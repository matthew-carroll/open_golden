import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import {
  DecompressionError,
  DuplicateMetadataError,
  InvalidCrcError,
  InvalidJsonError,
  InvalidPngError,
  MalformedChunkError,
  OPEN_GOLDEN_CHUNK_KEYWORD,
  OpenGoldenError,
  OpenGoldenErrorCode,
  UnsupportedVersionError,
  ValidationError,
  hasMetadata,
  read,
  strip,
  validatePng,
  write,
  type OpenGoldenDocument,
} from "../src/index.js";

interface PlainCase {
  id: string;
  file: string;
  description: string;
  width: number;
  height: number;
}

interface ValidCase {
  id: string;
  file: string;
  description: string;
  width: number;
  height: number;
  compressed: boolean;
  expected: OpenGoldenDocument;
  hasUnknownFields?: boolean;
}

interface InvalidCase {
  id: string;
  file: string;
  expectedError: string;
  description: string;
}

interface RoundTripCase {
  id: string;
  baseFile: string;
  document: OpenGoldenDocument;
  compress: boolean;
  expectStripEqualsBase: boolean;
}

interface ConformanceManifest {
  specVersion: string;
  plain: PlainCase[];
  valid: ValidCase[];
  invalid: InvalidCase[];
  roundTrip: RoundTripCase[];
}

function resolveConformanceDir(): string {
  const thisDir = fileURLToPath(new URL(".", import.meta.url));
  const candidates = [
    resolve(thisDir, "../../../../conformance"), // from dist-test/test/
    resolve(thisDir, "../../../conformance"), // from test/
    resolve(process.cwd(), "../../conformance"),
    resolve(process.cwd(), "conformance"),
  ];
  for (const dir of candidates) {
    if (existsSync(resolve(dir, "tests.json"))) {
      return dir;
    }
  }
  throw new Error(
    `Could not locate conformance/tests.json from ${process.cwd()}`,
  );
}

interface RawChunk {
  type: string;
  offset: number;
  data: Uint8Array;
}

function readRawChunks(bytes: Uint8Array): RawChunk[] {
  const chunks: RawChunk[] = [];
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const asciiDecoder = new TextDecoder("latin1");
  let offset = 8;
  while (offset < bytes.byteLength) {
    const length = view.getUint32(offset, false);
    const type = asciiDecoder.decode(bytes.subarray(offset + 4, offset + 8));
    const data = bytes.subarray(offset + 8, offset + 8 + length);
    chunks.push({ type, offset, data });
    offset += 12 + length;
    if (type === "IEND") break;
  }
  return chunks;
}

function isOpenGoldenChunk(chunk: RawChunk): boolean {
  if (chunk.type !== "iTXt") return false;
  const nul = chunk.data.indexOf(0);
  if (nul === -1) return false;
  const keyword = new TextDecoder("latin1").decode(chunk.data.subarray(0, nul));
  return keyword === OPEN_GOLDEN_CHUNK_KEYWORD;
}

function isSubset(expected: unknown, actual: unknown): boolean {
  if (
    typeof expected === "object" &&
    expected !== null &&
    !Array.isArray(expected) &&
    typeof actual === "object" &&
    actual !== null &&
    !Array.isArray(actual)
  ) {
    const expObj = expected as Record<string, unknown>;
    const actObj = actual as Record<string, unknown>;
    for (const [key, value] of Object.entries(expObj)) {
      if (!Object.prototype.hasOwnProperty.call(actObj, key)) return false;
      if (!isSubset(value, actObj[key])) return false;
    }
    return true;
  }
  if (Array.isArray(expected) && Array.isArray(actual)) {
    if (expected.length !== actual.length) return false;
    for (let i = 0; i < expected.length; i++) {
      if (!isSubset(expected[i], actual[i])) return false;
    }
    return true;
  }
  return Object.is(expected, actual);
}

const ERROR_CLASS_BY_CODE: Record<string, new (...args: never[]) => OpenGoldenError> = {
  [OpenGoldenErrorCode.InvalidPng]: InvalidPngError,
  [OpenGoldenErrorCode.InvalidCrc]: InvalidCrcError,
  [OpenGoldenErrorCode.MalformedChunk]: MalformedChunkError,
  [OpenGoldenErrorCode.DecompressionError]: DecompressionError,
  [OpenGoldenErrorCode.DuplicateMetadata]: DuplicateMetadataError,
  [OpenGoldenErrorCode.InvalidJson]: InvalidJsonError,
  [OpenGoldenErrorCode.UnsupportedVersion]: UnsupportedVersionError,
  [OpenGoldenErrorCode.ValidationError]: ValidationError,
};

