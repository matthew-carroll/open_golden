import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'crc32.dart';
import 'errors.dart';
import 'models.dart';
import 'validator.dart';

/// Default maximum decompressed payload size (64 MiB) for zlib `iTXt` chunks.
const int defaultMaxDecompressedBytes = 64 * 1024 * 1024;

/// Exact PNG `iTXt` keyword defined by the OpenGolden specification.
const String openGoldenChunkKeyword = 'opengolden';

const List<int> _pngSignature = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

const List<int> _typeIhdr = <int>[0x49, 0x48, 0x44, 0x52]; // IHDR
const List<int> _typeItxt = <int>[0x69, 0x54, 0x58, 0x74]; // iTXt
const List<int> _typeIend = <int>[0x49, 0x45, 0x4E, 0x44]; // IEND
const List<int> _keywordBytes = <int>[
  0x6F, 0x70, 0x65, 0x6E, 0x67, 0x6F, 0x6C, 0x64, 0x65, 0x6E, // opengolden
];

const int _maxChunkLength = 0x7FFFFFFF;
const int _decompressSliceBytes = 4096;

final class _ChunkSpan {
  const _ChunkSpan({
    required this.rawStart,
    required this.rawEnd,
    required this.dataStart,
    required this.dataLength,
    required this.storedCrc,
    required this.isOpenGolden,
    required this.isIend,
  });

  final int rawStart;
  final int rawEnd;
  final int dataStart;
  final int dataLength;
  final int storedCrc;
  final bool isOpenGolden;
  final bool isIend;
}

final class _ScannedPng {
  const _ScannedPng({
    required this.canvasSize,
    required this.chunks,
    required this.openGoldenChunks,
  });

  final PixelSize canvasSize;
  final List<_ChunkSpan> chunks;
  final List<_ChunkSpan> openGoldenChunks;
}

_ScannedPng _scanPng(Uint8List bytes) {
  if (bytes.length < _pngSignature.length ||
      !_bytesEqualAt(bytes, 0, _pngSignature)) {
    throw const InvalidPngException(
      'Input does not begin with the 8-byte PNG signature.',
    );
  }

  final byteData = ByteData.sublistView(bytes);
  final chunks = <_ChunkSpan>[];
  final openGoldenChunks = <_ChunkSpan>[];
  PixelSize? canvasSize;
  var seenIend = false;
  var offset = _pngSignature.length;

  while (offset < bytes.length) {
    if (bytes.length - offset < 12) {
      throw const InvalidPngException(
        'Truncated PNG chunk header before IEND.',
      );
    }

    final length = byteData.getUint32(offset, Endian.big);
    if (length > _maxChunkLength) {
      throw InvalidPngException(
        'PNG chunk length $length exceeds maximum allowed size (0x7FFFFFFF).',
      );
    }
    if (length > bytes.length - offset - 12) {
      throw InvalidPngException(
        'Truncated PNG chunk at offset $offset (declared $length bytes).',
      );
    }

    final typeOffset = offset + 4;
    final dataStart = offset + 8;
    final crcOffset = dataStart + length;
    final rawEnd = crcOffset + 4;
    final storedCrc = byteData.getUint32(crcOffset, Endian.big);

    final isFirst = chunks.isEmpty;
    if (isFirst) {
      if (!_bytesEqualAt(bytes, typeOffset, _typeIhdr) || length != 13) {
        throw const InvalidPngException(
          'First PNG chunk must be IHDR with length 13.',
        );
      }
      final width = byteData.getUint32(dataStart, Endian.big);
      final height = byteData.getUint32(dataStart + 4, Endian.big);
      if (width < 1 || height < 1) {
        throw InvalidPngException(
          'Invalid PNG IHDR dimensions: ${width}x$height (both must be >= 1).',
        );
      }
      canvasSize = PixelSize(width: width, height: height);
    }

    final isIend = _bytesEqualAt(bytes, typeOffset, _typeIend);
    if (isIend && length != 0) {
      throw InvalidPngException(
        'IEND chunk must have length 0, found $length.',
      );
    }

    final isOpenGolden = _bytesEqualAt(bytes, typeOffset, _typeItxt) &&
        _hasOpenGoldenKeyword(bytes, dataStart, length);

    final span = _ChunkSpan(
      rawStart: offset,
      rawEnd: rawEnd,
      dataStart: dataStart,
      dataLength: length,
      storedCrc: storedCrc,
      isOpenGolden: isOpenGolden,
      isIend: isIend,
    );
    chunks.add(span);
    if (isOpenGolden) {
      openGoldenChunks.add(span);
    }

    offset = rawEnd;
    if (isIend) {
      seenIend = true;
      break;
    }
  }

  if (canvasSize == null || !seenIend) {
    throw const InvalidPngException(
      'PNG stream is missing required IHDR or terminating IEND chunk.',
    );
  }

  return _ScannedPng(
    canvasSize: canvasSize,
    chunks: chunks,
    openGoldenChunks: openGoldenChunks,
  );
}

