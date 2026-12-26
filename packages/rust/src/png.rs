//! Lossless PNG chunk walker and OpenGolden `"opengolden"` `iTXt` codec.

use std::fs;
use std::path::Path;

use crate::crc32::{compute_chunk_crc32, compute_crc32};
use crate::error::OpenGoldenError;
use crate::json::JsonValue;
use crate::model::{OpenGoldenDocument, PixelSize, DEFAULT_MAX_DECOMPRESSED_BYTES};
use crate::validator::{parse_and_validate_document, validate_document};
use crate::zlib::{compress_zlib, decompress_zlib};

const PNG_SIGNATURE: [u8; 8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
const TYPE_IHDR: [u8; 4] = *b"IHDR";
const TYPE_ITXT: [u8; 4] = *b"iTXt";
const TYPE_IEND: [u8; 4] = *b"IEND";
const KEYWORD_BYTES: &[u8] = b"opengolden";
const MAX_CHUNK_LENGTH: u32 = 0x7FFF_FFFF;

struct ChunkSpan {
    raw_start: usize,
    raw_end: usize,
    data_start: usize,
    data_end: usize,
    stored_crc: u32,
    is_open_golden: bool,
    is_iend: bool,
}

struct ScannedPng {
    canvas_size: PixelSize,
    chunks: Vec<ChunkSpan>,
    open_golden_indices: Vec<usize>,
}

fn has_open_golden_keyword(data: &[u8]) -> bool {
    data.len() > KEYWORD_BYTES.len()
        && data[..KEYWORD_BYTES.len()] == *KEYWORD_BYTES
        && data[KEYWORD_BYTES.len()] == 0x00
}

fn scan_png(bytes: &[u8]) -> Result<ScannedPng, OpenGoldenError> {
    if bytes.len() < PNG_SIGNATURE.len() || bytes[..PNG_SIGNATURE.len()] != PNG_SIGNATURE {
        return Err(OpenGoldenError::InvalidPng(
            "Input does not begin with the 8-byte PNG signature.".to_string(),
        ));
    }

    let mut chunks = Vec::new();
    let mut open_golden_indices = Vec::new();
    let mut canvas_size: Option<PixelSize> = None;
    let mut seen_iend = false;
    let mut offset = PNG_SIGNATURE.len();

    while offset < bytes.len() {
        if bytes.len() - offset < 12 {
            return Err(OpenGoldenError::InvalidPng(
                "Truncated PNG chunk header before IEND.".to_string(),
            ));
        }

        let length_u32 = u32::from_be_bytes([
            bytes[offset],
            bytes[offset + 1],
            bytes[offset + 2],
            bytes[offset + 3],
        ]);
        if length_u32 > MAX_CHUNK_LENGTH {
            return Err(OpenGoldenError::InvalidPng(format!(
                "PNG chunk length {length_u32} exceeds maximum allowed size (0x7FFFFFFF)."
            )));
        }
        let length = usize::try_from(length_u32).map_err(|_| {
            OpenGoldenError::InvalidPng(format!(
                "PNG chunk length {length_u32} exceeds addressable memory."
            ))
        })?;
        if length > bytes.len() - offset - 12 {
            return Err(OpenGoldenError::InvalidPng(format!(
                "Truncated PNG chunk at offset {offset} (declared {length} bytes)."
            )));
        }

        let chunk_type = &bytes[offset + 4..offset + 8];
        let data_start = offset + 8;
        let data_end = data_start + length;
        let crc_offset = data_end;
        let raw_end = crc_offset + 4;
        let stored_crc = u32::from_be_bytes([
            bytes[crc_offset],
            bytes[crc_offset + 1],
            bytes[crc_offset + 2],
            bytes[crc_offset + 3],
        ]);

        if chunks.is_empty() {
            if chunk_type != TYPE_IHDR || length != 13 {
                return Err(OpenGoldenError::InvalidPng(
                    "First PNG chunk must be IHDR with length 13.".to_string(),
                ));
            }
            let width = u32::from_be_bytes([
                bytes[data_start],
                bytes[data_start + 1],
                bytes[data_start + 2],
                bytes[data_start + 3],
            ]);
            let height = u32::from_be_bytes([
                bytes[data_start + 4],
                bytes[data_start + 5],
                bytes[data_start + 6],
                bytes[data_start + 7],
            ]);
            if width < 1 || height < 1 {
                return Err(OpenGoldenError::InvalidPng(format!(
                    "Invalid PNG IHDR dimensions: {width}x{height} (both must be >= 1)."
                )));
            }
            canvas_size = Some(PixelSize::new(i64::from(width), i64::from(height)));
        }

        let is_iend = chunk_type == TYPE_IEND;
        if is_iend && length != 0 {
            return Err(OpenGoldenError::InvalidPng(format!(
                "IEND chunk must have length 0, found {length}."
            )));
        }

        let is_open_golden =
            chunk_type == TYPE_ITXT && has_open_golden_keyword(&bytes[data_start..data_end]);

        let chunk_idx = chunks.len();
        chunks.push(ChunkSpan {
            raw_start: offset,
            raw_end,
            data_start,
            data_end,
            stored_crc,
            is_open_golden,
            is_iend,
        });
        if is_open_golden {
            open_golden_indices.push(chunk_idx);
        }

        offset = raw_end;
        if is_iend {
            seen_iend = true;
            break;
        }
    }

    let Some(canvas_size) = canvas_size else {
        return Err(OpenGoldenError::InvalidPng(
            "PNG stream is missing required IHDR chunk.".to_string(),
        ));
    };
    if !seen_iend {
        return Err(OpenGoldenError::InvalidPng(
            "PNG stream is missing required terminating IEND chunk.".to_string(),
        ));
    }

    Ok(ScannedPng {
        canvas_size,
        chunks,
        open_golden_indices,
    })
}

fn decode_itxt_payload(
    chunk_data: &[u8],
    max_decompressed_bytes: usize,
) -> Result<Vec<u8>, OpenGoldenError> {
    // Keyword ("opengolden") is already verified at [0..10), NUL at index 10.
    const NUL1: usize = 10;
    if chunk_data.len() < NUL1 + 3 {
        return Err(OpenGoldenError::MalformedChunk(
            "Truncated \"opengolden\" iTXt header before compression fields.".to_string(),
        ));
    }

    let compression_flag = chunk_data[NUL1 + 1];
    let compression_method = chunk_data[NUL1 + 2];
    if compression_flag != 0 && compression_flag != 1 {
        return Err(OpenGoldenError::MalformedChunk(format!(
            "Invalid iTXt compressionFlag {compression_flag} (expected 0 or 1)."
        )));
    }
    if compression_method != 0 {
        return Err(OpenGoldenError::MalformedChunk(format!(
            "Invalid iTXt compressionMethod {compression_method} (expected 0)."
        )));
    }

    let nul2_rel = chunk_data[NUL1 + 3..]
        .iter()
        .position(|&b| b == 0x00)
        .ok_or_else(|| {
            OpenGoldenError::MalformedChunk(
                "Truncated \"opengolden\" iTXt header: missing languageTag terminator.".to_string(),
            )
        })?;
    let nul2 = NUL1 + 3 + nul2_rel;

    let nul3_rel = chunk_data[nul2 + 1..]
        .iter()
        .position(|&b| b == 0x00)
        .ok_or_else(|| {
            OpenGoldenError::MalformedChunk(
                "Truncated \"opengolden\" iTXt header: missing translatedKeyword terminator."
                    .to_string(),
            )
        })?;
    let nul3 = nul2 + 1 + nul3_rel;

    let payload = &chunk_data[nul3 + 1..];
    if compression_flag == 0 {
        Ok(payload.to_vec())
    } else {
        decompress_zlib(payload, max_decompressed_bytes)
    }
}

fn encode_open_golden_chunk(
    document: &OpenGoldenDocument,
    compress: bool,
) -> Result<Vec<u8>, OpenGoldenError> {
    let json_text = document.to_json().to_compact_string()?;
    let json_bytes = json_text.as_bytes();
    let payload: Vec<u8> = if compress {
        compress_zlib(json_bytes)
    } else {
        json_bytes.to_vec()
    };

    let mut body = Vec::with_capacity(KEYWORD_BYTES.len() + 5 + payload.len());
    body.extend_from_slice(KEYWORD_BYTES);
    body.push(0x00); // keyword null separator
    body.push(if compress { 0x01 } else { 0x00 }); // compressionFlag
    body.push(0x00); // compressionMethod (0 = zlib/DEFLATE)
    body.push(0x00); // empty languageTag terminator
    body.push(0x00); // empty translatedKeyword terminator
    body.extend_from_slice(&payload);

    let body_len_u32 = u32::try_from(body.len())
        .ok()
        .filter(|&n| n <= MAX_CHUNK_LENGTH);
    let Some(body_len) = body_len_u32 else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Encoded \"opengolden\" chunk ({} bytes) exceeds PNG chunk limit.",
            body.len()
        )));
    };

    let crc = compute_chunk_crc32(&TYPE_ITXT, &body);
    let mut chunk = Vec::with_capacity(12 + body.len());
    chunk.extend_from_slice(&body_len.to_be_bytes());
    chunk.extend_from_slice(&TYPE_ITXT);
    chunk.extend_from_slice(&body);
    chunk.extend_from_slice(&crc.to_be_bytes());
    Ok(chunk)
}

