# OpenGolden Specification v0.1.0

**Status:** Draft (`0.1.0`)
**Canonical Schema URI:** `https://opengolden.org/schemas/v0.1/opengolden.schema.json`
**PNG `iTXt` Keyword:** `opengolden`
**License:** `MIT OR Apache-2.0`

---

## 1. Overview

**OpenGolden** is a vendor-neutral, cross-platform PNG metadata protocol for golden and snapshot testing. It defines:

1. A **lossless PNG wire format** that embeds UTF-8 JSON inside a standard PNG `iTXt` chunk without decoding or re-encoding pixel data.
2. A **lean, versioned core JSON schema** describing golden scenes, candidate scenes, failure scenes, generator and test-case metadata, rendering environments, and namespaced custom extensions.
3. **Validation and conformance rules** shared across all native language implementations.

### 1.1 Scope & Strict Boundary

OpenGolden strictly covers:

- Defining the metadata schema and wire format.
- Losslessly reading, writing, stripping, and validating `"opengolden"` metadata in PNG byte streams or files.

OpenGolden explicitly **excludes**:

- Pixel decoding (`IDAT` decompression or pixel format interpretation).
- Image cropping, compositing, or rendering.
- Pixel comparison or visual diff algorithms.

Test frameworks, CLIs, and visual review tools build those capabilities on top of OpenGolden. Domain-specific additions (such as animation timelines, UI focus/semantics trees, diff masks, or CI/VCS metadata) are designed to live in namespaced `extensions` rather than bloating the core protocol.

### 1.2 Normative Language

The key words **MUST**, **MUST NOT**, **REQUIRED**, **SHALL**, **SHALL NOT**, **SHOULD**, **SHOULD NOT**, **RECOMMENDED**, **MAY**, and **OPTIONAL** in this document are to be interpreted as described in [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119).

---

## 2. PNG Wire Format

### 2.1 PNG Container Validation

Every PNG input processed by an OpenGolden reader, writer, or stripper MUST satisfy basic PNG container framing:

1. **Signature:** Input MUST start with the exact 8-byte PNG signature:
   ```text
   89 50 4E 47 0D 0A 1A 0A
   ```
2. **Chunk Framing:** Starting at byte offset `8`, input consists of sequential chunks, each encoded as:
   - `length` — 4-byte unsigned big-endian integer (`0 <= length <= 0x7FFFFFFF`).
   - `type` — 4 raw ASCII bytes (e.g., `IHDR`, `iTXt`, `IDAT`, `IEND`).
   - `data` — `length` bytes.
   - `crc` — 4-byte unsigned big-endian ISO 3309 / IEEE 802.3 CRC-32 computed over `type || data` (polynomial `0xEDB88320`, initial value `0xFFFFFFFF`, final XOR `0xFFFFFFFF`).
   - Every chunk MUST fit completely within the input byte length (`offset + 12 + length <= inputLength`, computed without integer overflow).
3. **`IHDR` Header:** The first chunk MUST have type `IHDR` with `length == 13`. Its first 8 data bytes encode the PNG canvas `width` (bytes `0..4`, big-endian `uint32`) and `height` (bytes `4..8`, big-endian `uint32`). Both `width` and `height` MUST be `>= 1`.
4. **`IEND` Terminator:** The stream MUST contain an `IEND` chunk with `length == 0`. Readers MUST stop chunk traversal once `IEND` is reached.

Implementations MUST NOT decode `IDAT` chunks.

### 2.2 The `"opengolden"` `iTXt` Chunk

OpenGolden metadata is stored in a standard PNG `iTXt` chunk (ISO/IEC 15948 / W3C PNG) with the following data layout:

| Field | Format | Writer Requirement | Reader Requirement |
| --- | --- | --- | --- |
| Keyword | Exact ASCII bytes `6F 70 65 6E 67 6F 6C 64 65 6E` (`"opengolden"`) | MUST write `"opengolden"` | MUST match exact case-sensitive bytes |
| Null separator | 1 byte `0x00` | MUST write `0x00` | MUST require `0x00` |
| Compression flag | 1 byte | Default `0x00` (uncompressed); opt-in `0x01` (zlib) | MUST support `0x00` and `0x01`; MUST reject any other value |
| Compression method | 1 byte | MUST write `0x00` | MUST require `0x00` (reject non-zero) |
| Language tag | Null-terminated ASCII string | MUST write empty (`0x00`) | MUST advance past `0x00`; ignore value |
| Translated keyword | Null-terminated UTF-8 string | MUST write empty (`0x00`) | MUST advance past `0x00`; ignore value |
| Text | Remaining chunk bytes | UTF-8 JSON bytes (raw if flag `0`, RFC 1950 zlib if flag `1`) | Decode per flag; MUST validate UTF-8 and JSON |

