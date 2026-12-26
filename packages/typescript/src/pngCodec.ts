import {
  readFileSync as fsReadFileSync,
  writeFileSync as fsWriteFileSync,
  type PathLike,
} from "node:fs";
import {
  readFile as fsReadFile,
  writeFile as fsWriteFile,
} from "node:fs/promises";
import { deflateSync, inflateSync } from "node:zlib";

import { computeChunkCrc32, computeCrc32 } from "./crc32.js";
import {
  DecompressionError,
  DuplicateMetadataError,
  InvalidCrcError,
  InvalidJsonError,
  InvalidPngError,
  MalformedChunkError,
  ValidationError,
} from "./errors.js";
import {
  DEFAULT_MAX_DECOMPRESSED_BYTES,
  type OpenGoldenDocument,
  type PixelSize,
  type ReadOptions,
  type ValidateOptions,
  type WriteOptions,
} from "./types.js";
import { parseAndValidateDocument, validateDocument } from "./validator.js";

const PNG_SIGNATURE = new Uint8Array([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
]);
const TYPE_IHDR = new Uint8Array([0x49, 0x48, 0x44, 0x52]); // IHDR
const TYPE_ITXT = new Uint8Array([0x69, 0x54, 0x58, 0x74]); // iTXt
const TYPE_IEND = new Uint8Array([0x49, 0x45, 0x4e, 0x44]); // IEND
const KEYWORD_BYTES = new Uint8Array([
  0x6f, 0x70, 0x65, 0x6e, 0x67, 0x6f, 0x6c, 0x64, 0x65, 0x6e, // opengolden
]);

const MAX_CHUNK_LENGTH = 0x7fffffff;

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

interface ChunkSpan {
  readonly rawStart: number;
  readonly rawEnd: number;
  readonly dataStart: number;
  readonly dataLength: number;
  readonly storedCrc: number;
  readonly isOpenGolden: boolean;
  readonly isIend: boolean;
}

interface ScannedPng {
  readonly canvasSize: PixelSize;
  readonly chunks: readonly ChunkSpan[];
  readonly openGoldenChunks: readonly ChunkSpan[];
}

function bytesEqualAt(
  bytes: Uint8Array,
  offset: number,
  expected: Uint8Array,
): boolean {
  if (offset + expected.byteLength > bytes.byteLength) return false;
  for (let i = 0; i < expected.byteLength; i++) {
    if (bytes[offset + i] !== expected[i]) return false;
  }
  return true;
}

function hasOpenGoldenKeyword(
  bytes: Uint8Array,
  dataStart: number,
  dataLength: number,
): boolean {
  if (dataLength < KEYWORD_BYTES.byteLength + 1) return false;
  for (let i = 0; i < KEYWORD_BYTES.byteLength; i++) {
    if (bytes[dataStart + i] !== KEYWORD_BYTES[i]) return false;
  }
  return bytes[dataStart + KEYWORD_BYTES.byteLength] === 0x00;
}

