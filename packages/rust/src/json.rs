//! Strict RFC 8259 pure-Rust JSON value representation, parser, and compact serializer.

use std::collections::BTreeMap;
use std::fmt;

use crate::error::OpenGoldenError;

const MAX_NESTING_DEPTH: usize = 256;

/// Arbitrary RFC 8259 JSON value, keeping integers and floating-point numbers distinct.
#[derive(Debug, Clone, PartialEq)]
pub enum JsonValue {
    /// JSON `null`.
    Null,
    /// JSON boolean (`true` or `false`).
    Bool(bool),
    /// JSON integer (number literal without fractional part or exponent that fits in `i64`).
    Integer(i64),
    /// JSON floating-point number (number literal with fractional part or exponent).
    Float(f64),
    /// JSON UTF-8 string.
    String(String),
    /// JSON array.
    Array(Vec<JsonValue>),
    /// JSON object with deterministic key ordering.
    Object(BTreeMap<String, JsonValue>),
}

impl JsonValue {
    /// Parses a strict RFC 8259 JSON string into a [`JsonValue`].
    pub fn parse(input: &str) -> Result<Self, OpenGoldenError> {
        let mut parser = JsonParser::new(input);
        let value = parser.parse_value(0)?;
        parser.skip_whitespace();
        if !parser.is_eof() {
            return Err(OpenGoldenError::InvalidJson(format!(
                "Unexpected trailing token at byte offset {}.",
                parser.pos
            )));
        }
        Ok(value)
    }

    /// Serializes this value to compact RFC 8259 JSON (no insignificant whitespace).
    ///
    /// Returns [`OpenGoldenError::ValidationError`] if any nested [`JsonValue::Float`]
    /// is non-finite (`NaN` or `±Infinity`).
    pub fn to_compact_string(&self) -> Result<String, OpenGoldenError> {
        let mut out = String::new();
        self.write_compact(&mut out)?;
        Ok(out)
    }

    fn write_compact(&self, out: &mut String) -> Result<(), OpenGoldenError> {
        match self {
            Self::Null => out.push_str("null"),
            Self::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
            Self::Integer(n) => {
                out.push_str(&n.to_string());
            }
            Self::Float(f) => {
                if !f.is_finite() {
                    return Err(OpenGoldenError::ValidationError(
                        "Cannot serialize non-finite floating-point value to JSON.".to_string(),
                    ));
                }
                let normalized = if *f == 0.0 { 0.0 } else { *f };
                let s = normalized.to_string();
                out.push_str(&s);
                if !s.contains('.') && !s.contains('e') && !s.contains('E') {
                    out.push_str(".0");
                }
            }
            Self::String(s) => write_escaped_string(s, out),
            Self::Array(items) => {
                out.push('[');
                for (i, item) in items.iter().enumerate() {
                    if i > 0 {
                        out.push(',');
                    }
                    item.write_compact(out)?;
                }
                out.push(']');
            }
            Self::Object(map) => {
                out.push('{');
                for (i, (key, value)) in map.iter().enumerate() {
                    if i > 0 {
                        out.push(',');
                    }
                    write_escaped_string(key, out);
                    out.push(':');
                    value.write_compact(out)?;
                }
                out.push('}');
            }
        }
        Ok(())
    }

    /// Returns a reference to the underlying map if this value is a [`JsonValue::Object`].
    pub fn as_object(&self) -> Option<&BTreeMap<String, JsonValue>> {
        match self {
            Self::Object(map) => Some(map),
            _ => None,
        }
    }

    /// Returns a reference to the underlying slice if this value is a [`JsonValue::Array`].
    pub fn as_array(&self) -> Option<&[JsonValue]> {
        match self {
            Self::Array(items) => Some(items),
            _ => None,
        }
    }

