"""Lossless PNG iTXt chunk codec and public API for OpenGolden metadata."""

from __future__ import annotations

import json
import os
import zlib
from dataclasses import dataclass
from pathlib import Path
from typing import Final, NoReturn

from .errors import (
    DecompressionError,
    DuplicateMetadataError,
    InvalidCrcError,
    InvalidJsonError,
    InvalidPngError,
    MalformedChunkError,
    ValidationError,
)
from .models import CHUNK_KEYWORD, OpenGoldenDocument, PixelSize
from .validator import parse_and_validate_document, validate_document

DEFAULT_MAX_DECOMPRESSED_BYTES: Final[int] = 64 * 1024 * 1024

_PNG_SIGNATURE: Final[bytes] = b"\x89PNG\r\n\x1a\n"
_TYPE_IHDR: Final[bytes] = b"IHDR"
_TYPE_ITXT: Final[bytes] = b"iTXt"
_TYPE_IEND: Final[bytes] = b"IEND"
_KEYWORD_BYTES: Final[bytes] = CHUNK_KEYWORD.encode("ascii")
_KEYWORD_PREFIX: Final[bytes] = _KEYWORD_BYTES + b"\x00"
_UTF8_BOM: Final[bytes] = b"\xef\xbb\xbf"

_MAX_CHUNK_LENGTH: Final[int] = 0x7FFFFFFF
_DECOMPRESS_SLICE_BYTES: Final[int] = 4096


@dataclass(frozen=True)
class _ChunkSpan:
    raw_start: int
    raw_end: int
    data_start: int
    data_length: int
    stored_crc: int
    is_open_golden: bool
    is_iend: bool


@dataclass(frozen=True)
class _ScannedPng:
    canvas_size: PixelSize
    chunks: tuple[_ChunkSpan, ...]
    open_golden_chunks: tuple[_ChunkSpan, ...]


def _as_bytes(png_bytes: bytes | bytearray | memoryview) -> bytes:
    if isinstance(png_bytes, bytes):
        return png_bytes
    return bytes(png_bytes)


def _read_u32_be(data: bytes, offset: int) -> int:
    return int.from_bytes(data[offset : offset + 4], "big")


def _has_open_golden_keyword(data: bytes, data_start: int, data_length: int) -> bool:
    if data_length < len(_KEYWORD_PREFIX):
        return False
    return data[data_start : data_start + len(_KEYWORD_PREFIX)] == _KEYWORD_PREFIX


def _scan_png(data: bytes) -> _ScannedPng:
    total_len = len(data)
    if not data.startswith(_PNG_SIGNATURE):
        raise InvalidPngError("Input does not begin with the 8-byte PNG signature.")

    chunks: list[_ChunkSpan] = []
    open_golden_chunks: list[_ChunkSpan] = []
    canvas_size: PixelSize | None = None
    seen_iend = False
    offset = len(_PNG_SIGNATURE)

    while offset < total_len:
        if total_len - offset < 12:
            raise InvalidPngError("Truncated PNG chunk header before IEND.")

        length = _read_u32_be(data, offset)
        if length > _MAX_CHUNK_LENGTH:
            raise InvalidPngError(
                f"PNG chunk length {length} exceeds maximum allowed size (0x7FFFFFFF)."
            )
        if length > total_len - offset - 12:
            raise InvalidPngError(
                f"Truncated PNG chunk at offset {offset} (declared {length} bytes)."
            )

        type_start = offset + 4
        data_start = offset + 8
        crc_offset = data_start + length
        raw_end = crc_offset + 4
        chunk_type = data[type_start:data_start]
        stored_crc = _read_u32_be(data, crc_offset)

        if not chunks:
            if chunk_type != _TYPE_IHDR or length != 13:
                raise InvalidPngError("First PNG chunk must be IHDR with length 13.")
            width = _read_u32_be(data, data_start)
            height = _read_u32_be(data, data_start + 4)
            if width < 1 or height < 1:
                raise InvalidPngError(
                    f"Invalid PNG IHDR dimensions: {width}x{height} "
                    "(both must be >= 1)."
                )
            canvas_size = PixelSize(width=width, height=height)

        is_iend = chunk_type == _TYPE_IEND
        if is_iend and length != 0:
            raise InvalidPngError(f"IEND chunk must have length 0, found {length}.")

        is_open_golden = chunk_type == _TYPE_ITXT and _has_open_golden_keyword(
            data,
            data_start,
            length,
        )

        span = _ChunkSpan(
            raw_start=offset,
            raw_end=raw_end,
            data_start=data_start,
            data_length=length,
            stored_crc=stored_crc,
            is_open_golden=is_open_golden,
            is_iend=is_iend,
        )
        chunks.append(span)
        if is_open_golden:
            open_golden_chunks.append(span)

        offset = raw_end
        if is_iend:
            seen_iend = True
            break

    if canvas_size is None or not seen_iend:
        raise InvalidPngError(
            "PNG stream is missing required IHDR or terminating IEND chunk."
        )

    return _ScannedPng(
        canvas_size=canvas_size,
        chunks=tuple(chunks),
        open_golden_chunks=tuple(open_golden_chunks),
    )