function scanPng(bytes: Uint8Array): ScannedPng {
  if (
    bytes.byteLength < PNG_SIGNATURE.byteLength ||
    !bytesEqualAt(bytes, 0, PNG_SIGNATURE)
  ) {
    throw new InvalidPngError(
      "Input does not begin with the 8-byte PNG signature.",
    );
  }

  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const chunks: ChunkSpan[] = [];
  const openGoldenChunks: ChunkSpan[] = [];
  let canvasSize: PixelSize | undefined;
  let seenIend = false;
  let offset = PNG_SIGNATURE.byteLength;

  while (offset < bytes.byteLength) {
    if (bytes.byteLength - offset < 12) {
      throw new InvalidPngError("Truncated PNG chunk header before IEND.");
    }

    const length = view.getUint32(offset, false);
    if (length > MAX_CHUNK_LENGTH) {
      throw new InvalidPngError(
        `PNG chunk length ${length} exceeds maximum allowed size (0x7FFFFFFF).`,
      );
    }
    if (length > bytes.byteLength - offset - 12) {
      throw new InvalidPngError(
        `Truncated PNG chunk at offset ${offset} (declared ${length} bytes).`,
      );
    }

    const typeOffset = offset + 4;
    const dataStart = offset + 8;
    const crcOffset = dataStart + length;
    const rawEnd = crcOffset + 4;
    const storedCrc = view.getUint32(crcOffset, false);

    if (chunks.length === 0) {
      if (!bytesEqualAt(bytes, typeOffset, TYPE_IHDR) || length !== 13) {
        throw new InvalidPngError(
          "First PNG chunk must be IHDR with length 13.",
        );
      }
      const width = view.getUint32(dataStart, false);
      const height = view.getUint32(dataStart + 4, false);
      if (width < 1 || height < 1) {
        throw new InvalidPngError(
          `Invalid PNG IHDR dimensions: ${width}x${height} (both must be >= 1).`,
        );
      }
      canvasSize = { width, height };
    }

    const isIend = bytesEqualAt(bytes, typeOffset, TYPE_IEND);
    if (isIend && length !== 0) {
      throw new InvalidPngError(
        `IEND chunk must have length 0, found ${length}.`,
      );
    }

    const isOpenGolden =
      bytesEqualAt(bytes, typeOffset, TYPE_ITXT) &&
      hasOpenGoldenKeyword(bytes, dataStart, length);

    const span: ChunkSpan = {
      rawStart: offset,
      rawEnd,
      dataStart,
      dataLength: length,
      storedCrc,
      isOpenGolden,
      isIend,
    };
    chunks.push(span);
    if (isOpenGolden) {
      openGoldenChunks.push(span);
    }

    offset = rawEnd;
    if (isIend) {
      seenIend = true;
      break;
    }
  }

  if (canvasSize === undefined || !seenIend) {
    throw new InvalidPngError(
      "PNG stream is missing required IHDR or terminating IEND chunk.",
    );
  }

  return { canvasSize, chunks, openGoldenChunks };
}

function decodeItxtPayload(
  chunkData: Uint8Array,
  maxDecompressedBytes: number,
): Uint8Array {
  // Keyword ("opengolden") is already verified at [0..10), 0x00 at index 10.
  const nul1 = KEYWORD_BYTES.byteLength;
  if (nul1 + 3 > chunkData.byteLength) {
    throw new MalformedChunkError(
      'Truncated "opengolden" iTXt header before compression fields.',
    );
  }

  const compressionFlag = chunkData[nul1 + 1]!;
  const compressionMethod = chunkData[nul1 + 2]!;
  if (compressionFlag !== 0 && compressionFlag !== 1) {
    throw new MalformedChunkError(
      `Invalid iTXt compressionFlag ${compressionFlag} (expected 0 or 1).`,
    );
  }
  if (compressionMethod !== 0) {
    throw new MalformedChunkError(
      `Invalid iTXt compressionMethod ${compressionMethod} (expected 0).`,
    );
  }

  const nul2 = chunkData.indexOf(0x00, nul1 + 3);
  if (nul2 === -1) {
    throw new MalformedChunkError(
      'Truncated "opengolden" iTXt header: missing languageTag terminator.',
    );
  }
  const nul3 = chunkData.indexOf(0x00, nul2 + 1);
  if (nul3 === -1) {
    throw new MalformedChunkError(
      'Truncated "opengolden" iTXt header: missing translatedKeyword terminator.',
    );
  }

  const payload = chunkData.subarray(nul3 + 1);
  if (compressionFlag === 0) {
    return payload;
  }

  let inflated: Buffer;
  try {
    inflated = inflateSync(payload, { maxOutputLength: maxDecompressedBytes });
  } catch (error) {
    throw new DecompressionError(
      `Failed to decompress zlib "opengolden" payload: ${
        error instanceof Error ? error.message : String(error)
      }`,
      { cause: error },
    );
  }

  if (inflated.byteLength > maxDecompressedBytes) {
    throw new DecompressionError(
      `Decompressed "opengolden" payload exceeds limit of ${maxDecompressedBytes} bytes.`,
    );
  }

  return inflated;
}