/// Reads and validates `"opengolden"` metadata from `png_bytes` using the default
/// 64 MiB decompression limit.
///
/// Returns `Ok(None)` when `png_bytes` is a valid plain PNG with no `"opengolden"` chunk.
pub fn read(png_bytes: &[u8]) -> Result<Option<OpenGoldenDocument>, OpenGoldenError> {
    read_with_limit(png_bytes, DEFAULT_MAX_DECOMPRESSED_BYTES)
}

/// Reads and validates `"opengolden"` metadata from `png_bytes` with a custom
/// `max_decompressed_bytes` limit for zlib payloads.
///
/// Returns `Ok(None)` when `png_bytes` is a valid plain PNG with no `"opengolden"` chunk.
pub fn read_with_limit(
    png_bytes: &[u8],
    max_decompressed_bytes: usize,
) -> Result<Option<OpenGoldenDocument>, OpenGoldenError> {
    if max_decompressed_bytes == 0 {
        return Err(OpenGoldenError::DecompressionError(
            "max_decompressed_bytes must be >= 1.".to_string(),
        ));
    }

    let scanned = scan_png(png_bytes)?;
    if scanned.open_golden_indices.is_empty() {
        return Ok(None);
    }
    if scanned.open_golden_indices.len() > 1 {
        return Err(OpenGoldenError::DuplicateMetadata(format!(
            "PNG contains {} \"opengolden\" iTXt chunks; at most one is allowed.",
            scanned.open_golden_indices.len()
        )));
    }

    let chunk = &scanned.chunks[scanned.open_golden_indices[0]];
    let computed_crc = compute_crc32(&png_bytes[chunk.raw_start + 4..chunk.data_end]);
    if computed_crc != chunk.stored_crc {
        return Err(OpenGoldenError::InvalidCrc(format!(
            "CRC-32 mismatch on \"opengolden\" iTXt chunk: expected 0x{computed_crc:08x}, found 0x{:08x}.",
            chunk.stored_crc
        )));
    }

    let raw_payload = decode_itxt_payload(
        &png_bytes[chunk.data_start..chunk.data_end],
        max_decompressed_bytes,
    )?;

    if raw_payload.starts_with(&[0xEF, 0xBB, 0xBF]) {
        return Err(OpenGoldenError::InvalidJson(
            "OpenGolden payload must not begin with a UTF-8 BOM.".to_string(),
        ));
    }

    let json_text = std::str::from_utf8(&raw_payload).map_err(|e| {
        OpenGoldenError::InvalidJson(format!("OpenGolden payload is not valid UTF-8: {e}"))
    })?;

    let decoded = JsonValue::parse(json_text)?;
    let Some(root_obj) = decoded.as_object() else {
        return Err(OpenGoldenError::InvalidJson(
            "OpenGolden JSON root value must be an object.".to_string(),
        ));
    };

    let document = parse_and_validate_document(root_obj, Some(scanned.canvas_size))?;
    Ok(Some(document))
}