#### 2.2.1 Non-`"opengolden"` Chunks

- **Other `iTXt` chunks:** Readers MUST inspect only the keyword prefix up to the first `0x00` byte to identify `"opengolden"` chunks. If a chunk's keyword does not match `"opengolden"` (or if it is any other chunk type such as `tEXt`, `zTXt`, `pHYs`, `sRGB`, `iCCP`, `IDAT`), readers MUST skip it without failing — even if that chunk uses Latin-1 characters, compression, or non-UTF-8 content.
- **Byte-for-byte preservation:** Writers and strippers MUST copy all non-`"opengolden"` chunks byte-for-byte verbatim (preserving exact chunk order, payload bytes, and original CRC bytes).

#### 2.2.2 Compression

- **Writers** MUST default to `compressionFlag = 0` (uncompressed UTF-8 JSON) and MUST provide an opt-in option to write `compressionFlag = 1` (RFC 1950 zlib-wrapped DEFLATE stream, `compressionMethod = 0`).
- **Readers** MUST transparently support both `compressionFlag = 0` and `compressionFlag = 1`.
- **Decompression safety:** Readers SHOULD enforce a configurable maximum decompressed payload size (RECOMMENDED default: `64 MiB` / `67,108,864` bytes) to protect against decompression bombs.

#### 2.2.3 CRC-32 Verification

- **Writers** MUST compute and write a valid CRC-32 for the emitted `"opengolden"` `iTXt` chunk.
- **Readers** MUST verify the CRC-32 of every `"opengolden"` `iTXt` chunk and MUST fail with a corrupted-chunk error if the computed CRC-32 does not match the stored 4-byte CRC.
- Readers are NOT required to verify CRC-32 on non-`"opengolden"` chunks (such as `IDAT`), avoiding unnecessary scanning of image payloads.

#### 2.2.4 Text Encoding & JSON Framing

- Decoded `text` bytes MUST be valid UTF-8 (strict decoding; invalid byte sequences MUST fail rather than silently inserting U+FFFD replacement characters).
- Decoded `text` MUST NOT begin with a UTF-8 Byte Order Mark (`EF BB BF`).
- Decoded `text` MUST parse as a valid RFC 8259 JSON **object** (arrays, primitives, and `null` at the root MUST be rejected).
- Writers SHOULD emit compact UTF-8 JSON (no insignificant whitespace) to minimize file overhead; readers MUST accept any valid RFC 8259 JSON formatting.

### 2.3 Cardinality, Placement, and Mutation Semantics

1. **Plain PNG (0 `"opengolden"` chunks):**
   - A valid PNG with zero `"opengolden"` `iTXt` chunks is NOT an error.
   - Readers MUST return absence (`null` / `None` / `nil` / `undefined` per host language conventions).
2. **Valid OpenGolden PNG (1 `"opengolden"` chunk):**
   - A valid OpenGolden PNG MUST contain at most one `"opengolden"` `iTXt` chunk.
3. **Duplicate `"opengolden"` chunks (>1):**
   - Readers MUST reject PNGs containing more than one `"opengolden"` `iTXt` chunk with a duplicate-metadata error.
4. **Write / Replace semantics:**
   - Writing OpenGolden metadata to a PNG MUST:
     1. Validate the input PNG framing (`signature`, `IHDR`, chunk bounds, `IEND`) and validate the metadata document against v0.1 rules (including canvas bounds against `IHDR`).
     2. Copy the 8-byte PNG signature and every non-`"opengolden"` chunk before `IEND` byte-for-byte in original order, removing all existing `"opengolden"` `iTXt` chunks.
     3. Insert the single newly encoded `"opengolden"` `iTXt` chunk immediately before the `IEND` chunk.
     4. Copy the `IEND` chunk byte-for-byte.
   - Writing metadata twice MUST replace the previous chunk rather than duplicating it.
