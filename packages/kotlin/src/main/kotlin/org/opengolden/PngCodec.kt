package org.opengolden

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.nio.charset.StandardCharsets
import java.util.zip.CRC32
import java.util.zip.DataFormatException
import java.util.zip.Deflater
import java.util.zip.Inflater

/** Default maximum decompressed payload size (64 MiB) for zlib `iTXt` chunks. */
const val DEFAULT_MAX_DECOMPRESSED_BYTES: Int = 64 * 1024 * 1024

/** Exact PNG `iTXt` keyword defined by the OpenGolden specification. */
const val OPEN_GOLDEN_CHUNK_KEYWORD: String = "opengolden"

private val PNG_SIGNATURE = byteArrayOf(
    0x89.toByte(),
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
)

private val TYPE_IHDR = byteArrayOf(0x49, 0x48, 0x44, 0x52) // IHDR
private val TYPE_ITXT = byteArrayOf(0x69, 0x54, 0x58, 0x74) // iTXt
private val TYPE_IEND = byteArrayOf(0x49, 0x45, 0x4E, 0x44) // IEND
private val KEYWORD_BYTES = byteArrayOf(
    0x6F, 0x70, 0x65, 0x6E, 0x67, 0x6F, 0x6C, 0x64, 0x65, 0x6E, // opengolden
)

private const val MAX_CHUNK_LENGTH: Long = 0x7FFFFFFFL
private const val DECOMPRESS_BUFFER_BYTES: Int = 4096

private class ChunkSpan(
    val rawStart: Int,
    val rawEnd: Int,
    val dataStart: Int,
    val dataLength: Int,
    val storedCrc: Long,
    val isOpenGolden: Boolean,
    val isIend: Boolean,
)

private class ScannedPng(
    val canvasSize: PixelSize,
    val chunks: List<ChunkSpan>,
    val openGoldenChunks: List<ChunkSpan>,
)

private fun scanPng(bytes: ByteArray): ScannedPng {
    if (bytes.size < PNG_SIGNATURE.size || !bytesEqualAt(bytes, 0, PNG_SIGNATURE)) {
        throw InvalidPngException(
            "Input does not begin with the 8-byte PNG signature.",
        )
    }

    val chunks = ArrayList<ChunkSpan>()
    val openGoldenChunks = ArrayList<ChunkSpan>()
    var canvasSize: PixelSize? = null
    var seenIend = false
    var offset = PNG_SIGNATURE.size

    while (offset < bytes.size) {
        if (bytes.size - offset < 12) {
            throw InvalidPngException(
                "Truncated PNG chunk header before IEND.",
            )
        }

        val lengthLong = readUint32BigEndian(bytes, offset)
        if (lengthLong > MAX_CHUNK_LENGTH) {
            throw InvalidPngException(
                "PNG chunk length $lengthLong exceeds maximum allowed size (0x7FFFFFFF).",
            )
        }
        val length = lengthLong.toInt()
        if (length > bytes.size - offset - 12) {
            throw InvalidPngException(
                "Truncated PNG chunk at offset $offset (declared $length bytes).",
            )
        }

        val typeOffset = offset + 4
        val dataStart = offset + 8
        val crcOffset = dataStart + length
        val rawEnd = crcOffset + 4
        val storedCrc = readUint32BigEndian(bytes, crcOffset)

        if (chunks.isEmpty()) {
            if (!bytesEqualAt(bytes, typeOffset, TYPE_IHDR) || length != 13) {
                throw InvalidPngException(
                    "First PNG chunk must be IHDR with length 13.",
                )
            }
            val widthLong = readUint32BigEndian(bytes, dataStart)
            val heightLong = readUint32BigEndian(bytes, dataStart + 4)
            if (widthLong < 1L || heightLong < 1L ||
                widthLong > MAX_CHUNK_LENGTH || heightLong > MAX_CHUNK_LENGTH
            ) {
                throw InvalidPngException(
                    "Invalid PNG IHDR dimensions: ${widthLong}x$heightLong (both must be in 1..0x7FFFFFFF).",
                )
            }
            canvasSize = PixelSize(width = widthLong.toInt(), height = heightLong.toInt())
        }

        val isIend = bytesEqualAt(bytes, typeOffset, TYPE_IEND)
        if (isIend && length != 0) {
            throw InvalidPngException(
                "IEND chunk must have length 0, found $length.",
            )
        }

        val isOpenGolden = bytesEqualAt(bytes, typeOffset, TYPE_ITXT) &&
            hasOpenGoldenKeyword(bytes, dataStart, length)

        val span = ChunkSpan(
            rawStart = offset,
            rawEnd = rawEnd,
            dataStart = dataStart,
            dataLength = length,
            storedCrc = storedCrc,
            isOpenGolden = isOpenGolden,
            isIend = isIend,
        )
        chunks.add(span)
        if (isOpenGolden) {
            openGoldenChunks.add(span)
        }

        offset = rawEnd
        if (isIend) {
            seenIend = true
            break
        }
    }

    if (canvasSize == null || !seenIend) {
        throw InvalidPngException(
            "PNG stream is missing required IHDR or terminating IEND chunk.",
        )
    }

    return ScannedPng(
        canvasSize = canvasSize,
        chunks = chunks,
        openGoldenChunks = openGoldenChunks,
    )
}