    /// Returns the string slice if this value is a [`JsonValue::String`].
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Self::String(s) => Some(s),
            _ => None,
        }
    }

    /// Returns the boolean if this value is a [`JsonValue::Bool`].
    pub fn as_bool(&self) -> Option<bool> {
        match self {
            Self::Bool(b) => Some(*b),
            _ => None,
        }
    }

    /// Returns the integer if this value is a [`JsonValue::Integer`].
    pub fn as_i64(&self) -> Option<i64> {
        match self {
            Self::Integer(n) => Some(*n),
            _ => None,
        }
    }

    /// Returns a finite `f64` if this value is [`JsonValue::Integer`] or a finite [`JsonValue::Float`].
    pub fn as_finite_f64(&self) -> Option<f64> {
        match self {
            Self::Integer(n) => Some(*n as f64),
            Self::Float(f) if f.is_finite() => Some(*f),
            _ => None,
        }
    }
}

impl fmt::Display for JsonValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self.to_compact_string() {
            Ok(s) => f.write_str(&s),
            Err(_) => f.write_str("<non-finite JSON value>"),
        }
    }
}

fn write_escaped_string(s: &str, out: &mut String) {
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\u{08}' => out.push_str("\\b"),
            '\u{0C}' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                use std::fmt::Write;
                let _ = write!(out, "\\u{:04x}", c as u32);
            }
            c => out.push(c),
        }
    }
    out.push('"');
}

