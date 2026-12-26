# org.opengolden:open-golden

Pure-Kotlin (JVM), zero-runtime-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`open-golden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only `kotlin-stdlib` and the JDK standard library (`java.util.zip`, `java.nio`). No third-party JSON or image libraries required.
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `compress = true`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection (64 MiB default limit).
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, strict UTF-8 and RFC 8259 JSON, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.
- **JVM 17+ compatible** — compiled to JVM 17 bytecode with Java-friendly `@JvmStatic` / `@JvmOverloads` entry points.

## Usage

```kotlin
import java.nio.file.Files
import java.nio.file.Path
import org.opengolden.Environment
import org.opengolden.ImageEntry
import org.opengolden.OpenGolden
import org.opengolden.OpenGoldenDocument
import org.opengolden.PixelRect
import org.opengolden.SceneType

fun main() {
    val pngBytes = Files.readAllBytes(Path.of("login_golden.png"))

    val document = OpenGoldenDocument(
        sceneType = SceneType.GOLDEN,
        name = "Login Screen",
        environment = Environment(
            hostOs = "macos",
            simulatedPlatform = "android",
            devicePixelRatio = 3.0,
            colorScheme = "light",
        ),
        goldens = listOf(
            ImageEntry(
                id = "default",
                bounds = PixelRect(x = 0, y = 0, width = 390, height = 844),
            ),
        ),
    )

    // Embed metadata losslessly (replaces any existing "opengolden" chunk).
    val updatedPng = OpenGolden.write(pngBytes, document)

    // Read and validate metadata (returns null for plain PNGs).
    val readBack = OpenGolden.read(updatedPng)
    println(readBack?.name) // Login Screen

    // Remove metadata while preserving all other PNG chunks byte-for-byte.
    val strippedPng = OpenGolden.strip(updatedPng)
    println(OpenGolden.hasMetadata(strippedPng)) // false
}
```

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
