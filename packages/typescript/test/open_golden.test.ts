import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync as fsWriteFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import {
  DecompressionError,
  DuplicateMetadataError,
  InvalidPngError,
  OPEN_GOLDEN_SCHEMA_VERSION,
  OpenGolden,
  UnsupportedVersionError,
  ValidationError,
  effectiveEnvironmentFor,
  hasMetadata,
  hasMetadataFile,
  hasMetadataFileSync,
  mergeEnvironment,
  read,
  readFile,
  readFileSync as ogReadFileSync,
  stripFile,
  stripFileSync,
  validate,
  write,
  writeFile,
  writeFileSync as ogWriteFileSync,
  type Environment,
  type OpenGoldenDocument,
} from "../src/index.js";

function loadFixture(relativePath: string): Uint8Array {
  const thisDir = fileURLToPath(new URL(".", import.meta.url));
  const candidates = [
    resolve(thisDir, "../../../../conformance", relativePath),
    resolve(thisDir, "../../../conformance", relativePath),
    resolve(process.cwd(), "../../conformance", relativePath),
  ];
  for (const path of candidates) {
    if (existsSync(path)) {
      return new Uint8Array(readFileSync(path));
    }
  }
  throw new Error(`Could not locate fixture ${relativePath}`);
}

describe("mergeEnvironment & effectiveEnvironmentFor", () => {
  it("shallow-merges per-image overrides onto root environment", () => {
    const rootEnv: Environment = {
      hostOs: "macos",
      simulatedPlatform: "ios",
      device: "iPhone 16 Pro",
      devicePixelRatio: 3.0,
      colorScheme: "light",
      locale: "en-US",
      textDirection: "ltr",
      textScaleFactor: 1.0,
    };
    const overrideEnv: Environment = {
      hostOs: "linux",
      colorScheme: "dark",
      textDirection: "rtl",
    };

    const expected: Environment = {
      hostOs: "linux",
      simulatedPlatform: "ios",
      device: "iPhone 16 Pro",
      devicePixelRatio: 3.0,
      colorScheme: "dark",
      locale: "en-US",
      textDirection: "rtl",
      textScaleFactor: 1.0,
    };

    assert.deepStrictEqual(mergeEnvironment(rootEnv, overrideEnv), expected);

    const doc: OpenGoldenDocument = {
      schemaVersion: OPEN_GOLDEN_SCHEMA_VERSION,
      sceneType: "failure",
      environment: rootEnv,
      failures: [
        {
          id: "card",
          candidate: { environment: overrideEnv },
        },
      ],
    };
    assert.deepStrictEqual(
      effectiveEnvironmentFor(doc, doc.failures![0]!.candidate!),
      expected,
    );
  });

  it("handles omitted base or override environments cleanly", () => {
    const entry = {
      id: "a",
      environment: { hostOs: "linux" },
    };
    const doc: OpenGoldenDocument = {
      schemaVersion: "0.1.0",
      sceneType: "golden",
      goldens: [entry],
    };

    assert.deepStrictEqual(effectiveEnvironmentFor(doc, entry), {
      hostOs: "linux",
    });
    assert.deepStrictEqual(mergeEnvironment({ hostOs: "macos" }, undefined), {
      hostOs: "macos",
    });
    assert.equal(mergeEnvironment(undefined, undefined), undefined);
  });
});

describe("decompression bomb protection", () => {
  it("rejects compressed payload exceeding maxDecompressedBytes", () => {
    const base = loadFixture("fixtures/plain/minimal_1x1.png");
    const largeDoc: OpenGoldenDocument = {
      schemaVersion: "0.1.0",
      sceneType: "golden",
      description: "A".repeat(8192),
    };
    const compressedPng = write(base, largeDoc, { compress: true });

    // Default limit succeeds.
    assert.deepStrictEqual(read(compressedPng), largeDoc);

    // Tight limit fails with DecompressionError.
    assert.throws(
      () => read(compressedPng, { maxDecompressedBytes: 512 }),
      DecompressionError,
    );
  });

  it("rejects invalid maxDecompressedBytes option values", () => {
    const base = loadFixture("fixtures/plain/minimal_1x1.png");
    assert.throws(
      () => read(base, { maxDecompressedBytes: 0 }),
      RangeError,
    );
    assert.throws(
      () => read(base, { maxDecompressedBytes: 1.5 }),
      RangeError,
    );
  });
});