5. **Strip / Remove semantics:**
   - Stripping OpenGolden metadata from a PNG MUST validate PNG framing and remove all `"opengolden"` `iTXt` chunks while preserving all other chunks byte-for-byte.
   - Stripping a plain PNG with no `"opengolden"` chunk MUST produce bytes identical to the input (up through `IEND`).

---

## 3. Schema Versioning & Forward Compatibility

Every OpenGolden document MUST include `"schemaVersion"` as a 3-part Semantic Version (`MAJOR.MINOR.PATCH`) string matching `^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$`.

Compatibility follows standard SemVer caret semantics — **breaking boundaries are defined by the first non-zero component**:

- **Current version:** `"0.1.0"`
- **Pre-1.0 (`0.y.z`, `y >= 1`):**
  - Incrementing `PATCH` (`0.1.0` → `0.1.1` → `0.1.2`) denotes strictly additive, backward-compatible changes (e.g., new optional fields). A `0.1` reader MUST accept any `"0.1.x"` version matching `^0\.1\.(0|[1-9][0-9]*)$`.
  - Incrementing `MINOR` (`0.1.x` → `0.2.0`) denotes a breaking schema change. A `0.1` reader MUST reject any other `0.y.*` or major version (e.g., `"0.2.0"`, `"1.0.0"`) with an unsupported-version error.
- **Post-1.0 (`x.y.z`, `x >= 1`):**
  - Incrementing `MINOR` or `PATCH` (`1.0.0` → `1.1.0`) denotes strictly additive, backward-compatible changes. A `1.x` reader MUST accept any `"1.*.*"`.
  - Incrementing `MAJOR` (`1.x.y` → `2.0.0`) denotes a breaking schema change.
- **Unknown properties:** Readers MUST tolerate (MUST NOT reject) unrecognized properties on any JSON object in the schema, including root, `ImageEntry`, `FailureEntry`, `Environment`, and nested objects.
- **`$schema` property:** Writers MAY include `"$schema": "https://opengolden.org/schemas/v0.1/opengolden.schema.json"`; writers SHOULD omit it by default to keep embedded chunks compact. Readers MUST tolerate it.

---

## 4. Data Model

The canonical machine-readable schema is [`spec/schema/v0.1/opengolden.schema.json`](schema/v0.1/opengolden.schema.json) (JSON Schema Draft 2020-12). All JSON property names use `camelCase`.

### 4.1 Coordinate System

OpenGolden v0.1 uses a **single coordinate system**: every `PixelRect` (`x`, `y`, `width`, `height` — integers with `x >= 0`, `y >= 0`, `width >= 1`, `height >= 1`) is measured in **physical PNG canvas pixels** with origin `(0, 0)` at the PNG's top-left corner, `+x` rightward, and `+y` downward.

Every `PixelRect` in a document (`goldens[*].bounds`, `candidates[*].bounds`, `passes[*].bounds`, and `failures[*].{golden, candidate, diffAbsolute, diffRelative}.bounds`) MUST lie completely within the PNG `IHDR` canvas:

- `x + width <= pngWidth`
- `y + height <= pngHeight`

### 4.2 Root Document (`OpenGoldenDocument`)

| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `schemaVersion` | `string` | **Yes** | `"0.1.0"` (v0.1 readers accept `^0\.1\.(0\|[1-9][0-9]*)$`) |
| `sceneType` | `enum` | **Yes** | `"golden"`, `"candidate"`, or `"failure"` |
| `name` | `string` | No | Short human-readable title (`minLength: 1`) |
| `description` | `string` | No | Human-readable description |
| `createdAt` | `string` | No | RFC 3339 / ISO 8601 timestamp (e.g., `"2026-01-15T12:00:00Z"`). Writers SHOULD omit volatile timestamps on version-controlled baseline goldens to avoid unnecessary VCS diffs. |
| `generator` | `Generator` | No | Tool & UI framework that produced the scene |
| `testCase` | `TestCase` | No | Originating test case (`file`, `suite`, `name`) |
| `environment` | `Environment` | No | Default host & simulated rendering environment |
| `goldens` | `ImageEntry[]` | No | Golden images (`sceneType == "golden"` only) |
| `candidates` | `ImageEntry[]` | No | Candidate images (`sceneType == "candidate"` only) |
| `passes` | `ImageEntry[]` | No | Passing items (`sceneType == "failure"` only) |
| `failures` | `FailureEntry[]` | No | Failing items (`sceneType == "failure"` only) |
| `extensions` | `Extensions` | No | Namespaced custom or official extension metadata map |

