<div align="center">
  <h1>OpenGolden</h1>

  <p>Open standard for golden screenshot structure and comparison</p>

  <p>
    <a href="https://github.com/matthew-carroll/open_golden/actions/workflows/ci.yml"><img src="https://github.com/matthew-carroll/open_golden/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
    <a href="https://github.com/matthew-carroll/open_golden/releases"><img src="https://img.shields.io/github/v/release/matthew-carroll/open_golden" alt="Release"></a>
    <a href="LICENSE-MIT"><img src="https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue" alt="License: MIT OR Apache-2.0"></a>
  </p>

  <p>
    <a href="https://pub.dev/packages/open_golden"><img src="https://img.shields.io/pub/v/open_golden?label=pub.dev" alt="pub.dev"></a>
    <a href="https://www.npmjs.com/package/open-golden"><img src="https://img.shields.io/npm/v/open-golden?label=npm" alt="npm"></a>
    <a href="https://pypi.org/project/open-golden/"><img src="https://img.shields.io/pypi/v/open-golden?label=PyPI" alt="PyPI"></a>
    <a href="https://crates.io/crates/open-golden"><img src="https://img.shields.io/crates/v/open-golden?label=crates.io" alt="crates.io"></a>
    <a href="https://github.com/matthew-carroll/open_golden/releases"><img src="https://img.shields.io/github/v/tag/matthew-carroll/open_golden?label=SwiftPM" alt="SwiftPM"></a>
    <a href="https://central.sonatype.com/artifact/org.opengolden/open-golden"><img src="https://img.shields.io/maven-central/v/org.opengolden/open-golden?label=Maven%20Central" alt="Maven Central"></a>
    <a href="https://www.nuget.org/packages/OpenGolden"><img src="https://img.shields.io/nuget/v/OpenGolden?label=NuGet" alt="NuGet"></a>
  </p>

  <p>
    <a href="spec/SPEC.md">Specification</a> ·
    <a href="spec/schema/v0.1/opengolden.schema.json">JSON Schema</a> ·
    <a href="conformance/README.md">Conformance Suite</a> ·
    <a href="https://github.com/matthew-carroll/open_golden/releases">Releases</a>
  </p>
</div>

## Why OpenGolden?

Golden and snapshot tests save screenshots as plain PNGs—great for human eyes, but opaque to tools. A bare PNG cannot tell a test runner, CI bot, or visual review dashboard what platform, device, or theme produced it, where individual screens sit inside a multi-state gallery, or how to locate the expected, actual, and diff regions of a failure image.

Today, every test framework works around this with its own filename conventions, folder layouts, or fragile sidecar JSON files. Those conventions lock teams into framework-specific tooling and fall apart the moment a screenshot is moved or attached to a pull request.

**OpenGolden** defines a shared, open metadata standard carried inside the PNG itself. Every golden screenshot, multi-image gallery, and failure report becomes a single self-contained image that any test runner, CLI, or review tool can inspect—across languages and UI frameworks—without sidecar files.

## Multiple Goldens in a Single PNG

Instead of scattering dozens of separate PNG files for every theme, device, and UI state, OpenGolden makes it possible to save **multiple golden images inside a single PNG gallery**. Humans can review related states side by side in one file, while tools read each golden's exact pixel bounds and environment to crop, compare, and report failures individually:

<p align="center">
  <img src="assets/golden-scene-gallery.png" alt="Example OpenGolden golden scene gallery showing three login screen states (ios_light_default, ios_dark_default, android_light_error) inside a single 1200x640 PNG" width="100%">
</p>

<p align="center">
  <em>This gallery image is a real OpenGolden PNG—downloading it and reading it with any official package returns the metadata below.</em>
</p>

## How It Works

OpenGolden stores a compact, versioned JSON document inside a standard PNG text chunk (`iTXt`, keyword `"opengolden"`), leaving image pixels untouched. Any valid PNG without that chunk is still treated cleanly as a plain PNG:

```json
{
  "schemaVersion": "0.1.0",
  "sceneType": "golden",
  "name": "Login Screen States",
  "environment": {
    "hostOs": "macos",
    "devicePixelRatio": 3.0,
    "locale": "en-US"
  },
  "goldens": [
    {
      "id": "ios_light_default",
      "bounds": { "x": 48, "y": 104, "width": 340, "height": 472 },
      "environment": { "simulatedPlatform": "ios", "colorScheme": "light" }
    },
    {
      "id": "ios_dark_default",
      "bounds": { "x": 430, "y": 104, "width": 340, "height": 472 },
      "environment": { "simulatedPlatform": "ios", "colorScheme": "dark" }
    },
    {
      "id": "android_light_error",
      "bounds": { "x": 812, "y": 104, "width": 340, "height": 472 },
      "environment": { "simulatedPlatform": "android", "colorScheme": "light" }
    }
  ]
}
```

Candidate and failure scenes follow the same structure, capturing passing and failing states, diff metrics, sub-image bounds (golden, candidate, absolute diff, relative diff), and namespaced custom `extensions`.

## Designed to Stay Minimal

- **Lossless by design** — Official libraries read, write, strip, and validate `"opengolden"` chunks directly on PNG framing without decoding or re-encoding `IDAT` pixel data.
- **Clear scope boundary** — OpenGolden defines the metadata schema, wire format, and validation rules. Image rendering, cropping, and pixel-diff algorithms stay in the test frameworks and review tools built on top of it.
- **Pure-native across seven ecosystems** — Every official package uses its language standard library only (zero runtime dependencies, no C/FFI bindings) and passes the same [shared binary conformance suite](conformance/README.md).

## Official Packages

Pick your language for installation and usage examples:

| Language | Package | Registry | Guide |
| --- | --- | --- | --- |
| Dart | [`open_golden`](https://pub.dev/packages/open_golden) | pub.dev | [Dart README](packages/dart/README.md) |
| TypeScript | [`open-golden`](https://www.npmjs.com/package/open-golden) | npm | [TypeScript README](packages/typescript/README.md) |
| Python | [`open-golden`](https://pypi.org/project/open-golden/) | PyPI | [Python README](packages/python/README.md) |
| Rust | [`open-golden`](https://crates.io/crates/open-golden) | crates.io | [Rust README](packages/rust/README.md) |
| Swift | [`OpenGolden`](https://github.com/matthew-carroll/open_golden/releases) | SwiftPM | [Swift README](packages/swift/README.md) |
| Kotlin / JVM | [`org.opengolden:open-golden`](https://central.sonatype.com/artifact/org.opengolden/open-golden) | Maven Central | [Kotlin README](packages/kotlin/README.md) |
| .NET | [`OpenGolden`](https://www.nuget.org/packages/OpenGolden) | NuGet | [.NET README](packages/dotnet/README.md) |

## Specification & Conformance

- **[OpenGolden v0.1.0 Specification](spec/SPEC.md)** — PNG `iTXt` wire format, SemVer forward-compatibility rules, coordinate system, and full data model.
- **[JSON Schema (Draft 2020-12)](spec/schema/v0.1/opengolden.schema.json)** — Machine-readable schema for tooling and custom validators ([Changelog](spec/CHANGELOG.md)).
- **[Conformance Suite](conformance/README.md)** — Shared binary `.png` fixtures (`plain`, `valid`, `invalid`, and round-trip cases) that every implementation must pass.

## License

Dual-licensed under either the [MIT License](LICENSE-MIT) or the [Apache License, Version 2.0](LICENSE-APACHE), at your option.