private fun readUint32BigEndian(bytes: ByteArray, offset: Int): Long =
    ((bytes[offset].toLong() and 0xFFL) shl 24) or
        ((bytes[offset + 1].toLong() and 0xFFL) shl 16) or
        ((bytes[offset + 2].toLong() and 0xFFL) shl 8) or
        (bytes[offset + 3].toLong() and 0xFFL)

private fun writeUint32BigEndian(target: ByteArray, offset: Int, value: Long) {
    target[offset] = ((value ushr 24) and 0xFFL).toByte()
    target[offset + 1] = ((value ushr 16) and 0xFFL).toByte()
    target[offset + 2] = ((value ushr 8) and 0xFFL).toByte()
    target[offset + 3] = (value and 0xFFL).toByte()
}

private fun bytesEqualAt(bytes: ByteArray, offset: Int, expected: ByteArray): Boolean {
    if (offset + expected.size > bytes.size) return false
    for (i in expected.indices) {
        if (bytes[offset + i] != expected[i]) return false
    }
    return true
}

private fun hasOpenGoldenKeyword(bytes: ByteArray, dataStart: Int, dataLength: Int): Boolean {
    // Keyword "opengolden" followed immediately by a 0x00 separator.
    if (dataLength < KEYWORD_BYTES.size + 1) return false
    for (i in KEYWORD_BYTES.indices) {
        if (bytes[dataStart + i] != KEYWORD_BYTES[i]) return false
    }
    return bytes[dataStart + KEYWORD_BYTES.size] == 0.toByte()
}

private fun indexOfByte(bytes: ByteArray, target: Byte, start: Int, endExclusive: Int): Int {
    for (i in start until endExclusive) {
        if (bytes[i] == target) return i
    }
    return -1
}

/** Returns `true` if [pngBytes] is a valid PNG containing an `"opengolden"` chunk. */
internal fun hasOpenGoldenMetadata(pngBytes: ByteArray): Boolean {
    val scanned = scanPng(pngBytes)
    if (scanned.openGoldenChunks.size > 1) {
        throw DuplicateMetadataException(
            "PNG contains ${scanned.openGoldenChunks.size} \"opengolden\" iTXt chunks; at most one is allowed.",
        )
    }
    return scanned.openGoldenChunks.isNotEmpty()
}

/**
 * Reads and validates OpenGolden metadata from [pngBytes].
 *
 * Returns `null` when [pngBytes] is a valid PNG with no `"opengolden"` chunk.
 */
internal fun readOpenGoldenPng(
    pngBytes: ByteArray,
    maxDecompressedBytes: Int = DEFAULT_MAX_DECOMPRESSED_BYTES,
): OpenGoldenDocument? {
    require(maxDecompressedBytes >= 1) {
        "maxDecompressedBytes must be >= 1, got $maxDecompressedBytes."
    }

    val scanned = scanPng(pngBytes)
    if (scanned.openGoldenChunks.isEmpty()) {
        return null
    }
    if (scanned.openGoldenChunks.size > 1) {
        throw DuplicateMetadataException(
            "PNG contains ${scanned.openGoldenChunks.size} \"opengolden\" iTXt chunks; at most one is allowed.",
        )
    }

    val chunk = scanned.openGoldenChunks.single()
    val crc = CRC32()
    crc.update(pngBytes, chunk.rawStart + 4, 4 + chunk.dataLength)
    val computedCrc = crc.value
    if (computedCrc != chunk.storedCrc) {
        throw InvalidCrcException(
            "CRC-32 mismatch on \"opengolden\" iTXt chunk: " +
                "expected 0x${computedCrc.toString(16).padStart(8, '0')}, " +
                "found 0x${chunk.storedCrc.toString(16).padStart(8, '0')}.",
        )
    }

    val rawPayload = decodeItxtPayload(
        pngBytes = pngBytes,
        dataStart = chunk.dataStart,
        dataLength = chunk.dataLength,
        maxDecompressedBytes = maxDecompressedBytes,
    )

    if (rawPayload.size >= 3 &&
        (rawPayload[0].toInt() and 0xFF) == 0xEF &&
        (rawPayload[1].toInt() and 0xFF) == 0xBB &&
        (rawPayload[2].toInt() and 0xFF) == 0xBF
    ) {
        throw InvalidJsonException(
            "OpenGolden payload must not begin with a UTF-8 BOM.",
        )
    }

    val jsonText = try {
        StandardCharsets.UTF_8
            .newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
            .decode(ByteBuffer.wrap(rawPayload))
            .toString()
    } catch (e: CharacterCodingException) {
        throw InvalidJsonException("OpenGolden payload is not valid UTF-8: ${e.message}", e)
    }

    val decoded = JsonParser.parseObject(jsonText)
    return parseAndValidateDocument(decoded, canvasSize = scanned.canvasSize)
}

