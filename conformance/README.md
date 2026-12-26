# OpenGolden Conformance Suite

Language-agnostic binary `.png` fixtures and manifest ([`tests.json`](tests.json)) that **every** OpenGolden implementation must pass in CI.

## Contents

- [`tests.json`](tests.json) — Machine-readable test manifest covering four categories:
  - `plain` — Valid PNGs containing zero `"opengolden"` `iTXt` chunks (including PNGs with ancillary `sRGB`, `pHYs`, Latin-1 `tEXt`, `zTXt`, and unrelated/wrong-case `iTXt` chunks).
  - `valid` — Valid OpenGolden PNGs covering single-shot goldens, compressed candidates, multi-image galleries, exact-canvas-edge bounds, failure scenes (`passes` + `failures` with distinct `golden`/`candidate` environments and `diffAbsolute`/`diffRelative`), forward-compatible `0.1.x` versions with unknown fields, pre-`IDAT` chunk placement, non-empty `languageTag`/`translatedKeyword`, and multi-byte UTF-8.
  - `invalid` — Malformed PNGs, corrupted CRCs, bad `iTXt` framing/compression, duplicate `"opengolden"` chunks, invalid UTF-8/BOM/JSON, unsupported versions, and schema/semantic/canvas-bounds violations.
  - `roundTrip` — Write (uncompressed & compressed), replace-without-duplicating, and strip-to-original-bytes scenarios.
- `fixtures/plain/` — Binary plain `.png` fixtures.
- `fixtures/valid/` — Binary valid OpenGolden `.png` fixtures.
- `fixtures/invalid/` — Binary invalid `.png` fixtures.

## Required Test Assertions per Implementation

Every package's test runner MUST load [`tests.json`](tests.json) and verify:

1. **`plain` cases:**
   - `hasMetadata(bytes)` returns `false`.
   - `read(bytes)` returns absence (`null` / `None` / `nil` / `undefined`).
   - `strip(bytes)` returns bytes identical to the input.
2. **`valid` cases:**
   - `hasMetadata(bytes)` returns `true`.
   - `read(bytes)` succeeds and equals `expected` (for cases with `hasUnknownFields: true`, all known OpenGolden fields match `expected` and unknown fields MUST NOT cause errors).
   - `strip(bytes)` returns a valid PNG where `hasMetadata(stripped)` is `false` and `read(stripped)` returns absence.
3. **`invalid` cases:**
   - `read(bytes)` fails with an error matching `expectedError`.
   - Supported `expectedError` categories (matching Section 6 of [`spec/SPEC.md`](../spec/SPEC.md)):
     - `invalid_png`
     - `invalid_crc`
     - `malformed_chunk`
     - `decompression_error`
     - `duplicate_metadata`
     - `invalid_json`
     - `unsupported_version`
     - `validation_error`
4. **`roundTrip` cases:**
   - Writing `document` onto `baseFile` with `compress` produces a valid PNG whose `read()` equals `document`, whose `hasMetadata()` is `true`, and which contains exactly one `"opengolden"` chunk immediately before `IEND` with the expected compression flag (`0` or `1`).
   - Writing a second time replaces the existing `"opengolden"` chunk rather than duplicating it.
   - Calling `strip()` after `write()` restores `baseFile` byte-for-byte whenever `expectStripEqualsBase` is `true` (proving lossless preservation of `IDAT` and all ancillary chunks).

## Regenerating Fixtures

Fixtures are generated deterministically using only the Python 3 standard library:

```bash
python3 tools/generate_fixtures/generate.py
```

CI checks that running the generator produces no git diff against committed fixtures.
