use std::fmt;

/// Categorized error codes defined by the OpenGolden specification.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum OpenGoldenErrorCode {
    /// Input is not a valid PNG container (bad signature, missing/invalid `IHDR`,
    /// truncated chunk, or missing/invalid `IEND`).
    InvalidPng,
    /// The `"opengolden"` `iTXt` chunk failed CRC-32 verification.
    InvalidCrc,
    /// The `"opengolden"` `iTXt` chunk has invalid framing, compression flag, or
    /// compression method.
    MalformedChunk,
    /// Zlib decompression of the `"opengolden"` payload failed or exceeded the
    /// configured byte limit.
    DecompressionError,
    /// The PNG contains more than one `"opengolden"` `iTXt` chunk.
    DuplicateMetadata,
    /// The `"opengolden"` payload has invalid UTF-8, a UTF-8 BOM, malformed JSON,
    /// or a non-object JSON root.
    InvalidJson,
    /// The document's `schemaVersion` is a valid SemVer string outside the
    /// supported `0.1.x` compatibility line.
    UnsupportedVersion,
    /// The document violated schema, semantic, or PNG canvas-bounds rules.
    ValidationError,
    /// A filesystem I/O error occurred in a file helper function.
    Io,
}

impl OpenGoldenErrorCode {
    /// Returns the canonical machine-readable wire name matching `conformance/tests.json`.
    pub const fn wire_name(self) -> &'static str {
        match self {
            Self::InvalidPng => "invalid_png",
            Self::InvalidCrc => "invalid_crc",
            Self::MalformedChunk => "malformed_chunk",
            Self::DecompressionError => "decompression_error",
            Self::DuplicateMetadata => "duplicate_metadata",
            Self::InvalidJson => "invalid_json",
            Self::UnsupportedVersion => "unsupported_version",
            Self::ValidationError => "validation_error",
            Self::Io => "io_error",
        }
    }
}

impl fmt::Display for OpenGoldenErrorCode {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.wire_name())
    }
}

/// Structured error returned by all OpenGolden operations.
#[derive(Debug)]
pub enum OpenGoldenError {
    /// Invalid PNG framing (`signature`, `IHDR`, chunk bounds, or `IEND`).
    InvalidPng(String),
    /// CRC-32 verification failed on an `"opengolden"` `iTXt` chunk.
    InvalidCrc(String),
    /// Malformed `"opengolden"` `iTXt` header fields.
    MalformedChunk(String),
    /// Zlib decompression failed or exceeded `max_decompressed_bytes`.
    DecompressionError(String),
    /// PNG contains more than one `"opengolden"` `iTXt` chunk.
    DuplicateMetadata(String),
    /// Payload is not valid BOM-free UTF-8 JSON object text.
    InvalidJson(String),
    /// `schemaVersion` is valid 3-part SemVer outside the `0.1.x` compatibility line.
    UnsupportedVersion {
        /// The unsupported SemVer string encountered in the document.
        schema_version: String,
        /// Human-readable error details.
        message: String,
    },
    /// Document failed schema, semantic, or PNG canvas-bounds validation.
    ValidationError(String),
    /// Filesystem I/O error from a file convenience helper.
    Io(std::io::Error),
}

impl OpenGoldenError {
    /// Returns the categorized [`OpenGoldenErrorCode`] for this error.
    pub const fn code(&self) -> OpenGoldenErrorCode {
        match self {
            Self::InvalidPng(_) => OpenGoldenErrorCode::InvalidPng,
            Self::InvalidCrc(_) => OpenGoldenErrorCode::InvalidCrc,
            Self::MalformedChunk(_) => OpenGoldenErrorCode::MalformedChunk,
            Self::DecompressionError(_) => OpenGoldenErrorCode::DecompressionError,
            Self::DuplicateMetadata(_) => OpenGoldenErrorCode::DuplicateMetadata,
            Self::InvalidJson(_) => OpenGoldenErrorCode::InvalidJson,
            Self::UnsupportedVersion { .. } => OpenGoldenErrorCode::UnsupportedVersion,
            Self::ValidationError(_) => OpenGoldenErrorCode::ValidationError,
            Self::Io(_) => OpenGoldenErrorCode::Io,
        }
    }
}

impl fmt::Display for OpenGoldenError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidPng(msg)
            | Self::InvalidCrc(msg)
            | Self::MalformedChunk(msg)
            | Self::DecompressionError(msg)
            | Self::DuplicateMetadata(msg)
            | Self::InvalidJson(msg)
            | Self::ValidationError(msg) => {
                write!(f, "{}: {msg}", self.code().wire_name())
            }
            Self::UnsupportedVersion { message, .. } => {
                write!(f, "{}: {message}", self.code().wire_name())
            }
            Self::Io(err) => write!(f, "{}: {err}", self.code().wire_name()),
        }
    }
}

impl std::error::Error for OpenGoldenError {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Self::Io(err) => Some(err),
            _ => None,
        }
    }
}

impl From<std::io::Error> for OpenGoldenError {
    fn from(err: std::io::Error) -> Self {
        Self::Io(err)
    }
}
