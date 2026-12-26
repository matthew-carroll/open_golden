/// Categorized error codes defined by the OpenGolden specification.
enum OpenGoldenErrorCode {
  /// Input is not a valid PNG container (bad signature, missing/invalid IHDR,
  /// truncated chunk, or missing/invalid IEND).
  invalidPng('invalid_png'),

  /// The `"opengolden"` `iTXt` chunk failed CRC-32 verification.
  invalidCrc('invalid_crc'),

  /// The `"opengolden"` `iTXt` chunk has invalid framing, compression flag, or
  /// compression method.
  malformedChunk('malformed_chunk'),

  /// Zlib decompression of the `"opengolden"` payload failed or exceeded the
  /// configured byte limit.
  decompressionError('decompression_error'),

  /// The PNG contains more than one `"opengolden"` `iTXt` chunk.
  duplicateMetadata('duplicate_metadata'),

  /// The `"opengolden"` payload has invalid UTF-8, a UTF-8 BOM, malformed JSON,
  /// or a non-object JSON root.
  invalidJson('invalid_json'),

  /// The document's `schemaVersion` is a valid SemVer string outside the
  /// supported `0.1.x` compatibility line.
  unsupportedVersion('unsupported_version'),

  /// The document violated schema, semantic, or PNG canvas-bounds rules.
  validationError('validation_error');

  const OpenGoldenErrorCode(this.wireName);

  /// Canonical machine-readable error code matching `conformance/tests.json`.
  final String wireName;
}

/// Base class for all structured errors thrown by OpenGolden operations.
sealed class OpenGoldenException implements Exception {
  /// Creates an [OpenGoldenException] with the given [code] and [message].
  const OpenGoldenException(this.code, this.message);

  /// Machine-readable error category.
  final OpenGoldenErrorCode code;

  /// Human-readable description of the error.
  final String message;

  @override
  String toString() => '$runtimeType(${code.wireName}): $message';
}

/// Thrown when PNG framing (`signature`, `IHDR`, chunk bounds, `IEND`) is invalid.
final class InvalidPngException extends OpenGoldenException {
  const InvalidPngException(String message)
      : super(OpenGoldenErrorCode.invalidPng, message);
}

/// Thrown when an `"opengolden"` `iTXt` chunk fails CRC-32 verification.
final class InvalidCrcException extends OpenGoldenException {
  const InvalidCrcException(String message)
      : super(OpenGoldenErrorCode.invalidCrc, message);
}

/// Thrown when an `"opengolden"` `iTXt` chunk has malformed header fields.
final class MalformedChunkException extends OpenGoldenException {
  const MalformedChunkException(String message)
      : super(OpenGoldenErrorCode.malformedChunk, message);
}

/// Thrown when zlib decompression fails or exceeds the maximum byte limit.
final class DecompressionException extends OpenGoldenException {
  const DecompressionException(String message)
      : super(OpenGoldenErrorCode.decompressionError, message);
}

/// Thrown when a PNG contains more than one `"opengolden"` `iTXt` chunk.
final class DuplicateMetadataException extends OpenGoldenException {
  const DuplicateMetadataException(String message)
      : super(OpenGoldenErrorCode.duplicateMetadata, message);
}

/// Thrown when the payload is not valid BOM-free UTF-8 JSON object text.
final class InvalidJsonException extends OpenGoldenException {
  const InvalidJsonException(String message)
      : super(OpenGoldenErrorCode.invalidJson, message);
}

/// Thrown when `schemaVersion` is a valid SemVer string outside `0.1.x`.
final class UnsupportedVersionException extends OpenGoldenException {
  const UnsupportedVersionException(this.schemaVersion, String message)
      : super(OpenGoldenErrorCode.unsupportedVersion, message);

  /// The unsupported version string encountered in the document.
  final String schemaVersion;
}

/// Thrown when a document fails schema, semantic, or PNG canvas-bounds checks.
final class ValidationException extends OpenGoldenException {
  const ValidationException(String message)
      : super(OpenGoldenErrorCode.validationError, message);
}
