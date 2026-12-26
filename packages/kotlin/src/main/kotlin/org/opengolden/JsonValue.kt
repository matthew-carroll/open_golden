package org.opengolden

/**
 * Pure-Kotlin RFC 8259 JSON value representation preserving integer (`JsonLong`)
 * vs floating-point (`JsonDouble`) distinction without external dependencies.
 */
sealed interface JsonValue {
    /** Serializes this value to compact RFC 8259 JSON text. */
    fun toJsonString(): String {
        val sb = StringBuilder()
        writeJsonValue(this, sb)
        return sb.toString()
    }
}

/** JSON `null` literal. */
data object JsonNull : JsonValue

/** JSON boolean literal (`true` or `false`). */
data class JsonBool(val value: Boolean) : JsonValue

/** JSON integer number (no fractional or exponent part). */
data class JsonLong(val value: Long) : JsonValue

/** JSON floating-point number (finite IEEE 754 `Double`). */
data class JsonDouble(val value: Double) : JsonValue {
    init {
        require(value.isFinite()) { "JSON numbers must be finite, got $value." }
    }
}

/** JSON string value. */
data class JsonString(val value: String) : JsonValue

/** JSON array value. */
data class JsonArray(val elements: List<JsonValue>) : JsonValue {
    val size: Int get() = elements.size
    operator fun get(index: Int): JsonValue = elements[index]
}

/** JSON object value mapping string keys to [JsonValue]s. */
data class JsonObject(val fields: Map<String, JsonValue>) : JsonValue {
    val size: Int get() = fields.size
    val keys: Set<String> get() = fields.keys
    operator fun get(key: String): JsonValue? = fields[key]
    fun containsKey(key: String): Boolean = fields.containsKey(key)
}

private const val HEX_DIGITS = "0123456789abcdef"

internal fun writeJsonValue(value: JsonValue, out: StringBuilder) {
    when (value) {
        JsonNull -> out.append("null")
        is JsonBool -> out.append(if (value.value) "true" else "false")
        is JsonLong -> out.append(value.value)
        is JsonDouble -> out.append(value.value)
        is JsonString -> writeJsonString(value.value, out)
        is JsonArray -> {
            out.append('[')
            for (i in value.elements.indices) {
                if (i > 0) out.append(',')
                writeJsonValue(value.elements[i], out)
            }
            out.append(']')
        }
        is JsonObject -> {
            out.append('{')
            var first = true
            for ((k, v) in value.fields) {
                if (!first) out.append(',')
                first = false
                writeJsonString(k, out)
                out.append(':')
                writeJsonValue(v, out)
            }
            out.append('}')
        }
    }
}

internal fun writeJsonString(value: String, out: StringBuilder) {
    out.append('"')
    for (ch in value) {
        when (ch) {
            '"' -> out.append("\\\"")
            '\\' -> out.append("\\\\")
            '\b' -> out.append("\\b")
            '\u000C' -> out.append("\\f")
            '\n' -> out.append("\\n")
            '\r' -> out.append("\\r")
            '\t' -> out.append("\\t")
            else -> if (ch.code < 0x20) {
                out.append("\\u00")
                out.append(HEX_DIGITS[(ch.code ushr 4) and 0x0F])
                out.append(HEX_DIGITS[ch.code and 0x0F])
            } else {
                out.append(ch)
            }
        }
    }
    out.append('"')
}

/**
 * Strict RFC 8259 JSON parser.
 *
 * Rejects trailing tokens, trailing commas, leading zeros, unescaped control
 * characters, invalid escape sequences, unpaired UTF-16 surrogates, and
 * non-RFC-8259 whitespace.
 */
object JsonParser {
    private const val MAX_NESTING_DEPTH = 512

    /** Parses a single RFC 8259 JSON value from [input]. */
    @JvmStatic
    fun parse(input: String): JsonValue {
        val reader = Reader(input)
        reader.skipWhitespace()
        if (reader.isAtEnd()) {
            throw InvalidJsonException("Empty JSON input.")
        }
        val value = reader.parseValue(depth = 0)
        reader.skipWhitespace()
        if (!reader.isAtEnd()) {
            throw InvalidJsonException(
                "Unexpected trailing character '${reader.peek()}' at index ${reader.pos}.",
            )
        }
        return value
    }