struct JsonParser<'a> {
    src: &'a str,
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonParser<'a> {
    fn new(src: &'a str) -> Self {
        Self {
            src,
            bytes: src.as_bytes(),
            pos: 0,
        }
    }

    fn is_eof(&self) -> bool {
        self.pos >= self.bytes.len()
    }

    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn skip_whitespace(&mut self) {
        while let Some(b) = self.peek() {
            if matches!(b, b' ' | b'\t' | b'\n' | b'\r') {
                self.pos += 1;
            } else {
                break;
            }
        }
    }

    fn err(&self, msg: impl Into<String>) -> OpenGoldenError {
        OpenGoldenError::InvalidJson(msg.into())
    }

    fn parse_value(&mut self, depth: usize) -> Result<JsonValue, OpenGoldenError> {
        if depth > MAX_NESTING_DEPTH {
            return Err(self.err("JSON nesting depth exceeds maximum allowed limit."));
        }
        self.skip_whitespace();
        let b = self
            .peek()
            .ok_or_else(|| self.err("Unexpected end of JSON input."))?;
        match b {
            b'{' => self.parse_object(depth + 1),
            b'[' => self.parse_array(depth + 1),
            b'"' => self.parse_string().map(JsonValue::String),
            b't' => self.parse_literal(b"true", JsonValue::Bool(true)),
            b'f' => self.parse_literal(b"false", JsonValue::Bool(false)),
            b'n' => self.parse_literal(b"null", JsonValue::Null),
            b'-' | b'0'..=b'9' => self.parse_number(),
            _ => Err(self.err(format!(
                "Unexpected character 0x{b:02x} at byte offset {}.",
                self.pos
            ))),
        }
    }

    fn parse_literal(
        &mut self,
        expected: &[u8],
        value: JsonValue,
    ) -> Result<JsonValue, OpenGoldenError> {
        if self.bytes[self.pos..].starts_with(expected) {
            self.pos += expected.len();
            Ok(value)
        } else {
            Err(self.err(format!("Invalid JSON literal at byte offset {}.", self.pos)))
        }
    }

    fn parse_object(&mut self, depth: usize) -> Result<JsonValue, OpenGoldenError> {
        debug_assert_eq!(self.peek(), Some(b'{'));
        self.pos += 1;
        self.skip_whitespace();

        let mut map = BTreeMap::new();
        if self.peek() == Some(b'}') {
            self.pos += 1;
            return Ok(JsonValue::Object(map));
        }

        loop {
            self.skip_whitespace();
            if self.peek() != Some(b'"') {
                return Err(self.err(format!(
                    "Expected string key in JSON object at byte offset {}.",
                    self.pos
                )));
            }
            let key = self.parse_string()?;
            self.skip_whitespace();
            if self.peek() != Some(b':') {
                return Err(self.err(format!(
                    "Expected ':' after object key at byte offset {}.",
                    self.pos
                )));
            }
            self.pos += 1;
            let value = self.parse_value(depth)?;
            map.insert(key, value);

            self.skip_whitespace();
            match self.peek() {
                Some(b',') => {
                    self.pos += 1;
                }
                Some(b'}') => {
                    self.pos += 1;
                    return Ok(JsonValue::Object(map));
                }
                _ => {
                    return Err(self.err(format!(
                        "Expected ',' or '}}' in JSON object at byte offset {}.",
                        self.pos
                    )));
                }
            }
        }
    }

    fn parse_array(&mut self, depth: usize) -> Result<JsonValue, OpenGoldenError> {
        debug_assert_eq!(self.peek(), Some(b'['));
        self.pos += 1;
        self.skip_whitespace();

        let mut items = Vec::new();
        if self.peek() == Some(b']') {
            self.pos += 1;
            return Ok(JsonValue::Array(items));
        }

        loop {
            let value = self.parse_value(depth)?;
            items.push(value);
            self.skip_whitespace();
            match self.peek() {
                Some(b',') => {
                    self.pos += 1;
                }
                Some(b']') => {
                    self.pos += 1;
                    return Ok(JsonValue::Array(items));
                }
                _ => {
                    return Err(self.err(format!(
                        "Expected ',' or ']' in JSON array at byte offset {}.",
                        self.pos
                    )));
                }
            }
        }
    }

    fn parse_string(&mut self) -> Result<String, OpenGoldenError> {
        debug_assert_eq!(self.peek(), Some(b'"'));
        self.pos += 1;
        let mut out = String::new();
        let mut chunk_start = self.pos;

        while self.pos < self.bytes.len() {
            let b = self.bytes[self.pos];
            match b {
                b'"' => {
                    out.push_str(&self.src[chunk_start..self.pos]);
                    self.pos += 1;
                    return Ok(out);
                }
                b'\\' => {
                    out.push_str(&self.src[chunk_start..self.pos]);
                    self.pos += 1;
                    let esc = self
                        .peek()
                        .ok_or_else(|| self.err("Unterminated escape sequence in JSON string."))?;
                    self.pos += 1;
                    match esc {
                        b'"' => out.push('"'),
                        b'\\' => out.push('\\'),
                        b'/' => out.push('/'),
                        b'b' => out.push('\u{08}'),
                        b'f' => out.push('\u{0C}'),
                        b'n' => out.push('\n'),
                        b'r' => out.push('\r'),
                        b't' => out.push('\t'),
                        b'u' => {
                            let code_unit = self.parse_hex4()?;
                            if (0xD800..=0xDBFF).contains(&code_unit) {
                                // High surrogate: must be immediately followed by \uXXXX low surrogate.
                                if !self.bytes[self.pos..].starts_with(b"\\u") {
                                    return Err(self.err(
                                        "Unpaired high UTF-16 surrogate escape in JSON string.",
                                    ));
                                }
                                self.pos += 2;
                                let low = self.parse_hex4()?;
                                if !(0xDC00..=0xDFFF).contains(&low) {
                                    return Err(self.err(
                                        "High UTF-16 surrogate not followed by a valid low surrogate.",
                                    ));
                                }
                                let code_point = 0x10000
                                    + ((u32::from(code_unit - 0xD800)) << 10)
                                    + u32::from(low - 0xDC00);
                                let ch = char::from_u32(code_point).ok_or_else(|| {
                                    self.err("Invalid Unicode scalar value from surrogate pair.")
                                })?;
                                out.push(ch);
                            } else if (0xDC00..=0xDFFF).contains(&code_unit) {
                                return Err(self
                                    .err("Unpaired low UTF-16 surrogate escape in JSON string."));
                            } else {
                                let ch = char::from_u32(u32::from(code_unit)).ok_or_else(|| {
                                    self.err("Invalid Unicode escape code point.")
                                })?;
                                out.push(ch);
                            }
                        }
                        _ => {
                            return Err(self.err(format!(
                                "Invalid escape sequence '\\{}' in JSON string.",
                                esc as char
                            )));
                        }
                    }
                    chunk_start = self.pos;
                }
                0x00..=0x1F => {
                    return Err(self.err(format!(
                        "Unescaped control character 0x{b:02x} in JSON string at byte offset {}.",
                        self.pos
                    )));
                }
                _ => {
                    self.pos += 1;
                }
            }
        }

        Err(self.err("Unterminated JSON string literal."))
    }

    fn parse_hex4(&mut self) -> Result<u16, OpenGoldenError> {
        if self.bytes.len() - self.pos < 4 {
            return Err(self.err("Truncated \\uXXXX escape sequence in JSON string."));
        }
        let mut value: u16 = 0;
        for i in 0..4 {
            let digit = match self.bytes[self.pos + i] {
                b'0'..=b'9' => u16::from(self.bytes[self.pos + i] - b'0'),
                b'a'..=b'f' => u16::from(self.bytes[self.pos + i] - b'a' + 10),
                b'A'..=b'F' => u16::from(self.bytes[self.pos + i] - b'A' + 10),
                _ => {
                    return Err(self.err("Invalid hexadecimal digit in \\uXXXX escape sequence."));
                }
            };
            value = (value << 4) | digit;
        }
        self.pos += 4;
        Ok(value)
    }

    fn parse_number(&mut self) -> Result<JsonValue, OpenGoldenError> {
        let start = self.pos;
        if self.peek() == Some(b'-') {
            self.pos += 1;
        }

        match self.peek() {
            Some(b'0') => {
                self.pos += 1;
                if matches!(self.peek(), Some(b'0'..=b'9')) {
                    return Err(self.err("Leading zeros are not permitted in JSON numbers."));
                }
            }
            Some(b'1'..=b'9') => {
                self.pos += 1;
                while matches!(self.peek(), Some(b'0'..=b'9')) {
                    self.pos += 1;
                }
            }
            _ => {
                return Err(self.err(format!("Invalid JSON number at byte offset {start}.")));
            }
        }

        let mut is_float = false;

        if self.peek() == Some(b'.') {
            is_float = true;
            self.pos += 1;
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return Err(self.err("Expected digit after decimal point in JSON number."));
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }

        if matches!(self.peek(), Some(b'e' | b'E')) {
            is_float = true;
            self.pos += 1;
            if matches!(self.peek(), Some(b'+' | b'-')) {
                self.pos += 1;
            }
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return Err(self.err("Expected digit in JSON number exponent."));
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }

        let slice = &self.src[start..self.pos];
        if !is_float {
            if let Ok(n) = slice.parse::<i64>() {
                return Ok(JsonValue::Integer(n));
            }
        }

        let f = slice
            .parse::<f64>()
            .map_err(|_| self.err(format!("Invalid floating-point number '{slice}'.")))?;
        if !f.is_finite() {
            return Err(self.err(format!("Out-of-range JSON number '{slice}'.")));
        }
        Ok(JsonValue::Float(f))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_surrogate_pairs_and_escapes() {
        let val = JsonValue::parse(r#""Hello \uD83D\uDE80 \n\t\"\\\/""#).unwrap();
        assert_eq!(val, JsonValue::String("Hello 🚀 \n\t\"\\/".to_string()));
    }

    #[test]
    fn rejects_lone_surrogates_and_bad_syntax() {
        assert!(JsonValue::parse(r#""\uD83D""#).is_err());
        assert!(JsonValue::parse(r#""\uDE80""#).is_err());
        assert!(JsonValue::parse(r#""\uD83D\u0041""#).is_err());
        assert!(JsonValue::parse("[1, 2,]").is_err());
        assert!(JsonValue::parse("{\"a\": 1,}").is_err());
        assert!(JsonValue::parse("01").is_err());
        assert!(JsonValue::parse("+1").is_err());
        assert!(JsonValue::parse(".5").is_err());
        assert!(JsonValue::parse("1.").is_err());
        assert!(JsonValue::parse("\"raw\nnewline\"").is_err());
    }

    #[test]
    fn distinguishes_integer_and_float() {
        assert_eq!(JsonValue::parse("42").unwrap(), JsonValue::Integer(42));
        assert_eq!(JsonValue::parse("1.5").unwrap(), JsonValue::Float(1.5));
        assert_eq!(JsonValue::parse("2.0").unwrap(), JsonValue::Float(2.0));
    }
}
