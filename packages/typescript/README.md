# open-golden

Pure-TypeScript, zero-dependency implementation of the [OpenGolden](https://opengolden.org) v0.1.0 PNG metadata protocol for golden and snapshot testing.

`open-golden` embeds and extracts structured, versioned JSON metadata inside standard PNG `iTXt` chunks (`"opengolden"`) without decoding or re-encoding `IDAT` pixel data.

## Features

- **Zero runtime dependencies** — uses only standard ECMAScript / Node.js built-ins (`node:zlib`, `node:fs`, `Uint8Array`, `DataView`, `TextEncoder`, `TextDecoder`).
- **Lossless PNG chunk operations** — preserves `IDAT` and all ancillary chunks byte-for-byte on write and strip.
- **Transparent zlib support** — writes uncompressed by default (opt-in `{ compress: true }`), transparently reads both uncompressed and RFC 1950 zlib-compressed chunks with decompression-bomb protection (64 MiB default limit).
- **Full v0.1 validation** — verifies PNG framing, CRC-32 on `"opengolden"` chunks, UTF-8/JSON validity, SemVer compatibility (`0.1.x`), schema rules, unique IDs, and `IHDR` canvas bounds.
- **Forward-compatible** — tolerates unknown fields and future `0.1.x` patch versions.

## Installation

```bash
npm install open-golden
```

## Usage

```ts
import { readFileSync } from "node:fs";
import {
  read,
  write,
  strip,
  hasMetadata,
  effectiveEnvironmentFor,
  type OpenGoldenDocument,
} from "open-golden";

const pngBytes = readFileSync("login_golden.png");

const document: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "golden",
  name: "Login Screen",
  environment: {
    hostOs: "macos",
    simulatedPlatform: "ios",
    devicePixelRatio: 3.0,
    colorScheme: "light",
  },
  goldens: [
    {
      id: "default",
      bounds: { x: 0, y: 0, width: 390, height: 844 },
    },
  ],
};

// Embed metadata losslessly (replaces any existing "opengolden" chunk).
const updatedPng = write(pngBytes, document);

// Read and validate metadata (returns null for plain PNGs).
const readBack = read(updatedPng);
console.log(readBack?.name); // Login Screen

// Compute effective environment for an individual image entry.
if (readBack?.goldens?.[0]) {
  console.log(effectiveEnvironmentFor(readBack, readBack.goldens[0]));
}

// Remove metadata while preserving all other PNG chunks byte-for-byte.
const strippedPng = strip(updatedPng);
console.log(hasMetadata(strippedPng)); // false
```

## License

Dual-licensed under either the MIT License or the Apache License, Version 2.0, at your option.