#### 4.2.1 Scene Types & Array Pairing

Each `sceneType` pairs exclusively with its corresponding entry array(s):

- **`"golden"`** (approved baseline scene): MAY contain `goldens`; MUST NOT contain `candidates`, `passes`, or `failures`.
  - Omitting `goldens` (or providing 1 entry without `bounds`) represents a full-canvas single-shot golden.
  - Providing 1 entry with `bounds` represents a decorated single-shot golden.
  - Providing 2 or more entries represents a multi-image golden gallery; every entry MUST specify `bounds` and a unique `id`.
- **`"candidate"`** (newly captured test screenshot/scene): MAY contain `candidates`; MUST NOT contain `goldens`, `passes`, or `failures`.
  - Follows the exact same single-shot vs. gallery `bounds` rules as `goldens`.
- **`"failure"`** (failure comparison scene): MAY contain `passes` and `failures`; MUST NOT contain `goldens` or `candidates`.
  - `passes` lists items from the scene that passed (`bounds` is optional — included if painted on the failure PNG, omitted if not painted).
  - `failures` lists items that failed, each carrying mismatch metrics and `ImageEntry` descriptors for its comparison sub-images (`golden`, `candidate`, `diffAbsolute`, `diffRelative`).
  - All `id` values across `passes` and `failures` combined MUST be unique.

### 4.3 `ImageEntry`

`ImageEntry` is the single universal descriptor for an individual image anywhere in OpenGolden (`goldens[*]`, `candidates[*]`, `passes[*]`, and `failures[*].{golden, candidate, diffAbsolute, diffRelative}`):

| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `id` | `string` | Conditional | Non-empty identifier. **Required** (and unique) on entries in `goldens`, `candidates`, and `passes`; optional on failure sub-images |
| `name` | `string` | No | Short human-readable title |
| `description` | `string` | No | Human-readable description of this image or state |
| `bounds` | `PixelRect` | Conditional | **Required** on every entry when `goldens.length >= 2` or `candidates.length >= 2`; optional for single-shot scenes (defaults to full PNG canvas) and non-painted entries |
| `environment` | `Environment` | No | Per-image overrides shallow-merged onto root `environment` |
| `extensions` | `Extensions` | No | Namespaced extension metadata for this image |

### 4.4 `FailureEntry` (`failures`)

Each entry in `failures[]` describes one failed golden comparison:

| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `id` | `string` | **Yes** | Identifier matching the golden's `id`, unique across `passes` and `failures` |
| `name` | `string` | No | Short human-readable title |
| `description` | `string` | No | Human-readable description of this image or state |
| `reason` | `enum` | No | `"pixel_mismatch"`, `"size_mismatch"`, `"missing_golden"`, `"missing_candidate"`, `"extra_candidate"`, or `"other"` |
| `diffPixels` | `integer` | No | Count of differing pixels (`>= 0`; `<= totalPixels` if both present) |
| `totalPixels` | `integer` | No | Total pixels compared (`>= 1`) |
| `diffRatio` | `number` | No | Fraction of differing pixels in `[0.0, 1.0]` (e.g., `0.0025` = `0.25%`) |
| `tolerance` | `number` | No | Configured mismatch tolerance fraction in `[0.0, 1.0]` |
| `expectedSize` | `PixelSize` | No | Expected (golden) pixel dimensions `{ width, height }` |
| `actualSize` | `PixelSize` | No | Actual (candidate) pixel dimensions `{ width, height }` |
| `message` | `string` | No | Human-readable diagnostic summary |
| `golden` | `ImageEntry` | No | Expected baseline image (`bounds`, `environment`, etc.) |
| `candidate` | `ImageEntry` | No | Actual candidate image (`bounds`, `environment`, etc.) |
| `diffAbsolute` | `ImageEntry` | No | Absolute/binary pixel diff image (`bounds`, etc.) |
| `diffRelative` | `ImageEntry` | No | Relative/heatmap severity diff image (`bounds`, etc.) |
| `extensions` | `Extensions` | No | Namespaced extension metadata for this failure |

### 4.5 `Generator`, `TestCase`, and `Environment`

