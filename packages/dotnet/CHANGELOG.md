# Changelog

## 0.1.0

- Initial release implementing the OpenGolden v0.1.0 specification.
- Lossless PNG `iTXt` (`"opengolden"`) reader, writer, stripper, and metadata checker with zero runtime dependencies on .NET 8.
- Full schema, semantic, and PNG `IHDR` canvas-bounds validation.
- Transparent RFC 1950 zlib decompression with configurable byte limit (default 64 MiB) and opt-in compressed writing.
- Typed immutable models for `OpenGoldenDocument`, `ImageEntry`, `FailureEntry`, `Generator`, `TestCase`, `OpenGoldenEnvironment`, `PixelRect`, and `PixelSize`.
- Sync and async file-path helper methods (`ReadFile`, `WriteFile`, `StripFile`, `HasMetadataFile` and `*Async` equivalents).
