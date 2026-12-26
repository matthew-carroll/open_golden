import Foundation

/// Pure-Swift ISO 3309 / IEEE 802.3 CRC-32 (polynomial `0xEDB88320`,
/// initial value `0xFFFFFFFF`, final XOR `0xFFFFFFFF`).
internal enum CRC32 {
    private static let table: [UInt32] = {
        var result = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 {
                if (c & 1) != 0 {
                    c = 0xEDB8_8320 ^ (c >> 1)
                } else {
                    c >>= 1
                }
            }
            result[i] = c
        }
        return result
    }()

    /// Computes CRC-32 over `data[start..<end]` (0-based offsets into `data`).
    internal static func compute(_ data: Data, start: Int, end: Int) -> UInt32 {
        data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            return update(crc: 0xFFFF_FFFF, bytes: bytes, start: start, end: end) ^ 0xFFFF_FFFF
        }
    }

    /// Computes CRC-32 over PNG chunk `type || body`.
    internal static func computeChunk(type: [UInt8], body: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in type {
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = table[index] ^ (crc >> 8)
        }
        for byte in body {
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = table[index] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }

    private static func update(
        crc initial: UInt32,
        bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int
    ) -> UInt32 {
        var crc = initial
        var i = start
        while i < end {
            let index = Int((crc ^ UInt32(bytes[i])) & 0xFF)
            crc = table[index] ^ (crc >> 8)
            i += 1
        }
        return crc
    }
}