describe("validation edge cases", () => {
  it("rejects unsupported SemVer versions with UnsupportedVersionError", () => {
    for (const version of ["0.2.0", "1.0.0", "0.0.1"]) {
      assert.throws(
        () =>
          validate({
            schemaVersion: version,
            sceneType: "golden",
          }),
        (err: unknown) => {
          assert.ok(err instanceof UnsupportedVersionError);
          assert.equal(err.schemaVersion, version);
          return true;
        },
      );
    }
  });

  it("validates RFC 3339 timestamps strictly", () => {
    // Valid timestamps
    assert.doesNotThrow(() =>
      validate({
        schemaVersion: "0.1.0",
        sceneType: "golden",
        createdAt: "2024-02-29T23:59:59.123456+05:30",
      }),
    );
    assert.doesNotThrow(() =>
      validate({
        schemaVersion: "0.1.0",
        sceneType: "golden",
        createdAt: "2026-12-31 23:59:60z",
      }),
    );

    // Invalid timestamps (including V8 rollover date 2026-02-30)
    for (const badTs of [
      "not-a-timestamp",
      "2026-01-15",
      "2026-01-15T12:00:00",
      "2026-02-29T00:00:00Z",
      "2026-02-30T00:00:00Z",
      "2026-13-01T00:00:00Z",
      "2026-01-15T24:00:00Z",
      "2026-01-15T12:00:00+25:00",
    ]) {
      assert.throws(
        () =>
          validate({
            schemaVersion: "0.1.0",
            sceneType: "golden",
            createdAt: badTs,
          }),
        ValidationError,
        `Expected "${badTs}" to fail RFC 3339 validation`,
      );
    }
  });

  it("rejects non-finite, out-of-range, and non-integer numbers", () => {
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          environment: { devicePixelRatio: Number.NaN },
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          environment: { textScaleFactor: Number.POSITIVE_INFINITY },
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          environment: { devicePixelRatio: 0 },
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "failure",
          failures: [{ id: "a", diffRatio: 1.01 }],
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "failure",
          failures: [{ id: "a", tolerance: -0.01 }],
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "failure",
          failures: [{ id: "a", diffPixels: 1.5 }],
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "failure",
          failures: [{ id: "a", totalPixels: 0 }],
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          goldens: [
            { id: "a", bounds: { x: 0, y: 0, width: 10.5, height: 10 } },
          ],
        }),
      ValidationError,
    );
  });

  it("rejects empty extension keys and empty minLength-1 fields", () => {
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          extensions: { "": "empty-key" },
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "golden",
          name: "",
        }),
      ValidationError,
    );
    assert.throws(
      () =>
        validate({
          schemaVersion: "0.1.0",
          sceneType: "candidate",
          candidates: [{ id: "a" }, { id: "b" }],
        }),
      ValidationError,
    );
  });

  it("validates bounds against PNG IHDR dimensions on write and validate", () => {
    const base = loadFixture("fixtures/plain/minimal_1x1.png");
    const outOfBounds: OpenGoldenDocument = {
      schemaVersion: "0.1.0",
      sceneType: "golden",
      goldens: [
        {
          id: "too_big",
          bounds: { x: 0, y: 0, width: 2, height: 1 },
        },
      ],
    };

    assert.throws(() => write(base, outOfBounds), ValidationError);
    assert.throws(
      () => validate(outOfBounds, { canvasSize: { width: 1, height: 1 } }),
      ValidationError,
    );
    assert.doesNotThrow(() =>
      validate(outOfBounds, { canvasSize: { width: 2, height: 1 } }),
    );
  });

  it("handles Uint8Array slices with non-zero byteOffset cleanly", () => {
    const valid = loadFixture("fixtures/valid/minimal_golden.png");
    const padded = new Uint8Array(valid.byteLength + 16);
    padded.set(valid, 7);
    const slice = padded.subarray(7, 7 + valid.byteLength);

    assert.equal(hasMetadata(slice), true);
    assert.deepStrictEqual(read(slice), {
      schemaVersion: "0.1.0",
      sceneType: "golden",
    });
  });

  it("hasMetadata rejects invalid PNGs and duplicate metadata chunks", () => {
    const notPng = loadFixture("fixtures/invalid/not_a_png.png");
    const dup = loadFixture("fixtures/invalid/duplicate_chunks.png");

    assert.throws(() => hasMetadata(notPng), InvalidPngError);
    assert.throws(() => hasMetadata(dup), DuplicateMetadataError);
  });
});

describe("File helpers (async and sync) & OpenGolden namespace", () => {
  it("readFile, writeFile, hasMetadataFile, and stripFile round-trip", async () => {
    const tempDir = mkdtempSync(join(tmpdir(), "open_golden_ts_test_"));
    try {
      const filePath = join(tempDir, "sample.png");
      const original = loadFixture("fixtures/plain/with_other_chunks.png");
      fsWriteFileSync(filePath, original);

      assert.equal(await hasMetadataFile(filePath), false);
      assert.equal(await readFile(filePath), null);

      const doc: OpenGoldenDocument = {
        schemaVersion: "0.1.0",
        sceneType: "golden",
        name: "File Round-Trip",
        extensions: {
          "com.example.nested": {
            tags: ["a", "b"],
            count: 2,
          },
        },
      };

      await writeFile(filePath, doc, { compress: true });
      assert.equal(await hasMetadataFile(filePath), true);
      assert.deepStrictEqual(await readFile(filePath), doc);
      assert.deepStrictEqual(ogReadFileSync(filePath), doc);
      assert.equal(hasMetadataFileSync(filePath), true);

      await stripFile(filePath);
      assert.equal(await hasMetadataFile(filePath), false);
      assert.deepStrictEqual(new Uint8Array(readFileSync(filePath)), original);

      ogWriteFileSync(filePath, doc);
      assert.deepStrictEqual(OpenGolden.readFileSync(filePath), doc);
      stripFileSync(filePath);
      assert.deepStrictEqual(new Uint8Array(readFileSync(filePath)), original);
    } finally {
      rmSync(tempDir, { recursive: true, force: true });
    }
  });
});