private fun decodeItxtPayload(
    pngBytes: ByteArray,
    dataStart: Int,
    dataLength: Int,
    maxDecompressedBytes: Int,
): ByteArray {
    val dataEnd = dataStart + dataLength
    // Keyword ("opengolden") is already verified at [dataStart..dataStart+10), NUL at dataStart+10.
    val nul1 = dataStart + KEYWORD_BYTES.size
    if (nul1 + 3 > dataEnd) {
        throw MalformedChunkException(
            "Truncated \"opengolden\" iTXt header before compression fields.",
        )
    }

    val compressionFlag = pngBytes[nul1 + 1].toInt() and 0xFF
    val compressionMethod = pngBytes[nul1 + 2].toInt() and 0xFF
    if (compressionFlag != 0 && compressionFlag != 1) {
        throw MalformedChunkException(
            "Invalid iTXt compressionFlag $compressionFlag (expected 0 or 1).",
        )
    }
    if (compressionMethod != 0) {
        throw MalformedChunkException(
            "Invalid iTXt compressionMethod $compressionMethod (expected 0).",
        )
    }

    val nul2 = indexOfByte(pngBytes, 0.toByte(), nul1 + 3, dataEnd)
    if (nul2 == -1) {
        throw MalformedChunkException(
            "Truncated \"opengolden\" iTXt header: missing languageTag terminator.",
        )
    }
    val nul3 = indexOfByte(pngBytes, 0.toByte(), nul2 + 1, dataEnd)
    if (nul3 == -1) {
        throw MalformedChunkException(
            "Truncated \"opengolden\" iTXt header: missing translatedKeyword terminator.",
        )
    }

    val payloadStart = nul3 + 1
    val payloadLength = dataEnd - payloadStart
    if (compressionFlag == 0) {
        return pngBytes.copyOfRange(payloadStart, dataEnd)
    }

    return decompressZlibBounded(
        input = pngBytes,
        offset = payloadStart,
        length = payloadLength,
        maxDecompressedBytes = maxDecompressedBytes,
    )
}

private fun decompressZlibBounded(
    input: ByteArray,
    offset: Int,
    length: Int,
    maxDecompressedBytes: Int,
): ByteArray {
    if (length == 0) {
        throw DecompressionException("Empty zlib stream in \"opengolden\" chunk.")
    }
    val inflater = Inflater()
    try {
        inflater.setInput(input, offset, length)
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(DECOMPRESS_BUFFER_BYTES)
        var totalBytes = 0L

        while (!inflater.finished()) {
            val count = try {
                inflater.inflate(buffer)
            } catch (e: DataFormatException) {
                throw DecompressionException(
                    "Failed to decompress zlib \"opengolden\" payload: ${e.message}",
                    e,
                )
            }

            if (count > 0) {
                totalBytes += count.toLong()
                if (totalBytes > maxDecompressedBytes.toLong()) {
                    throw DecompressionException(
                        "Decompressed \"opengolden\" payload exceeds limit of $maxDecompressedBytes bytes.",
                    )
                }
                out.write(buffer, 0, count)
            } else {
                if (inflater.finished()) {
                    break
                }
                if (inflater.needsDictionary()) {
                    throw DecompressionException(
                        "Zlib \"opengolden\" payload requires an unsupported preset dictionary.",
                    )
                }
                if (inflater.needsInput()) {
                    throw DecompressionException(
                        "Truncated or incomplete zlib stream in \"opengolden\" chunk.",
                    )
                }
                throw DecompressionException(
                    "Failed to make progress decompressing zlib \"opengolden\" payload.",
                )
            }
        }

        if (inflater.remaining != 0) {
            throw DecompressionException(
                "Unexpected trailing bytes (${inflater.remaining}) after zlib stream in \"opengolden\" chunk.",
            )
        }

        return out.toByteArray()
    } finally {
        inflater.end()
    }
}

