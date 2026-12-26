# open_golden

Pure-Dart, zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`open_golden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only the Dart standard library (`dart:convert`, `dart:io`, `dart:typed_data`).
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `compress: true`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection.
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, UTF-8/JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.

## Usage

```dart
import 'dart:io';
import 'package:open_golden/open_golden.dart';

void main() {
  final pngBytes = File('login_golden.png').readAsBytesSync();

  const document = OpenGoldenDocument(
    sceneType: SceneType.golden,
    name: 'Login Screen',
    environment: Environment(
      hostOs: 'macos',
      simulatedPlatform: 'ios',
      devicePixelRatio: 3.0,
      colorScheme: 'light',
    ),
    goldens: [
      ImageEntry(
        id: 'default',
        bounds: PixelRect(x: 0, y: 0, width: 390, height: 844),
      ),
    ],
  );

  // Embed metadata losslessly (replaces any existing "opengolden" chunk).
  final updatedPng = OpenGolden.write(pngBytes, document);

  // Read and validate metadata (returns null for plain PNGs).
  final readBack = OpenGolden.read(updatedPng);
  print(readBack?.name); // Login Screen

  // Remove metadata while preserving all other PNG chunks byte-for-byte.
  final strippedPng = OpenGolden.strip(updatedPng);
  print(OpenGolden.hasMetadata(strippedPng)); // false
}
```

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
