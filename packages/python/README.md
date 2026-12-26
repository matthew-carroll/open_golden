# open-golden

Pure-Python, zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`open_golden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only the Python standard library (`json`, `struct`, `zlib`, `dataclasses`, `enum`, `pathlib`, `re`, `datetime`).
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `compress=True`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection (default `64 MiB` limit).
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, UTF-8/BOM/JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible & strictly typed** — tolerates unknown fields and future `0.1.x` patch versions, and ships a PEP 561 `py.typed` marker.

## Installation

```bash
pip install open-golden
```

Requires Python 3.9 or newer.

## Usage

```python
from pathlib import Path
import open_golden
from open_golden import (
    Environment,
    ImageEntry,
    OpenGoldenDocument,
    PixelRect,
    SceneType,
)

png_bytes = Path("login_golden.png").read_bytes()

document = OpenGoldenDocument(
    scene_type=SceneType.GOLDEN,
    name="Login Screen",
    environment=Environment(
        host_os="macos",
        simulated_platform="ios",
        device_pixel_ratio=3.0,
        color_scheme="light",
    ),
    goldens=[
        ImageEntry(
            id="default",
            bounds=PixelRect(x=0, y=0, width=390, height=844),
        ),
    ],
)

# Embed metadata losslessly (replaces any existing "opengolden" chunk).
updated_png = open_golden.write(png_bytes, document)

# Read and validate metadata (returns None for plain PNGs).
read_back = open_golden.read(updated_png)
assert read_back is not None
print(read_back.name)  # Login Screen

# Remove metadata while preserving all other PNG chunks byte-for-byte.
stripped_png = open_golden.strip(updated_png)
print(open_golden.has_metadata(stripped_png))  # False
```

Convenience file helpers (`read_file`, `write_file`, `strip_file`, `has_metadata_file`) are also provided for working directly with file paths.

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
