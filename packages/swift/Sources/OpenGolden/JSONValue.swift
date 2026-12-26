import Foundation

/// Strongly typed, `Sendable` JSON value preserving exact distinction between
/// booleans, 64-bit integers, and floating-point numbers across macOS and Linux.
public enum JSONValue: Equatable, Hashable, Sendable {
    case null
    case bool(Bool)
    case integer(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// Parses strict RFC 8259 JSON from UTF-8 bytes (without a UTF-8 BOM).
    ///
    /// Throws `OpenGoldenError.invalidJson` on invalid UTF-8, BOM, or syntax errors.
    public static func parse(_ data: Data) throws -> JSONValue {
        try parse([UInt8](data))
    }

    /// Parses strict RFC 8259 JSON from a UTF-8 byte array (without a UTF-8 BOM).
    ///
    /// Throws `OpenGoldenError.invalidJson` on invalid UTF-8, BOM, or syntax errors.
    public static func parse(_ bytes: [UInt8]) throws -> JSONValue {
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
            throw OpenGoldenError.invalidJson(
                "OpenGolden payload must not begin with a UTF-8 BOM."
            )
        }
        try validateStrictUTF8(bytes)
        var parser = Parser(bytes: bytes)
        return try parser.parseRoot()
    }

    /// Serializes a `JSONValue` to compact RFC 8259 UTF-8 bytes with deterministic
    /// sorted object keys.
    public static func serialize(_ value: JSONValue) throws -> [UInt8] {
        var output: [UInt8] = []
        output.reserveCapacity(256)
        try writeValue(value, to: &output)
        return output
    }

    /// Serializes a `JSONValue` to compact RFC 8259 UTF-8 `Data`.
    public static func serializeData(_ value: JSONValue) throws -> Data {
        Data(try serialize(value))
    }

    // MARK: - Strict RFC 3629 UTF-8 Validation

