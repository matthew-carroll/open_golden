# OpenGolden Specification Changelog

All notable changes to the OpenGolden protocol specification and JSON Schema are documented in this file.

## [0.1.0] - Unreleased (Draft)

### Added
- Lossless PNG `iTXt` wire format using keyword `"opengolden"` with uncompressed (`0`, default) and RFC 1950 zlib-compressed (`1`, opt-in) payloads, CRC-32 validation, byte-for-byte preservation of non-`"opengolden"` chunks, and replace-on-write semantics.
- 3-part SemVer schema versioning (`schemaVersion`: `"0.1.0"`) using first-non-zero compatibility (`0.1.x` additive/forward-compatible; `0.2.0` breaking; `1.x.y` additive once stable) with unknown-field tolerance.
- Domain-named scene model with `sceneType` (`"golden"`, `"candidate"`, `"failure"`), pairing `"golden"` with `goldens[]`, `"candidate"` with `candidates[]`, and `"failure"` with `passes[]` and `failures[]`.
- Single universal `ImageEntry` type across `goldens`, `candidates`, `passes`, and failure comparison sub-images (`golden`, `candidate`, `diffAbsolute`, `diffRelative`), enabling independent `environment` tracking per image (e.g., macOS golden vs. Linux candidate).
- Single PNG-canvas coordinate frame using integer `PixelRect` bounding boxes validated against `IHDR` dimensions.
- Structured `generator`, `testCase` (`file`, `suite`, `name`), and `environment` metadata (with root-to-image environment inheritance).
- Namespaced custom `extensions` support at document, image, and failure levels (`org.opengolden.*` reserved for future official extensions).
- JSON Schema Draft 2020-12 definition at `spec/schema/v0.1/opengolden.schema.json`.
