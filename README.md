# OpenGolden

**OpenGolden** is an open, cross-platform PNG metadata protocol for golden and snapshot testing.

OpenGolden embeds structured, versioned JSON metadata directly inside PNG files using a lossless `iTXt` chunk (`"opengolden"`), enabling self-contained single-shot goldens, multi-image galleries, failure reports, provenance, rendering environment details, and namespaced extensions — without sidecar files.

## Scope

OpenGolden is intentionally focused and minimal:

- **In scope:** Defining the OpenGolden metadata schema and losslessly reading, writing, stripping, and validating `"opengolden"` metadata inside PNG files (walking PNG chunks without decoding `IDAT` pixel data).
- **Out of scope:** Pixel decoding, image cropping, image rendering, and visual diff analysis. Those responsibilities belong to test frameworks, CLIs, and visual review tools built on top of OpenGolden.

## Specification

- [OpenGolden v0.1.0 Specification](spec/SPEC.md)
- [JSON Schema (Draft 2020-12)](spec/schema/v0.1/opengolden.schema.json)
- [Specification Changelog](spec/CHANGELOG.md)
- Conformance Suite (`conformance/` — shared binary `.png` fixtures that every implementation must pass)

## Packages

Every official package is pure-native with zero external runtime dependencies (standard library only — no C/FFI bindings):

| Language | Registry | Package | Path |
| --- | --- | --- | --- |
| Dart | pub.dev | `open_golden` | [`packages/dart/`](packages/dart/) |
| Kotlin | Maven Central | `org.opengolden:open-golden` | [`packages/kotlin/`](packages/kotlin/) |
| Swift | Swift Package Manager | `OpenGolden` | [`packages/swift/`](packages/swift/) |
| Rust | crates.io | `open-golden` | [`packages/rust/`](packages/rust/) |
| TypeScript | npm | `open-golden` | [`packages/typescript/`](packages/typescript/) |
| Python | PyPI | `open-golden` (`open_golden`) | [`packages/python/`](packages/python/) |
| .NET | NuGet | `OpenGolden` | [`packages/dotnet/`](packages/dotnet/) |

## Repository Structure

```text
open_golden/
├── spec/
│   ├── SPEC.md
│   ├── CHANGELOG.md
│   └── schema/v0.1/opengolden.schema.json
├── conformance/
│   ├── README.md
│   ├── tests.json
│   └── fixtures/{plain,valid,invalid}/
├── tools/
│   └── generate_fixtures/
├── packages/
│   ├── dart/
│   ├── kotlin/
│   ├── swift/
│   ├── rust/
│   ├── typescript/
│   ├── python/
│   └── dotnet/
└── .github/workflows/
```

## License

Licensed under either of:

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <https://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in the work by you, as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