def _decompress_zlib_bounded(
    compressed: bytes,
    *,
    max_decompressed_bytes: int,
) -> bytes:
    decompressor = zlib.decompressobj()
    parts: list[bytes] = []
    total = 0
    limit_msg = (
        'Decompressed "opengolden" payload exceeds limit of '
        f"{max_decompressed_bytes} bytes."
    )

    try:
        pos = 0
        comp_len = len(compressed)
        while pos < comp_len:
            end = min(pos + _DECOMPRESS_SLICE_BYTES, comp_len)
            buf = compressed[pos:end]
            pos = end
            while buf:
                remaining = max_decompressed_bytes - total
                out = decompressor.decompress(buf, remaining + 1)
                total += len(out)
                if total > max_decompressed_bytes:
                    raise DecompressionError(limit_msg)
                if out:
                    parts.append(out)
                buf = decompressor.unconsumed_tail
                if buf and total >= max_decompressed_bytes:
                    raise DecompressionError(limit_msg)

        tail = decompressor.flush()
        total += len(tail)
        if total > max_decompressed_bytes:
            raise DecompressionError(limit_msg)
        if tail:
            parts.append(tail)
    except DecompressionError:
        raise
    except zlib.error as exc:
        raise DecompressionError(
            f'Failed to decompress zlib "opengolden" payload: {exc}'
        ) from exc

    if not decompressor.eof:
        raise DecompressionError(
            'Truncated or incomplete zlib stream in "opengolden" payload.'
        )
    return b"".join(parts)


def _decode_itxt_payload(
    chunk_data: bytes,
    *,
    max_decompressed_bytes: int,
) -> bytes:
    # Keyword "opengolden" is at [0:10], null separator at index 10.
    nul1 = len(_KEYWORD_BYTES)
    if nul1 + 3 > len(chunk_data):
        raise MalformedChunkError(
            'Truncated "opengolden" iTXt header before compression fields.'
        )

    compression_flag = chunk_data[nul1 + 1]
    compression_method = chunk_data[nul1 + 2]
    if compression_flag not in (0, 1):
        raise MalformedChunkError(
            f"Invalid iTXt compressionFlag {compression_flag} (expected 0 or 1)."
        )
    if compression_method != 0:
        raise MalformedChunkError(
            f"Invalid iTXt compressionMethod {compression_method} (expected 0)."
        )

    nul2 = chunk_data.find(0, nul1 + 3)
    if nul2 == -1:
        raise MalformedChunkError(
            'Truncated "opengolden" iTXt header: missing languageTag terminator.'
        )
    nul3 = chunk_data.find(0, nul2 + 1)
    if nul3 == -1:
        raise MalformedChunkError(
            'Truncated "opengolden" iTXt header: missing translatedKeyword terminator.'
        )

    payload = chunk_data[nul3 + 1 :]
    if compression_flag == 0:
        return payload

    return _decompress_zlib_bounded(
        payload,
        max_decompressed_bytes=max_decompressed_bytes,
    )