private fun compressZlib(input: ByteArray): ByteArray {
    val deflater = Deflater()
    try {
        deflater.setInput(input)
        deflater.finish()
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(DECOMPRESS_BUFFER_BYTES)
        while (!deflater.finished()) {
            val count = deflater.deflate(buffer)
            if (count > 0) {
                out.write(buffer, 0, count)
            } else if (deflater.finished()) {
                break
            }
        }
        return out.toByteArray()
    } finally {
        deflater.end()
    }
}

/**
 * Validates [pngBytes] and [document] (including `IHDR` canvas bounds),
 * replaces any existing `"opengolden"` chunk(s), and inserts a single new
 * `"opengolden"` `iTXt` chunk immediately before `IEND`.
 */
internal fun writeOpenGoldenPng(
    pngBytes: ByteArray,
    document: OpenGoldenDocument,
    compress: Boolean = false,
): ByteArray {
    val scanned = scanPng(pngBytes)
    validateDocument(document, canvasSize = scanned.canvasSize)

    val encodedChunk = encodeOpenGoldenChunk(document, compress = compress)
    val out = ByteArrayOutputStream(pngBytes.size + encodedChunk.size)
    out.write(PNG_SIGNATURE)

    for (chunk in scanned.chunks) {
        if (chunk.isOpenGolden) {
            continue
        }
        if (chunk.isIend) {
            out.write(encodedChunk)
        }
        out.write(pngBytes, chunk.rawStart, chunk.rawEnd - chunk.rawStart)
    }

    return out.toByteArray()
}

/**
 * Validates PNG framing and removes all `"opengolden"` `iTXt` chunks while
 * preserving all other chunks byte-for-byte.
 */
internal fun stripOpenGoldenPng(pngBytes: ByteArray): ByteArray {
    val scanned = scanPng(pngBytes)
    val out = ByteArrayOutputStream(pngBytes.size)
    out.write(PNG_SIGNATURE)

    for (chunk in scanned.chunks) {
        if (chunk.isOpenGolden) {
            continue
        }
        out.write(pngBytes, chunk.rawStart, chunk.rawEnd - chunk.rawStart)
    }

    return out.toByteArray()
}

private fun encodeOpenGoldenChunk(
    document: OpenGoldenDocument,
    compress: Boolean,
): ByteArray {
    val jsonBytes = document.toJson().toJsonString().toByteArray(StandardCharsets.UTF_8)
    val payload = if (compress) compressZlib(jsonBytes) else jsonBytes

    // iTXt body: keyword + NUL + compressionFlag + compressionMethod + NUL (lang) + NUL (translated) + payload
    val headerLength = KEYWORD_BYTES.size + 5
    val bodyLengthLong = headerLength.toLong() + payload.size.toLong()
    if (bodyLengthLong > MAX_CHUNK_LENGTH) {
        throw ValidationException(
            "Encoded \"opengolden\" chunk ($bodyLengthLong bytes) exceeds PNG chunk limit.",
        )
    }
    val bodyLength = bodyLengthLong.toInt()

    val chunk = ByteArray(12 + bodyLength)
    writeUint32BigEndian(chunk, 0, bodyLengthLong)
    System.arraycopy(TYPE_ITXT, 0, chunk, 4, TYPE_ITXT.size)
    System.arraycopy(KEYWORD_BYTES, 0, chunk, 8, KEYWORD_BYTES.size)

    var pos = 8 + KEYWORD_BYTES.size
    chunk[pos++] = 0.toByte() // keyword null separator
    chunk[pos++] = if (compress) 1.toByte() else 0.toByte() // compressionFlag
    chunk[pos++] = 0.toByte() // compressionMethod (0 = zlib/DEFLATE)
    chunk[pos++] = 0.toByte() // empty languageTag terminator
    chunk[pos++] = 0.toByte() // empty translatedKeyword terminator
    System.arraycopy(payload, 0, chunk, pos, payload.size)

    val crc = CRC32()
    crc.update(chunk, 4, 4 + bodyLength)
    writeUint32BigEndian(chunk, 8 + bodyLength, crc.value)
    return chunk
}