/// Validates `png_bytes` and `document` (including `IHDR` canvas bounds), replaces
/// any existing `"opengolden"` chunk(s), and returns updated PNG bytes with all
/// other chunks preserved byte-for-byte.
///
/// Pass `compress = false` for standard uncompressed UTF-8 JSON (default per spec)
/// or `compress = true` for RFC 1950 zlib compression.
pub fn write(
    png_bytes: &[u8],
    document: &OpenGoldenDocument,
    compress: bool,
) -> Result<Vec<u8>, OpenGoldenError> {
    let scanned = scan_png(png_bytes)?;
    validate_document(document, Some(scanned.canvas_size))?;

    let encoded_chunk = encode_open_golden_chunk(document, compress)?;
    let mut out = Vec::with_capacity(png_bytes.len() + encoded_chunk.len());
    out.extend_from_slice(&PNG_SIGNATURE);

    for chunk in &scanned.chunks {
        if chunk.is_open_golden {
            continue;
        }
        if chunk.is_iend {
            out.extend_from_slice(&encoded_chunk);
        }
        out.extend_from_slice(&png_bytes[chunk.raw_start..chunk.raw_end]);
    }

    Ok(out)
}

/// Validates PNG framing and removes all `"opengolden"` `iTXt` chunks while
/// preserving all other chunks byte-for-byte.
pub fn strip(png_bytes: &[u8]) -> Result<Vec<u8>, OpenGoldenError> {
    let scanned = scan_png(png_bytes)?;
    let mut out = Vec::with_capacity(png_bytes.len());
    out.extend_from_slice(&PNG_SIGNATURE);

    for chunk in &scanned.chunks {
        if chunk.is_open_golden {
            continue;
        }
        out.extend_from_slice(&png_bytes[chunk.raw_start..chunk.raw_end]);
    }

    Ok(out)
}