def _reject_json_constant(token: str) -> NoReturn:
    raise InvalidJsonError(
        f"OpenGolden JSON payload contains forbidden constant: {token}."
    )


def _encode_open_golden_chunk(
    document: OpenGoldenDocument,
    *,
    compress: bool,
) -> bytes:
    try:
        json_text = json.dumps(
            document.to_dict(),
            ensure_ascii=False,
            separators=(",", ":"),
            allow_nan=False,
        )
    except (TypeError, ValueError) as exc:
        raise ValidationError(f"Document is not JSON-serializable: {exc}") from exc

    json_bytes = json_text.encode("utf-8")
    payload = zlib.compress(json_bytes) if compress else json_bytes
    header = _KEYWORD_PREFIX + bytes([1 if compress else 0, 0, 0, 0])
    body = header + payload

    if len(body) > _MAX_CHUNK_LENGTH:
        raise ValidationError(
            f'Encoded "opengolden" chunk ({len(body)} bytes) exceeds PNG chunk limit.'
        )

    crc = zlib.crc32(_TYPE_ITXT + body) & 0xFFFFFFFF
    return len(body).to_bytes(4, "big") + _TYPE_ITXT + body + crc.to_bytes(4, "big")


def has_metadata(png_bytes: bytes | bytearray | memoryview) -> bool:
    """Return True if png_bytes is a valid PNG containing an "opengolden" chunk.

    Raises InvalidPngError on malformed PNG framing and DuplicateMetadataError
    if more than one "opengolden" iTXt chunk is present.
    """
    scanned = _scan_png(_as_bytes(png_bytes))
    if len(scanned.open_golden_chunks) > 1:
        raise DuplicateMetadataError(
            f'PNG contains {len(scanned.open_golden_chunks)} "opengolden" '
            "iTXt chunks; at most one is allowed."
        )
    return len(scanned.open_golden_chunks) == 1


def read(
    png_bytes: bytes | bytearray | memoryview,
    *,
    max_decompressed_bytes: int = DEFAULT_MAX_DECOMPRESSED_BYTES,
) -> OpenGoldenDocument | None:
    """Read and validate OpenGolden metadata from a PNG byte buffer.

    Returns None when png_bytes is a valid plain PNG with no "opengolden" chunk.
    Raises an OpenGoldenError subclass on invalid PNG framing, chunk corruption,
    duplicate chunks, invalid UTF-8/JSON, unsupported versions, or validation errors.
    """
    if isinstance(max_decompressed_bytes, bool) or max_decompressed_bytes < 1:
        raise ValueError("max_decompressed_bytes must be >= 1.")

    data = _as_bytes(png_bytes)
    scanned = _scan_png(data)
    if not scanned.open_golden_chunks:
        return None
    if len(scanned.open_golden_chunks) > 1:
        raise DuplicateMetadataError(
            f'PNG contains {len(scanned.open_golden_chunks)} "opengolden" '
            "iTXt chunks; at most one is allowed."
        )

    chunk = scanned.open_golden_chunks[0]
    crc_slice = memoryview(data)[
        chunk.raw_start + 4 : chunk.data_start + chunk.data_length
    ]
    computed_crc = zlib.crc32(crc_slice) & 0xFFFFFFFF
    if computed_crc != chunk.stored_crc:
        raise InvalidCrcError(
            'CRC-32 mismatch on "opengolden" iTXt chunk: '
            f"expected 0x{computed_crc:08x}, found 0x{chunk.stored_crc:08x}."
        )

    chunk_data = data[chunk.data_start : chunk.data_start + chunk.data_length]
    raw_payload = _decode_itxt_payload(
        chunk_data,
        max_decompressed_bytes=max_decompressed_bytes,
    )

    if raw_payload.startswith(_UTF8_BOM):
        raise InvalidJsonError("OpenGolden payload must not begin with a UTF-8 BOM.")

    try:
        json_text = raw_payload.decode("utf-8", errors="strict")
    except UnicodeDecodeError as exc:
        raise InvalidJsonError(f"OpenGolden payload is not valid UTF-8: {exc}") from exc

    try:
        decoded: object = json.loads(json_text, parse_constant=_reject_json_constant)
    except InvalidJsonError:
        raise
    except json.JSONDecodeError as exc:
        raise InvalidJsonError(f"OpenGolden payload is not valid JSON: {exc}") from exc

    if not isinstance(decoded, dict):
        raise InvalidJsonError("OpenGolden JSON root value must be an object.")

    return parse_and_validate_document(decoded, canvas_size=scanned.canvas_size)


