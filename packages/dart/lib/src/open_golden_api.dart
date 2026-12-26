import 'dart:io';
import 'dart:typed_data';

import 'models.dart';
import 'png_codec.dart';
import 'validator.dart';

/// Entry point for reading, writing, stripping, and validating OpenGolden
/// metadata inside PNG byte buffers and files.
abstract final class OpenGolden {
  /// Current schema version written by this package (`"0.1.0"`).
  static const String schemaVersion = openGoldenSchemaVersion;

  /// Canonical OpenGolden v0.1 JSON Schema URI.
  static const String schemaUri = openGoldenSchemaUri;

  /// Exact PNG `iTXt` chunk keyword (`"opengolden"`).
  static const String chunkKeyword = openGoldenChunkKeyword;

  /// Default maximum decompressed payload size (`64 MiB`).
  static const int defaultMaxDecompressedSize = defaultMaxDecompressedBytes;

  /// Reads and validates `"opengolden"` metadata from [pngBytes].
  ///
  /// Returns `null` if [pngBytes] is a valid plain PNG with no `"opengolden"`
  /// chunk. Throws a subclass of [OpenGoldenException] on invalid PNG framing,
  /// chunk corruption, duplicate chunks, invalid JSON, unsupported versions, or
  /// validation errors.
  static OpenGoldenDocument? read(
    Uint8List pngBytes, {
    int maxDecompressedBytes = defaultMaxDecompressedBytes,
  }) =>
      readOpenGoldenPng(
        pngBytes,
        maxDecompressedBytes: maxDecompressedBytes,
      );

  /// Validates [pngBytes] and [document] (including `IHDR` canvas bounds),
  /// replaces any existing `"opengolden"` chunk(s), and returns updated PNG
  /// bytes with all other chunks preserved byte-for-byte.
  ///
  /// Defaults to uncompressed `iTXt` (`compress: false`). Pass `compress: true`
  /// to emit an RFC 1950 zlib-compressed chunk.
  static Uint8List write(
    Uint8List pngBytes,
    OpenGoldenDocument document, {
    bool compress = false,
  }) =>
      writeOpenGoldenPng(pngBytes, document, compress: compress);

  /// Validates PNG framing and removes all `"opengolden"` `iTXt` chunks from
  /// [pngBytes], preserving all other chunks byte-for-byte.
  static Uint8List strip(Uint8List pngBytes) => stripOpenGoldenPng(pngBytes);

  /// Returns `true` if [pngBytes] is a valid PNG containing an `"opengolden"`
  /// `iTXt` chunk, or `false` for a valid plain PNG.
  ///
  /// Throws [InvalidPngException] on malformed PNG framing and
  /// [DuplicateMetadataException] if more than one `"opengolden"` chunk exists.
  static bool hasMetadata(Uint8List pngBytes) =>
      hasOpenGoldenMetadata(pngBytes);

  /// Validates [document] standalone (or against an optional PNG [canvasSize]).
  ///
  /// Throws [UnsupportedVersionException] or [ValidationException] on error.
  static void validate(
    OpenGoldenDocument document, {
    PixelSize? canvasSize,
  }) =>
      validateDocument(document, canvasSize: canvasSize);

  /// Validates a PNG buffer's container framing and embedded OpenGolden
  /// metadata (if present). Plain PNGs without metadata are valid.
  static void validatePng(
    Uint8List pngBytes, {
    int maxDecompressedBytes = defaultMaxDecompressedBytes,
  }) {
    readOpenGoldenPng(
      pngBytes,
      maxDecompressedBytes: maxDecompressedBytes,
    );
  }

  // -------------------------------------------------------------------------
  // Convenience File helpers
  // -------------------------------------------------------------------------

  /// Reads and validates OpenGolden metadata from a PNG file on disk.
  static Future<OpenGoldenDocument?> readFile(
    File file, {
    int maxDecompressedBytes = defaultMaxDecompressedBytes,
  }) async {
    final bytes = await file.readAsBytes();
    return read(bytes, maxDecompressedBytes: maxDecompressedBytes);
  }

  /// Synchronously reads and validates OpenGolden metadata from a PNG file.
  static OpenGoldenDocument? readFileSync(
    File file, {
    int maxDecompressedBytes = defaultMaxDecompressedBytes,
  }) =>
      read(
        file.readAsBytesSync(),
        maxDecompressedBytes: maxDecompressedBytes,
      );

  /// Embeds [document] into a PNG [file] in place (losslessly preserving all
  /// non-`"opengolden"` chunks).
  static Future<void> writeFile(
    File file,
    OpenGoldenDocument document, {
    bool compress = false,
  }) async {
    final bytes = await file.readAsBytes();
    final updated = write(bytes, document, compress: compress);
    await file.writeAsBytes(updated, flush: true);
  }

  /// Synchronously embeds [document] into a PNG [file] in place.
  static void writeFileSync(
    File file,
    OpenGoldenDocument document, {
    bool compress = false,
  }) {
    final updated = write(
      file.readAsBytesSync(),
      document,
      compress: compress,
    );
    file.writeAsBytesSync(updated, flush: true);
  }

  /// Strips all `"opengolden"` metadata chunks from a PNG [file] in place.
  static Future<void> stripFile(File file) async {
    final bytes = await file.readAsBytes();
    final stripped = strip(bytes);
    await file.writeAsBytes(stripped, flush: true);
  }

  /// Synchronously strips all `"opengolden"` metadata chunks from [file].
  static void stripFileSync(File file) {
    final stripped = strip(file.readAsBytesSync());
    file.writeAsBytesSync(stripped, flush: true);
  }

  /// Returns `true` if the PNG [file] contains an `"opengolden"` chunk.
  static Future<bool> hasMetadataFile(File file) async =>
      hasMetadata(await file.readAsBytes());

  /// Synchronously returns `true` if [file] contains an `"opengolden"` chunk.
  static bool hasMetadataFileSync(File file) =>
      hasMetadata(file.readAsBytesSync());
}
