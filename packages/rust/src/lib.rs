//! Pure-Rust, zero-dependency implementation of the [OpenGolden](https://opengolden.org)
//! v0.1.0 PNG metadata protocol for golden and snapshot testing.
//!
//! `open-golden` losslessly reads, writes, strips, and validates structured JSON
//! metadata embedded in standard PNG `iTXt` chunks (`"opengolden"`) without
//! decoding or re-encoding `IDAT` pixel data.

#![forbid(unsafe_code)]
#![warn(missing_docs)]

mod crc32;
mod error;
mod json;
mod model;
mod png;
mod validator;
mod zlib;

pub use crate::error::{OpenGoldenError, OpenGoldenErrorCode};
pub use crate::json::JsonValue;
pub use crate::model::{
    Environment, Extensions, FailureEntry, FailureReason, Generator, ImageEntry,
    OpenGoldenDocument, PixelRect, PixelSize, SceneType, TestCase, TextDirection, CHUNK_KEYWORD,
    DEFAULT_MAX_DECOMPRESSED_BYTES, SCHEMA_URI, SCHEMA_VERSION,
};
pub use crate::png::{
    has_metadata, has_metadata_file, read, read_file, read_file_with_limit, read_with_limit, strip,
    strip_file, validate, validate_png, validate_png_with_limit, write, write_file,
};