#### `Generator`
Identifies the tool and UI framework that produced the PNG:
- `name` (`string`) — e.g. `"flutter_test_goldens"`, `"playwright"`, `"paparazzi"`, `"swift-snapshot-testing"`
- `version` (`string`) — tool version
- `framework` (`string`) — e.g. `"flutter"`, `"swiftui"`, `"uikit"`, `"jetpack-compose"`, `"web"`, `"react-native"`
- `frameworkVersion` (`string`) — framework version

#### `TestCase`
Identifies the originating test case:
- `file` (`string`) — repository-relative path (forward slashes RECOMMENDED)
- `suite` (`string`) — enclosing group, class, or describe block
- `name` (`string`) — test case name

#### `Environment`
Captures both the host machine executing the test and the simulated/target UI rendering conditions. When `environment` is present on both the root document and an `ImageEntry` (including `failures[*].golden` and `failures[*].candidate`), consumers MUST compute the effective environment for that image by shallow-merging the image's fields over the root's fields (non-null image fields win; omitted image fields inherit from root).

This allows a `failure` scene to express distinct environments for `golden` vs. `candidate` (for example, a golden captured on `hostOs: "macos"` compared against a candidate rendered on `hostOs: "linux"`).

| Field | Type | Canonical Examples / Notes |
| --- | --- | --- |
| `hostOs` | `string` | `"macos"`, `"linux"`, `"windows"` (OS running the test) |
| `simulatedPlatform` | `string` | `"ios"`, `"android"`, `"macos"`, `"windows"`, `"linux"`, `"web"`, `"fuchsia"` |
| `device` | `string` | `"iPhone 16 Pro"`, `"Pixel 9"`, `"Desktop 1440p"` |
| `devicePixelRatio` | `number` | `1.0`, `2.0`, `3.0` (`> 0`) |
| `colorScheme` | `string` | `"light"`, `"dark"`, `"high-contrast"` |
| `locale` | `string` | BCP 47 tag, e.g. `"en-US"`, `"ar-SA"`, `"ja-JP"` |
| `textDirection` | `enum` | `"ltr"` or `"rtl"` |
| `textScaleFactor` | `number` | `1.0`, `1.5`, `2.0` (`> 0`) |

> **Note:** `hostOs` and `simulatedPlatform` are intentionally separate. A Flutter test running on a Linux CI runner (`hostOs: "linux"`) frequently renders an iOS UI (`simulatedPlatform: "ios"`), and pixel differences often trace back to `hostOs` font rasterization differences.

### 4.6 Custom Extension Metadata (`extensions`)

`extensions` is a JSON object mapping non-empty string keys to arbitrary JSON values, available at the root document, on any `ImageEntry`, and on any `FailureEntry`.

- Extension keys SHOULD use **reverse-DNS namespacing** to prevent collisions across independent tools and organizations, e.g.:
  - `"dev.flutter.flutter_test_goldens"`
  - `"io.goldeneye.triage"`
  - `"com.acme.design_system"`
- The `"org.opengolden.*"` namespace is reserved for future official OpenGolden protocol extensions (such as animation timelines, accessibility/focus layers, or diff masks).
- Readers MUST preserve or safely ignore unknown extension keys without error.

---

## 5. Validation Rules

Conforming OpenGolden implementations MUST enforce all four validation tiers:

### 5.1 Wire-Level Validation
1. Valid 8-byte PNG signature.
2. First chunk is `IHDR` with `length == 13`, `width >= 1`, `height >= 1`.
3. No truncated chunks and no chunk length `> 0x7FFFFFFF`.
4. `IEND` chunk with `length == 0` is present.
5. At most one `"opengolden"` `iTXt` chunk is present (on read).
6. For the `"opengolden"` `iTXt` chunk:
   - Stored CRC-32 matches computed CRC-32 over `type || data`.
   - Null separators after keyword, language tag, and translated keyword are present.
   - `compressionFlag` is `0` or `1`, and `compressionMethod` is `0`.
   - If `compressionFlag == 1`, payload is valid RFC 1950 zlib data within decompression limits.
   - Payload is valid UTF-8 with no UTF-8 BOM.
   - Payload is a valid RFC 8259 JSON object.

