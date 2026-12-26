import Foundation

/// Default maximum decompressed payload size (64 MiB) for zlib `iTXt` chunks.
public let defaultMaxDecompressedBytes = 64 * 1024 * 1024

/// Exact PNG `iTXt` keyword defined by the OpenGolden specification.
public let openGoldenChunkKeyword = "opengolden"

/// Lossless PNG wire-format scanner, reader, writer, and stripper for `"opengolden"` `iTXt` chunks.
internal enum PNGCodec {
    private static let pngSignature: [UInt8] = [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ]
    private static let typeIHDR: [UInt8] = [0x49, 0x48, 0x44, 0x52] // IHDR
    private static let typeITXt: [UInt8] = [0x69, 0x54, 0x58, 0x74] // iTXt
    private static let typeIEND: [UInt8] = [0x49, 0x45, 0x4E, 0x44] // IEND
    private static let keywordBytes: [UInt8] = [
        0x6F, 0x70, 0x65, 0x6E, 0x67, 0x6F, 0x6C, 0x64, 0x65, 0x6E, // opengolden
    ]
    private static let maxChunkLength: UInt32 = 0x7FFF_FFFF

    private struct ChunkSpan {
        let rawStart: Int
        let rawEnd: Int
        let dataStart: Int
        let dataLength: Int
        let storedCRC: UInt32
        let isOpenGolden: Bool
        let isIEND: Bool
    }

    private struct ScannedPNG {
        let canvasSize: PixelSize
        let chunks: [ChunkSpan]
        let openGoldenChunks: [ChunkSpan]
    }

    // MARK: - Container Scanner