    /** Parses [input] and requires the root JSON value to be a [JsonObject]. */
    @JvmStatic
    fun parseObject(input: String): JsonObject {
        val value = parse(input)
        if (value !is JsonObject) {
            throw InvalidJsonException("OpenGolden JSON root value must be an object.")
        }
        return value
    }

    private class Reader(private val input: String) {
        private val len: Int = input.length
        var pos: Int = 0
            private set

        fun isAtEnd(): Boolean = pos >= len

        fun peek(): Char = input[pos]

        fun skipWhitespace() {
            while (pos < len) {
                when (input[pos]) {
                    ' ', '\t', '\n', '\r' -> pos++
                    else -> return
                }
            }
        }

        fun parseValue(depth: Int): JsonValue {
            if (pos >= len) {
                throw InvalidJsonException("Unexpected end of JSON input at index $pos.")
            }
            return when (val ch = input[pos]) {
                '{' -> parseObject(depth)
                '[' -> parseArray(depth)
                '"' -> JsonString(parseString())
                't' -> parseLiteral("true", JsonBool(true))
                'f' -> parseLiteral("false", JsonBool(false))
                'n' -> parseLiteral("null", JsonNull)
                '-', in '0'..'9' -> parseNumber()
                else -> throw InvalidJsonException("Unexpected character '$ch' at index $pos.")
            }
        }

        private fun parseObject(depth: Int): JsonObject {
            if (depth >= MAX_NESTING_DEPTH) {
                throw InvalidJsonException("JSON nesting depth exceeds maximum ($MAX_NESTING_DEPTH).")
            }
            pos++ // consume '{'
            skipWhitespace()
            if (pos < len && input[pos] == '}') {
                pos++
                return JsonObject(emptyMap())
            }
            val map = LinkedHashMap<String, JsonValue>()
            while (true) {
                skipWhitespace()
                if (pos >= len || input[pos] != '"') {
                    throw InvalidJsonException("Expected string key in JSON object at index $pos.")
                }
                val key = parseString()
                skipWhitespace()
                if (pos >= len || input[pos] != ':') {
                    throw InvalidJsonException("Expected ':' after key \"$key\" at index $pos.")
                }
                pos++ // consume ':'
                skipWhitespace()
                val value = parseValue(depth + 1)
                map[key] = value
                skipWhitespace()
                if (pos >= len) {
                    throw InvalidJsonException("Unterminated JSON object.")
                }
                when (input[pos]) {
                    ',' -> pos++
                    '}' -> {
                        pos++
                        return JsonObject(map)
                    }
                    else -> throw InvalidJsonException(
                        "Expected ',' or '}' in JSON object at index $pos.",
                    )
                }
            }
        }