function encodeOpenGoldenChunk(
  document: OpenGoldenDocument,
  compress: boolean,
): Uint8Array {
  let jsonString: string;
  try {
    jsonString = JSON.stringify(document);
  } catch (error) {
    throw new ValidationError(
      `Failed to serialize OpenGolden document to JSON: ${
        error instanceof Error ? error.message : String(error)
      }`,
      { cause: error },
    );
  }

  const jsonBytes = textEncoder.encode(jsonString);
  const payload: Uint8Array = compress ? deflateSync(jsonBytes) : jsonBytes;

  // Header: "opengolden" (10) + NUL + compressionFlag + compressionMethod + NUL + NUL = 15 bytes
  const headerLength = KEYWORD_BYTES.byteLength + 5;
  const bodyLength = headerLength + payload.byteLength;
  if (bodyLength > MAX_CHUNK_LENGTH) {
    throw new ValidationError(
      `Encoded "opengolden" chunk (${bodyLength} bytes) exceeds PNG chunk limit.`,
    );
  }

  const body = new Uint8Array(bodyLength);
  body.set(KEYWORD_BYTES, 0);
  body[10] = 0x00; // keyword null separator
  body[11] = compress ? 0x01 : 0x00; // compressionFlag
  body[12] = 0x00; // compressionMethod (0 = zlib/DEFLATE)
  body[13] = 0x00; // empty languageTag terminator
  body[14] = 0x00; // empty translatedKeyword terminator
  body.set(payload, headerLength);

  const crc = computeChunkCrc32(TYPE_ITXT, body);
  const chunk = new Uint8Array(12 + bodyLength);
  const view = new DataView(chunk.buffer, chunk.byteOffset, chunk.byteLength);
  view.setUint32(0, bodyLength, false);
  chunk.set(TYPE_ITXT, 4);
  chunk.set(body, 8);
  view.setUint32(8 + bodyLength, crc, false);
  return chunk;
}

/**
 * Returns `true` if `pngBytes` is a valid PNG containing an `"opengolden"`
 * `iTXt` chunk, or `false` for a valid plain PNG.
 *
 * Throws {@link InvalidPngError} on malformed PNG framing and
 * {@link DuplicateMetadataError} if more than one `"opengolden"` chunk exists.
 */
export function hasMetadata(pngBytes: Uint8Array): boolean {
  const scanned = scanPng(pngBytes);
  if (scanned.openGoldenChunks.length > 1) {
    throw new DuplicateMetadataError(
      `PNG contains ${scanned.openGoldenChunks.length} "opengolden" iTXt chunks; at most one is allowed.`,
    );
  }
  return scanned.openGoldenChunks.length === 1;
}

/**
 * Reads and validates `"opengolden"` metadata from `pngBytes`.
 *
 * Returns `null` when `pngBytes` is a valid plain PNG with no `"opengolden"`
 * chunk. Throws a subclass of {@link OpenGoldenError} on invalid PNG framing,
 * chunk corruption, duplicate chunks, invalid UTF-8/JSON, unsupported versions,
 * or schema/semantic/canvas-bounds validation errors.
 */
