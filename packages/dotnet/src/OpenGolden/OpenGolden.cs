namespace OpenGolden;

/// <summary>
/// Entry point for reading, writing, stripping, and validating OpenGolden metadata
/// inside PNG byte buffers and files.
/// </summary>
public static class OpenGolden
{
    /// <summary>
    /// Current schema version written by this package (<c>"0.1.0"</c>).
    /// </summary>
    public const string SchemaVersion = "0.1.0";

    /// <summary>
    /// Canonical OpenGolden v0.1 JSON Schema URI.
    /// </summary>
    public const string SchemaUri = "https://opengolden.org/schemas/v0.1/opengolden.schema.json";

    /// <summary>
    /// Exact PNG <c>iTXt</c> chunk keyword (<c>"opengolden"</c>).
    /// </summary>
    public const string ChunkKeyword = "opengolden";

    /// <summary>
    /// Default maximum decompressed payload size (64 MiB) for zlib <c>iTXt</c> chunks.
    /// </summary>
    public const int DefaultMaxDecompressedBytes = 64 * 1024 * 1024;

    /// <summary>
    /// Reads and validates <c>"opengolden"</c> metadata from <paramref name="pngBytes"/>.
    /// Returns <see langword="null"/> if <paramref name="pngBytes"/> is a valid plain PNG
    /// with no <c>"opengolden"</c> chunk.
    /// </summary>
    public static OpenGoldenDocument? Read(
        ReadOnlySpan<byte> pngBytes,
        int maxDecompressedBytes = DefaultMaxDecompressedBytes)
    {
        return PngCodec.Read(pngBytes, maxDecompressedBytes);
    }

    /// <summary>
    /// Validates <paramref name="pngBytes"/> and <paramref name="document"/> (including
    /// <c>IHDR</c> canvas bounds), replaces any existing <c>"opengolden"</c> chunk(s),
    /// and returns updated PNG bytes with all other chunks preserved byte-for-byte.
    /// </summary>
    public static byte[] Write(
        ReadOnlySpan<byte> pngBytes,
        OpenGoldenDocument document,
        bool compress = false)
    {
        return PngCodec.Write(pngBytes, document, compress);
    }

    /// <summary>
    /// Validates PNG framing and removes all <c>"opengolden"</c> <c>iTXt</c> chunks from
    /// <paramref name="pngBytes"/>, preserving all other chunks byte-for-byte.
    /// </summary>
    public static byte[] Strip(ReadOnlySpan<byte> pngBytes)
    {
        return PngCodec.Strip(pngBytes);
    }

    /// <summary>
    /// Returns <see langword="true"/> if <paramref name="pngBytes"/> is a valid PNG containing
    /// an <c>"opengolden"</c> <c>iTXt</c> chunk, or <see langword="false"/> for a valid plain PNG.
    /// </summary>
    public static bool HasMetadata(ReadOnlySpan<byte> pngBytes)
    {
        return PngCodec.HasMetadata(pngBytes);
    }

    /// <summary>
    /// Validates <paramref name="document"/> standalone or against an optional PNG
    /// <paramref name="canvasSize"/>.
    /// </summary>
    public static void Validate(OpenGoldenDocument document, PixelSize? canvasSize = null)
    {
        Validator.ValidateDocument(document, canvasSize);
    }

    /// <summary>
    /// Validates a PNG buffer's container framing and embedded OpenGolden metadata (if present).
    /// Plain PNGs without metadata are valid.
    /// </summary>
    public static void ValidatePng(
        ReadOnlySpan<byte> pngBytes,
        int maxDecompressedBytes = DefaultMaxDecompressedBytes)
    {
        _ = PngCodec.Read(pngBytes, maxDecompressedBytes);
    }

    /// <summary>
    /// Synchronously reads and validates OpenGolden metadata from a PNG file on disk.
    /// </summary>
    public static OpenGoldenDocument? ReadFile(
        string path,
        int maxDecompressedBytes = DefaultMaxDecompressedBytes)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = File.ReadAllBytes(path);
        return Read(bytes, maxDecompressedBytes);
    }

    /// <summary>
    /// Asynchronously reads and validates OpenGolden metadata from a PNG file on disk.
    /// </summary>
    public static async Task<OpenGoldenDocument?> ReadFileAsync(
        string path,
        int maxDecompressedBytes = DefaultMaxDecompressedBytes,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = await File.ReadAllBytesAsync(path, cancellationToken).ConfigureAwait(false);
        return Read(bytes, maxDecompressedBytes);
    }

    /// <summary>
    /// Synchronously embeds <paramref name="document"/> into a PNG file in place,
    /// losslessly preserving all non-<c>"opengolden"</c> chunks.
    /// </summary>
    public static void WriteFile(
        string path,
        OpenGoldenDocument document,
        bool compress = false)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        ArgumentNullException.ThrowIfNull(document);
        byte[] bytes = File.ReadAllBytes(path);
        byte[] updated = Write(bytes, document, compress);
        File.WriteAllBytes(path, updated);
    }

    /// <summary>
    /// Asynchronously embeds <paramref name="document"/> into a PNG file in place,
    /// losslessly preserving all non-<c>"opengolden"</c> chunks.
    /// </summary>
    public static async Task WriteFileAsync(
        string path,
        OpenGoldenDocument document,
        bool compress = false,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        ArgumentNullException.ThrowIfNull(document);
        byte[] bytes = await File.ReadAllBytesAsync(path, cancellationToken).ConfigureAwait(false);
        byte[] updated = Write(bytes, document, compress);
        await File.WriteAllBytesAsync(path, updated, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>
    /// Synchronously strips all <c>"opengolden"</c> metadata chunks from a PNG file in place.
    /// </summary>
    public static void StripFile(string path)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = File.ReadAllBytes(path);
        byte[] stripped = Strip(bytes);
        File.WriteAllBytes(path, stripped);
    }

    /// <summary>
    /// Asynchronously strips all <c>"opengolden"</c> metadata chunks from a PNG file in place.
    /// </summary>
    public static async Task StripFileAsync(
        string path,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = await File.ReadAllBytesAsync(path, cancellationToken).ConfigureAwait(false);
        byte[] stripped = Strip(bytes);
        await File.WriteAllBytesAsync(path, stripped, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>
    /// Synchronously returns <see langword="true"/> if the PNG file at <paramref name="path"/>
    /// contains an <c>"opengolden"</c> chunk.
    /// </summary>
    public static bool HasMetadataFile(string path)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = File.ReadAllBytes(path);
        return HasMetadata(bytes);
    }

    /// <summary>
    /// Asynchronously returns <see langword="true"/> if the PNG file at <paramref name="path"/>
    /// contains an <c>"opengolden"</c> chunk.
    /// </summary>
    public static async Task<bool> HasMetadataFileAsync(
        string path,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrEmpty(path);
        byte[] bytes = await File.ReadAllBytesAsync(path, cancellationToken).ConfigureAwait(false);
        return HasMetadata(bytes);
    }
}
