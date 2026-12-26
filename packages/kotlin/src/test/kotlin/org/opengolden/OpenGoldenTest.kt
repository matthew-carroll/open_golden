package org.opengolden

import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path
import java.util.zip.CRC32
import java.util.zip.Deflater
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class OpenGoldenTest {
    private fun loadFixture(relativePath: String): ByteArray {
        val candidates = listOf(
            Path.of("../../conformance").resolve(relativePath),
            Path.of("conformance").resolve(relativePath),
        )
        for (candidate in candidates) {
            if (Files.isRegularFile(candidate)) {
                return Files.readAllBytes(candidate)
            }
        }
        error("Could not locate fixture $relativePath")
    }

    @Test
    fun environmentMergeAndEffectiveEnvironmentFor() {
        val rootEnv = Environment(
            hostOs = "macos",
            simulatedPlatform = "ios",
            device = "iPhone 16 Pro",
            devicePixelRatio = 3.0,
            colorScheme = "light",
            locale = "en-US",
            textDirection = TextDirection.LTR,
            textScaleFactor = 1.0,
        )
        val overrideEnv = Environment(
            hostOs = "linux",
            colorScheme = "dark",
            textDirection = TextDirection.RTL,
        )

        val merged = rootEnv.merge(overrideEnv)
        assertEquals(
            Environment(
                hostOs = "linux",
                simulatedPlatform = "ios",
                device = "iPhone 16 Pro",
                devicePixelRatio = 3.0,
                colorScheme = "dark",
                locale = "en-US",
                textDirection = TextDirection.RTL,
                textScaleFactor = 1.0,
            ),
            merged,
        )
        assertEquals(rootEnv, rootEnv.merge(null))

        val candidateEntry = ImageEntry(environment = overrideEnv)
        val doc = OpenGoldenDocument(
            sceneType = SceneType.FAILURE,
            environment = rootEnv,
            failures = listOf(
                FailureEntry(
                    id = "card",
                    candidate = candidateEntry,
                ),
            ),
        )
        assertEquals(merged, doc.effectiveEnvironmentFor(candidateEntry))

        val entryWithoutRoot = ImageEntry(
            id = "a",
            environment = Environment(hostOs = "linux"),
        )
        val docWithoutRoot = OpenGoldenDocument(
            sceneType = SceneType.GOLDEN,
            goldens = listOf(entryWithoutRoot),
        )
        assertEquals(
            Environment(hostOs = "linux"),
            docWithoutRoot.effectiveEnvironmentFor(entryWithoutRoot),
        )
    }

    @Test
    fun decompressionBombProtectionAndInflaterEdgeCases() {
        val base = loadFixture("fixtures/plain/minimal_1x1.png")
        val largeDoc = OpenGoldenDocument(
            sceneType = SceneType.GOLDEN,
            description = "A".repeat(8192),
        )
        val compressedPng = OpenGolden.write(base, largeDoc, compress = true)

        // Reading with default limit succeeds.
        assertEquals(largeDoc, OpenGolden.read(compressedPng))

        // Reading with tight limit fails with DecompressionException.
        assertFailsWith<DecompressionException> {
            OpenGolden.read(compressedPng, maxDecompressedBytes = 512)
        }

        // Invalid limit parameter throws IllegalArgumentException.
        assertFailsWith<IllegalArgumentException> {
            OpenGolden.read(compressedPng, maxDecompressedBytes = 0)
        }

        // Truncated zlib stream (missing Adler-32 trailer) fails with DecompressionException.
        val validJsonBytes = """{"schemaVersion":"0.1.0","sceneType":"golden"}"""
            .toByteArray(StandardCharsets.UTF_8)
        val validZlib = deflateZlib(validJsonBytes)
        val truncatedZlib = validZlib.copyOf(validZlib.size - 4)
        val pngWithTruncatedZlib = injectRawCompressedOpenGoldenChunk(base, truncatedZlib)
        assertFailsWith<DecompressionException> {
            OpenGolden.read(pngWithTruncatedZlib)
        }

        // Trailing garbage after valid zlib stream fails with DecompressionException.
        val trailingGarbageZlib = validZlib + byteArrayOf(0x01, 0x02, 0x03)
        val pngWithTrailingGarbage = injectRawCompressedOpenGoldenChunk(base, trailingGarbageZlib)
        assertFailsWith<DecompressionException> {
            OpenGolden.read(pngWithTrailingGarbage)
        }

        // Empty compressed payload fails with DecompressionException.
        val pngWithEmptyZlib = injectRawCompressedOpenGoldenChunk(base, ByteArray(0))
        assertFailsWith<DecompressionException> {
            OpenGolden.read(pngWithEmptyZlib)
        }
    }

    @Test
    fun validationEdgeCases() {
        assertFailsWith<UnsupportedVersionException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    schemaVersion = "0.2.0",
                    sceneType = SceneType.GOLDEN,
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    createdAt = "not-a-timestamp",
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    createdAt = "2026-02-30T12:00:00Z",
                ),
            )
        }

        // Valid RFC 3339 timestamp variants (lowercase t/z, space separator, offset, fractional seconds).
        OpenGolden.validate(
            OpenGoldenDocument(
                sceneType = SceneType.GOLDEN,
                createdAt = "2026-01-15t12:00:00.123456z",
            ),
        )
        OpenGolden.validate(
            OpenGoldenDocument(
                sceneType = SceneType.GOLDEN,
                createdAt = "2026-01-15 12:00:00+02:00",
            ),
        )

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    environment = Environment(devicePixelRatio = Double.NaN),
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    environment = Environment(textScaleFactor = Double.POSITIVE_INFINITY),
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.FAILURE,
                    failures = listOf(FailureEntry(id = "a", diffRatio = 1.01)),
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.FAILURE,
                    failures = listOf(FailureEntry(id = "a", tolerance = -0.01)),
                ),
            )
        }

        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    extensions = mapOf("" to JsonString("empty-key")),
                ),
            )
        }

        // Overflow-safe canvas bounds check (Int.MAX_VALUE + 1 must not wrap negative).
        assertFailsWith<ValidationException> {
            OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType = SceneType.GOLDEN,
                    goldens = listOf(
                        ImageEntry(
                            id = "overflow",
                            bounds = PixelRect(x = Int.MAX_VALUE, y = 0, width = 1, height = 1),
                        ),
                    ),
                ),
                canvasSize = PixelSize(width = 100, height = 100),
            )
        }
    }

    @Test
    fun writeValidatesBoundsAgainstPngIhdr() {
        val base = loadFixture("fixtures/plain/minimal_1x1.png")
        val outOfBounds = OpenGoldenDocument(
            sceneType = SceneType.GOLDEN,
            goldens = listOf(
                ImageEntry(
                    id = "too_big",
                    bounds = PixelRect(x = 0, y = 0, width = 2, height = 1),
                ),
            ),
        )

        assertFailsWith<ValidationException> {
            OpenGolden.write(base, outOfBounds)
        }
    }

    @Test
    fun hasMetadataRejectsInvalidPngAndDuplicateChunks() {
        val notPng = loadFixture("fixtures/invalid/not_a_png.png")
        val dup = loadFixture("fixtures/invalid/duplicate_chunks.png")

        assertFailsWith<InvalidPngException> {
            OpenGolden.hasMetadata(notPng)
        }
        assertFailsWith<DuplicateMetadataException> {
            OpenGolden.hasMetadata(dup)
        }
    }

    @Test
    fun pathFileHelpersRoundTrip() {
        val tempDir = Files.createTempDirectory("open_golden_test_")
        val file = tempDir.resolve("sample.png")
        try {
            val original = loadFixture("fixtures/plain/with_other_chunks.png")
            Files.write(file, original)

            assertFalse(OpenGolden.hasMetadataFile(file))
            assertNull(OpenGolden.readFile(file))

            val doc = OpenGoldenDocument(
                sceneType = SceneType.GOLDEN,
                name = "File Round-Trip",
                extensions = mapOf(
                    "com.example.nested" to JsonObject(
                        mapOf(
                            "tags" to JsonArray(listOf(JsonString("a"), JsonString("b"))),
                            "count" to JsonLong(2),
                        ),
                    ),
                ),
            )

            OpenGolden.writeFile(file, doc, compress = true)
            assertTrue(OpenGolden.hasMetadataFile(file))
            assertEquals(doc, OpenGolden.readFile(file))

            OpenGolden.stripFile(file)
            assertFalse(OpenGolden.hasMetadataFile(file))
            assertContentEquals(original, Files.readAllBytes(file))
        } finally {
            Files.deleteIfExists(file)
            Files.deleteIfExists(tempDir)
        }
    }

    @Test
    fun jsonParserHandlesSurrogatePairsEscapesAndStrictSyntax() {
        // Surrogate pair U+1F600 (😀) and BMP escape U+2728 (✨).
        val parsed = JsonParser.parseObject(
            """{"emoji":"\uD83D\uDE00","sparkle":"\u2728","escaped":"a\"b\\c\/d\b\f\n\r\t","intVal":42,"floatVal":1.5}""",
        )
        assertEquals(JsonString("\uD83D\uDE00"), parsed["emoji"])
        assertEquals(JsonString("😀"), parsed["emoji"])
        assertEquals(JsonString("✨"), parsed["sparkle"])
        assertEquals(JsonString("a\"b\\c/d\b\u000C\n\r\t"), parsed["escaped"])
        assertEquals(JsonLong(42L), parsed["intVal"])
        assertEquals(JsonDouble(1.5), parsed["floatVal"])

        // Round-trip compact serialization preserves exact values and control-char escaping.
        val controlObj = JsonObject(mapOf("ctrl" to JsonString("\u0000\u001F\n\"\\")))
        assertEquals("""{"ctrl":"\u0000\u001f\n\"\\"}""", controlObj.toJsonString())
        assertEquals(controlObj, JsonParser.parseObject(controlObj.toJsonString()))

        // Strict RFC 8259 rejections.
        val invalidInputs = listOf(
            "",
            "   ",
            "{} trailing",
            "{\"a\":1,}",
            "[1,]",
            "{\"n\":01}",
            "{\"n\":-01}",
            "{\"n\":+1}",
            "{\"n\":1.}",
            "{\"n\":.5}",
            "{\"n\":1e}",
            "{\"n\":1e+}",
            "{\"s\":\"unterminated",
            "{\"s\":\"line\nbreak\"}",
            "{\"s\":\"\\x20\"}",
            "{\"s\":\"\\u123\"}",
            "{\"s\":\"\\uD83D\"}",
            "{\"s\":\"\\uDE00\"}",
            "{\"s\":\"\\uD83D\\u0041\"}",
        )
        for (bad in invalidInputs) {
            assertFailsWith<InvalidJsonException>(message = "Expected failure for JSON: $bad") {
                JsonParser.parse(bad)
            }
        }
    }

    private fun deflateZlib(input: ByteArray): ByteArray {
        val deflater = Deflater()
        try {
            deflater.setInput(input)
            deflater.finish()
            val out = ByteArrayOutputStream()
            val buf = ByteArray(1024)
            while (!deflater.finished()) {
                val n = deflater.deflate(buf)
                if (n > 0) out.write(buf, 0, n)
            }
            return out.toByteArray()
        } finally {
            deflater.end()
        }
    }

    private fun injectRawCompressedOpenGoldenChunk(
        basePng: ByteArray,
        compressedPayload: ByteArray,
    ): ByteArray {
        // Insert immediately before the final 12-byte IEND chunk.
        val iendStart = basePng.size - 12
        val header = "opengolden".toByteArray(StandardCharsets.US_ASCII) +
            byteArrayOf(0, 1, 0, 0, 0)
        val body = header + compressedPayload
        val type = "iTXt".toByteArray(StandardCharsets.US_ASCII)
        val crc = CRC32().apply {
            update(type)
            update(body)
        }.value

        val chunk = ByteArray(12 + body.size)
        val len = body.size.toLong()
        chunk[0] = ((len ushr 24) and 0xFFL).toByte()
        chunk[1] = ((len ushr 16) and 0xFFL).toByte()
        chunk[2] = ((len ushr 8) and 0xFFL).toByte()
        chunk[3] = (len and 0xFFL).toByte()
        System.arraycopy(type, 0, chunk, 4, 4)
        System.arraycopy(body, 0, chunk, 8, body.size)
        chunk[8 + body.size] = ((crc ushr 24) and 0xFFL).toByte()
        chunk[9 + body.size] = ((crc ushr 16) and 0xFFL).toByte()
        chunk[10 + body.size] = ((crc ushr 8) and 0xFFL).toByte()
        chunk[11 + body.size] = (crc and 0xFFL).toByte()

        val out = ByteArrayOutputStream(basePng.size + chunk.size)
        out.write(basePng, 0, iendStart)
        out.write(chunk)
        out.write(basePng, iendStart, 12)
        return out.toByteArray()
    }
}
