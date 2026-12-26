import Foundation

/// Entry point for reading, writing, stripping, and validating OpenGolden
/// metadata inside PNG byte buffers and files.
public enum OpenGolden {
    /// Current schema version written by this package (`"0.1.0"`).
    public static let schemaVersion: String = openGoldenSchemaVersion

    /// Canonical OpenGolden v0.1 JSON Schema URI.
    public static let schemaURI: String = openGoldenSchemaURI

    /// Exact PNG `iTXt` chunk keyword (`"opengolden"`).
    public static let chunkKeyword: String = openGoldenChunkKeyword

    /// Default maximum decompressed payload size (`64 MiB`).
    public static let defaultMaxDecompressedSize: Int = defaultMaxDecompressedBytes

    // MARK: - Byte Buffer Operations

    /// Reads and validates `"opengolden"` metadata from `pngData`.
    ///
    /// Returns `nil` if `pngData` is a valid plain PNG with no `"opengolden"`
    /// chunk. Throws `OpenGoldenError` on invalid PNG framing, chunk corruption,
    /// duplicate chunks, invalid JSON, unsupported versions, or validation errors.
    public static func read(
        _ pngData: Data,
        maxDecompressedBytes: Int = defaultMaxDecompressedBytes
    ) throws -> OpenGoldenDocument? {
        try PNGCodec.read(pngData, maxDecompressedBytes: maxDecompressedBytes)
    }

    /// Validates `pngData` and `document` (including `IHDR` canvas bounds),
    /// replaces any existing `"opengolden"` chunk(s), and returns updated PNG
    /// bytes with all other chunks preserved byte-for-byte.
    ///
    /// Defaults to uncompressed `iTXt` (`compress: false`). Pass `compress: true`
    /// to emit an RFC 1950 zlib-compressed chunk.
    public static func write(
        _ pngData: Data,
        document: OpenGoldenDocument,
        compress: Bool = false
    ) throws -> Data {
        try PNGCodec.write(pngData, document: document, compress: compress)
    }

    /// Validates PNG framing and removes all `"opengolden"` `iTXt` chunks from
    /// `pngData`, preserving all other chunks byte-for-byte.
    public static func strip(_ pngData: Data) throws -> Data {
        try PNGCodec.strip(pngData)
    }

    /// Returns `true` if `pngData` is a valid PNG containing an `"opengolden"`
    /// `iTXt` chunk, or `false` for a valid plain PNG.
    ///
    /// Throws `OpenGoldenError.invalidPng` on malformed PNG framing and
    /// `OpenGoldenError.duplicateMetadata` if more than one `"opengolden"` chunk exists.
    public static func hasMetadata(_ pngData: Data) throws -> Bool {
        try PNGCodec.hasMetadata(pngData)
    }

    /// Validates `document` standalone (or against an optional PNG `canvasSize`).
    ///
    /// Throws `OpenGoldenError.unsupportedVersion` or `OpenGoldenError.validationError` on error.
    public static func validate(
        _ document: OpenGoldenDocument,
        canvasSize: PixelSize? = nil
    ) throws {
        try Validator.validateDocument(document, canvasSize: canvasSize)
    }

    /// Validates a PNG buffer's container framing and embedded OpenGolden
    /// metadata (if present). Plain PNGs without metadata are valid.
    public static func validatePng(
        _ pngData: Data,
        maxDecompressedBytes: Int = defaultMaxDecompressedBytes
    ) throws {
        _ = try PNGCodec.read(pngData, maxDecompressedBytes: maxDecompressedBytes)
    }

    // MARK: - URL File Helpers

    /// Reads and validates OpenGolden metadata from a PNG file on disk.
    public static func read(
        contentsOf url: URL,
        maxDecompressedBytes: Int = defaultMaxDecompressedBytes
    ) throws -> OpenGoldenDocument? {
        let data = try Data(contentsOf: url)
        return try read(data, maxDecompressedBytes: maxDecompressedBytes)
    }

    /// Embeds `document` into a PNG file on disk in place (losslessly preserving
    /// all non-`"opengolden"` chunks).
    public static func write(
        _ document: OpenGoldenDocument,
        to url: URL,
        compress: Bool = false
    ) throws {
        let data = try Data(contentsOf: url)
        let updated = try write(data, document: document, compress: compress)
        try updated.write(to: url, options: .atomic)
    }

    /// Strips all `"opengolden"` metadata chunks from a PNG file on disk in place.
    public static func strip(at url: URL) throws {
        let data = try Data(contentsOf: url)
        let stripped = try strip(data)
        try stripped.write(to: url, options: .atomic)
    }

    /// Returns `true` if the PNG file at `url` contains an `"opengolden"` chunk.
    public static func hasMetadata(at url: URL) throws -> Bool {
        let data = try Data(contentsOf: url)
        return try hasMetadata(data)
    }
}
