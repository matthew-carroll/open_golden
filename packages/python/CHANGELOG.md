## 0.1.0

- Initial release implementing the OpenGolden v0.1.0 specification.
- Lossless PNG `iTXt` (`"opengolden"`) reader, writer, stripper, and metadata checker with zero runtime dependencies.
- Full schema, semantic, and PNG `IHDR` canvas-bounds validation.
- Transparent RFC 1950 zlib decompression with configurable byte limit (default 64 MiB) and opt-in compressed writing.
- Typed immutable frozen dataclasses for `OpenGoldenDocument`, `ImageEntry`, `FailureEntry`, `Generator`, `TestCase`, `Environment`, `PixelRect`, and `PixelSize`.
- Convenience file helpers (`read_file`, `write_file`, `strip_file`, `has_metadata_file`) and PEP 561 `py.typed` marker.