### 5.2 Schema-Level Validation
1. Document conforms to [`opengolden.schema.json`](schema/v0.1/opengolden.schema.json).
2. `schemaVersion` matches `^0\.1\.(0|[1-9][0-9]*)$` (the `0.1.x` compatibility line).
3. `sceneType` is one of `"golden"`, `"candidate"`, `"failure"`.
4. Scene arrays match `sceneType` (e.g., `goldens` only on `"golden"`, `candidates` only on `"candidate"`, `passes`/`failures` only on `"failure"`).
5. Every entry in `goldens`, `candidates`, `passes`, and `failures` MUST have a non-empty `id`.
6. All present known fields match their declared types, enums, patterns, and numeric bounds.
7. When `goldens` has `>= 2` entries (or `candidates` has `>= 2` entries), every entry MUST have `bounds`.

### 5.3 Semantic Validation (Beyond JSON Schema)
1. **Unique entry IDs:** All `id` values MUST be unique within `goldens`, within `candidates`, and across the union of `passes` and `failures`.
2. **Finite numbers:** All numeric fields MUST be finite (no `NaN` or `±Infinity`).
3. **Consistent counts:** If `diffPixels` and `totalPixels` are both present on a `FailureEntry`, `diffPixels <= totalPixels`.

### 5.4 PNG Canvas Bounds Validation
When validating metadata in the context of a PNG (during `read`, `write`, or PNG `validate`), every `PixelRect` present anywhere in the document (`goldens[*].bounds`, `candidates[*].bounds`, `passes[*].bounds`, and `failures[*].{golden, candidate, diffAbsolute, diffRelative}.bounds`) MUST satisfy:
- `rect.x + rect.width <= pngWidth`
- `rect.y + rect.height <= pngHeight`

---

## 6. Native Package API Guidelines

Each official language package (`open_golden`, `org.opengolden:open-golden`, `OpenGolden`, `open-golden`) SHOULD expose idiomatic equivalents of these core operations operating on byte buffers (and convenience file-path wrappers where idiomatic):

- **`read(pngBytes) -> OpenGoldenDocument?`** — Reads and validates `"opengolden"` metadata; returns absent (`null`/`None`/`nil`/`undefined`) for valid plain PNGs; throws/returns a structured error for invalid PNGs or invalid metadata.
- **`write(pngBytes, document, { compress: false }) -> pngBytes`** — Validates the PNG and document, replaces any existing `"opengolden"` chunk, and returns the updated PNG bytes losslessly.
- **`strip(pngBytes) -> pngBytes`** — Validates PNG framing and removes any `"opengolden"` chunk(s), preserving all other chunks byte-for-byte.
- **`hasMetadata(pngBytes) -> bool`** — Returns `true` if a valid PNG contains an `"opengolden"` `iTXt` chunk (rejecting malformed PNGs or duplicate chunks).
- **`validate(document)` / `validatePng(pngBytes)`** — Validates a document standalone or inside a PNG.

Packages MUST distinguish clear error categories (using language-idiomatic exception hierarchies or typed error enums):
- Invalid PNG framing (`InvalidPng`)
- Malformed or CRC-corrupted `iTXt` chunk (`MalformedChunk` / `InvalidCrc` / `DecompressionError`)
- Duplicate `"opengolden"` chunks (`DuplicateMetadata`)
- Invalid UTF-8 or JSON (`InvalidJson`)
- Unsupported schema version (`UnsupportedVersion`)
- Schema, semantic, or canvas-bounds validation failure (`ValidationError`)

---

## 7. Complete Examples

### 7.1 Minimal Single-Shot Golden

```json
{
  "schemaVersion": "0.1.0",
  "sceneType": "golden"
}
```

### 7.2 Single-Shot Candidate with Test Case & Environment

```json
{
  "schemaVersion": "0.1.0",
  "sceneType": "candidate",
  "name": "Primary Checkout Button",
  "generator": {
    "name": "playwright",
    "version": "1.52.0",
    "framework": "web"
  },
  "testCase": {
    "file": "tests/checkout/button.spec.ts",
    "suite": "CheckoutButton",
    "name": "renders primary CTA"
  },
  "environment": {
    "hostOs": "linux",
    "simulatedPlatform": "web",
    "devicePixelRatio": 2.0,
    "colorScheme": "light",
    "locale": "en-US",
    "textDirection": "ltr"
  }
}
```

### 7.3 Multi-Image Golden Gallery with Per-Image Overrides & Extensions

