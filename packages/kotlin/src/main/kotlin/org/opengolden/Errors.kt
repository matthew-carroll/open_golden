package org.opengolden

/**
 * Categorized error codes defined by the OpenGolden specification.
 */
enum class OpenGoldenErrorCode(
    /** Canonical machine-readable error code matching `conformance/tests.json`. */
    val wireName: String,
) {
    /** Input is not a valid PNG container (bad signature, missing/invalid IHDR, truncated chunk, or missing/invalid IEND). */
    INVALID_PNG("invalid_png"),

    /** The `"opengolden"` `iTXt` chunk failed CRC-32 verification. */
    INVALID_CRC("invalid_crc"),

    /** The `"opengolden"` `iTXt` chunk has invalid framing, compression flag, or compression method. */
    MALFORMED_CHUNK("malformed_chunk"),

    /** Zlib decompression of the `"opengolden"` payload failed or exceeded the configured byte limit. */
    DECOMPRESSION_ERROR("decompression_error"),

    /** The PNG contains more than one `"opengolden"` `iTXt` chunk. */
    DUPLICATE_METADATA("duplicate_metadata"),

    /** The `"opengolden"` payload has invalid UTF-8, a UTF-8 BOM, malformed JSON, or a non-object JSON root. */
    INVALID_JSON("invalid_json"),

    /** The document's `schemaVersion` is a valid SemVer string outside the supported `0.1.x` compatibility line. */
    UNSUPPORTED_VERSION("unsupported_version"),

    /** The document violated schema, semantic, or PNG canvas-bounds rules. */
    VALIDATION_ERROR("validation_error"),
}

/**
 * Base exception for all structured errors thrown by OpenGolden operations.
 */
sealed class OpenGoldenException(
    /** Machine-readable error category. */
    val code: OpenGoldenErrorCode,
    /** Human-readable description of the error. */
    override val message: String,
    cause: Throwable? = null,
) : RuntimeException(message, cause)

/** Thrown when PNG framing (`signature`, `IHDR`, chunk bounds, `IEND`) is invalid. */
class InvalidPngException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.INVALID_PNG, message, cause)

/** Thrown when an `"opengolden"` `iTXt` chunk fails CRC-32 verification. */
class InvalidCrcException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.INVALID_CRC, message, cause)

/** Thrown when an `"opengolden"` `iTXt` chunk has malformed header fields. */
class MalformedChunkException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.MALFORMED_CHUNK, message, cause)

/** Thrown when zlib decompression fails or exceeds the maximum byte limit. */
class DecompressionException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.DECOMPRESSION_ERROR, message, cause)

/** Thrown when a PNG contains more than one `"opengolden"` `iTXt` chunk. */
class DuplicateMetadataException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.DUPLICATE_METADATA, message, cause)

/** Thrown when the payload is not valid BOM-free UTF-8 JSON object text. */
class InvalidJsonException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.INVALID_JSON, message, cause)

/** Thrown when `schemaVersion` is a valid SemVer string outside `0.1.x`. */
class UnsupportedVersionException(
    /** The unsupported version string encountered in the document. */
    val schemaVersion: String,
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.UNSUPPORTED_VERSION, message, cause)

/** Thrown when a document fails schema, semantic, or PNG canvas-bounds checks. */
class ValidationException(
    message: String,
    cause: Throwable? = null,
) : OpenGoldenException(OpenGoldenErrorCode.VALIDATION_ERROR, message, cause)