def write(
    png_bytes: bytes | bytearray | memoryview,
    document: OpenGoldenDocument,
    *,
    compress: bool = False,
) -> bytes:
    """Validate png_bytes and document, then embed a single "opengolden" chunk.

    Replaces any existing "opengolden" iTXt chunk(s), inserts the new chunk
    immediately before IEND, and preserves all other chunks byte-for-byte.
    """
    data = _as_bytes(png_bytes)
    scanned = _scan_png(data)
    validate_document(document, canvas_size=scanned.canvas_size)

    encoded_chunk = _encode_open_golden_chunk(document, compress=compress)
    parts: list[bytes] = [_PNG_SIGNATURE]
    for chunk in scanned.chunks:
        if chunk.is_open_golden:
            continue
        if chunk.is_iend:
            parts.append(encoded_chunk)
        parts.append(data[chunk.raw_start : chunk.raw_end])
    return b"".join(parts)


def strip(png_bytes: bytes | bytearray | memoryview) -> bytes:
    """Validate PNG framing and remove all "opengolden" iTXt chunks.

    Preserves the PNG signature and all non-"opengolden" chunks byte-for-byte.
    """
    data = _as_bytes(png_bytes)
    scanned = _scan_png(data)
    parts: list[bytes] = [_PNG_SIGNATURE]
    for chunk in scanned.chunks:
        if chunk.is_open_golden:
            continue
        parts.append(data[chunk.raw_start : chunk.raw_end])
    return b"".join(parts)


def validate(
    document: OpenGoldenDocument,
    *,
    canvas_size: PixelSize | None = None,
) -> None:
    """Validate a document standalone or against an optional PNG canvas size."""
    validate_document(document, canvas_size=canvas_size)


def validate_png(
    png_bytes: bytes | bytearray | memoryview,
    *,
    max_decompressed_bytes: int = DEFAULT_MAX_DECOMPRESSED_BYTES,
) -> None:
    """Validate a PNG buffer's container framing and embedded metadata (if present)."""
    read(png_bytes, max_decompressed_bytes=max_decompressed_bytes)


# ---------------------------------------------------------------------------
# Convenience file helpers
# ---------------------------------------------------------------------------


def read_file(
    path: str | os.PathLike[str],
    *,
    max_decompressed_bytes: int = DEFAULT_MAX_DECOMPRESSED_BYTES,
) -> OpenGoldenDocument | None:
    """Read and validate OpenGolden metadata from a PNG file on disk."""
    data = Path(path).read_bytes()
    return read(data, max_decompressed_bytes=max_decompressed_bytes)


def write_file(
    path: str | os.PathLike[str],
    document: OpenGoldenDocument,
    *,
    compress: bool = False,
) -> None:
    """Embed document into a PNG file in place, preserving all other chunks."""
    file_path = Path(path)
    updated = write(file_path.read_bytes(), document, compress=compress)
    file_path.write_bytes(updated)


def strip_file(path: str | os.PathLike[str]) -> None:
    """Strip all "opengolden" metadata chunks from a PNG file in place."""
    file_path = Path(path)
    stripped = strip(file_path.read_bytes())
    file_path.write_bytes(stripped)


def has_metadata_file(path: str | os.PathLike[str]) -> bool:
    """Return True if the PNG file at path contains an "opengolden" chunk."""
    return has_metadata(Path(path).read_bytes())
