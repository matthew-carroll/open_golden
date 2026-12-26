import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:open_golden/open_golden.dart';
import 'package:test/test.dart';

Directory _resolveConformanceDir() {
  final candidates = <String>[
    '../../conformance',
    'conformance',
  ];
  for (final candidate in candidates) {
    final dir = Directory(candidate);
    if (File('${dir.path}/tests.json').existsSync()) {
      return dir;
    }
  }
  throw StateError(
    'Could not locate conformance/tests.json from ${Directory.current.path}',
  );
}

List<({String type, int offset, Uint8List data})> _readRawChunks(
  Uint8List bytes,
) {
  final result = <({String type, int offset, Uint8List data})>[];
  final bd = ByteData.sublistView(bytes);
  var offset = 8;
  while (offset < bytes.length) {
    final length = bd.getUint32(offset, Endian.big);
    final type = ascii.decode(bytes.sublist(offset + 4, offset + 8));
    final data = bytes.sublist(offset + 8, offset + 8 + length);
    result.add((type: type, offset: offset, data: data));
    offset += 12 + length;
    if (type == 'IEND') break;
  }
  return result;
}

bool _isOpenGoldenChunk(({String type, int offset, Uint8List data}) chunk) {
  if (chunk.type != 'iTXt') return false;
  final nul = chunk.data.indexOf(0);
  if (nul == -1) return false;
  return ascii.decode(chunk.data.sublist(0, nul), allowInvalid: true) ==
      OpenGolden.chunkKeyword;
}

bool _isSubset(Object? expected, Object? actual) {
  if (expected is Map && actual is Map) {
    for (final entry in expected.entries) {
      if (!actual.containsKey(entry.key)) return false;
      if (!_isSubset(entry.value, actual[entry.key])) return false;
    }
    return true;
  }
  if (expected is List && actual is List) {
    if (expected.length != actual.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (!_isSubset(expected[i], actual[i])) return false;
    }
    return true;
  }
  return expected == actual;
}

void main() {
  final conformanceDir = _resolveConformanceDir();
  final manifest = jsonDecode(
    File('${conformanceDir.path}/tests.json').readAsStringSync(),
  ) as Map<String, Object?>;

  group('conformance: plain PNGs', () {
    final cases =
        (manifest['plain']! as List<Object?>).cast<Map<String, Object?>>();

    for (final testCase in cases) {
      final id = testCase['id']! as String;
      final relFile = testCase['file']! as String;

      test(id, () {
        final bytes = File('${conformanceDir.path}/$relFile').readAsBytesSync();

        expect(OpenGolden.hasMetadata(bytes), isFalse);
        expect(OpenGolden.read(bytes), isNull);
        expect(() => OpenGolden.validatePng(bytes), returnsNormally);

        final stripped = OpenGolden.strip(bytes);
        expect(stripped, equals(bytes));
      });
    }
  });

  group('conformance: valid OpenGolden PNGs', () {
    final cases =
        (manifest['valid']! as List<Object?>).cast<Map<String, Object?>>();

    for (final testCase in cases) {
      final id = testCase['id']! as String;
      final relFile = testCase['file']! as String;
      final expectedJson = testCase['expected']! as Map<String, Object?>;
      final hasUnknownFields = testCase['hasUnknownFields'] as bool? ?? false;

      test(id, () {
        final bytes = File('${conformanceDir.path}/$relFile').readAsBytesSync();

        expect(OpenGolden.hasMetadata(bytes), isTrue);
        expect(() => OpenGolden.validatePng(bytes), returnsNormally);

        final doc = OpenGolden.read(bytes);
        expect(doc, isNotNull);

        if (hasUnknownFields) {
          expect(_isSubset(expectedJson, doc!.toJson()), isTrue);
        } else {
          final expectedDoc = OpenGoldenDocument.fromJson(expectedJson);
          expect(doc, equals(expectedDoc));
          expect(doc!.toJson(), equals(expectedJson));
        }

        final stripped = OpenGolden.strip(bytes);
        expect(OpenGolden.hasMetadata(stripped), isFalse);
        expect(OpenGolden.read(stripped), isNull);
      });
    }
  });

  group('conformance: invalid PNGs and metadata', () {
    final cases =
        (manifest['invalid']! as List<Object?>).cast<Map<String, Object?>>();

    for (final testCase in cases) {
      final id = testCase['id']! as String;
      final relFile = testCase['file']! as String;
      final expectedError = testCase['expectedError']! as String;

      test('$id -> $expectedError', () {
        final bytes = File('${conformanceDir.path}/$relFile').readAsBytesSync();

        expect(
          () => OpenGolden.read(bytes),
          throwsA(
            isA<OpenGoldenException>().having(
              (e) => e.code.wireName,
              'code.wireName',
              equals(expectedError),
            ),
          ),
        );
      });
    }
  });

  group('conformance: round-trip write, replace, and strip', () {
    final cases =
        (manifest['roundTrip']! as List<Object?>).cast<Map<String, Object?>>();

    for (final testCase in cases) {
      final id = testCase['id']! as String;
      final baseFile = testCase['baseFile']! as String;
      final docJson = testCase['document']! as Map<String, Object?>;
      final compress = testCase['compress']! as bool;
      final expectStripEqualsBase = testCase['expectStripEqualsBase']! as bool;

      test(id, () {
        final baseBytes =
            File('${conformanceDir.path}/$baseFile').readAsBytesSync();
        final document = OpenGoldenDocument.fromJson(docJson);

        // 1. Write metadata and read back.
        final written = OpenGolden.write(
          baseBytes,
          document,
          compress: compress,
        );
        expect(OpenGolden.hasMetadata(written), isTrue);
        expect(OpenGolden.read(written), equals(document));

        // Verify exact chunk placement (immediately before IEND) and compressionFlag.
        final chunks = _readRawChunks(written);
        final ogIndices = <int>[
          for (var i = 0; i < chunks.length; i++)
            if (_isOpenGoldenChunk(chunks[i])) i,
        ];
        expect(ogIndices, hasLength(1));
        expect(chunks.last.type, equals('IEND'));
        expect(ogIndices.single, equals(chunks.length - 2));

        final ogChunkData = chunks[ogIndices.single].data;
        final nul = ogChunkData.indexOf(0);
        expect(ogChunkData[nul + 1], equals(compress ? 1 : 0));
        expect(ogChunkData[nul + 2], equals(0));

        // 2. Writing a second time replaces rather than duplicating.
        final rewritten = OpenGolden.write(
          written,
          document,
          compress: !compress,
        );
        expect(OpenGolden.read(rewritten), equals(document));
        final rewrittenChunks = _readRawChunks(rewritten);
        expect(rewrittenChunks.where(_isOpenGoldenChunk), hasLength(1));

        // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
        final stripped = OpenGolden.strip(written);
        expect(OpenGolden.hasMetadata(stripped), isFalse);
        expect(OpenGolden.read(stripped), isNull);
        if (expectStripEqualsBase) {
          expect(stripped, equals(baseBytes));
        }
      });
    }
  });
}
