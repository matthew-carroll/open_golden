# OpenGolden

Pure-C# (.NET 8), zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`OpenGolden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only the .NET 8 Base Class Library (`System.Buffers.Binary`, `System.IO.Compression`, `System.Text`, `System.Text.Json`).
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `compress: true`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection (default 64 MiB).
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, UTF-8/JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.

## Usage

```csharp
using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

byte[] pngBytes = File.ReadAllBytes("login_golden.png");

var document = new OpenGoldenDocument
{
    SceneType = SceneType.Golden,
    Name = "Login Screen",
    Environment = new OpenGoldenEnvironment
    {
        HostOs = "macos",
        SimulatedPlatform = "ios",
        DevicePixelRatio = 3.0,
        ColorScheme = "light",
    },
    Goldens =
    [
        new ImageEntry
        {
            Id = "default",
            Bounds = new PixelRect(0, 0, 390, 844),
        },
    ],
};

// Embed metadata losslessly (replaces any existing "opengolden" chunk).
byte[] updatedPng = OpenGoldenApi.Write(pngBytes, document);

// Read and validate metadata (returns null for plain PNGs).
OpenGoldenDocument? readBack = OpenGoldenApi.Read(updatedPng);
Console.WriteLine(readBack?.Name); // Login Screen

// Remove metadata while preserving all other PNG chunks byte-for-byte.
byte[] strippedPng = OpenGoldenApi.Strip(updatedPng);
Console.WriteLine(OpenGoldenApi.HasMetadata(strippedPng)); // False
```

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