    internal static func validateStrictUTF8(_ bytes: [UInt8]) throws {
        var i = 0
        let n = bytes.count
        while i < n {
            let b0 = bytes[i]
            if b0 < 0x80 {
                i += 1
            } else if b0 >= 0xC2 && b0 <= 0xDF {
                guard i + 1 < n else {
                    throw OpenGoldenError.invalidJson("Truncated 2-byte UTF-8 sequence.")
                }
                let b1 = bytes[i + 1]
                guard (b1 & 0xC0) == 0x80 else {
                    throw OpenGoldenError.invalidJson("Invalid UTF-8 continuation byte.")
                }
                i += 2
            } else if b0 >= 0xE0 && b0 <= 0xEF {
                guard i + 2 < n else {
                    throw OpenGoldenError.invalidJson("Truncated 3-byte UTF-8 sequence.")
                }
                let b1 = bytes[i + 1]
                let b2 = bytes[i + 2]
                guard (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 else {
                    throw OpenGoldenError.invalidJson("Invalid UTF-8 continuation byte.")
                }
                // Reject overlong encodings (E0 80..9F) and UTF-16 surrogates (ED A0..BF).
                if (b0 == 0xE0 && b1 < 0xA0) || (b0 == 0xED && b1 >= 0xA0) {
                    throw OpenGoldenError.invalidJson("Invalid UTF-8 sequence (overlong or surrogate).")
                }
                i += 3
            } else if b0 >= 0xF0 && b0 <= 0xF4 {
                guard i + 3 < n else {
                    throw OpenGoldenError.invalidJson("Truncated 4-byte UTF-8 sequence.")
                }
                let b1 = bytes[i + 1]
                let b2 = bytes[i + 2]
                let b3 = bytes[i + 3]
                guard (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 else {
                    throw OpenGoldenError.invalidJson("Invalid UTF-8 continuation byte.")
                }
                // Reject overlong encodings (F0 80..8F) and code points > U+10FFFF (F4 90..BF).
                if (b0 == 0xF0 && b1 < 0x90) || (b0 == 0xF4 && b1 >= 0x90) {
                    throw OpenGoldenError.invalidJson("Invalid UTF-8 sequence (overlong or out of range).")
                }
                i += 4
            } else {
                throw OpenGoldenError.invalidJson("Invalid UTF-8 lead byte 0x\(String(b0, radix: 16)).")
            }
        }
    }

    // MARK: - Strict RFC 8259 Parser

    private struct Parser {
        private static let maxDepth = 512

        let bytes: [UInt8]
        var index: Int = 0

        mutating func parseRoot() throws -> JSONValue {
            skipWhitespace()
            let value = try parseValue(depth: 0)
            skipWhitespace()
            if index != bytes.count {
                throw OpenGoldenError.invalidJson(
                    "Unexpected trailing content after JSON root value at byte \(index)."
                )
            }
            return value
        }

        private mutating func skipWhitespace() {
            while index < bytes.count {
                switch bytes[index] {
                case 0x20, 0x09, 0x0A, 0x0D:
                    index += 1
                default:
                    return
                }
            }
        }

        private mutating func parseValue(depth: Int) throws -> JSONValue {
            guard depth <= Self.maxDepth else {
                throw OpenGoldenError.invalidJson("JSON nesting depth exceeds limit (\(Self.maxDepth)).")
            }
            guard index < bytes.count else {
                throw OpenGoldenError.invalidJson("Unexpected end of JSON input.")
            }

            switch bytes[index] {
            case 0x7B: // '{'
                return try parseObject(depth: depth + 1)
            case 0x5B: // '['
                return try parseArray(depth: depth + 1)
            case 0x22: // '"'
                return .string(try parseString())
            case 0x74: // 't'
                try expectLiteral([0x74, 0x72, 0x75, 0x65]) // true
                return .bool(true)
            case 0x66: // 'f'
                try expectLiteral([0x66, 0x61, 0x6C, 0x73, 0x65]) // false
                return .bool(false)
            case 0x6E: // 'n'
                try expectLiteral([0x6E, 0x75, 0x6C, 0x6C]) // null
                return .null
            case 0x2D, 0x30...0x39: // '-' or '0'...'9'
                return try parseNumber()
            default:
                throw OpenGoldenError.invalidJson(
                    "Unexpected JSON token byte 0x\(String(bytes[index], radix: 16)) at offset \(index)."
                )
            }
        }

        private mutating func expectLiteral(_ literal: [UInt8]) throws {
            guard index + literal.count <= bytes.count else {
                throw OpenGoldenError.invalidJson("Unexpected end of JSON literal.")
            }
            for b in literal {
                guard bytes[index] == b else {
                    throw OpenGoldenError.invalidJson("Invalid JSON literal at offset \(index).")
                }
                index += 1
            }
        }

        private mutating func parseObject(depth: Int) throws -> JSONValue {
            index += 1 // consume '{'
            skipWhitespace()
            var dict: [String: JSONValue] = [:]

            if index < bytes.count && bytes[index] == 0x7D { // '}'
                index += 1
                return .object(dict)
            }

            while true {
                skipWhitespace()
                guard index < bytes.count && bytes[index] == 0x22 else {
                    throw OpenGoldenError.invalidJson(
                        "Expected string key in JSON object at offset \(index)."
                    )
                }
                let key = try parseString()
                skipWhitespace()
                guard index < bytes.count && bytes[index] == 0x3A else { // ':'
                    throw OpenGoldenError.invalidJson(
                        "Expected ':' after object key at offset \(index)."
                    )
                }
                index += 1
                skipWhitespace()
                let value = try parseValue(depth: depth)
                dict[key] = value
                skipWhitespace()
                guard index < bytes.count else {
                    throw OpenGoldenError.invalidJson("Unterminated JSON object.")
                }
                let next = bytes[index]
                if next == 0x7D { // '}'
                    index += 1
                    return .object(dict)
                } else if next == 0x2C { // ','
                    index += 1
                } else {
                    throw OpenGoldenError.invalidJson(
                        "Expected ',' or '}' in JSON object at offset \(index)."
                    )
                }
            }
        }

        private mutating func parseArray(depth: Int) throws -> JSONValue {
            index += 1 // consume '['
            skipWhitespace()
            var list: [JSONValue] = []

            if index < bytes.count && bytes[index] == 0x5D { // ']'
                index += 1
                return .array(list)
            }

            while true {
                skipWhitespace()
                let element = try parseValue(depth: depth)
                list.append(element)
                skipWhitespace()
                guard index < bytes.count else {
                    throw OpenGoldenError.invalidJson("Unterminated JSON array.")
                }
                let next = bytes[index]
                if next == 0x5D { // ']'
                    index += 1
                    return .array(list)
                } else if next == 0x2C { // ','
                    index += 1
                } else {
                    throw OpenGoldenError.invalidJson(
                        "Expected ',' or ']' in JSON array at offset \(index)."
                    )
                }
            }
        }

        private mutating func parseString() throws -> String {
            index += 1 // consume opening '"'
            var utf8Buffer: [UInt8] = []
            let start = index

            while index < bytes.count {
                let b = bytes[index]
                if b == 0x22 { // closing '"'
                    let str: String
                    if utf8Buffer.isEmpty {
                        str = String(decoding: bytes[start..<index], as: UTF8.self)
                    } else {
                        str = String(decoding: utf8Buffer, as: UTF8.self)
                    }
                    index += 1
                    return str
                } else if b < 0x20 {
                    throw OpenGoldenError.invalidJson(
                        "Unescaped control character 0x\(String(b, radix: 16)) in JSON string."
                    )
                } else if b == 0x5C { // '\'
                    if utf8Buffer.isEmpty && index > start {
                        utf8Buffer.append(contentsOf: bytes[start..<index])
                    }
                    index += 1
                    guard index < bytes.count else {
                        throw OpenGoldenError.invalidJson("Unterminated escape sequence in JSON string.")
                    }
                    let esc = bytes[index]
                    index += 1
                    switch esc {
                    case 0x22: utf8Buffer.append(0x22) // \"
                    case 0x5C: utf8Buffer.append(0x5C) // \\
                    case 0x2F: utf8Buffer.append(0x2F) // \/
                    case 0x62: utf8Buffer.append(0x08) // \b
                    case 0x66: utf8Buffer.append(0x0C) // \f
                    case 0x6E: utf8Buffer.append(0x0A) // \n
                    case 0x72: utf8Buffer.append(0x0D) // \r
                    case 0x74: utf8Buffer.append(0x09) // \t
                    case 0x75: // \uXXXX
                        let firstUnit = try parseHex4()
                        let scalar: Unicode.Scalar
                        if (0xD800...0xDBFF).contains(firstUnit) {
                            // High surrogate: must be followed by \uDC00...\uDFFF.
                            guard index + 1 < bytes.count
                                && bytes[index] == 0x5C
                                && bytes[index + 1] == 0x75
                            else {
                                throw OpenGoldenError.invalidJson(
                                    "Unpaired high UTF-16 surrogate in JSON string."
                                )
                            }
                            index += 2
                            let secondUnit = try parseHex4()
                            guard (0xDC00...0xDFFF).contains(secondUnit) else {
                                throw OpenGoldenError.invalidJson(
                                    "Invalid low UTF-16 surrogate in JSON string."
                                )
                            }
                            let codePoint = 0x10000
                                + ((UInt32(firstUnit) - 0xD800) << 10)
                                + (UInt32(secondUnit) - 0xDC00)
                            guard let combined = Unicode.Scalar(codePoint) else {
                                throw OpenGoldenError.invalidJson("Invalid Unicode scalar.")
                            }
                            scalar = combined
                        } else if (0xDC00...0xDFFF).contains(firstUnit) {
                            throw OpenGoldenError.invalidJson(
                                "Unpaired low UTF-16 surrogate in JSON string."
                            )
                        } else {
                            guard let s = Unicode.Scalar(UInt32(firstUnit)) else {
                                throw OpenGoldenError.invalidJson("Invalid Unicode scalar.")
                            }
                            scalar = s
                        }
                        utf8Buffer.append(contentsOf: String(scalar).utf8)
                    default:
                        throw OpenGoldenError.invalidJson(
                            "Invalid escape character in JSON string."
                        )
                    }
                } else {
                    if !utf8Buffer.isEmpty {
                        utf8Buffer.append(b)
                    }
                    index += 1
                }
            }

            throw OpenGoldenError.invalidJson("Unterminated JSON string.")
        }

        private mutating func parseHex4() throws -> UInt16 {
            guard index + 4 <= bytes.count else {
                throw OpenGoldenError.invalidJson("Truncated \\uXXXX escape in JSON string.")
            }
            var value: UInt16 = 0
            for _ in 0..<4 {
                let b = bytes[index]
                index += 1
                let digit: UInt16
                if b >= 0x30 && b <= 0x39 {
                    digit = UInt16(b - 0x30)
                } else if b >= 0x41 && b <= 0x46 {
                    digit = UInt16(b - 0x41 + 10)
                } else if b >= 0x61 && b <= 0x66 {
                    digit = UInt16(b - 0x61 + 10)
                } else {
                    throw OpenGoldenError.invalidJson("Invalid hex digit in \\uXXXX escape.")
                }
                value = (value << 4) | digit
            }
            return value
        }

        private mutating func parseNumber() throws -> JSONValue {
            let start = index
            var isFloat = false

            if bytes[index] == 0x2D { // '-'
                index += 1
                guard index < bytes.count else {
                    throw OpenGoldenError.invalidJson("Invalid JSON number: lone '-'.")
                }
            }

            if bytes[index] == 0x30 { // '0'
                index += 1
                if index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    throw OpenGoldenError.invalidJson("Invalid JSON number: leading zero.")
                }
            } else if bytes[index] >= 0x31 && bytes[index] <= 0x39 {
                index += 1
                while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    index += 1
                }
            } else {
                throw OpenGoldenError.invalidJson("Invalid JSON number at offset \(index).")
            }

            if index < bytes.count && bytes[index] == 0x2E { // '.'
                isFloat = true
                index += 1
                guard index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 else {
                    throw OpenGoldenError.invalidJson("Invalid JSON number: missing fractional digits.")
                }
                while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    index += 1
                }
            }

            if index < bytes.count && (bytes[index] == 0x65 || bytes[index] == 0x45) { // 'e' or 'E'
                isFloat = true
                index += 1
                if index < bytes.count && (bytes[index] == 0x2B || bytes[index] == 0x2D) {
                    index += 1
                }
                guard index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 else {
                    throw OpenGoldenError.invalidJson("Invalid JSON number: missing exponent digits.")
                }
                while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    index += 1
                }
            }

