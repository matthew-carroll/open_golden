# OpenGolden (Swift)

Pure-Swift, zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`OpenGolden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only `Foundation` (no external SPM packages, no C system libraries, no Apple-only `Compression` framework). Compiles and passes all tests on both macOS/Apple platforms and Linux.
- **Swift 6 strict concurrency ready** — all public models, values, and error types conform to `Sendable` and `Equatable`.
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Pure-Swift RFC 1950 zlib & RFC 1951 DEFLATE** — writes uncompressed by default (opt-in `compress: true`), transparently reads uncompressed and zlib-compressed chunks (stored, fixed Huffman, and dynamic Huffman) with Adler-32 verification and decompression-bomb protection (default 64 MiB limit).
- **Full v0.1 validation** — verifies PNG framing, IEEE 802.3 CRC-32 on `"opengolden"` chunks, strict UTF-8/RFC 8259 JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.

## Installation

Add `OpenGolden` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/matthew-carroll/open_golden.git", from: "0.1.0"),
]
```

And add `"OpenGolden"` to your target's dependencies:

```swift
.target(
    name: "MyTests",
    dependencies: [
        .product(name: "OpenGolden", package: "open_golden"),
    ]
)
```

## Usage

```swift
import Foundation
import OpenGolden

let pngURL = URL(fileURLWithPath: "login_golden.png")
let pngData = try Data(contentsOf: pngURL)

let document = OpenGoldenDocument(
    sceneType: .golden,
    name: "Login Screen",
    environment: Environment(
        hostOs: "macos",
        simulatedPlatform: "ios",
        devicePixelRatio: 3.0,
        colorScheme: "light"
    ),
    goldens: [
        ImageEntry(
            id: "default",
            bounds: PixelRect(x: 0, y: 0, width: 390, height: 844)
        ),
    ]
)

// Embed metadata losslessly (replaces any existing "opengolden" chunk).
let updatedPNG = try OpenGolden.write(pngData, document: document)

// Read and validate metadata (returns nil for plain PNGs).
let readBack = try OpenGolden.read(updatedPNG)
print(readBack?.name ?? "") // Login Screen

// Remove metadata while preserving all other PNG chunks byte-for-byte.
let strippedPNG = try OpenGolden.strip(updatedPNG)
print(try OpenGolden.hasMetadata(strippedPNG)) // false
```

### File URL Helpers

```swift
try OpenGolden.write(document, to: pngURL, compress: true)
let hasMeta = try OpenGolden.hasMetadata(at: pngURL)
let loaded = try OpenGolden.read(contentsOf: pngURL)
try OpenGolden.strip(at: pngURL)
```

## Running Tests

From the repository root:

```bash
swift test
```

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
