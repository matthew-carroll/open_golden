package org.opengolden

import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ConformanceTest {
    private val conformanceDir: Path = resolveConformanceDir()
    private val manifest: JsonObject = JsonParser.parseObject(
        Files.readString(conformanceDir.resolve("tests.json"), StandardCharsets.UTF_8),
    )

    @Test
    fun plainPngsHaveNoMetadataAndStripIdentically() {
        val cases = manifest.requireArray("plain")
        assertTrue(cases.size > 0, "Expected at least one plain conformance case.")

        for (element in cases.elements) {
            val testCase = element as JsonObject
            val id = testCase.requireString("id")
            val relFile = testCase.requireString("file")
            val bytes = Files.readAllBytes(conformanceDir.resolve(relFile))

            assertFalse(OpenGolden.hasMetadata(bytes), "plain/$id: hasMetadata should be false")
            assertNull(OpenGolden.read(bytes), "plain/$id: read should return null")
            OpenGolden.validatePng(bytes)

            val stripped = OpenGolden.strip(bytes)
            assertContentEquals(bytes, stripped, "plain/$id: strip should preserve bytes verbatim")
        }
    }

    @Test
    fun validOpenGoldenPngsParseValidateAndStripCleanly() {
        val cases = manifest.requireArray("valid")
        assertTrue(cases.size > 0, "Expected at least one valid conformance case.")

        for (element in cases.elements) {
            val testCase = element as JsonObject
            val id = testCase.requireString("id")
            val relFile = testCase.requireString("file")
            val expectedJson = testCase.requireObject("expected")
            val hasUnknownFields = (testCase["hasUnknownFields"] as? JsonBool)?.value ?: false

            val bytes = Files.readAllBytes(conformanceDir.resolve(relFile))

            assertTrue(OpenGolden.hasMetadata(bytes), "valid/$id: hasMetadata should be true")
            OpenGolden.validatePng(bytes)

            val doc = assertNotNull(OpenGolden.read(bytes), "valid/$id: read should return document")
            if (hasUnknownFields) {
                assertTrue(
                    isJsonSubset(expectedJson, doc.toJson()),
                    "valid/$id: expected known fields to match ($expectedJson vs ${doc.toJson()})",
                )
            } else {
                val expectedDoc = OpenGoldenDocument.fromJson(expectedJson)
                assertEquals(expectedDoc, doc, "valid/$id: parsed document mismatch")
                assertEquals(expectedJson, doc.toJson(), "valid/$id: serialized JSON mismatch")
            }

            val stripped = OpenGolden.strip(bytes)
            assertFalse(OpenGolden.hasMetadata(stripped), "valid/$id: stripped hasMetadata should be false")
            assertNull(OpenGolden.read(stripped), "valid/$id: stripped read should return null")
        }
    }

    @Test
    fun invalidPngsAndMetadataFailWithExpectedErrorCode() {
        val cases = manifest.requireArray("invalid")
        assertTrue(cases.size > 0, "Expected at least one invalid conformance case.")

        for (element in cases.elements) {
            val testCase = element as JsonObject
            val id = testCase.requireString("id")
            val relFile = testCase.requireString("file")
            val expectedError = testCase.requireString("expectedError")
            val bytes = Files.readAllBytes(conformanceDir.resolve(relFile))

            val ex = assertFailsWith<OpenGoldenException>(
                message = "invalid/$id: expected OpenGoldenException($expectedError)",
            ) {
                OpenGolden.read(bytes)
            }
            assertEquals(
                expectedError,
                ex.code.wireName,
                "invalid/$id: error code mismatch (message: ${ex.message})",
            )
        }
    }

    @Test
    fun roundTripWriteReplaceAndStripPreserveNonOpenGoldenChunks() {
        val cases = manifest.requireArray("roundTrip")
        assertTrue(cases.size > 0, "Expected at least one roundTrip conformance case.")

        for (element in cases.elements) {
            val testCase = element as JsonObject
            val id = testCase.requireString("id")
            val baseFile = testCase.requireString("baseFile")
            val docJson = testCase.requireObject("document")
            val compress = testCase.requireBool("compress")
            val expectStripEqualsBase = testCase.requireBool("expectStripEqualsBase")

            val baseBytes = Files.readAllBytes(conformanceDir.resolve(baseFile))
            val document = OpenGoldenDocument.fromJson(docJson)

            // 1. Write metadata and read back.
            val written = OpenGolden.write(baseBytes, document, compress = compress)
            assertTrue(OpenGolden.hasMetadata(written), "roundTrip/$id: written hasMetadata")
            assertEquals(document, OpenGolden.read(written), "roundTrip/$id: read back mismatch")

            // Verify exact chunk placement (immediately before IEND) and compressionFlag/method.
            val chunks = readRawChunks(written)
            val ogIndices = chunks.indices.filter { isOpenGoldenChunk(chunks[it]) }
            assertEquals(1, ogIndices.size, "roundTrip/$id: expected exactly 1 opengolden chunk")
            assertEquals("IEND", chunks.last().type, "roundTrip/$id: last chunk must be IEND")
            assertEquals(
                chunks.size - 2,
                ogIndices.single(),
                "roundTrip/$id: opengolden chunk must immediately precede IEND",
            )

            val ogChunkData = chunks[ogIndices.single()].data
            val nulIndex = ogChunkData.indexOf(0.toByte())
            assertTrue(nulIndex >= 0, "roundTrip/$id: missing keyword NUL separator")
            assertEquals(
                if (compress) 1 else 0,
                ogChunkData[nulIndex + 1].toInt() and 0xFF,
                "roundTrip/$id: unexpected compressionFlag",
            )
            assertEquals(
                0,
                ogChunkData[nulIndex + 2].toInt() and 0xFF,
                "roundTrip/$id: compressionMethod must be 0",
            )

            // 2. Writing a second time replaces rather than duplicating.
            val rewritten = OpenGolden.write(written, document, compress = !compress)
            assertEquals(document, OpenGolden.read(rewritten), "roundTrip/$id: rewritten read back")
            val rewrittenChunks = readRawChunks(rewritten)
            val rewrittenOgChunks = rewrittenChunks.filter { isOpenGoldenChunk(it) }
            assertEquals(1, rewrittenOgChunks.size, "roundTrip/$id: rewrite must not duplicate chunk")
            val rewrittenData = rewrittenOgChunks.single().data
            val rewrittenNul = rewrittenData.indexOf(0.toByte())
            assertEquals(
                if (!compress) 1 else 0,
                rewrittenData[rewrittenNul + 1].toInt() and 0xFF,
                "roundTrip/$id: rewritten compressionFlag mismatch",
            )

            // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
            val stripped = OpenGolden.strip(written)
            assertFalse(OpenGolden.hasMetadata(stripped), "roundTrip/$id: stripped hasMetadata")
            assertNull(OpenGolden.read(stripped), "roundTrip/$id: stripped read must be null")
            if (expectStripEqualsBase) {
                assertContentEquals(
                    baseBytes,
                    stripped,
                    "roundTrip/$id: strip must restore baseFile byte-for-byte",
                )
            }
        }
    }

    private class RawChunk(
        val type: String,
        val data: ByteArray,
    )

    private fun readRawChunks(bytes: ByteArray): List<RawChunk> {
        val result = ArrayList<RawChunk>()
        var offset = 8
        while (offset < bytes.size) {
            val length = (((bytes[offset].toLong() and 0xFFL) shl 24) or
                ((bytes[offset + 1].toLong() and 0xFFL) shl 16) or
                ((bytes[offset + 2].toLong() and 0xFFL) shl 8) or
                (bytes[offset + 3].toLong() and 0xFFL)).toInt()
            val type = String(bytes, offset + 4, 4, StandardCharsets.US_ASCII)
            val data = bytes.copyOfRange(offset + 8, offset + 8 + length)
            result.add(RawChunk(type = type, data = data))
            offset += 12 + length
            if (type == "IEND") break
        }
        return result
    }

    private fun isOpenGoldenChunk(chunk: RawChunk): Boolean {
        if (chunk.type != "iTXt") return false
        val nul = chunk.data.indexOf(0.toByte())
        if (nul == -1) return false
        val keyword = String(chunk.data, 0, nul, StandardCharsets.ISO_8859_1)
        return keyword == OpenGolden.CHUNK_KEYWORD
    }

    private fun isJsonSubset(expected: JsonValue, actual: JsonValue): Boolean {
        if (expected is JsonObject && actual is JsonObject) {
            for ((key, expectedVal) in expected.fields) {
                val actualVal = actual[key] ?: return false
                if (!isJsonSubset(expectedVal, actualVal)) return false
            }
            return true
        }
        if (expected is JsonArray && actual is JsonArray) {
            if (expected.size != actual.size) return false
            for (i in expected.elements.indices) {
                if (!isJsonSubset(expected[i], actual[i])) return false
            }
            return true
        }
        return expected == actual
    }

    private fun JsonObject.requireString(key: String): String =
        (this[key] as? JsonString)?.value ?: error("Missing string key \"$key\" in tests.json")

    private fun JsonObject.requireBool(key: String): Boolean =
        (this[key] as? JsonBool)?.value ?: error("Missing boolean key \"$key\" in tests.json")

    private fun JsonObject.requireArray(key: String): JsonArray =
        (this[key] as? JsonArray) ?: error("Missing array key \"$key\" in tests.json")

    private fun JsonObject.requireObject(key: String): JsonObject =
        (this[key] as? JsonObject) ?: error("Missing object key \"$key\" in tests.json")

    companion object {
        private fun resolveConformanceDir(): Path {
            val candidates = listOf(
                Path.of("../../conformance"),
                Path.of("conformance"),
            )
            for (candidate in candidates) {
                if (Files.isRegularFile(candidate.resolve("tests.json"))) {
                    return candidate
                }
            }
            error("Could not locate conformance/tests.json from ${Path.of("").toAbsolutePath()}")
        }
    }
}