bool _bytesEqualAt(Uint8List bytes, int offset, List<int> expected) {
  if (offset + expected.length > bytes.length) return false;
  for (var i = 0; i < expected.length; i++) {
    if (bytes[offset + i] != expected[i]) return false;
  }
  return true;
}

bool _hasOpenGoldenKeyword(Uint8List bytes, int dataStart, int dataLength) {
  // Keyword "opengolden" followed immediately by a 0x00 separator.
  if (dataLength < _keywordBytes.length + 1) return false;
  for (var i = 0; i < _keywordBytes.length; i++) {
    if (bytes[dataStart + i] != _keywordBytes[i]) return false;
  }
  return bytes[dataStart + _keywordBytes.length] == 0x00;
}

/// Returns `true` if [pngBytes] is a valid PNG containing an `"opengolden"` chunk.
bool hasOpenGoldenMetadata(Uint8List pngBytes) {
  final scanned = _scanPng(pngBytes);
  if (scanned.openGoldenChunks.length > 1) {
    throw DuplicateMetadataException(
      'PNG contains ${scanned.openGoldenChunks.length} "opengolden" iTXt chunks; '
      'at most one is allowed.',
    );
  }
  return scanned.openGoldenChunks.isNotEmpty;
}

/// Reads and validates OpenGolden metadata from [pngBytes].
///
/// Returns `null` when [pngBytes] is a valid PNG with no `"opengolden"` chunk.
OpenGoldenDocument? readOpenGoldenPng(
  Uint8List pngBytes, {
  int maxDecompressedBytes = defaultMaxDecompressedBytes,
}) {
  if (maxDecompressedBytes < 1) {
    throw ArgumentError.value(
      maxDecompressedBytes,
      'maxDecompressedBytes',
      'Must be >= 1.',
    );
  }

  final scanned = _scanPng(pngBytes);
  if (scanned.openGoldenChunks.isEmpty) {
    return null;
  }
  if (scanned.openGoldenChunks.length > 1) {
    throw DuplicateMetadataException(
      'PNG contains ${scanned.openGoldenChunks.length} "opengolden" iTXt chunks; '
      'at most one is allowed.',
    );
  }

  final chunk = scanned.openGoldenChunks.single;
  final computedCrc = computeCrc32(
    pngBytes,
    chunk.rawStart + 4,
    chunk.dataStart + chunk.dataLength,
  );
  if (computedCrc != chunk.storedCrc) {
    throw InvalidCrcException(
      'CRC-32 mismatch on "opengolden" iTXt chunk: '
      'expected 0x${computedCrc.toRadixString(16).padLeft(8, '0')}, '
      'found 0x${chunk.storedCrc.toRadixString(16).padLeft(8, '0')}.',
    );
  }

  final chunkData = Uint8List.sublistView(
    pngBytes,
    chunk.dataStart,
    chunk.dataStart + chunk.dataLength,
  );
  final rawPayload = _decodeItxtPayload(
    chunkData,
    maxDecompressedBytes: maxDecompressedBytes,
  );

  if (rawPayload.length >= 3 &&
      rawPayload[0] == 0xEF &&
      rawPayload[1] == 0xBB &&
      rawPayload[2] == 0xBF) {
    throw const InvalidJsonException(
      'OpenGolden payload must not begin with a UTF-8 BOM.',
    );
  }

  final String jsonText;
  try {
    jsonText = utf8.decode(rawPayload, allowMalformed: false);
  } on FormatException catch (e) {
    throw InvalidJsonException('OpenGolden payload is not valid UTF-8: $e');
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    throw InvalidJsonException('OpenGolden payload is not valid JSON: $e');
  }

  if (decoded is! Map<String, Object?>) {
    throw const InvalidJsonException(
      'OpenGolden JSON root value must be an object.',
    );
  }

  return parseAndValidateDocument(decoded, canvasSize: scanned.canvasSize);
}

Uint8List _decodeItxtPayload(
  Uint8List chunkData, {
  required int maxDecompressedBytes,
}) {
  // Keyword ("opengolden") is already verified at [0..10), null at index 10.
  const nul1 = 10;
  if (nul1 + 3 > chunkData.length) {
    throw const MalformedChunkException(
      'Truncated "opengolden" iTXt header before compression fields.',
    );
  }

  final compressionFlag = chunkData[nul1 + 1];
  final compressionMethod = chunkData[nul1 + 2];
  if (compressionFlag != 0 && compressionFlag != 1) {
    throw MalformedChunkException(
      'Invalid iTXt compressionFlag $compressionFlag (expected 0 or 1).',
    );
  }
  if (compressionMethod != 0) {
    throw MalformedChunkException(
      'Invalid iTXt compressionMethod $compressionMethod (expected 0).',
    );
  }

  final nul2 = _indexOfByte(chunkData, 0x00, nul1 + 3);
  if (nul2 == -1) {
    throw const MalformedChunkException(
      'Truncated "opengolden" iTXt header: missing languageTag terminator.',
    );
  }
  final nul3 = _indexOfByte(chunkData, 0x00, nul2 + 1);
  if (nul3 == -1) {
    throw const MalformedChunkException(
      'Truncated "opengolden" iTXt header: missing translatedKeyword terminator.',
    );
  }

  final payload = Uint8List.sublistView(chunkData, nul3 + 1);
  if (compressionFlag == 0) {
    return payload;
  }

  return _decompressZlibBounded(
    payload,
    maxDecompressedBytes: maxDecompressedBytes,
  );
}