            let token = String(decoding: bytes[start..<index], as: UTF8.self)
            if !isFloat, let intVal = Int64(token) {
                return .integer(intVal)
            }
            guard let doubleVal = Double(token), doubleVal.isFinite else {
                throw OpenGoldenError.invalidJson("Non-finite or out-of-range JSON number '\(token)'.")
            }
            return .double(doubleVal)
        }
    }

    // MARK: - Compact RFC 8259 Serializer

    private static func writeValue(_ value: JSONValue, to out: inout [UInt8]) throws {
        switch value {
        case .null:
            out.append(contentsOf: [0x6E, 0x75, 0x6C, 0x6C]) // null
        case .bool(let b):
            if b {
                out.append(contentsOf: [0x74, 0x72, 0x75, 0x65]) // true
            } else {
                out.append(contentsOf: [0x66, 0x61, 0x6C, 0x73, 0x65]) // false
            }
        case .integer(let i):
            out.append(contentsOf: String(i).utf8)
        case .double(let d):
            guard d.isFinite else {
                throw OpenGoldenError.validationError(
                    "Cannot serialize non-finite floating-point number to JSON."
                )
            }
            let normalized = (d == 0.0) ? 0.0 : d
            out.append(contentsOf: String(normalized).utf8)
        case .string(let s):
            writeString(s, to: &out)
        case .array(let items):
            out.append(0x5B) // '['
            for (i, item) in items.enumerated() {
                if i > 0 { out.append(0x2C) } // ','
                try writeValue(item, to: &out)
            }
            out.append(0x5D) // ']'
        case .object(let dict):
            out.append(0x7B) // '{'
            let sortedKeys = dict.keys.sorted()
            for (i, key) in sortedKeys.enumerated() {
                if i > 0 { out.append(0x2C) } // ','
                writeString(key, to: &out)
                out.append(0x3A) // ':'
                if let val = dict[key] {
                    try writeValue(val, to: &out)
                }
            }
            out.append(0x7D) // '}'
        }
    }

    private static let hexDigits: [UInt8] = Array("0123456789abcdef".utf8)

    private static func writeString(_ string: String, to out: inout [UInt8]) {
        out.append(0x22) // '"'
        for byte in string.utf8 {
            switch byte {
            case 0x22: out.append(contentsOf: [0x5C, 0x22]) // \"
            case 0x5C: out.append(contentsOf: [0x5C, 0x5C]) // \\
            case 0x08: out.append(contentsOf: [0x5C, 0x62]) // \b
            case 0x0C: out.append(contentsOf: [0x5C, 0x66]) // \f
            case 0x0A: out.append(contentsOf: [0x5C, 0x6E]) // \n
            case 0x0D: out.append(contentsOf: [0x5C, 0x72]) // \r
            case 0x09: out.append(contentsOf: [0x5C, 0x74]) // \t
            case 0x00..<0x20:
                out.append(contentsOf: [
                    0x5C, 0x75, 0x30, 0x30,
                    hexDigits[Int(byte >> 4)],
                    hexDigits[Int(byte & 0x0F)],
                ])
            default:
                out.append(byte)
            }
        }
        out.append(0x22) // '"'
    }
}
