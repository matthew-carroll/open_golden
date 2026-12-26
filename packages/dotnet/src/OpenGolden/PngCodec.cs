using System.Buffers.Binary;
using System.IO.Compression;
using System.Text;
using System.Text.Json;

namespace OpenGolden;

/// <summary>
/// Lossless PNG chunk walker and <c>"opengolden"</c> <c>iTXt</c> encoder/decoder.
/// </summary>
internal static class PngCodec
{
    private const uint MaxChunkLength = 0x7FFFFFFFu;
    private const int DecompressBufferSize = 4096;

    private static readonly byte[] PngSignature =
    {
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    };

    private static readonly byte[] TypeIhdr =
    {
        0x49, 0x48, 0x44, 0x52, // IHDR
    };

    private static readonly byte[] TypeItxt =
    {
        0x69, 0x54, 0x58, 0x74, // iTXt
    };

    private static readonly byte[] TypeIend =
    {
        0x49, 0x45, 0x4E, 0x44, // IEND
    };

    private static readonly byte[] KeywordBytes =
    {
        0x6F, 0x70, 0x65, 0x6E, 0x67, 0x6F, 0x6C, 0x64, 0x65, 0x6E, // opengolden
    };

    private static readonly UTF8Encoding StrictUtf8 = new(
        encoderShouldEmitUTF8Identifier: false,
        throwOnInvalidBytes: true);

    private readonly record struct ChunkSpan(
        int RawStart,
        int RawEnd,
        int DataStart,
        int DataLength,
        uint StoredCrc,
        bool IsOpenGolden,
        bool IsIend);

    private sealed class ScannedPng
    {
        public ScannedPng(
            PixelSize canvasSize,
            List<ChunkSpan> chunks,
            List<ChunkSpan> openGoldenChunks)
        {
            CanvasSize = canvasSize;
            Chunks = chunks;
            OpenGoldenChunks = openGoldenChunks;
        }

        public PixelSize CanvasSize { get; }

        public List<ChunkSpan> Chunks { get; }

        public List<ChunkSpan> OpenGoldenChunks { get; }
    }

    public static bool HasMetadata(ReadOnlySpan<byte> pngBytes)
    {
        ScannedPng scanned = ScanPng(pngBytes);
        if (scanned.OpenGoldenChunks.Count > 1)
        {
            throw new DuplicateMetadataException(
                $"PNG contains {scanned.OpenGoldenChunks.Count} \"opengolden\" iTXt chunks; at most one is allowed.");
        }

        return scanned.OpenGoldenChunks.Count > 0;
    }

