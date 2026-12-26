import 'dart:io';
import 'dart:typed_data';

import 'package:open_golden/open_golden.dart';
import 'package:test/test.dart';

Uint8List _loadFixture(String relativePath) {
  final file = File('../../conformance/$relativePath');
  return file.readAsBytesSync();
}

void main() {
  group('Environment.merge & effectiveEnvironmentFor', () {
    test('shallow-merges per-image overrides onto root environment', () {
      const rootEnv = Environment(
        hostOs: 'macos',
        simulatedPlatform: 'ios',
        device: 'iPhone 16 Pro',
        devicePixelRatio: 3.0,
        colorScheme: 'light',
        locale: 'en-US',
        textDirection: OpenGoldenTextDirection.ltr,
        textScaleFactor: 1.0,
      );
      const overrideEnv = Environment(
        hostOs: 'linux',
        colorScheme: 'dark',
        textDirection: OpenGoldenTextDirection.rtl,
      );

      final merged = rootEnv.merge(overrideEnv);
      expect(
        merged,
        equals(
          const Environment(
            hostOs: 'linux',
            simulatedPlatform: 'ios',
            device: 'iPhone 16 Pro',
            devicePixelRatio: 3.0,
            colorScheme: 'dark',
            locale: 'en-US',
            textDirection: OpenGoldenTextDirection.rtl,
            textScaleFactor: 1.0,
          ),
        ),
      );

      const doc = OpenGoldenDocument(
        sceneType: SceneType.failure,
        environment: rootEnv,
        failures: [
          FailureEntry(
            id: 'card',
            candidate: ImageEntry(environment: overrideEnv),
          ),
        ],
      );
      expect(
        doc.effectiveEnvironmentFor(doc.failures!.single.candidate!),
        equals(merged),
      );
    });

    test('returns override directly when root environment is null', () {
      const entry = ImageEntry(
        id: 'a',
        environment: Environment(hostOs: 'linux'),
      );
      const doc = OpenGoldenDocument(
        sceneType: SceneType.golden,
        goldens: [entry],
      );
      expect(
        doc.effectiveEnvironmentFor(entry),
        equals(const Environment(hostOs: 'linux')),
      );
    });
  });

  group('decompression bomb protection', () {
    test('rejects compressed payload exceeding maxDecompressedBytes', () {
      final base = _loadFixture('fixtures/plain/minimal_1x1.png');
      final largeDoc = OpenGoldenDocument(
        sceneType: SceneType.golden,
        description: 'A' * 8192,
      );
      final compressedPng = OpenGolden.write(base, largeDoc, compress: true);

      // Reading with default limit succeeds.
      expect(OpenGolden.read(compressedPng), equals(largeDoc));

      // Reading with tight limit fails with DecompressionException.
      expect(
        () => OpenGolden.read(compressedPng, maxDecompressedBytes: 512),
        throwsA(isA<DecompressionException>()),
      );
    });
  });

  group('validation rules', () {
    test('rejects invalid standalone documents', () {
      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            schemaVersion: '0.2.0',
            sceneType: SceneType.golden,
          ),
        ),
        throwsA(isA<UnsupportedVersionException>()),
      );

      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            sceneType: SceneType.golden,
            createdAt: 'not-a-timestamp',
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            sceneType: SceneType.golden,
            environment: Environment(devicePixelRatio: double.nan),
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            sceneType: SceneType.golden,
            environment: Environment(textScaleFactor: double.infinity),
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            sceneType: SceneType.failure,
            failures: [
              FailureEntry(id: 'a', diffRatio: 1.01),
            ],
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        () => OpenGolden.validate(
          const OpenGoldenDocument(
            sceneType: SceneType.golden,
            extensions: {'': 'empty-key'},
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('write validates bounds against PNG IHDR dimensions', () {
      final base = _loadFixture('fixtures/plain/minimal_1x1.png');
      const outOfBounds = OpenGoldenDocument(
        sceneType: SceneType.golden,
        goldens: [
          ImageEntry(
            id: 'too_big',
            bounds: PixelRect(x: 0, y: 0, width: 2, height: 1),
          ),
        ],
      );

      expect(
        () => OpenGolden.write(base, outOfBounds),
        throwsA(isA<ValidationException>()),
      );
    });

    test('hasMetadata rejects invalid PNGs and duplicate metadata chunks', () {
      final notPng = _loadFixture('fixtures/invalid/not_a_png.png');
      final dup = _loadFixture('fixtures/invalid/duplicate_chunks.png');

      expect(
        () => OpenGolden.hasMetadata(notPng),
        throwsA(isA<InvalidPngException>()),
      );
      expect(
        () => OpenGolden.hasMetadata(dup),
        throwsA(isA<DuplicateMetadataException>()),
      );
    });
  });

  group('File helpers (async and sync)', () {
    test('readFile, writeFile, hasMetadataFile, and stripFile round-trip',
        () async {
      final tempDir =
          await Directory.systemTemp.createTemp('open_golden_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final file = File('${tempDir.path}/sample.png');
      final original = _loadFixture('fixtures/plain/with_other_chunks.png');
      await file.writeAsBytes(original);

      expect(await OpenGolden.hasMetadataFile(file), isFalse);
      expect(await OpenGolden.readFile(file), isNull);

      const doc = OpenGoldenDocument(
        sceneType: SceneType.golden,
        name: 'File Round-Trip',
        extensions: {
          'com.example.nested': {
            'tags': ['a', 'b'],
            'count': 2,
          },
        },
      );

      await OpenGolden.writeFile(file, doc, compress: true);
      expect(await OpenGolden.hasMetadataFile(file), isTrue);
      expect(await OpenGolden.readFile(file), equals(doc));
      expect(OpenGolden.readFileSync(file), equals(doc));
      expect(OpenGolden.hasMetadataFileSync(file), isTrue);

      await OpenGolden.stripFile(file);
      expect(await OpenGolden.hasMetadataFile(file), isFalse);
      expect(await file.readAsBytes(), equals(original));

      OpenGolden.writeFileSync(file, doc);
      expect(OpenGolden.readFileSync(file), equals(doc));
      OpenGolden.stripFileSync(file);
      expect(file.readAsBytesSync(), equals(original));
    });
  });
}
