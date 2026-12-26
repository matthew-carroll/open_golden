namespace OpenGolden;

/// <summary>
/// Pure-C# ISO 3309 / IEEE 802.3 CRC-32 implementation (polynomial 0xEDB88320).
/// </summary>
internal static class Crc32
{
    private static readonly uint[] Table = BuildTable();

    private static uint[] BuildTable()
    {
        uint[] table = new uint[256];
        for (uint n = 0; n < 256; n++)
        {
            uint c = n;
            for (int k = 0; k < 8; k++)
            {
                if ((c & 1u) != 0)
                {
                    c = 0xEDB88320u ^ (c >> 1);
                }
                else
                {
                    c >>= 1;
                }
            }

            table[n] = c;
        }

        return table;
    }

    /// <summary>
    /// Computes the IEEE 802.3 CRC-32 over <paramref name="data"/>.
    /// </summary>
    public static uint Compute(ReadOnlySpan<byte> data)
    {
        uint crc = 0xFFFFFFFFu;
        foreach (byte b in data)
        {
            crc = Table[(crc ^ b) & 0xFFu] ^ (crc >> 8);
        }

        return crc ^ 0xFFFFFFFFu;
    }

    /// <summary>
    /// Computes the IEEE 802.3 CRC-32 over a PNG chunk's 4-byte <paramref name="chunkType"/>
    /// followed by <paramref name="chunkData"/>.
    /// </summary>
    public static uint ComputeChunk(ReadOnlySpan<byte> chunkType, ReadOnlySpan<byte> chunkData)
    {
        uint crc = 0xFFFFFFFFu;
        foreach (byte b in chunkType)
        {
            crc = Table[(crc ^ b) & 0xFFu] ^ (crc >> 8);
        }

        foreach (byte b in chunkData)
        {
            crc = Table[(crc ^ b) & 0xFFu] ^ (crc >> 8);
        }

        return crc ^ 0xFFFFFFFFu;
    }
}
