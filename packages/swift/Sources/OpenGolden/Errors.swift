import Foundation

/// Categorized error codes defined by the OpenGolden specification.
public enum OpenGoldenErrorCode: String, Equatable, Hashable, Sendable, CaseIterable {
    /// Input is not a valid PNG container (bad signature, missing/invalid IHDR,
    /// truncated chunk, or missing/invalid IEND).
    case invalidPng = "invalid_png"

    /// The `"opengolden"` `iTXt` chunk failed CRC-32 verification.
    case invalidCrc = "invalid_crc"

    /// The `"opengolden"` `iTXt` chunk has invalid framing, compression flag, or
    /// compression method.
    case malformedChunk = "malformed_chunk"

    /// Zlib decompression of the `"opengolden"` payload failed or exceeded the
    /// configured byte limit.
    case decompressionError = "decompression_error"

    /// The PNG contains more than one `"opengolden"` `iTXt` chunk.
    case duplicateMetadata = "duplicate_metadata"

    /// The `"opengolden"` payload has invalid UTF-8, a UTF-8 BOM, malformed JSON,
    /// or a non-object JSON root.
    case invalidJson = "invalid_json"

    /// The document's `schemaVersion` is a valid SemVer string outside the
    /// supported `0.1.x` compatibility line.
    case unsupportedVersion = "unsupported_version"

    /// The document violated schema, semantic, or PNG canvas-bounds rules.
    case validationError = "validation_error"

    /// Canonical machine-readable error code matching `conformance/tests.json`.
    public var wireName: String { rawValue }
}

/// Structured errors thrown by OpenGolden operations.
public enum OpenGoldenError: Error, Equatable, Sendable, CustomStringConvertible, LocalizedError {
    /// PNG framing (`signature`, `IHDR`, chunk bounds, `IEND`) is invalid.
    case invalidPng(String)

    /// An `"opengolden"` `iTXt` chunk failed CRC-32 verification.
    case invalidCrc(String)

    /// An `"opengolden"` `iTXt` chunk has malformed header fields.
    case malformedChunk(String)

    /// Zlib decompression failed or exceeded the maximum decompressed byte limit.
    case decompressionError(String)

    /// A PNG contains more than one `"opengolden"` `iTXt` chunk.
    case duplicateMetadata(String)

    /// The payload is not valid BOM-free UTF-8 JSON object text.
    case invalidJson(String)

    /// `schemaVersion` is a valid SemVer string outside the supported `0.1.x` line.
    case unsupportedVersion(schemaVersion: String, message: String)

    /// The document failed schema, semantic, or PNG canvas-bounds validation.
    case validationError(String)

    /// Machine-readable error category.
    public var code: OpenGoldenErrorCode {
        switch self {
        case .invalidPng:
            return .invalidPng
        case .invalidCrc:
            return .invalidCrc
        case .malformedChunk:
            return .malformedChunk
        case .decompressionError:
            return .decompressionError
        case .duplicateMetadata:
            return .duplicateMetadata
        case .invalidJson:
            return .invalidJson
        case .unsupportedVersion:
            return .unsupportedVersion
        case .validationError:
            return .validationError
        }
    }

    /// Human-readable description of the error.
    public var message: String {
        switch self {
        case .invalidPng(let msg),
             .invalidCrc(let msg),
             .malformedChunk(let msg),
             .decompressionError(let msg),
             .duplicateMetadata(let msg),
             .invalidJson(let msg),
             .validationError(let msg):
            return msg
        case .unsupportedVersion(_, let msg):
            return msg
        }
    }

    public var description: String {
        "OpenGoldenError(\(code.wireName)): \(message)"
    }

    public var errorDescription: String? {
        description
    }
}