int _indexOfByte(Uint8List bytes, int target, int start) {
  for (var i = start; i < bytes.length; i++) {
    if (bytes[i] == target) return i;
  }
  return -1;
}

Uint8List _decompressZlibBounded(
  Uint8List compressed, {
  required int maxDecompressedBytes,
}) {
  final sink = _BoundedBytesSink(maxDecompressedBytes);
  try {
    final conversion = ZLibDecoder().startChunkedConversion(sink);
    for (var offset = 0;
        offset < compressed.length;
        offset += _decompressSliceBytes) {
      final end = offset + _decompressSliceBytes < compressed.length
          ? offset + _decompressSliceBytes
          : compressed.length;
      conversion.add(Uint8List.sublistView(compressed, offset, end));
    }
    conversion.close();
    return sink.takeBytes();
  } on DecompressionException {
    rethrow;
  } catch (e) {
    throw DecompressionException(
      'Failed to decompress zlib "opengolden" payload: $e',
    );
  }
}

final class _BoundedBytesSink implements Sink<List<int>> {
  _BoundedBytesSink(this.maxBytes);

  final int maxBytes;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _totalBytes = 0;

  @override
  void add(List<int> data) {
    _totalBytes += data.length;
    if (_totalBytes > maxBytes) {
      throw DecompressionException(
        'Decompressed "opengolden" payload exceeds limit of $maxBytes bytes.',
      );
    }
    _builder.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}

/// Validates [pngBytes] and [document] (including `IHDR` canvas bounds),
/// replaces any existing `"opengolden"` chunk(s), and inserts a single new
/// `"opengolden"` `iTXt` chunk immediately before `IEND`.
Uint8List writeOpenGoldenPng(
  Uint8List pngBytes,
  OpenGoldenDocument document, {
  bool compress = false,
}) {
  final scanned = _scanPng(pngBytes);
  validateDocument(document, canvasSize: scanned.canvasSize);

  final encodedChunk = _encodeOpenGoldenChunk(document, compress: compress);
  final out = BytesBuilder(copy: false);
  out.add(_pngSignature);

  for (final chunk in scanned.chunks) {
    if (chunk.isOpenGolden) {
      continue;
    }
    if (chunk.isIend) {
      out.add(encodedChunk);
    }
    out.add(Uint8List.sublistView(pngBytes, chunk.rawStart, chunk.rawEnd));
  }

  return out.takeBytes();
}

/// Validates PNG framing and removes all `"opengolden"` `iTXt` chunks while
/// preserving all other chunks byte-for-byte.
Uint8List stripOpenGoldenPng(Uint8List pngBytes) {
  final scanned = _scanPng(pngBytes);
  final out = BytesBuilder(copy: false);
  out.add(_pngSignature);

  for (final chunk in scanned.chunks) {
    if (chunk.isOpenGolden) {
      continue;
    }
    out.add(Uint8List.sublistView(pngBytes, chunk.rawStart, chunk.rawEnd));
  }

  return out.takeBytes();
}

Uint8List _encodeOpenGoldenChunk(
  OpenGoldenDocument document, {
  required bool compress,
}) {
  final jsonBytes = utf8.encode(jsonEncode(document.toJson()));
  final payload = compress ? ZLibEncoder().convert(jsonBytes) : jsonBytes;

  final bodyBuilder = BytesBuilder(copy: false);
  bodyBuilder.add(_keywordBytes);
  bodyBuilder.addByte(0x00); // keyword null separator
  bodyBuilder.addByte(compress ? 0x01 : 0x00); // compressionFlag
  bodyBuilder.addByte(0x00); // compressionMethod (0 = zlib/DEFLATE)
  bodyBuilder.addByte(0x00); // empty languageTag terminator
  bodyBuilder.addByte(0x00); // empty translatedKeyword terminator
  bodyBuilder.add(payload);

  final body = bodyBuilder.takeBytes();
  if (body.length > _maxChunkLength) {
    throw ValidationException(
      'Encoded "opengolden" chunk (${body.length} bytes) exceeds PNG chunk limit.',
    );
  }

  final crc = computeChunkCrc32(_typeItxt, body);
  final chunk = Uint8List(12 + body.length);
  final headerData = ByteData.sublistView(chunk);
  headerData.setUint32(0, body.length, Endian.big);
  chunk.setRange(4, 8, _typeItxt);
  chunk.setRange(8, 8 + body.length, body);
  headerData.setUint32(8 + body.length, crc, Endian.big);
  return chunk;
}