    public static OpenGoldenDocument? Read(
        ReadOnlySpan<byte> pngBytes,
        int maxDecompressedBytes = OpenGolden.DefaultMaxDecompressedBytes)
    {
        if (maxDecompressedBytes < 1)
        {
            throw new ArgumentOutOfRangeException(
                nameof(maxDecompressedBytes),
                maxDecompressedBytes,
                "maxDecompressedBytes must be >= 1.");
        }

        ScannedPng scanned = ScanPng(pngBytes);
        if (scanned.OpenGoldenChunks.Count == 0)
        {
            return null;
        }

        if (scanned.OpenGoldenChunks.Count > 1)
        {
            throw new DuplicateMetadataException(
                $"PNG contains {scanned.OpenGoldenChunks.Count} \"opengolden\" iTXt chunks; at most one is allowed.");
        }

        ChunkSpan chunk = scanned.OpenGoldenChunks[0];
        uint computedCrc = Crc32.Compute(pngBytes.Slice(chunk.RawStart + 4, 4 + chunk.DataLength));
        if (computedCrc != chunk.StoredCrc)
        {
            throw new InvalidCrcException(
                $"CRC-32 mismatch on \"opengolden\" iTXt chunk: expected 0x{computedCrc:x8}, found 0x{chunk.StoredCrc:x8}.");
        }

        ReadOnlySpan<byte> chunkData = pngBytes.Slice(chunk.DataStart, chunk.DataLength);
        ReadOnlySpan<byte> rawPayload = DecodeItxtPayload(chunkData, maxDecompressedBytes);

        if (rawPayload.Length >= 3 &&
            rawPayload[0] == 0xEF &&
            rawPayload[1] == 0xBB &&
            rawPayload[2] == 0xBF)
        {
            throw new InvalidJsonException("OpenGolden payload must not begin with a UTF-8 BOM.");
        }

        string jsonText;
        try
        {
            jsonText = StrictUtf8.GetString(rawPayload);
        }
        catch (DecoderFallbackException ex)
        {
            throw new InvalidJsonException($"OpenGolden payload is not valid UTF-8: {ex.Message}", ex);
        }

        JsonDocument jsonDocument;
        try
        {
            jsonDocument = JsonDocument.Parse(jsonText);
        }
        catch (JsonException ex)
        {
            throw new InvalidJsonException($"OpenGolden payload is not valid JSON: {ex.Message}", ex);
        }

        using (jsonDocument)
        {
            if (jsonDocument.RootElement.ValueKind != JsonValueKind.Object)
            {
                throw new InvalidJsonException("OpenGolden JSON root value must be an object.");
            }

            return Validator.ParseAndValidateDocument(jsonDocument.RootElement, scanned.CanvasSize);
        }
    }

    public static byte[] Write(
        ReadOnlySpan<byte> pngBytes,
        OpenGoldenDocument document,
        bool compress = false)
    {
        ArgumentNullException.ThrowIfNull(document);

        ScannedPng scanned = ScanPng(pngBytes);
        Validator.ValidateDocument(document, scanned.CanvasSize);

        byte[] encodedChunk = EncodeOpenGoldenChunk(document, compress);
        using var output = new MemoryStream(pngBytes.Length + encodedChunk.Length);
        output.Write(PngSignature);

        foreach (ChunkSpan chunk in scanned.Chunks)
        {
            if (chunk.IsOpenGolden)
            {
                continue;
            }

            if (chunk.IsIend)
            {
                output.Write(encodedChunk);
            }

            output.Write(pngBytes.Slice(chunk.RawStart, chunk.RawEnd - chunk.RawStart));
        }

        return output.ToArray();
    }

    public static byte[] Strip(ReadOnlySpan<byte> pngBytes)
    {
        ScannedPng scanned = ScanPng(pngBytes);
        using var output = new MemoryStream(pngBytes.Length);
        output.Write(PngSignature);

        foreach (ChunkSpan chunk in scanned.Chunks)
        {
            if (chunk.IsOpenGolden)
            {
                continue;
            }

            output.Write(pngBytes.Slice(chunk.RawStart, chunk.RawEnd - chunk.RawStart));
        }

        return output.ToArray();
    }

