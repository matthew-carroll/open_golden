## 0.1.0

- Initial release implementing the OpenGolden v0.1.0 specification.
- Pure-Kotlin (JVM), zero-runtime-dependency lossless PNG `iTXt` (`"opengolden"`) reader, writer, stripper, and metadata checker.
- Built-in strict RFC 8259 JSON parser and compact serializer preserving integer vs floating-point distinction.
- Full schema, semantic, and PNG `IHDR` canvas-bounds validation.
- Transparent RFC 1950 zlib decompression with configurable byte limit (default 64 MiB) and opt-in compressed writing.
- Immutable typed models for `OpenGoldenDocument`, `ImageEntry`, `FailureEntry`, `Generator`, `TestCase`, `Environment`, `PixelRect`, and `PixelSize`, plus `java.nio.file.Path` convenience helpers.
