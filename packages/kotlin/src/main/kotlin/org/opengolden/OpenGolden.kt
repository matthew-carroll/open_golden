package org.opengolden

import java.nio.file.Files
import java.nio.file.Path

/**
 * Entry point for reading, writing, stripping, and validating OpenGolden
 * metadata inside PNG byte arrays and files.
 */
object OpenGolden {
    /** Current schema version written by this package (`"0.1.0"`). */
    const val SCHEMA_VERSION: String = OPEN_GOLDEN_SCHEMA_VERSION

    /** Canonical OpenGolden v0.1 JSON Schema URI. */
    const val SCHEMA_URI: String = OPEN_GOLDEN_SCHEMA_URI

    /** Exact PNG `iTXt` chunk keyword (`"opengolden"`). */
    const val CHUNK_KEYWORD: String = OPEN_GOLDEN_CHUNK_KEYWORD

    /** Default maximum decompressed payload size (`64 MiB`). */
    const val DEFAULT_MAX_DECOMPRESSED_SIZE: Int = DEFAULT_MAX_DECOMPRESSED_BYTES

    /**
     * Reads and validates `"opengolden"` metadata from [pngBytes].
     *
     * Returns `null` if [pngBytes] is a valid plain PNG with no `"opengolden"`
     * chunk. Throws a subclass of [OpenGoldenException] on invalid PNG framing,
     * chunk corruption, duplicate chunks, invalid JSON, unsupported versions, or
     * validation errors.
     */
    @JvmStatic
    @JvmOverloads
    fun read(
        pngBytes: ByteArray,
        maxDecompressedBytes: Int = DEFAULT_MAX_DECOMPRESSED_BYTES,
    ): OpenGoldenDocument? =
        readOpenGoldenPng(pngBytes, maxDecompressedBytes = maxDecompressedBytes)

    /**
     * Validates [pngBytes] and [document] (including `IHDR` canvas bounds),
     * replaces any existing `"opengolden"` chunk(s), and returns updated PNG
     * bytes with all other chunks preserved byte-for-byte.
     *
     * Defaults to uncompressed `iTXt` (`compress = false`). Pass `compress = true`
     * to emit an RFC 1950 zlib-compressed chunk.
     */
    @JvmStatic
    @JvmOverloads
    fun write(
        pngBytes: ByteArray,
        document: OpenGoldenDocument,
        compress: Boolean = false,
    ): ByteArray = writeOpenGoldenPng(pngBytes, document, compress = compress)

    /**
     * Validates PNG framing and removes all `"opengolden"` `iTXt` chunks from
     * [pngBytes], preserving all other chunks byte-for-byte.
     */
    @JvmStatic
    fun strip(pngBytes: ByteArray): ByteArray = stripOpenGoldenPng(pngBytes)

    /**
     * Returns `true` if [pngBytes] is a valid PNG containing an `"opengolden"`
     * `iTXt` chunk, or `false` for a valid plain PNG.
     *
     * Throws [InvalidPngException] on malformed PNG framing and
     * [DuplicateMetadataException] if more than one `"opengolden"` chunk exists.
     */
    @JvmStatic
    fun hasMetadata(pngBytes: ByteArray): Boolean = hasOpenGoldenMetadata(pngBytes)

    /**
     * Validates [document] standalone (or against an optional PNG [canvasSize]).
     *
     * Throws [UnsupportedVersionException] or [ValidationException] on error.
     */
    @JvmStatic
    @JvmOverloads
    fun validate(
        document: OpenGoldenDocument,
        canvasSize: PixelSize? = null,
    ) {
        validateDocument(document, canvasSize = canvasSize)
    }

    /**
     * Validates a PNG buffer's container framing and embedded OpenGolden
     * metadata (if present). Plain PNGs without metadata are valid.
     */
    @JvmStatic
    @JvmOverloads
    fun validatePng(
        pngBytes: ByteArray,
        maxDecompressedBytes: Int = DEFAULT_MAX_DECOMPRESSED_BYTES,
    ) {
        readOpenGoldenPng(pngBytes, maxDecompressedBytes = maxDecompressedBytes)
    }

    // -------------------------------------------------------------------------
    // Convenience java.nio.file.Path helpers
    // -------------------------------------------------------------------------

    /** Reads and validates OpenGolden metadata from a PNG file on disk. */
    @JvmStatic
    @JvmOverloads
    fun readFile(
        path: Path,
        maxDecompressedBytes: Int = DEFAULT_MAX_DECOMPRESSED_BYTES,
    ): OpenGoldenDocument? =
        read(Files.readAllBytes(path), maxDecompressedBytes = maxDecompressedBytes)

    /**
     * Embeds [document] into a PNG file at [path] in place (losslessly
     * preserving all non-`"opengolden"` chunks).
     */
    @JvmStatic
    @JvmOverloads
    fun writeFile(
        path: Path,
        document: OpenGoldenDocument,
        compress: Boolean = false,
    ) {
        val updated = write(Files.readAllBytes(path), document, compress = compress)
        Files.write(path, updated)
    }

    /** Strips all `"opengolden"` metadata chunks from a PNG file at [path] in place. */
    @JvmStatic
    fun stripFile(path: Path) {
        val stripped = strip(Files.readAllBytes(path))
        Files.write(path, stripped)
    }

    /** Returns `true` if the PNG file at [path] contains an `"opengolden"` chunk. */
    @JvmStatic
    fun hasMetadataFile(path: Path): Boolean = hasMetadata(Files.readAllBytes(path))
}
