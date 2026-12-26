"""Structured error types and error codes for the OpenGolden protocol."""

from __future__ import annotations

from enum import Enum


class OpenGoldenErrorCode(str, Enum):
    """Categorized error codes defined by the OpenGolden specification."""

    INVALID_PNG = "invalid_png"
    INVALID_CRC = "invalid_crc"
    MALFORMED_CHUNK = "malformed_chunk"
    DECOMPRESSION_ERROR = "decompression_error"
    DUPLICATE_METADATA = "duplicate_metadata"
    INVALID_JSON = "invalid_json"
    UNSUPPORTED_VERSION = "unsupported_version"
    VALIDATION_ERROR = "validation_error"

    @property
    def wire_name(self) -> str:
        """Canonical machine-readable error code matching conformance/tests.json."""
        return self.value

    def __str__(self) -> str:
        return self.value


class OpenGoldenError(Exception):
    """Base class for all structured errors raised by OpenGolden operations."""

    def __init__(self, code: OpenGoldenErrorCode, message: str) -> None:
        self.code: OpenGoldenErrorCode = code
        self.message: str = message
        super().__init__(message)

    def __str__(self) -> str:
        return f"{type(self).__name__}({self.code.value}): {self.message}"


class InvalidPngError(OpenGoldenError):
    """Raised when PNG framing (signature, IHDR, chunk bounds, IEND) is invalid."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.INVALID_PNG, message)


class InvalidCrcError(OpenGoldenError):
    """Raised when an "opengolden" iTXt chunk fails CRC-32 verification."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.INVALID_CRC, message)


class MalformedChunkError(OpenGoldenError):
    """Raised when an "opengolden" iTXt chunk has malformed header fields."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.MALFORMED_CHUNK, message)


class DecompressionError(OpenGoldenError):
    """Raised when zlib decompression fails or exceeds the maximum byte limit."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.DECOMPRESSION_ERROR, message)


class DuplicateMetadataError(OpenGoldenError):
    """Raised when a PNG contains more than one "opengolden" iTXt chunk."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.DUPLICATE_METADATA, message)


class InvalidJsonError(OpenGoldenError):
    """Raised when the payload is not valid BOM-free UTF-8 JSON object text."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.INVALID_JSON, message)


class UnsupportedVersionError(OpenGoldenError):
    """Raised when schemaVersion is a valid SemVer string outside 0.1.x."""

    def __init__(self, schema_version: str, message: str) -> None:
        self.schema_version: str = schema_version
        super().__init__(OpenGoldenErrorCode.UNSUPPORTED_VERSION, message)


class ValidationError(OpenGoldenError):
    """Raised when a document fails schema, semantic, or PNG canvas-bounds checks."""

    def __init__(self, message: str) -> None:
        super().__init__(OpenGoldenErrorCode.VALIDATION_ERROR, message)