    private static ScannedPng ScanPng(ReadOnlySpan<byte> bytes)
    {
        if (bytes.Length < PngSignature.Length ||
            !bytes.Slice(0, PngSignature.Length).SequenceEqual(PngSignature))
        {
            throw new InvalidPngException("Input does not begin with the 8-byte PNG signature.");
        }

        var chunks = new List<ChunkSpan>();
        var openGoldenChunks = new List<ChunkSpan>();
        PixelSize? canvasSize = null;
        bool seenIend = false;
        int offset = PngSignature.Length;

        while (offset < bytes.Length)
        {
            if (bytes.Length - offset < 12)
            {
                throw new InvalidPngException("Truncated PNG chunk header before IEND.");
            }

            uint rawLength = BinaryPrimitives.ReadUInt32BigEndian(bytes.Slice(offset, 4));
            if (rawLength > MaxChunkLength)
            {
                throw new InvalidPngException(
                    $"PNG chunk length {rawLength} exceeds maximum allowed size (0x7FFFFFFF).");
            }

            int length = (int)rawLength;
            if (length > bytes.Length - offset - 12)
            {
                throw new InvalidPngException(
                    $"Truncated PNG chunk at offset {offset} (declared {length} bytes).");
            }

            int typeOffset = offset + 4;
            int dataStart = offset + 8;
            int crcOffset = dataStart + length;
            int rawEnd = crcOffset + 4;
            uint storedCrc = BinaryPrimitives.ReadUInt32BigEndian(bytes.Slice(crcOffset, 4));
            ReadOnlySpan<byte> chunkType = bytes.Slice(typeOffset, 4);

            if (chunks.Count == 0)
            {
                if (!chunkType.SequenceEqual(TypeIhdr) || length != 13)
                {
                    throw new InvalidPngException("First PNG chunk must be IHDR with length 13.");
                }

                uint width = BinaryPrimitives.ReadUInt32BigEndian(bytes.Slice(dataStart, 4));
                uint height = BinaryPrimitives.ReadUInt32BigEndian(bytes.Slice(dataStart + 4, 4));
                if (width < 1 || height < 1 || width > int.MaxValue || height > int.MaxValue)
                {
                    throw new InvalidPngException(
                        $"Invalid PNG IHDR dimensions: {width}x{height} (both must be >= 1).");
                }

                canvasSize = new PixelSize((int)width, (int)height);
            }

            bool isIend = chunkType.SequenceEqual(TypeIend);
            if (isIend && length != 0)
            {
                throw new InvalidPngException($"IEND chunk must have length 0, found {length}.");
            }

            bool isOpenGolden = chunkType.SequenceEqual(TypeItxt) &&
                HasOpenGoldenKeyword(bytes.Slice(dataStart, length));

            var span = new ChunkSpan(
                offset,
                rawEnd,
                dataStart,
                length,
                storedCrc,
                isOpenGolden,
                isIend);
            chunks.Add(span);
            if (isOpenGolden)
            {
                openGoldenChunks.Add(span);
            }

            offset = rawEnd;
            if (isIend)
            {
                seenIend = true;
                break;
            }
        }

        if (canvasSize is null || !seenIend)
        {
            throw new InvalidPngException(
                "PNG stream is missing required IHDR or terminating IEND chunk.");
        }

        return new ScannedPng(canvasSize, chunks, openGoldenChunks);
    }

    private static bool HasOpenGoldenKeyword(ReadOnlySpan<byte> data)
    {
        if (data.Length < KeywordBytes.Length + 1)
        {
            return false;
        }

        return data.Slice(0, KeywordBytes.Length).SequenceEqual(KeywordBytes) &&
            data[KeywordBytes.Length] == 0x00;
    }

    private static ReadOnlySpan<byte> DecodeItxtPayload(
        ReadOnlySpan<byte> chunkData,
        int maxDecompressedBytes)
    {
        // Keyword ("opengolden") is already verified at [0..10), with null separator at index 10.
        const int nul1 = 10;
        if (nul1 + 3 > chunkData.Length)
        {
            throw new MalformedChunkException(
                "Truncated \"opengolden\" iTXt header before compression fields.");
        }

        byte compressionFlag = chunkData[nul1 + 1];
        byte compressionMethod = chunkData[nul1 + 2];
        if (compressionFlag != 0 && compressionFlag != 1)
        {
            throw new MalformedChunkException(
                $"Invalid iTXt compressionFlag {compressionFlag} (expected 0 or 1).");
        }

        if (compressionMethod != 0)
        {
            throw new MalformedChunkException(
                $"Invalid iTXt compressionMethod {compressionMethod} (expected 0).");
        }

        int relNul2 = chunkData.Slice(nul1 + 3).IndexOf((byte)0x00);
        if (relNul2 < 0)
        {
            throw new MalformedChunkException(
                "Truncated \"opengolden\" iTXt header: missing languageTag terminator.");
        }

        int nul2 = nul1 + 3 + relNul2;
        int relNul3 = chunkData.Slice(nul2 + 1).IndexOf((byte)0x00);
        if (relNul3 < 0)
        {
            throw new MalformedChunkException(
                "Truncated \"opengolden\" iTXt header: missing translatedKeyword terminator.");
        }

        int nul3 = nul2 + 1 + relNul3;
        ReadOnlySpan<byte> payload = chunkData.Slice(nul3 + 1);
        if (compressionFlag == 0)
        {
            return payload;
        }

        return DecompressZlibBounded(payload, maxDecompressedBytes);
    }