        private fun parseArray(depth: Int): JsonArray {
            if (depth >= MAX_NESTING_DEPTH) {
                throw InvalidJsonException("JSON nesting depth exceeds maximum ($MAX_NESTING_DEPTH).")
            }
            pos++ // consume '['
            skipWhitespace()
            if (pos < len && input[pos] == ']') {
                pos++
                return JsonArray(emptyList())
            }
            val list = ArrayList<JsonValue>()
            while (true) {
                skipWhitespace()
                list.add(parseValue(depth + 1))
                skipWhitespace()
                if (pos >= len) {
                    throw InvalidJsonException("Unterminated JSON array.")
                }
                when (input[pos]) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return JsonArray(list)
                    }
                    else -> throw InvalidJsonException(
                        "Expected ',' or ']' in JSON array at index $pos.",
                    )
                }
            }
        }

        private fun parseString(): String {
            pos++ // consume opening '"'
            val sb = StringBuilder()
            while (pos < len) {
                val ch = input[pos++]
                when {
                    ch == '"' -> return sb.toString()
                    ch.code < 0x20 -> throw InvalidJsonException(
                        "Unescaped control character U+${ch.code.toString(16).padStart(4, '0')} in JSON string.",
                    )
                    ch == '\\' -> {
                        if (pos >= len) {
                            throw InvalidJsonException("Unterminated escape sequence in JSON string.")
                        }
                        when (val esc = input[pos++]) {
                            '"' -> sb.append('"')
                            '\\' -> sb.append('\\')
                            '/' -> sb.append('/')
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'u' -> {
                                val codeUnit = parseHex4()
                                when (codeUnit) {
                                    in 0xD800..0xDBFF -> {
                                        if (pos + 6 > len || input[pos] != '\\' || input[pos + 1] != 'u') {
                                            throw InvalidJsonException(
                                                "Unpaired high surrogate \\u${codeUnit.toString(16).padStart(4, '0')} in JSON string.",
                                            )
                                        }
                                        pos += 2
                                        val low = parseHex4()
                                        if (low !in 0xDC00..0xDFFF) {
                                            throw InvalidJsonException(
                                                "Expected low surrogate after high surrogate in JSON string.",
                                            )
                                        }
                                        sb.append(codeUnit.toChar())
                                        sb.append(low.toChar())
                                    }
                                    in 0xDC00..0xDFFF -> throw InvalidJsonException(
                                        "Unpaired low surrogate \\u${codeUnit.toString(16).padStart(4, '0')} in JSON string.",
                                    )
                                    else -> sb.append(codeUnit.toChar())
                                }
                            }
                            else -> throw InvalidJsonException(
                                "Invalid escape sequence '\\$esc' in JSON string.",
                            )
                        }
                    }
                    else -> sb.append(ch)
                }
            }
            throw InvalidJsonException("Unterminated JSON string.")
        }

        private fun parseHex4(): Int {
            if (pos + 4 > len) {
                throw InvalidJsonException("Truncated \\uXXXX escape sequence in JSON string.")
            }
            var result = 0
            repeat(4) {
                val c = input[pos++]
                val digit = when (c) {
                    in '0'..'9' -> c - '0'
                    in 'a'..'f' -> c - 'a' + 10
                    in 'A'..'F' -> c - 'A' + 10
                    else -> throw InvalidJsonException("Invalid hex digit '$c' in \\uXXXX escape.")
                }
                result = (result shl 4) or digit
            }
            return result
        }

        private fun parseLiteral(expected: String, result: JsonValue): JsonValue {
            if (pos + expected.length > len || !input.regionMatches(pos, expected, 0, expected.length)) {
                throw InvalidJsonException("Invalid JSON literal at index $pos.")
            }
            pos += expected.length
            return result
        }

        private fun parseNumber(): JsonValue {
            val start = pos
            if (pos < len && input[pos] == '-') {
                pos++
            }
            if (pos >= len) {
                throw InvalidJsonException("Unexpected end of JSON number at index $start.")
            }
            if (input[pos] == '0') {
                pos++
                if (pos < len && input[pos] in '0'..'9') {
                    throw InvalidJsonException("Leading zeros are not allowed in JSON numbers.")
                }
            } else if (input[pos] in '1'..'9') {
                pos++
                while (pos < len && input[pos] in '0'..'9') {
                    pos++
                }
            } else {
                throw InvalidJsonException("Invalid JSON number at index $start.")
            }

            var isFloat = false
            if (pos < len && input[pos] == '.') {
                isFloat = true
                pos++
                if (pos >= len || input[pos] !in '0'..'9') {
                    throw InvalidJsonException("Expected digit after decimal point in JSON number.")
                }
                while (pos < len && input[pos] in '0'..'9') {
                    pos++
                }
            }

            if (pos < len && (input[pos] == 'e' || input[pos] == 'E')) {
                isFloat = true
                pos++
                if (pos < len && (input[pos] == '+' || input[pos] == '-')) {
                    pos++
                }
                if (pos >= len || input[pos] !in '0'..'9') {
                    throw InvalidJsonException("Expected digit in exponent of JSON number.")
                }
                while (pos < len && input[pos] in '0'..'9') {
                    pos++
                }
            }

            val token = input.substring(start, pos)
            if (!isFloat) {
                val longValue = token.toLongOrNull()
                if (longValue != null) {
                    return JsonLong(longValue)
                }
            }
            val doubleValue = token.toDoubleOrNull()
            if (doubleValue == null || !doubleValue.isFinite()) {
                throw InvalidJsonException("JSON number out of finite range: $token.")
            }
            return JsonDouble(doubleValue)
        }
    }
}