export function read(
  pngBytes: Uint8Array,
  options?: ReadOptions,
): OpenGoldenDocument | null {
  const maxDecompressedBytes =
    options?.maxDecompressedBytes ?? DEFAULT_MAX_DECOMPRESSED_BYTES;
  if (!Number.isInteger(maxDecompressedBytes) || maxDecompressedBytes < 1) {
    throw new RangeError("maxDecompressedBytes must be an integer >= 1.");
  }

  const scanned = scanPng(pngBytes);
  if (scanned.openGoldenChunks.length === 0) {
    return null;
  }
  if (scanned.openGoldenChunks.length > 1) {
    throw new DuplicateMetadataError(
      `PNG contains ${scanned.openGoldenChunks.length} "opengolden" iTXt chunks; at most one is allowed.`,
    );
  }

  const chunk = scanned.openGoldenChunks[0]!;
  const computedCrc = computeCrc32(
    pngBytes,
    chunk.rawStart + 4,
    chunk.dataStart + chunk.dataLength,
  );
  if (computedCrc !== chunk.storedCrc) {
    throw new InvalidCrcError(
      `CRC-32 mismatch on "opengolden" iTXt chunk: expected 0x${computedCrc
        .toString(16)
        .padStart(8, "0")}, found 0x${chunk.storedCrc
        .toString(16)
        .padStart(8, "0")}.`,
    );
  }

  const chunkData = pngBytes.subarray(
    chunk.dataStart,
    chunk.dataStart + chunk.dataLength,
  );
  const rawPayload = decodeItxtPayload(chunkData, maxDecompressedBytes);

  if (
    rawPayload.byteLength >= 3 &&
    rawPayload[0] === 0xef &&
    rawPayload[1] === 0xbb &&
    rawPayload[2] === 0xbf
  ) {
    throw new InvalidJsonError(
      "OpenGolden payload must not begin with a UTF-8 BOM.",
    );
  }

  let jsonText: string;
  try {
    jsonText = textDecoder.decode(rawPayload);
  } catch (error) {
    throw new InvalidJsonError(
      `OpenGolden payload is not valid UTF-8: ${
        error instanceof Error ? error.message : String(error)
      }`,
      { cause: error },
    );
  }

  let decoded: unknown;
  try {
    decoded = JSON.parse(jsonText);
  } catch (error) {
    throw new InvalidJsonError(
      `OpenGolden payload is not valid JSON: ${
        error instanceof Error ? error.message : String(error)
      }`,
      { cause: error },
    );
  }

  if (typeof decoded !== "object" || decoded === null || Array.isArray(decoded)) {
    throw new InvalidJsonError("OpenGolden JSON root value must be an object.");
  }

  return parseAndValidateDocument(decoded, { canvasSize: scanned.canvasSize });
}

/**
 * Validates `pngBytes` and `document` (including `IHDR` canvas bounds),
 * replaces any existing `"opengolden"` chunk(s), and inserts a single new
 * `"opengolden"` `iTXt` chunk immediately before `IEND` while preserving all
 * other chunks byte-for-byte.
 */
export function write(
  pngBytes: Uint8Array,
  document: OpenGoldenDocument,
  options?: WriteOptions,
): Uint8Array {
  const scanned = scanPng(pngBytes);
  const validated = parseAndValidateDocument(document, {
    canvasSize: scanned.canvasSize,
  });
  const compress = options?.compress ?? false;
  const encodedChunk = encodeOpenGoldenChunk(validated, compress);

  let totalLength = PNG_SIGNATURE.byteLength + encodedChunk.byteLength;
  for (const chunk of scanned.chunks) {
    if (!chunk.isOpenGolden) {
      totalLength += chunk.rawEnd - chunk.rawStart;
    }
  }

  const out = new Uint8Array(totalLength);
  let cursor = 0;
  out.set(PNG_SIGNATURE, cursor);
  cursor += PNG_SIGNATURE.byteLength;

  for (const chunk of scanned.chunks) {
    if (chunk.isOpenGolden) continue;
    if (chunk.isIend) {
      out.set(encodedChunk, cursor);
      cursor += encodedChunk.byteLength;
    }
    const rawSlice = pngBytes.subarray(chunk.rawStart, chunk.rawEnd);
    out.set(rawSlice, cursor);
    cursor += rawSlice.byteLength;
  }

  return out;
}

