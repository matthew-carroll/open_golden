import Foundation

/// Pure-Swift RFC 1950 (zlib) + RFC 1951 (DEFLATE) codec with zero external or
/// platform-specific dependencies.
internal enum Zlib {
    // MARK: - RFC 1951 Tables

    private static let lengthBase: [Int] = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
    ]

    private static let lengthExtraBits: [Int] = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
    ]

    private static let distanceBase: [Int] = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
        257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
        8193, 12289, 16385, 24577,
    ]

    private static let distanceExtraBits: [Int] = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
    ]

    private static let codeLengthOrder: [Int] = [
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
    ]

    private static let fixedLitLenTree: HuffmanTree = {
        var lengths = [Int](repeating: 0, count: 288)
        for i in 0...143 { lengths[i] = 8 }
        for i in 144...255 { lengths[i] = 9 }
        for i in 256...279 { lengths[i] = 7 }
        for i in 280...287 { lengths[i] = 8 }
        // Fixed tables are guaranteed valid per RFC 1951.
        return try! HuffmanTree(codeLengths: lengths)
    }()

    private static let fixedDistTree: HuffmanTree = {
        let lengths = [Int](repeating: 5, count: 32)
        return try! HuffmanTree(codeLengths: lengths)
    }()

    // MARK: - Adler-32 (RFC 1950 Section 9)

    internal static func adler32(_ bytes: [UInt8]) -> UInt32 {
        var s1: UInt32 = 1
        var s2: UInt32 = 0
        let mod: UInt32 = 65521
        // Process in chunks of at most 5552 bytes before modulo to avoid UInt32 overflow.
        var index = 0
        let count = bytes.count
        while index < count {
            let chunkEnd = min(index + 5552, count)
            while index < chunkEnd {
                s1 &+= UInt32(bytes[index])
                s2 &+= s1
                index += 1
            }
            s1 %= mod
            s2 %= mod
        }
        return (s2 << 16) | s1
    }

    // MARK: - Decompression (RFC 1950 + RFC 1951)

    /// Decompresses an RFC 1950 zlib stream, enforcing `maxDecompressedBytes`
    /// and verifying the Adler-32 trailer.
    internal static func decompress(
        _ data: [UInt8],
        maxDecompressedBytes: Int
    ) throws -> [UInt8] {
        guard maxDecompressedBytes >= 1 else {
            throw OpenGoldenError.decompressionError(
                "maxDecompressedBytes must be >= 1."
            )
        }
        // Minimum RFC 1950 stream: 2-byte header + at least 1 byte DEFLATE + 4-byte Adler-32.
        guard data.count >= 7 else {
            throw OpenGoldenError.decompressionError(
                "Truncated zlib stream (expected at least 7 bytes, found \(data.count))."
            )
        }

        let cmf = data[0]
        let flg = data[1]

        let compressionMethod = cmf & 0x0F
        if compressionMethod != 8 {
            throw OpenGoldenError.decompressionError(
                "Unsupported zlib compression method \(compressionMethod) (expected 8/DEFLATE)."
            )
        }

        let cinfo = (cmf >> 4) & 0x0F
        if cinfo > 7 {
            throw OpenGoldenError.decompressionError(
                "Invalid zlib window size info CINFO=\(cinfo) (must be <= 7)."
            )
        }

        let headerCheck = (UInt16(cmf) << 8) | UInt16(flg)
        if headerCheck % 31 != 0 {
            throw OpenGoldenError.decompressionError(
                "Invalid zlib header checksum."
            )
        }

        let hasPresetDict = (flg & 0x20) != 0
        if hasPresetDict {
            throw OpenGoldenError.decompressionError(
                "Preset zlib dictionaries (FDICT=1) are not supported."
            )
        }

        var reader = BitReader(bytes: data, startOffset: 2, endOffset: data.count - 4)
        var output: [UInt8] = []
        output.reserveCapacity(min(data.count * 4, maxDecompressedBytes))

        var isFinal = false
        while !isFinal {
            isFinal = try reader.readBits(1) == 1
            let blockType = try reader.readBits(2)

            switch blockType {
            case 0:
                try decodeStoredBlock(
                    reader: &reader,
                    output: &output,
                    maxDecompressedBytes: maxDecompressedBytes
                )
            case 1:
                try decodeCompressedBlock(
                    reader: &reader,
                    litLenTree: fixedLitLenTree,
                    distTree: fixedDistTree,
                    output: &output,
                    maxDecompressedBytes: maxDecompressedBytes
                )
            case 2:
                let (litLenTree, distTree) = try readDynamicTrees(reader: &reader)
                try decodeCompressedBlock(
                    reader: &reader,
                    litLenTree: litLenTree,
                    distTree: distTree,
                    output: &output,
                    maxDecompressedBytes: maxDecompressedBytes
                )
            default:
                throw OpenGoldenError.decompressionError(
                    "Invalid DEFLATE block type \(blockType)."
                )
            }
        }

        reader.alignToByte()
        if reader.remainingBytes != 0 {
            throw OpenGoldenError.decompressionError(
                "Unexpected trailing bytes (\(reader.remainingBytes)) between DEFLATE stream and Adler-32 trailer."
            )
        }

        let trailerOffset = data.count - 4
        let expectedAdler = (UInt32(data[trailerOffset]) << 24)
            | (UInt32(data[trailerOffset + 1]) << 16)
            | (UInt32(data[trailerOffset + 2]) << 8)
            | UInt32(data[trailerOffset + 3])
        let actualAdler = adler32(output)
        if actualAdler != expectedAdler {
            throw OpenGoldenError.decompressionError(
                "Zlib Adler-32 checksum mismatch."
            )
        }

        return output
    }

    private static func decodeStoredBlock(
        reader: inout BitReader,
        output: inout [UInt8],
        maxDecompressedBytes: Int
    ) throws {
        reader.alignToByte()
        let lenLo = try Int(reader.readAlignedByte())
        let lenHi = try Int(reader.readAlignedByte())
        let nlenLo = try Int(reader.readAlignedByte())
        let nlenHi = try Int(reader.readAlignedByte())

        let len = lenLo | (lenHi << 8)
        let nlen = nlenLo | (nlenHi << 8)
        if (len ^ nlen) != 0xFFFF {
            throw OpenGoldenError.decompressionError(
                "Stored DEFLATE block LEN/NLEN mismatch."
            )
        }

        if len > maxDecompressedBytes - output.count {
            throw OpenGoldenError.decompressionError(
                "Decompressed \"opengolden\" payload exceeds limit of \(maxDecompressedBytes) bytes."
            )
        }

        try reader.readAlignedBytes(count: len, into: &output)
    }

    private static func readDynamicTrees(
        reader: inout BitReader
    ) throws -> (HuffmanTree, HuffmanTree) {
        let hlit = try reader.readBits(5) + 257
        let hdist = try reader.readBits(5) + 1
        let hclen = try reader.readBits(4) + 4

        if hlit > 286 || hdist > 32 {
            throw OpenGoldenError.decompressionError(
                "Invalid dynamic Huffman header counts (HLIT=\(hlit), HDIST=\(hdist))."
            )
        }

        var codeLenLengths = [Int](repeating: 0, count: 19)
        for i in 0..<hclen {
            codeLenLengths[codeLengthOrder[i]] = try reader.readBits(3)
        }

        let codeLenTree = try HuffmanTree(codeLengths: codeLenLengths)

        let totalCodes = hlit + hdist
        var allLengths = [Int](repeating: 0, count: totalCodes)
        var index = 0
        while index < totalCodes {
            let sym = try codeLenTree.decode(from: &reader)
            if sym < 16 {
                allLengths[index] = sym
                index += 1
            } else if sym == 16 {
                guard index > 0 else {
                    throw OpenGoldenError.decompressionError(
                        "Invalid dynamic Huffman repeat code 16 with no previous length."
                    )
                }
                let repeatCount = try reader.readBits(2) + 3
                let prev = allLengths[index - 1]
                guard index + repeatCount <= totalCodes else {
                    throw OpenGoldenError.decompressionError(
                        "Dynamic Huffman code length repeat exceeds HLIT + HDIST."
                    )
                }
                for _ in 0..<repeatCount {
                    allLengths[index] = prev
                    index += 1
                }
            } else if sym == 17 {
                let repeatCount = try reader.readBits(3) + 3
                guard index + repeatCount <= totalCodes else {
                    throw OpenGoldenError.decompressionError(
                        "Dynamic Huffman zero-repeat (17) exceeds HLIT + HDIST."
                    )
                }
                index += repeatCount
            } else if sym == 18 {
                let repeatCount = try reader.readBits(7) + 11
                guard index + repeatCount <= totalCodes else {
                    throw OpenGoldenError.decompressionError(
                        "Dynamic Huffman zero-repeat (18) exceeds HLIT + HDIST."
                    )
                }
                index += repeatCount
            } else {
                throw OpenGoldenError.decompressionError(
                    "Invalid code-length alphabet symbol \(sym)."
                )
            }
        }

        let litLenLengths = Array(allLengths[0..<hlit])
        let distLengths = Array(allLengths[hlit..<totalCodes])

        if litLenLengths[256] == 0 {
            throw OpenGoldenError.decompressionError(
                "Dynamic Huffman literal/length tree is missing end-of-block symbol 256."
            )
        }

        let litLenTree = try HuffmanTree(codeLengths: litLenLengths)
        let distTree = try HuffmanTree(codeLengths: distLengths)
        return (litLenTree, distTree)
    }

    private static func decodeCompressedBlock(
        reader: inout BitReader,
        litLenTree: HuffmanTree,
        distTree: HuffmanTree,
        output: inout [UInt8],
        maxDecompressedBytes: Int
    ) throws {
        while true {
            let sym = try litLenTree.decode(from: &reader)
            if sym < 256 {
                if output.count >= maxDecompressedBytes {
                    throw OpenGoldenError.decompressionError(
                        "Decompressed \"opengolden\" payload exceeds limit of \(maxDecompressedBytes) bytes."
                    )
                }
                output.append(UInt8(sym))
            } else if sym == 256 {
                return
            } else if sym <= 285 {
                let lenIdx = sym - 257
                let extraLen = try reader.readBits(lengthExtraBits[lenIdx])
                let matchLength = lengthBase[lenIdx] + extraLen

                let distSym = try distTree.decode(from: &reader)
                guard distSym < 30 else {
                    throw OpenGoldenError.decompressionError(
                        "Invalid DEFLATE distance symbol \(distSym)."
                    )
                }
                let extraDist = try reader.readBits(distanceExtraBits[distSym])
                let distance = distanceBase[distSym] + extraDist

                guard distance >= 1 && distance <= output.count else {
                    throw OpenGoldenError.decompressionError(
                        "Invalid DEFLATE back-reference distance \(distance) at output size \(output.count)."
                    )
                }
                if matchLength > maxDecompressedBytes - output.count {
                    throw OpenGoldenError.decompressionError(
                        "Decompressed \"opengolden\" payload exceeds limit of \(maxDecompressedBytes) bytes."
                    )
                }

                output.reserveCapacity(output.count + matchLength)
                var src = output.count - distance
                for _ in 0..<matchLength {
                    output.append(output[src])
                    src += 1
                }
            } else {
                throw OpenGoldenError.decompressionError(
                    "Invalid DEFLATE literal/length symbol \(sym)."
                )
            }
        }
    }

    // MARK: - Compression (RFC 1950 + RFC 1951 LZ77 + Fixed Huffman / Stored Fallback)

    /// Compresses `input` into a valid RFC 1950 zlib stream (with Adler-32 trailer).
    internal static func compress(_ input: [UInt8]) -> [UInt8] {
        let fixedDeflate = deflateFixedHuffman(input)
        let storedSize = storedDeflateByteLength(for: input.count)
        let deflatePayload: [UInt8] = fixedDeflate.count <= storedSize
            ? fixedDeflate
            : deflateStored(input)

        var out: [UInt8] = []
        out.reserveCapacity(2 + deflatePayload.count + 4)
        // Zlib header: CMF=0x78 (DEFLATE, 32 KiB window), FLG=0x9C (default level, valid check).
        out.append(0x78)
        out.append(0x9C)
        out.append(contentsOf: deflatePayload)

        let checksum = adler32(input)
        out.append(UInt8((checksum >> 24) & 0xFF))
        out.append(UInt8((checksum >> 16) & 0xFF))
        out.append(UInt8((checksum >> 8) & 0xFF))
        out.append(UInt8(checksum & 0xFF))
        return out
    }

    private static func storedDeflateByteLength(for count: Int) -> Int {
        if count == 0 {
            return 5
        }
        let blockCount = (count + 65534) / 65535
        return count + blockCount * 5
    }

    private static func deflateStored(_ input: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(storedDeflateByteLength(for: input.count))

        if input.isEmpty {
            out.append(0x01) // BFINAL=1, BTYPE=00
            out.append(0x00)
            out.append(0x00)
            out.append(0xFF)
            out.append(0xFF)
            return out
        }

        var offset = 0
        while offset < input.count {
            let chunkLen = min(65535, input.count - offset)
            let isFinal = (offset + chunkLen) == input.count
            out.append(isFinal ? 0x01 : 0x00) // BFINAL, BTYPE=00
            let len = UInt16(chunkLen)
            let nlen = ~len
            out.append(UInt8(len & 0xFF))
            out.append(UInt8((len >> 8) & 0xFF))
            out.append(UInt8(nlen & 0xFF))
            out.append(UInt8((nlen >> 8) & 0xFF))
            out.append(contentsOf: input[offset..<(offset + chunkLen)])
            offset += chunkLen
        }
        return out
    }

    private static func deflateFixedHuffman(_ input: [UInt8]) -> [UInt8] {
        var writer = BitWriter(capacity: max(16, input.count))
        // BFINAL = 1, BTYPE = 01 (fixed Huffman)
        writer.writeBits(1, count: 1)
        writer.writeBits(1, count: 2)

        let count = input.count
        if count > 0 {
            let hashBits = 15
            let hashSize = 1 << hashBits
            let hashMask = hashSize - 1
            let windowSize = 32768
            let windowMask = windowSize - 1
            let maxChainSteps = 32

            var head = [Int](repeating: -1, count: hashSize)
            var prev = [Int](repeating: -1, count: windowSize)

            @inline(__always)
            func hash3(_ pos: Int) -> Int {
                let b0 = Int(input[pos])
                let b1 = Int(input[pos + 1])
                let b2 = Int(input[pos + 2])
                return ((b0 << 10) ^ (b1 << 5) ^ b2) & hashMask
            }

            @inline(__always)
            func insertHash(_ pos: Int) -> Int {
                let h = hash3(pos)
                let previous = head[h]
                prev[pos & windowMask] = previous
                head[h] = pos
                return previous
            }

            var pos = 0
            while pos < count {
                var bestLength = 0
                var bestDistance = 0

                if pos + 2 < count {
                    var candidate = insertHash(pos)
                    let maxMatch = min(258, count - pos)
                    var steps = 0

                    while candidate >= 0 && steps < maxChainSteps {
                        let dist = pos - candidate
                        if dist <= 0 || dist > windowSize {
                            break
                        }
                        if input[candidate] == input[pos]
                            && input[candidate + 1] == input[pos + 1]
                            && input[candidate + 2] == input[pos + 2]
                        {
                            var matchLen = 3
                            while matchLen < maxMatch
                                && input[candidate + matchLen] == input[pos + matchLen]
                            {
                                matchLen += 1
                            }
                            if matchLen > bestLength {
                                bestLength = matchLen
                                bestDistance = dist
                                if matchLen == maxMatch {
                                    break
                                }
                            }
                        }
                        let nextCandidate = prev[candidate & windowMask]
                        if nextCandidate >= candidate {
                            break
                        }
                        candidate = nextCandidate
                        steps += 1
                    }
                }

                if bestLength >= 3 {
                    writeFixedLength(bestLength, to: &writer)
                    writeFixedDistance(bestDistance, to: &writer)
                    let end = pos + bestLength
                    var p = pos + 1
                    while p < end && p + 2 < count {
                        _ = insertHash(p)
                        p += 1
                    }
                    pos = end
                } else {
                    writeFixedLiteral(Int(input[pos]), to: &writer)
                    pos += 1
                }
            }
        }

        // End of block (symbol 256 -> 7-bit code 0000000).
        writer.writeHuffmanCode(0, length: 7)
        return writer.finish()
    }

    @inline(__always)
    private static func writeFixedLiteral(_ symbol: Int, to writer: inout BitWriter) {
        if symbol <= 143 {
            writer.writeHuffmanCode(0x30 + symbol, length: 8)
        } else if symbol <= 255 {
            writer.writeHuffmanCode(0x190 + (symbol - 144), length: 9)
        } else if symbol <= 279 {
            writer.writeHuffmanCode(symbol - 256, length: 7)
        } else {
            writer.writeHuffmanCode(0xC0 + (symbol - 280), length: 8)
        }
    }

    private static func writeFixedLength(_ length: Int, to writer: inout BitWriter) {
        // Find matching RFC 1951 length code index (0...28 -> symbols 257...285).
        var idx = 28
        if length < 258 {
            for i in 0..<28 {
                let nextBase = lengthBase[i + 1]
                if length < nextBase {
                    idx = i
                    break
                }
            }
        }
        writeFixedLiteral(257 + idx, to: &writer)
        let extra = lengthExtraBits[idx]
        if extra > 0 {
            writer.writeBits(length - lengthBase[idx], count: extra)
        }
    }

    private static func writeFixedDistance(_ distance: Int, to writer: inout BitWriter) {
        var idx = 29
        for i in 0..<29 {
            if distance < distanceBase[i + 1] {
                idx = i
                break
            }
        }
        // Fixed distance codes are 5-bit MSB-first codes 0...29.
        writer.writeHuffmanCode(idx, length: 5)
        let extra = distanceExtraBits[idx]
        if extra > 0 {
            writer.writeBits(distance - distanceBase[idx], count: extra)
        }
    }

    // MARK: - Canonical Huffman Tree

    private struct HuffmanTree: Sendable {
        let counts: [Int]       // indexed by code length 0...15
        let firstCode: [Int]    // indexed by code length 0...15
        let firstSymbol: [Int]  // indexed by code length 0...15
        let symbols: [Int]
        let maxLength: Int

        init(codeLengths: [Int]) throws {
            var counts = [Int](repeating: 0, count: 16)
            var maxLen = 0
            for len in codeLengths {
                guard len >= 0 && len <= 15 else {
                    throw OpenGoldenError.decompressionError(
                        "Invalid Huffman code length \(len)."
                    )
                }
                if len > 0 {
                    counts[len] += 1
                    if len > maxLen { maxLen = len }
                }
            }

            // Check for oversubscribed tree.
            if maxLen > 0 {
                var left = 1
                for len in 1...maxLen {
                    left <<= 1
                    left -= counts[len]
                    if left < 0 {
                        throw OpenGoldenError.decompressionError(
                            "Oversubscribed Huffman tree in DEFLATE stream."
                        )
                    }
                }
            }

            var firstCode = [Int](repeating: 0, count: 16)
            var firstSymbol = [Int](repeating: 0, count: 16)
            var code = 0
            var symbolOffset = 0
            for len in 1...15 {
                code <<= 1
                firstCode[len] = code
                firstSymbol[len] = symbolOffset
                code += counts[len]
                symbolOffset += counts[len]
            }

            var symbols = [Int](repeating: 0, count: symbolOffset)
            var nextOffsets = firstSymbol
            for (sym, len) in codeLengths.enumerated() where len > 0 {
                symbols[nextOffsets[len]] = sym
                nextOffsets[len] += 1
            }

            self.counts = counts
            self.firstCode = firstCode
            self.firstSymbol = firstSymbol
            self.symbols = symbols
            self.maxLength = maxLen
        }

        @inline(__always)
        func decode(from reader: inout BitReader) throws -> Int {
            guard maxLength > 0 else {
                throw OpenGoldenError.decompressionError(
                    "Attempted to decode symbol from an empty Huffman tree."
                )
            }
            var code = 0
            for len in 1...maxLength {
                code = (code << 1) | (try reader.readBit())
                let count = counts[len]
                if count > 0 {
                    let diff = code - firstCode[len]
                    if diff >= 0 && diff < count {
                        return symbols[firstSymbol[len] + diff]
                    }
                }
            }
            throw OpenGoldenError.decompressionError(
                "Invalid Huffman code in DEFLATE stream."
            )
        }
    }

    // MARK: - BitReader & BitWriter

    private struct BitReader {
        private let bytes: [UInt8]
        private var byteOffset: Int
        private let endOffset: Int
        private var bitBuffer: UInt32 = 0
        private var bitCount: Int = 0

        init(bytes: [UInt8], startOffset: Int, endOffset: Int) {
            self.bytes = bytes
            self.byteOffset = startOffset
            self.endOffset = endOffset
        }

        var remainingBytes: Int {
            (endOffset - byteOffset) + (bitCount / 8)
        }

        @inline(__always)
        mutating func readBit() throws -> Int {
            if bitCount == 0 {
                guard byteOffset < endOffset else {
                    throw OpenGoldenError.decompressionError(
                        "Unexpected end of DEFLATE bitstream."
                    )
                }
                bitBuffer = UInt32(bytes[byteOffset])
                byteOffset += 1
                bitCount = 8
            }
            let bit = Int(bitBuffer & 1)
            bitBuffer >>= 1
            bitCount -= 1
            return bit
        }

        @inline(__always)
        mutating func readBits(_ count: Int) throws -> Int {
            if count == 0 { return 0 }
            while bitCount < count {
                guard byteOffset < endOffset else {
                    throw OpenGoldenError.decompressionError(
                        "Unexpected end of DEFLATE bitstream."
                    )
                }
                bitBuffer |= UInt32(bytes[byteOffset]) << bitCount
                byteOffset += 1
                bitCount += 8
            }
            let mask = (UInt32(1) << count) - 1
            let value = Int(bitBuffer & mask)
            bitBuffer >>= count
            bitCount -= count
            return value
        }

        mutating func alignToByte() {
            let discard = bitCount & 7
            bitBuffer >>= discard
            bitCount -= discard
        }

        mutating func readAlignedByte() throws -> UInt8 {
            if bitCount >= 8 {
                let value = UInt8(bitBuffer & 0xFF)
                bitBuffer >>= 8
                bitCount -= 8
                return value
            }
            guard byteOffset < endOffset else {
                throw OpenGoldenError.decompressionError(
                    "Unexpected end of stored DEFLATE block."
                )
            }
            let value = bytes[byteOffset]
            byteOffset += 1
            return value
        }

        mutating func readAlignedBytes(count: Int, into output: inout [UInt8]) throws {
            var remaining = count
            while remaining > 0 && bitCount >= 8 {
                output.append(UInt8(bitBuffer & 0xFF))
                bitBuffer >>= 8
                bitCount -= 8
                remaining -= 1
            }
            guard byteOffset + remaining <= endOffset else {
                throw OpenGoldenError.decompressionError(
                    "Truncated stored DEFLATE block payload."
                )
            }
            if remaining > 0 {
                output.append(contentsOf: bytes[byteOffset..<(byteOffset + remaining)])
                byteOffset += remaining
            }
        }
    }

    private struct BitWriter {
        private var bytes: [UInt8] = []
        private var bitBuffer: UInt32 = 0
        private var bitCount: Int = 0

        init(capacity: Int) {
            bytes.reserveCapacity(capacity)
        }

        @inline(__always)
        mutating func writeBits(_ value: Int, count: Int) {
            if count == 0 { return }
            bitBuffer |= UInt32(value) << bitCount
            bitCount += count
            while bitCount >= 8 {
                bytes.append(UInt8(bitBuffer & 0xFF))
                bitBuffer >>= 8
                bitCount -= 8
            }
        }

        /// Writes an MSB-first canonical Huffman code into the LSB-first DEFLATE bitstream.
        @inline(__always)
        mutating func writeHuffmanCode(_ code: Int, length: Int) {
            var reversed = 0
            var c = code
            for _ in 0..<length {
                reversed = (reversed << 1) | (c & 1)
                c >>= 1
            }
            writeBits(reversed, count: length)
        }

        mutating func finish() -> [UInt8] {
            if bitCount > 0 {
                bytes.append(UInt8(bitBuffer & 0xFF))
                bitBuffer = 0
                bitCount = 0
            }
            return bytes
        }
    }
}
