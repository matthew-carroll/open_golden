export { computeChunkCrc32, computeCrc32 } from "./crc32.js";

export {
  DecompressionError,
  DuplicateMetadataError,
  InvalidCrcError,
  InvalidJsonError,
  InvalidPngError,
  MalformedChunkError,
  OpenGoldenError,
  OpenGoldenErrorCode,
  UnsupportedVersionError,
  ValidationError,
} from "./errors.js";

export {
  hasMetadata,
  hasMetadataFile,
  hasMetadataFileSync,
  read,
  readFile,
  readFileSync,
  strip,
  stripFile,
  stripFileSync,
  validate,
  validatePng,
  write,
  writeFile,
  writeFileSync,
} from "./pngCodec.js";

export {
  DEFAULT_MAX_DECOMPRESSED_BYTES,
  OPEN_GOLDEN_CHUNK_KEYWORD,
  OPEN_GOLDEN_SCHEMA_URI,
  OPEN_GOLDEN_SCHEMA_VERSION,
  effectiveEnvironmentFor,
  mergeEnvironment,
  type Environment,
  type Extensions,
  type FailureEntry,
  type FailureReason,
  type Generator,
  type ImageEntry,
  type OpenGoldenDocument,
  type PixelRect,
  type PixelSize,
  type ReadOptions,
  type SceneType,
  type TestCase,
  type TextDirection,
  type ValidateOptions,
  type WriteOptions,
} from "./types.js";

export {
  parseAndValidateDocument,
  validateDocument,
  validateSchemaVersion,
} from "./validator.js";

import {
  hasMetadata,
  hasMetadataFile,
  hasMetadataFileSync,
  read,
  readFile,
  readFileSync,
  strip,
  stripFile,
  stripFileSync,
  validate,
  validatePng,
  write,
  writeFile,
  writeFileSync,
} from "./pngCodec.js";
import {
  DEFAULT_MAX_DECOMPRESSED_BYTES,
  OPEN_GOLDEN_CHUNK_KEYWORD,
  OPEN_GOLDEN_SCHEMA_URI,
  OPEN_GOLDEN_SCHEMA_VERSION,
  effectiveEnvironmentFor,
  mergeEnvironment,
} from "./types.js";

/**
 * Namespace-style entry point mirroring the OpenGolden cross-language API.
 */
export const OpenGolden = {
  schemaVersion: OPEN_GOLDEN_SCHEMA_VERSION,
  schemaUri: OPEN_GOLDEN_SCHEMA_URI,
  chunkKeyword: OPEN_GOLDEN_CHUNK_KEYWORD,
  defaultMaxDecompressedBytes: DEFAULT_MAX_DECOMPRESSED_BYTES,
  read,
  write,
  strip,
  hasMetadata,
  validate,
  validatePng,
  readFile,
  readFileSync,
  writeFile,
  writeFileSync,
  stripFile,
  stripFileSync,
  hasMetadataFile,
  hasMetadataFileSync,
  mergeEnvironment,
  effectiveEnvironmentFor,
} as const;
