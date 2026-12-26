## 0.1.0

- Initial release implementing the OpenGolden v0.1.0 specification in pure Swift 6.
- Zero runtime dependencies (uses only `Foundation`) with full macOS and Linux support.
- Pure-Swift IEEE 802.3 CRC-32, RFC 1950 zlib / RFC 1951 DEFLATE codec (stored, fixed Huffman, and dynamic Huffman decoding with Adler-32 verification and configurable decompression limit), and strict RFC 8259 `JSONValue` parser and serializer.
- Lossless PNG `iTXt` (`"opengolden"`) reader, writer, stripper, and metadata checker, plus `URL` file helpers.
- Full schema, semantic, and PNG `IHDR` canvas-bounds validation.
- Typed `Sendable` and `Equatable` models for `OpenGoldenDocument`, `ImageEntry`, `FailureEntry`, `Generator`, `TestCase`, `Environment`, `PixelRect`, and `PixelSize`.
