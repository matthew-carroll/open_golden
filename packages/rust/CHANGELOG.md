# Changelog

## 0.1.0

- Initial release implementing the OpenGolden v0.1.0 specification.
- Pure-Rust, zero-dependency (`std` only, `#![forbid(unsafe_code)]`) implementation including CRC-32, RFC 1950 zlib / RFC 1951 DEFLATE, and strict RFC 8259 JSON codecs.
- Lossless PNG `iTXt` (`"opengolden"`) reader, writer, stripper, metadata checker, and convenience file helpers.
- Full schema, semantic, and PNG `IHDR` canvas-bounds validation.
- Transparent RFC 1950 zlib decompression with configurable byte limit (default 64 MiB) and opt-in compressed writing.
- Idiomatic Rust models for `OpenGoldenDocument`, `ImageEntry`, `FailureEntry`, `Generator`, `TestCase`, `Environment`, `PixelRect`, and `PixelSize`.