    private static func scanPNG(_ data: Data) throws -> ScannedPNG {
        let count = data.count
        return try data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            guard count >= pngSignature.count, bytesEqual(bytes, count: count, at: 0, expected: pngSignature) else {
                throw OpenGoldenError.invalidPng(
                    "Input does not begin with the 8-byte PNG signature."
                )
            }

            var chunks: [ChunkSpan] = []
            var openGoldenChunks: [ChunkSpan] = []
            var canvasSize: PixelSize?
            var seenIEND = false
            var offset = pngSignature.count

            while offset < count {
                guard count - offset >= 12 else {
                    throw OpenGoldenError.invalidPng(
                        "Truncated PNG chunk header before IEND."
                    )
                }

                let lengthU32 = readUInt32BE(bytes, at: offset)
                if lengthU32 > maxChunkLength {
                    throw OpenGoldenError.invalidPng(
                        "PNG chunk length \(lengthU32) exceeds maximum allowed size (0x7FFFFFFF)."
                    )
                }
                let length = Int(lengthU32)
                if length > count - offset - 12 {
                    throw OpenGoldenError.invalidPng(
                        "Truncated PNG chunk at offset \(offset) (declared \(length) bytes)."
                    )
                }

                let typeOffset = offset + 4
                let dataStart = offset + 8
                let crcOffset = dataStart + length
                let rawEnd = crcOffset + 4
                let storedCRC = readUInt32BE(bytes, at: crcOffset)

                if chunks.isEmpty {
                    guard bytesEqual(bytes, count: count, at: typeOffset, expected: typeIHDR),
                          length == 13
                    else {
                        throw OpenGoldenError.invalidPng(
                            "First PNG chunk must be IHDR with length 13."
                        )
                    }
                    let widthU32 = readUInt32BE(bytes, at: dataStart)
                    let heightU32 = readUInt32BE(bytes, at: dataStart + 4)
                    guard widthU32 >= 1, heightU32 >= 1,
                          let width = Int(exactly: widthU32),
                          let height = Int(exactly: heightU32)
                    else {
                        throw OpenGoldenError.invalidPng(
                            "Invalid PNG IHDR dimensions: \(widthU32)x\(heightU32) (both must be >= 1)."
                        )
                    }
                    canvasSize = PixelSize(width: width, height: height)
                }

                let isIEND = bytesEqual(bytes, count: count, at: typeOffset, expected: typeIEND)
                if isIEND && length != 0 {
                    throw OpenGoldenError.invalidPng(
                        "IEND chunk must have length 0, found \(length)."
                    )
                }

                let isOpenGolden = bytesEqual(bytes, count: count, at: typeOffset, expected: typeITXt)
                    && hasOpenGoldenKeyword(bytes, dataStart: dataStart, dataLength: length)

                let span = ChunkSpan(
                    rawStart: offset,
                    rawEnd: rawEnd,
                    dataStart: dataStart,
                    dataLength: length,
                    storedCRC: storedCRC,
                    isOpenGolden: isOpenGolden,
                    isIEND: isIEND
                )
                chunks.append(span)
                if isOpenGolden {
                    openGoldenChunks.append(span)
                }

                offset = rawEnd
                if isIEND {
                    seenIEND = true
                    break
                }
            }

            guard let resolvedCanvasSize = canvasSize, seenIEND else {
                throw OpenGoldenError.invalidPng(
                    "PNG stream is missing required IHDR or terminating IEND chunk."
                )
            }

            return ScannedPNG(
                canvasSize: resolvedCanvasSize,
                chunks: chunks,
                openGoldenChunks: openGoldenChunks
            )
        }
    }

    // MARK: - Public Operations

    internal static func hasMetadata(_ pngData: Data) throws -> Bool {
        let scanned = try scanPNG(pngData)
        if scanned.openGoldenChunks.count > 1 {
            throw OpenGoldenError.duplicateMetadata(
                "PNG contains \(scanned.openGoldenChunks.count) \"opengolden\" iTXt chunks; at most one is allowed."
            )
        }
        return !scanned.openGoldenChunks.isEmpty
    }

    internal static func read(
        _ pngData: Data,
        maxDecompressedBytes: Int = defaultMaxDecompressedBytes
    ) throws -> OpenGoldenDocument? {
        guard maxDecompressedBytes >= 1 else {
            throw OpenGoldenError.decompressionError("maxDecompressedBytes must be >= 1.")
        }

        let scanned = try scanPNG(pngData)
        if scanned.openGoldenChunks.isEmpty {
            return nil
        }
        if scanned.openGoldenChunks.count > 1 {
            throw OpenGoldenError.duplicateMetadata(
                "PNG contains \(scanned.openGoldenChunks.count) \"opengolden\" iTXt chunks; at most one is allowed."
            )
        }

        let chunk = scanned.openGoldenChunks[0]
        let computedCRC = CRC32.compute(
            pngData,
            start: chunk.rawStart + 4,
            end: chunk.dataStart + chunk.dataLength
        )
        if computedCRC != chunk.storedCRC {
            let expectedHex = hex8(computedCRC)
            let foundHex = hex8(chunk.storedCRC)
            throw OpenGoldenError.invalidCrc(
                "CRC-32 mismatch on \"opengolden\" iTXt chunk: expected 0x\(expectedHex), found 0x\(foundHex)."
            )
        }

        let chunkData = extractBytes(pngData, start: chunk.dataStart, length: chunk.dataLength)
        let rawPayload = try decodeITXtPayload(
            chunkData,
            maxDecompressedBytes: maxDecompressedBytes
        )

        let decodedJSON = try JSONValue.parse(rawPayload)
        guard case .object(let dict) = decodedJSON else {
            throw OpenGoldenError.invalidJson("OpenGolden JSON root value must be an object.")
        }

        return try Validator.parseAndValidateDocument(dict, canvasSize: scanned.canvasSize)
    }

    internal static func write(
        _ pngData: Data,
        document: OpenGoldenDocument,
        compress: Bool = false
    ) throws -> Data {
        let scanned = try scanPNG(pngData)
        try Validator.validateDocument(document, canvasSize: scanned.canvasSize)

        let encodedChunk = try encodeOpenGoldenChunk(document, compress: compress)

        var output = Data()
        output.reserveCapacity(pngData.count + encodedChunk.count)
        output.append(contentsOf: pngSignature)

        let baseIndex = pngData.startIndex
        for chunk in scanned.chunks {
            if chunk.isOpenGolden {
                continue
            }
            if chunk.isIEND {
                output.append(contentsOf: encodedChunk)
            }
            output.append(pngData[(baseIndex + chunk.rawStart)..<(baseIndex + chunk.rawEnd)])
        }

        return output
    }

    internal static func strip(_ pngData: Data) throws -> Data {
        let scanned = try scanPNG(pngData)

        var output = Data()
        output.reserveCapacity(pngData.count)
        output.append(contentsOf: pngSignature)

        let baseIndex = pngData.startIndex
        for chunk in scanned.chunks {
            if chunk.isOpenGolden {
                continue
            }
            output.append(pngData[(baseIndex + chunk.rawStart)..<(baseIndex + chunk.rawEnd)])
        }

        return output
    }

    // MARK: - iTXt Encoding & Decoding

    private static func decodeITXtPayload(
        _ chunkData: [UInt8],
        maxDecompressedBytes: Int
    ) throws -> [UInt8] {
        // Keyword ("opengolden") is already verified at [0..<10), null at index 10.
        let nul1 = 10
        guard nul1 + 3 <= chunkData.count else {
            throw OpenGoldenError.malformedChunk(
                "Truncated \"opengolden\" iTXt header before compression fields."
            )
        }

        let compressionFlag = chunkData[nul1 + 1]
        let compressionMethod = chunkData[nul1 + 2]
        if compressionFlag != 0 && compressionFlag != 1 {
            throw OpenGoldenError.malformedChunk(
                "Invalid iTXt compressionFlag \(compressionFlag) (expected 0 or 1)."
            )
        }
        if compressionMethod != 0 {
            throw OpenGoldenError.malformedChunk(
                "Invalid iTXt compressionMethod \(compressionMethod) (expected 0)."
            )
        }

        guard let nul2 = indexOfZero(in: chunkData, startingAt: nul1 + 3) else {
            throw OpenGoldenError.malformedChunk(
                "Truncated \"opengolden\" iTXt header: missing languageTag terminator."
            )
        }
        guard let nul3 = indexOfZero(in: chunkData, startingAt: nul2 + 1) else {
            throw OpenGoldenError.malformedChunk(
                "Truncated \"opengolden\" iTXt header: missing translatedKeyword terminator."
            )
        }

        let payload = Array(chunkData[(nul3 + 1)...])
        if compressionFlag == 0 {
            return payload
        }

        return try Zlib.decompress(payload, maxDecompressedBytes: maxDecompressedBytes)
    }

    private static func encodeOpenGoldenChunk(
        _ document: OpenGoldenDocument,
        compress: Bool
    ) throws -> [UInt8] {
        let jsonBytes = try JSONValue.serialize(document.toJSONValue())
        let payload = compress ? Zlib.compress(jsonBytes) : jsonBytes

        var body: [UInt8] = []
        body.reserveCapacity(keywordBytes.count + 5 + payload.count)
        body.append(contentsOf: keywordBytes)
        body.append(0x00) // keyword null separator
        body.append(compress ? 0x01 : 0x00) // compressionFlag
        body.append(0x00) // compressionMethod (0 = zlib/DEFLATE)
        body.append(0x00) // empty languageTag terminator
        body.append(0x00) // empty translatedKeyword terminator
        body.append(contentsOf: payload)

        if UInt64(body.count) > UInt64(maxChunkLength) {
            throw OpenGoldenError.validationError(
                "Encoded \"opengolden\" chunk (\(body.count) bytes) exceeds PNG chunk limit."
            )
        }

        let crc = CRC32.computeChunk(type: typeITXt, body: body)
        var chunk: [UInt8] = []
        chunk.reserveCapacity(12 + body.count)
        appendUInt32BE(UInt32(body.count), to: &chunk)
        chunk.append(contentsOf: typeITXt)
        chunk.append(contentsOf: body)
        appendUInt32BE(crc, to: &chunk)
        return chunk
    }

    // MARK: - Low-Level Byte Helpers

    @inline(__always)
    private static func readUInt32BE(_ bytes: UnsafeBufferPointer<UInt8>, at offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    @inline(__always)
    private static func appendUInt32BE(_ value: UInt32, to out: inout [UInt8]) {
        out.append(UInt8((value >> 24) & 0xFF))
        out.append(UInt8((value >> 16) & 0xFF))
        out.append(UInt8((value >> 8) & 0xFF))
        out.append(UInt8(value & 0xFF))
    }

    private static func bytesEqual(
        _ bytes: UnsafeBufferPointer<UInt8>,
        count: Int,
        at offset: Int,
        expected: [UInt8]
    ) -> Bool {
        guard offset + expected.count <= count else { return false }
        for i in 0..<expected.count {
            if bytes[offset + i] != expected[i] {
                return false
            }
        }
        return true
    }

    private static func hasOpenGoldenKeyword(
        _ bytes: UnsafeBufferPointer<UInt8>,
        dataStart: Int,
        dataLength: Int
    ) -> Bool {
        guard dataLength >= keywordBytes.count + 1 else { return false }
        for i in 0..<keywordBytes.count {
            if bytes[dataStart + i] != keywordBytes[i] {
                return false
            }
        }
        return bytes[dataStart + keywordBytes.count] == 0x00
    }

    private static func indexOfZero(in bytes: [UInt8], startingAt start: Int) -> Int? {
        var i = start
        while i < bytes.count {
            if bytes[i] == 0x00 {
                return i
            }
            i += 1
        }
        return nil
    }

    private static func extractBytes(_ data: Data, start: Int, length: Int) -> [UInt8] {
        data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            return Array(bytes[start..<(start + length)])
        }
    }

    private static func hex8(_ value: UInt32) -> String {
        let raw = String(value, radix: 16, uppercase: false)
        if raw.count >= 8 { return raw }
        return String(repeating: "0", count: 8 - raw.count) + raw
    }
}
