<div align="center">
  <h1>OpenGolden</h1>

  <p>An open PNG metadata protocol that turns golden test screenshots into self-contained, cross-platform artifacts—no sidecar files required.</p>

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

## Inside an OpenGolden PNG

OpenGolden embeds structured, versioned JSON inside a standard PNG `iTXt` chunk (`"opengolden"`)—so test runners, CLIs, and visual review tools can inspect any golden or failure image without tracking companion files:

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
      "id": "ios_light",
      "bounds": { "x": 24, "y": 24, "width": 390, "height": 844 },
      "environment": { "simulatedPlatform": "ios", "colorScheme": "light" }
    },
    {
      "id": "android_dark",
      "bounds": { "x": 438, "y": 24, "width": 412, "height": 915 },
      "environment": { "simulatedPlatform": "android", "colorScheme": "dark" }
    }
  ]
}
```

Any valid PNG without an `"opengolden"` chunk is treated cleanly as a plain PNG, and every official writer preserves `IDAT` pixels and all other chunks byte-for-byte.

## Built to Stay Minimal

- **Self-contained scenes** — Supports single-shot goldens, multi-image galleries, failure reports (`passes` + `failures` with diff bounds), rendering environments, and namespaced `extensions` inside the PNG itself.
- **Lossless chunk operations** — Reads, writes, strips, and validates `"opengolden"` chunks directly from PNG framing without decoding or re-encoding `IDAT` image data.
- **Strict scope boundary** — OpenGolden owns the wire format, schema, and validation. Pixel decoding, rendering, cropping, and visual diff algorithms belong to test frameworks and review tools built on top of it.
- **Pure-native & conformance-tested** — Every official library uses its language standard library only (zero runtime dependencies, no C/FFI bindings) and passes the same [shared binary conformance suite](conformance/README.md).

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
