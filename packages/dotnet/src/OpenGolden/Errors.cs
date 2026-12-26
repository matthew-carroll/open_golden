namespace OpenGolden;

/// <summary>
/// Categorized error codes defined by the OpenGolden specification.
/// </summary>
public enum OpenGoldenErrorCode
{
    /// <summary>
    /// Input is not a valid PNG container (bad signature, missing/invalid IHDR,
    /// truncated chunk, or missing/invalid IEND).
    /// </summary>
    InvalidPng,

    /// <summary>
    /// The <c>"opengolden"</c> <c>iTXt</c> chunk failed CRC-32 verification.
    /// </summary>
    InvalidCrc,

    /// <summary>
    /// The <c>"opengolden"</c> <c>iTXt</c> chunk has invalid framing, compression flag,
    /// or compression method.
    /// </summary>
    MalformedChunk,

    /// <summary>
    /// Zlib decompression of the <c>"opengolden"</c> payload failed or exceeded
    /// the configured byte limit.
    /// </summary>
    DecompressionError,

    /// <summary>
    /// The PNG contains more than one <c>"opengolden"</c> <c>iTXt</c> chunk.
    /// </summary>
    DuplicateMetadata,

    /// <summary>
    /// The <c>"opengolden"</c> payload has invalid UTF-8, a UTF-8 BOM, malformed JSON,
    /// or a non-object JSON root.
    /// </summary>
    InvalidJson,

    /// <summary>
    /// The document's <c>schemaVersion</c> is a valid SemVer string outside the
    /// supported <c>0.1.x</c> compatibility line.
    /// </summary>
    UnsupportedVersion,

    /// <summary>
    /// The document violated schema, semantic, or PNG canvas-bounds rules.
    /// </summary>
    ValidationError,
}

/// <summary>
/// Wire-name conversion helpers for <see cref="OpenGoldenErrorCode"/>.
/// </summary>
public static class OpenGoldenErrorCodeExtensions
{
    /// <summary>
    /// Returns the canonical machine-readable error code matching <c>conformance/tests.json</c>.
    /// </summary>
    public static string ToWireName(this OpenGoldenErrorCode code)
    {
        return code switch
        {
            OpenGoldenErrorCode.InvalidPng => "invalid_png",
            OpenGoldenErrorCode.InvalidCrc => "invalid_crc",
            OpenGoldenErrorCode.MalformedChunk => "malformed_chunk",
            OpenGoldenErrorCode.DecompressionError => "decompression_error",
            OpenGoldenErrorCode.DuplicateMetadata => "duplicate_metadata",
            OpenGoldenErrorCode.InvalidJson => "invalid_json",
            OpenGoldenErrorCode.UnsupportedVersion => "unsupported_version",
            OpenGoldenErrorCode.ValidationError => "validation_error",
            _ => throw new ArgumentOutOfRangeException(nameof(code), code, "Unknown OpenGoldenErrorCode value."),
        };
    }
}

/// <summary>
/// Base class for all structured exceptions thrown by OpenGolden operations.
/// </summary>
public abstract class OpenGoldenException : Exception
{
    /// <summary>
    /// Initializes a new instance of the <see cref="OpenGoldenException"/> class.
    /// </summary>
    protected OpenGoldenException(OpenGoldenErrorCode code, string message)
        : base(message)
    {
        Code = code;
    }

    /// <summary>
    /// Initializes a new instance of the <see cref="OpenGoldenException"/> class with an inner exception.
    /// </summary>
    protected OpenGoldenException(OpenGoldenErrorCode code, string message, Exception innerException)
        : base(message, innerException)
    {
        Code = code;
    }

    /// <summary>
    /// Gets the machine-readable error category.
    /// </summary>
    public OpenGoldenErrorCode Code { get; }

    /// <summary>
    /// Gets the canonical snake_case wire name of <see cref="Code"/>.
    /// </summary>
    public string WireCode => Code.ToWireName();
}

/// <summary>
/// Thrown when PNG framing (signature, IHDR, chunk bounds, or IEND) is invalid.
/// </summary>
public sealed class InvalidPngException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="InvalidPngException"/> class.
    /// </summary>
    public InvalidPngException(string message)
        : base(OpenGoldenErrorCode.InvalidPng, message)
    {
    }
}

/// <summary>
/// Thrown when an <c>"opengolden"</c> <c>iTXt</c> chunk fails CRC-32 verification.
/// </summary>
public sealed class InvalidCrcException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="InvalidCrcException"/> class.
    /// </summary>
    public InvalidCrcException(string message)
        : base(OpenGoldenErrorCode.InvalidCrc, message)
    {
    }
}

/// <summary>
/// Thrown when an <c>"opengolden"</c> <c>iTXt</c> chunk has malformed header fields.
/// </summary>
public sealed class MalformedChunkException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="MalformedChunkException"/> class.
    /// </summary>
    public MalformedChunkException(string message)
        : base(OpenGoldenErrorCode.MalformedChunk, message)
    {
    }
}

/// <summary>
/// Thrown when zlib decompression fails or exceeds the maximum byte limit.
/// </summary>
public sealed class DecompressionException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="DecompressionException"/> class.
    /// </summary>
    public DecompressionException(string message)
        : base(OpenGoldenErrorCode.DecompressionError, message)
    {
    }

    /// <summary>
    /// Initializes a new instance of the <see cref="DecompressionException"/> class with an inner exception.
    /// </summary>
    public DecompressionException(string message, Exception innerException)
        : base(OpenGoldenErrorCode.DecompressionError, message, innerException)
    {
    }
}

/// <summary>
/// Thrown when a PNG contains more than one <c>"opengolden"</c> <c>iTXt</c> chunk.
/// </summary>
public sealed class DuplicateMetadataException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="DuplicateMetadataException"/> class.
    /// </summary>
    public DuplicateMetadataException(string message)
        : base(OpenGoldenErrorCode.DuplicateMetadata, message)
    {
    }
}

/// <summary>
/// Thrown when the payload is not valid BOM-free UTF-8 JSON object text.
/// </summary>
public sealed class InvalidJsonException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="InvalidJsonException"/> class.
    /// </summary>
    public InvalidJsonException(string message)
        : base(OpenGoldenErrorCode.InvalidJson, message)
    {
    }

    /// <summary>
    /// Initializes a new instance of the <see cref="InvalidJsonException"/> class with an inner exception.
    /// </summary>
    public InvalidJsonException(string message, Exception innerException)
        : base(OpenGoldenErrorCode.InvalidJson, message, innerException)
    {
    }
}

/// <summary>
/// Thrown when <c>schemaVersion</c> is a valid SemVer string outside <c>0.1.x</c>.
/// </summary>
public sealed class UnsupportedVersionException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="UnsupportedVersionException"/> class.
    /// </summary>
    public UnsupportedVersionException(string schemaVersion, string message)
        : base(OpenGoldenErrorCode.UnsupportedVersion, message)
    {
        SchemaVersion = schemaVersion;
    }

    /// <summary>
    /// Gets the unsupported version string encountered in the document.
    /// </summary>
    public string SchemaVersion { get; }
}

/// <summary>
/// Thrown when a document fails schema, semantic, or PNG canvas-bounds checks.
/// </summary>
public sealed class ValidationException : OpenGoldenException
{
    /// <summary>
    /// Initializes a new instance of the <see cref="ValidationException"/> class.
    /// </summary>
    public ValidationException(string message)
        : base(OpenGoldenErrorCode.ValidationError, message)
    {
    }
}