/// Returns `Ok(true)` if `png_bytes` is a valid PNG containing an `"opengolden"`
/// `iTXt` chunk, or `Ok(false)` for a valid plain PNG.
///
/// Rejects invalid PNG framing (`InvalidPng`) and duplicate `"opengolden"` chunks
/// (`DuplicateMetadata`).
pub fn has_metadata(png_bytes: &[u8]) -> Result<bool, OpenGoldenError> {
    let scanned = scan_png(png_bytes)?;
    if scanned.open_golden_indices.len() > 1 {
        return Err(OpenGoldenError::DuplicateMetadata(format!(
            "PNG contains {} \"opengolden\" iTXt chunks; at most one is allowed.",
            scanned.open_golden_indices.len()
        )));
    }
    Ok(!scanned.open_golden_indices.is_empty())
}

/// Validates `document` standalone (or against an optional PNG `canvas_size`).
pub fn validate(
    document: &OpenGoldenDocument,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    validate_document(document, canvas_size)
}

/// Validates a PNG buffer's container framing and embedded OpenGolden metadata
/// (if present). Plain PNGs without metadata are valid.
pub fn validate_png(png_bytes: &[u8]) -> Result<(), OpenGoldenError> {
    validate_png_with_limit(png_bytes, DEFAULT_MAX_DECOMPRESSED_BYTES)
}

/// Validates a PNG buffer's container framing and embedded OpenGolden metadata
/// using a custom `max_decompressed_bytes` limit.
pub fn validate_png_with_limit(
    png_bytes: &[u8],
    max_decompressed_bytes: usize,
) -> Result<(), OpenGoldenError> {
    let _ = read_with_limit(png_bytes, max_decompressed_bytes)?;
    Ok(())
}

// ---------------------------------------------------------------------------
// File convenience helpers
// ---------------------------------------------------------------------------

/// Reads and validates OpenGolden metadata from a PNG file on disk.
pub fn read_file(path: impl AsRef<Path>) -> Result<Option<OpenGoldenDocument>, OpenGoldenError> {
    read_file_with_limit(path, DEFAULT_MAX_DECOMPRESSED_BYTES)
}

/// Reads and validates OpenGolden metadata from a PNG file on disk using a custom
/// `max_decompressed_bytes` limit.
pub fn read_file_with_limit(
    path: impl AsRef<Path>,
    max_decompressed_bytes: usize,
) -> Result<Option<OpenGoldenDocument>, OpenGoldenError> {
    let bytes = fs::read(path)?;
    read_with_limit(&bytes, max_decompressed_bytes)
}

/// Embeds `document` into a PNG file in place, losslessly preserving all
/// non-`"opengolden"` chunks.
pub fn write_file(
    path: impl AsRef<Path>,
    document: &OpenGoldenDocument,
    compress: bool,
) -> Result<(), OpenGoldenError> {
    let path = path.as_ref();
    let bytes = fs::read(path)?;
    let updated = write(&bytes, document, compress)?;
    fs::write(path, updated)?;
    Ok(())
}

/// Strips all `"opengolden"` metadata chunks from a PNG file in place.
pub fn strip_file(path: impl AsRef<Path>) -> Result<(), OpenGoldenError> {
    let path = path.as_ref();
    let bytes = fs::read(path)?;
    let stripped = strip(&bytes)?;
    fs::write(path, stripped)?;
    Ok(())
}

/// Returns `Ok(true)` if the PNG file at `path` contains an `"opengolden"` chunk.
pub fn has_metadata_file(path: impl AsRef<Path>) -> Result<bool, OpenGoldenError> {
    let bytes = fs::read(path)?;
    has_metadata(&bytes)
}
