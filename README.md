<div align="center">
  <h1>OpenGolden</h1>

  <p>Open standard for golden test screenshots</p>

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
    <a href="https://github.com/matthew-carroll/open_golden/releases">Releases</a>
  </p>
</div>

## Why Golden Tests?
In the AI agentic world, golden tests are more valuable than ever.

Golden tests take screenshots of your app to make sure that AI agents don't accidentally remove the password field from your login screen, or disable dark mode, or replace all of your English labels with French words.

Of course, the same safety net is useful for human programmers, too. But in the age of AI, this safety net is mandatory.

## Why OpenGolden?
Every framework and platform has its golden/screenshot test tools. But they have their problems:

 * Different for every platform, in a world where we're using AI to delivery on every platform.
 * One golden image per file, which turns into hundreds of files, and makes an absolute mess for the developers who review those goldens.
 * Poor tooling for investigating golden test failures, leaving it up to developers to painstakingly inspect tiny pixel differences across dozens of golden failures.
 
 **OpenGolden** delivers a foundation to solve these problems, in the form of a free and open protocol:
 
  * A cross-platform protocol for describing what's in a golden scene, and when/where/how it was generated.
  * Publicly available packages to read/write the OpenGolden protocol: Swift, Kotlin, Typescript, Python, Flutter/Dart, and .NET/C#.
  * Supports any number of golden images within a single PNG file.
  * The protocol sits in PNG metadata, so you don't have to maintain any new/separate configuration files. It just works.

<p align="center">
  <img src="assets/golden-scene-gallery.png" alt="Example golden scene gallery containing three login screen states inside a single PNG" width="100%">
</p>

<p align="center">
  <em>Three golden screenshots saved in one PNG—each screenshot is listed in the PNG metadata.</em>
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
      "bounds": { "x": 48, "y": 104, "width": 340, "height": 484 },
      "environment": { "simulatedPlatform": "ios", "colorScheme": "light" }
    },
    {
      "id": "ios_dark_default",
      "bounds": { "x": 430, "y": 104, "width": 340, "height": 484 },
      "environment": { "simulatedPlatform": "ios", "colorScheme": "dark" }
    },
    {
      "id": "android_light_error",
      "bounds": { "x": 812, "y": 104, "width": 340, "height": 484 },
      "environment": { "simulatedPlatform": "android", "colorScheme": "light" }
    }
  ]
}
```

Because OpenGolden images can contain multiple golden screenshots, each PNG image is called a "golden scene". It's no longer just a "golden image". Golden scenes include IDs and bounding boxes for every individual golden screenshot. Each golden screenshot also includes the platform that painted it (which is critical for evaluating the cause of failures).

When a test fails, it produces a "failure scene", which includes the original golden screenshots, the failing candidate, and pixel diffs between the two. Failure scene metadata includes various additional data points to help identify the significance of each failure.

## Designed to Stay Minimal

- **Safe editing** — Official libraries read, write, strip, and validate `"opengolden"` chunks directly on PNG framing without decoding or re-encoding `IDAT` pixel data.
- **No painting** — OpenGolden defines the metadata schema, wire format, and validation rules. Image rendering, cropping, and pixel-diff algorithms stay in the test frameworks and review tools built on top of it.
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