    private static byte[] DecompressZlibBounded(
        ReadOnlySpan<byte> compressed,
        int maxDecompressedBytes)
    {
        if (compressed.IsEmpty)
        {
            throw new DecompressionException("Compressed \"opengolden\" zlib payload is empty.");
        }

        try
        {
            using var input = new MemoryStream(compressed.ToArray(), writable: false);
            using var zlib = new ZLibStream(input, CompressionMode.Decompress);
            using var output = new MemoryStream();
            byte[] buffer = new byte[DecompressBufferSize];
            long totalRead = 0;

            while (true)
            {
                int bytesRead = zlib.Read(buffer, 0, buffer.Length);
                if (bytesRead == 0)
                {
                    break;
                }

                totalRead += bytesRead;
                if (totalRead > maxDecompressedBytes)
                {
                    throw new DecompressionException(
                        $"Decompressed \"opengolden\" payload exceeds limit of {maxDecompressedBytes} bytes.");
                }

                output.Write(buffer, 0, bytesRead);
            }

            return output.ToArray();
        }
        catch (DecompressionException)
        {
            throw;
        }
        catch (Exception ex) when (ex is InvalidDataException or IOException)
        {
            throw new DecompressionException(
                $"Failed to decompress zlib \"opengolden\" payload: {ex.Message}",
                ex);
        }
    }

    private static byte[] CompressZlib(ReadOnlySpan<byte> raw)
    {
        using var output = new MemoryStream();
        using (var zlib = new ZLibStream(output, CompressionLevel.Optimal, leaveOpen: true))
        {
            zlib.Write(raw);
        }

        return output.ToArray();
    }

    private static byte[] EncodeOpenGoldenChunk(OpenGoldenDocument document, bool compress)
    {
        byte[] jsonBytes = JsonSerializer.SerializeToUtf8Bytes(document.ToJsonObject());
        byte[] payload = compress ? CompressZlib(jsonBytes) : jsonBytes;

        long bodyLengthLong = (long)KeywordBytes.Length + 5 + payload.Length;
        if (bodyLengthLong > MaxChunkLength)
        {
            throw new ValidationException(
                $"Encoded \"opengolden\" chunk ({bodyLengthLong} bytes) exceeds PNG chunk limit.");
        }

        int bodyLength = (int)bodyLengthLong;

        byte[] chunk = new byte[12 + bodyLength];
        BinaryPrimitives.WriteUInt32BigEndian(chunk.AsSpan(0, 4), (uint)bodyLength);
        TypeItxt.CopyTo(chunk, 4);

        int cursor = 8;
        KeywordBytes.CopyTo(chunk, cursor);
        cursor += KeywordBytes.Length;
        chunk[cursor++] = 0x00; // keyword null separator
        chunk[cursor++] = compress ? (byte)0x01 : (byte)0x00; // compressionFlag
        chunk[cursor++] = 0x00; // compressionMethod (0 = zlib/DEFLATE)
        chunk[cursor++] = 0x00; // empty languageTag terminator
        chunk[cursor++] = 0x00; // empty translatedKeyword terminator
        payload.CopyTo(chunk, cursor);

        uint crc = Crc32.Compute(chunk.AsSpan(4, 4 + bodyLength));
        BinaryPrimitives.WriteUInt32BigEndian(chunk.AsSpan(8 + bodyLength, 4), crc);
        return chunk;
    }
}
