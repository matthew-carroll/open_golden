/**
 * Canonical machine-readable error codes defined by the OpenGolden specification
 * and matched by `conformance/tests.json`.
 */
export const OpenGoldenErrorCode = {
  /** Input is not a valid PNG container (signature, IHDR, chunk bounds, or IEND). */
  InvalidPng: "invalid_png",
  /** The `"opengolden"` `iTXt` chunk failed CRC-32 verification. */
  InvalidCrc: "invalid_crc",
  /** The `"opengolden"` `iTXt` chunk has invalid framing, compression flag, or method. */
  MalformedChunk: "malformed_chunk",
  /** Zlib decompression failed or exceeded the configured byte limit. */
  DecompressionError: "decompression_error",
  /** The PNG contains more than one `"opengolden"` `iTXt` chunk. */
  DuplicateMetadata: "duplicate_metadata",
  /** The `"opengolden"` payload has invalid UTF-8, a UTF-8 BOM, malformed JSON, or a non-object root. */
  InvalidJson: "invalid_json",
  /** The document's `schemaVersion` is valid SemVer outside the supported `0.1.x` line. */
  UnsupportedVersion: "unsupported_version",
  /** The document violated schema, semantic, or PNG canvas-bounds rules. */
  ValidationError: "validation_error",
} as const;

export type OpenGoldenErrorCode =
  (typeof OpenGoldenErrorCode)[keyof typeof OpenGoldenErrorCode];

/**
 * Base class for all structured errors thrown by OpenGolden operations.
 */
export class OpenGoldenError extends Error {
  /** Machine-readable error category matching the OpenGolden specification. */
  readonly code: OpenGoldenErrorCode;

  constructor(
    code: OpenGoldenErrorCode,
    message: string,
    options?: ErrorOptions,
  ) {
    super(message, options);
    this.code = code;
    this.name = new.target.name;
    Object.setPrototypeOf(this, new.target.prototype);
  }
}

/** Thrown when PNG framing (`signature`, `IHDR`, chunk bounds, `IEND`) is invalid. */
export class InvalidPngError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.InvalidPng, message, options);
  }
}

/** Thrown when an `"opengolden"` `iTXt` chunk fails CRC-32 verification. */
export class InvalidCrcError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.InvalidCrc, message, options);
  }
}

/** Thrown when an `"opengolden"` `iTXt` chunk has malformed header fields. */
export class MalformedChunkError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.MalformedChunk, message, options);
  }
}

/** Thrown when zlib decompression fails or exceeds the maximum byte limit. */
export class DecompressionError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.DecompressionError, message, options);
  }
}

/** Thrown when a PNG contains more than one `"opengolden"` `iTXt` chunk. */
export class DuplicateMetadataError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.DuplicateMetadata, message, options);
  }
}

/** Thrown when the payload is not valid BOM-free UTF-8 JSON object text. */
export class InvalidJsonError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.InvalidJson, message, options);
  }
}

/** Thrown when `schemaVersion` is a valid SemVer string outside `0.1.x`. */
export class UnsupportedVersionError extends OpenGoldenError {
  /** The unsupported version string encountered in the document. */
  readonly schemaVersion: string;

  constructor(
    schemaVersion: string,
    message: string,
    options?: ErrorOptions,
  ) {
    super(OpenGoldenErrorCode.UnsupportedVersion, message, options);
    this.schemaVersion = schemaVersion;
  }
}

/** Thrown when a document fails schema, semantic, or PNG canvas-bounds validation. */
export class ValidationError extends OpenGoldenError {
  constructor(message: string, options?: ErrorOptions) {
    super(OpenGoldenErrorCode.ValidationError, message, options);
  }
}
