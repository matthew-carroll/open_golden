# open-golden

Pure-Rust, zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`open-golden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero dependencies** — uses only the Rust standard library (`std`) with `#![forbid(unsafe_code)]`, including self-contained RFC 1950 zlib / RFC 1951 DEFLATE, IEEE 802.3 CRC-32, and strict RFC 8259 JSON codecs.
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `compress = true`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection (64 MiB default cap).
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, UTF-8/JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.

## Usage

```rust
use open_golden::{
    Environment, ImageEntry, OpenGoldenDocument, PixelRect, SceneType,
};

fn example(png_bytes: &[u8]) -> Result<(), open_golden::OpenGoldenError> {
    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.name = Some("Login Screen".to_string());
    doc.environment = Some(Environment {
        host_os: Some("macos".to_string()),
        simulated_platform: Some("ios".to_string()),
        device_pixel_ratio: Some(3.0),
        color_scheme: Some("light".to_string()),
        ..Default::default()
    });
    doc.goldens = Some(vec![ImageEntry {
        id: Some("default".to_string()),
        bounds: Some(PixelRect::new(0, 0, 390, 844)),
        ..Default::default()
    }]);

    // Embed metadata losslessly (replaces any existing "opengolden" chunk).
    let updated_png = open_golden::write(png_bytes, &doc, false)?;

    // Read and validate metadata (returns None for plain PNGs).
    let read_back = open_golden::read(&updated_png)?;
    assert_eq!(read_back.as_ref().and_then(|d| d.name.as_deref()), Some("Login Screen"));

    // Remove metadata while preserving all other PNG chunks byte-for-byte.
    let stripped_png = open_golden::strip(&updated_png)?;
    assert!(!open_golden::has_metadata(&stripped_png)?);
    Ok(())
}
```

## License

Dual-licensed under either the MIT License ([LICENSE-MIT](LICENSE-MIT)) or the Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE)), at your option.