/**
 * Validates PNG framing and removes all `"opengolden"` `iTXt` chunks while
 * preserving all other chunks byte-for-byte.
 */
export function strip(pngBytes: Uint8Array): Uint8Array {
  const scanned = scanPng(pngBytes);

  let totalLength = PNG_SIGNATURE.byteLength;
  for (const chunk of scanned.chunks) {
    if (!chunk.isOpenGolden) {
      totalLength += chunk.rawEnd - chunk.rawStart;
    }
  }

  const out = new Uint8Array(totalLength);
  let cursor = 0;
  out.set(PNG_SIGNATURE, cursor);
  cursor += PNG_SIGNATURE.byteLength;

  for (const chunk of scanned.chunks) {
    if (chunk.isOpenGolden) continue;
    const rawSlice = pngBytes.subarray(chunk.rawStart, chunk.rawEnd);
    out.set(rawSlice, cursor);
    cursor += rawSlice.byteLength;
  }

  return out;
}

/**
 * Validates an {@link OpenGoldenDocument} standalone (or against an optional
 * PNG `canvasSize`).
 */
export function validate(
  document: OpenGoldenDocument,
  options?: ValidateOptions,
): void {
  validateDocument(document, options);
}

/**
 * Validates a PNG buffer's container framing and embedded OpenGolden metadata
 * (if present). Valid plain PNGs without metadata succeed.
 */
export function validatePng(
  pngBytes: Uint8Array,
  options?: ReadOptions,
): void {
  read(pngBytes, options);
}

// ---------------------------------------------------------------------------
// Async & synchronous Node.js file convenience helpers
// ---------------------------------------------------------------------------

/** Reads and validates OpenGolden metadata from a PNG file on disk. */
export async function readFile(
  path: PathLike,
  options?: ReadOptions,
): Promise<OpenGoldenDocument | null> {
  const bytes = await fsReadFile(path);
  return read(bytes, options);
}

/** Synchronously reads and validates OpenGolden metadata from a PNG file. */
export function readFileSync(
  path: PathLike,
  options?: ReadOptions,
): OpenGoldenDocument | null {
  return read(fsReadFileSync(path), options);
}

/**
 * Embeds `document` into a PNG file in place, losslessly preserving all
 * non-`"opengolden"` chunks.
 */
export async function writeFile(
  path: PathLike,
  document: OpenGoldenDocument,
  options?: WriteOptions,
): Promise<void> {
  const bytes = await fsReadFile(path);
  const updated = write(bytes, document, options);
  await fsWriteFile(path, updated);
}

/** Synchronously embeds `document` into a PNG file in place. */
export function writeFileSync(
  path: PathLike,
  document: OpenGoldenDocument,
  options?: WriteOptions,
): void {
  const updated = write(fsReadFileSync(path), document, options);
  fsWriteFileSync(path, updated);
}

/** Strips all `"opengolden"` metadata chunks from a PNG file in place. */
export async function stripFile(path: PathLike): Promise<void> {
  const bytes = await fsReadFile(path);
  const stripped = strip(bytes);
  await fsWriteFile(path, stripped);
}

/** Synchronously strips all `"opengolden"` metadata chunks from a PNG file. */
export function stripFileSync(path: PathLike): void {
  const stripped = strip(fsReadFileSync(path));
  fsWriteFileSync(path, stripped);
}

/** Returns `true` if the PNG file contains an `"opengolden"` chunk. */
export async function hasMetadataFile(path: PathLike): Promise<boolean> {
  const bytes = await fsReadFile(path);
  return hasMetadata(bytes);
}

/** Synchronously returns `true` if the PNG file contains an `"opengolden"` chunk. */
export function hasMetadataFileSync(path: PathLike): boolean {
  return hasMetadata(fsReadFileSync(path));
}