```json
{
  "schemaVersion": "0.1.0",
  "sceneType": "golden",
  "name": "Login Screen States",
  "description": "Default and error states across light and dark themes",
  "generator": {
    "name": "flutter_test_goldens",
    "version": "0.2.0",
    "framework": "flutter",
    "frameworkVersion": "3.29.0"
  },
  "testCase": {
    "file": "test/auth/login_golden_test.dart",
    "suite": "LoginScreen",
    "name": "renders light and dark states"
  },
  "environment": {
    "hostOs": "macos",
    "devicePixelRatio": 3.0,
    "locale": "en-US"
  },
  "goldens": [
    {
      "id": "ios_light_default",
      "description": "iOS light theme default state",
      "bounds": { "x": 24, "y": 24, "width": 390, "height": 844 },
      "environment": {
        "simulatedPlatform": "ios",
        "device": "iPhone 16 Pro",
        "colorScheme": "light"
      }
    },
    {
      "id": "android_dark_error",
      "description": "Android dark theme invalid credentials state",
      "bounds": { "x": 438, "y": 24, "width": 412, "height": 915 },
      "environment": {
        "simulatedPlatform": "android",
        "device": "Pixel 9",
        "colorScheme": "dark"
      }
    }
  ],
  "extensions": {
    "dev.flutter.flutter_test_goldens": {
      "theme": "standard"
    }
  }
}
```

### 7.4 Failure Scene with Passes & Failures

```json
{
  "schemaVersion": "0.1.0",
  "sceneType": "failure",
  "name": "Login Screen States (Failure)",
  "environment": {
    "devicePixelRatio": 3.0,
    "locale": "en-US"
  },
  "passes": [
    {
      "id": "android_dark_error",
      "description": "Android dark theme invalid credentials state"
    }
  ],
  "failures": [
    {
      "id": "ios_light_default",
      "description": "iOS light theme default state",
      "reason": "pixel_mismatch",
      "diffPixels": 142,
      "totalPixels": 329160,
      "diffRatio": 0.0004314,
      "tolerance": 0.0,
      "message": "142 pixels differed (0.04%)",
      "golden": {
        "bounds": { "x": 24, "y": 48, "width": 390, "height": 844 },
        "environment": {
          "hostOs": "macos",
          "simulatedPlatform": "ios",
          "colorScheme": "light"
        }
      },
      "candidate": {
        "bounds": { "x": 418, "y": 48, "width": 390, "height": 844 },
        "environment": {
          "hostOs": "linux",
          "simulatedPlatform": "ios",
          "colorScheme": "light"
        }
      },
      "diffAbsolute": {
        "bounds": { "x": 24, "y": 896, "width": 390, "height": 844 }
      },
      "diffRelative": {
        "bounds": { "x": 418, "y": 896, "width": 390, "height": 844 }
      }
    }
  ]
}
```

---

## Appendix A: Mapping from `flutter_test_goldens` (Informative)

OpenGolden generalizes the PNG `iTXt` scene metadata model pioneered in `Flutter-Bounty-Hunters/flutter_test_goldens`:

| `flutter_test_goldens` | OpenGolden v0.1.0 |
| --- | --- |
| `iTXt` keyword `"flutter_test_goldens"` | `iTXt` keyword `"opengolden"` |
| `GoldenSceneMetadata` | Root `OpenGoldenDocument` (`sceneType: "golden"`, `goldens[]`) |
| `FailureSceneMetadata` | Root `OpenGoldenDocument` (`sceneType: "failure"`, `passes[]`, `failures[]`) |
| `GoldenSceneMetadata.description` | `description` |
| `GoldenImageMetadata.id` | `goldens[*].id` / `failures[*].id` |
| `GoldenImageMetadata.topLeft` + `.size` | `goldens[*].bounds` (`{ x, y, width, height }` integer pixels) |
| `GoldenScreenshotMetadata.description` | `goldens[*].description` |
| `GoldenScreenshotMetadata.simulatedPlatform` | `goldens[*].environment.simulatedPlatform` |
| Failure 2x2 golden/candidate/absoluteDiff/relativeDiff | `failures[*].{golden, candidate, diffAbsolute, diffRelative}` |
| Custom metadata (Issue #10) | `extensions` (root, `ImageEntry`, `FailureEntry`) |