const conformanceDir = resolveConformanceDir();
const manifest = JSON.parse(
  readFileSync(resolve(conformanceDir, "tests.json"), "utf8"),
) as ConformanceManifest;

describe("conformance: plain PNGs", () => {
  for (const testCase of manifest.plain) {
    it(testCase.id, () => {
      const bytes = new Uint8Array(
        readFileSync(resolve(conformanceDir, testCase.file)),
      );

      assert.equal(hasMetadata(bytes), false);
      assert.equal(read(bytes), null);
      assert.doesNotThrow(() => validatePng(bytes));

      const stripped = strip(bytes);
      assert.deepStrictEqual(stripped, bytes);
    });
  }
});

describe("conformance: valid OpenGolden PNGs", () => {
  for (const testCase of manifest.valid) {
    it(testCase.id, () => {
      const bytes = new Uint8Array(
        readFileSync(resolve(conformanceDir, testCase.file)),
      );

      assert.equal(hasMetadata(bytes), true);
      assert.doesNotThrow(() => validatePng(bytes));

      const doc = read(bytes);
      assert.notEqual(doc, null);

      if (testCase.hasUnknownFields) {
        assert.equal(
          isSubset(testCase.expected, doc),
          true,
          `Expected ${JSON.stringify(doc)} to contain all fields of ${JSON.stringify(testCase.expected)}`,
        );
      } else {
        assert.deepStrictEqual(doc, testCase.expected);
      }

      const stripped = strip(bytes);
      assert.equal(hasMetadata(stripped), false);
      assert.equal(read(stripped), null);
    });
  }
});

describe("conformance: invalid PNGs and metadata", () => {
  for (const testCase of manifest.invalid) {
    it(`${testCase.id} -> ${testCase.expectedError}`, () => {
      const bytes = new Uint8Array(
        readFileSync(resolve(conformanceDir, testCase.file)),
      );
      const ExpectedClass = ERROR_CLASS_BY_CODE[testCase.expectedError];
      assert.ok(
        ExpectedClass !== undefined,
        `Unknown expectedError "${testCase.expectedError}"`,
      );

      assert.throws(
        () => read(bytes),
        (err: unknown) => {
          assert.ok(
            err instanceof OpenGoldenError,
            `Expected OpenGoldenError, got ${String(err)}`,
          );
          assert.ok(
            err instanceof ExpectedClass,
            `Expected instance of ${ExpectedClass.name}, got ${err.constructor.name}`,
          );
          assert.equal(err.code, testCase.expectedError);
          return true;
        },
      );
    });
  }
});

describe("conformance: round-trip write, replace, and strip", () => {
  for (const testCase of manifest.roundTrip) {
    it(testCase.id, () => {
      const baseBytes = new Uint8Array(
        readFileSync(resolve(conformanceDir, testCase.baseFile)),
      );

      // 1. Write metadata and read back.
      const written = write(baseBytes, testCase.document, {
        compress: testCase.compress,
      });
      assert.equal(hasMetadata(written), true);
      assert.deepStrictEqual(read(written), testCase.document);

      // Verify exact chunk placement (immediately before IEND) and compression fields.
      const chunks = readRawChunks(written);
      const ogIndices: number[] = [];
      for (let i = 0; i < chunks.length; i++) {
        if (isOpenGoldenChunk(chunks[i]!)) {
          ogIndices.push(i);
        }
      }
      assert.equal(ogIndices.length, 1);
      assert.equal(chunks[chunks.length - 1]?.type, "IEND");
      assert.equal(ogIndices[0], chunks.length - 2);

      const ogChunkData = chunks[ogIndices[0]!]!.data;
      const nul = ogChunkData.indexOf(0);
      assert.equal(ogChunkData[nul + 1], testCase.compress ? 1 : 0);
      assert.equal(ogChunkData[nul + 2], 0);

      // 2. Writing a second time replaces rather than duplicating.
      const rewritten = write(written, testCase.document, {
        compress: !testCase.compress,
      });
      assert.deepStrictEqual(read(rewritten), testCase.document);
      const rewrittenChunks = readRawChunks(rewritten);
      assert.equal(rewrittenChunks.filter(isOpenGoldenChunk).length, 1);

      // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
      const stripped = strip(written);
      assert.equal(hasMetadata(stripped), false);
      assert.equal(read(stripped), null);
      if (testCase.expectStripEqualsBase) {
        assert.deepStrictEqual(stripped, baseBytes);
      }
    });
  }
});
