/** Current OpenGolden schema version written by this package (`"0.1.0"`). */
export const OPEN_GOLDEN_SCHEMA_VERSION = "0.1.0" as const;

/** Canonical OpenGolden v0.1 JSON Schema URI. */
export const OPEN_GOLDEN_SCHEMA_URI =
  "https://opengolden.org/schemas/v0.1/opengolden.schema.json" as const;

/** Exact PNG `iTXt` keyword defined by the OpenGolden specification. */
export const OPEN_GOLDEN_CHUNK_KEYWORD = "opengolden" as const;

/** Default maximum decompressed payload size (64 MiB) for zlib `iTXt` chunks. */
export const DEFAULT_MAX_DECOMPRESSED_BYTES = 64 * 1024 * 1024;

/** Role of a PNG scene in the OpenGolden protocol. */
export type SceneType = "golden" | "candidate" | "failure";

/** Reading and layout direction for an {@link Environment}. */
export type TextDirection = "ltr" | "rtl";

/** Categorized cause of a golden test failure. */
export type FailureReason =
  | "pixel_mismatch"
  | "size_mismatch"
  | "missing_golden"
  | "missing_candidate"
  | "extra_candidate"
  | "other";

/** Namespaced custom or official extension metadata map. */
export type Extensions = Record<string, unknown>;

/**
 * Axis-aligned rectangle in physical PNG canvas pixels with top-left origin `(0, 0)`.
 */
export interface PixelRect {
  /** Left edge offset in physical pixels (integer `>= 0`). */
  x: number;
  /** Top edge offset in physical pixels (integer `>= 0`). */
  y: number;
  /** Width in physical pixels (integer `>= 1`). */
  width: number;
  /** Height in physical pixels (integer `>= 1`). */
  height: number;
}

/** Dimensions in physical PNG pixels. */
export interface PixelSize {
  /** Width in physical pixels (integer `>= 1`). */
  width: number;
  /** Height in physical pixels (integer `>= 1`). */
  height: number;
}

/** Information about the software tool and UI framework that generated a scene. */
export interface Generator {
  name?: string;
  version?: string;
  framework?: string;
  frameworkVersion?: string;
}

/** Originating test case identity (`file`, `suite`, `name`). */
export interface TestCase {
  file?: string;
  suite?: string;
  name?: string;
}

/** Host and simulated rendering conditions under which an image was captured. */
export interface Environment {
  hostOs?: string;
  simulatedPlatform?: string;
  device?: string;
  devicePixelRatio?: number;
  colorScheme?: string;
  locale?: string;
  textDirection?: TextDirection;
  textScaleFactor?: number;
}

/**
 * Universal descriptor for an individual image anywhere in an OpenGolden scene
 * (`goldens[*]`, `candidates[*]`, `passes[*]`, and failure sub-images).
 */
export interface ImageEntry {
  id?: string;
  name?: string;
  description?: string;
  bounds?: PixelRect;
  environment?: Environment;
  extensions?: Extensions;
}

/** A single failed golden comparison within a `"failure"` scene. */
export interface FailureEntry {
  id: string;
  name?: string;
  description?: string;
  reason?: FailureReason;
  diffPixels?: number;
  totalPixels?: number;
  diffRatio?: number;
  tolerance?: number;
  expectedSize?: PixelSize;
  actualSize?: PixelSize;
  message?: string;
  golden?: ImageEntry;
  candidate?: ImageEntry;
  diffAbsolute?: ImageEntry;
  diffRelative?: ImageEntry;
  extensions?: Extensions;
}

/** Root OpenGolden metadata document embedded in a PNG `"opengolden"` `iTXt` chunk. */
export interface OpenGoldenDocument {
  $schema?: string;
  schemaVersion: string;
  sceneType: SceneType;
  name?: string;
  description?: string;
  createdAt?: string;
  generator?: Generator;
  testCase?: TestCase;
  environment?: Environment;
  goldens?: ImageEntry[];
  candidates?: ImageEntry[];
  passes?: ImageEntry[];
  failures?: FailureEntry[];
  extensions?: Extensions;
}

/** Options for reading and validating OpenGolden PNG buffers/files. */
export interface ReadOptions {
  /**
   * Maximum allowed decompressed payload size in bytes for zlib-compressed
   * `"opengolden"` chunks. Defaults to `64 MiB` (`67_108_864` bytes).
   */
  maxDecompressedBytes?: number;
}

/** Options for writing OpenGolden metadata into PNG buffers/files. */
export interface WriteOptions {
  /**
   * Whether to compress the embedded JSON payload using RFC 1950 zlib
   * (`compressionFlag = 1`). Defaults to `false` (uncompressed).
   */
  compress?: boolean;
}

/** Options for validating a standalone {@link OpenGoldenDocument}. */
export interface ValidateOptions {
  /** Optional PNG `IHDR` canvas dimensions to validate all `bounds` against. */
  canvasSize?: PixelSize;
}

/**
 * Shallow-merges `override` on top of `base`.
 *
 * Defined fields in `override` win over `base`; omitted (`undefined`) fields
 * inherit from `base`. Returns `undefined` when both inputs are `undefined`.
 */
export function mergeEnvironment(
  base: Environment | undefined,
  override: Environment | undefined,
): Environment | undefined {
  if (base === undefined && override === undefined) {
    return undefined;
  }

  const merged: Environment = {};
  const hostOs = override?.hostOs ?? base?.hostOs;
  if (hostOs !== undefined) merged.hostOs = hostOs;

  const simulatedPlatform =
    override?.simulatedPlatform ?? base?.simulatedPlatform;
  if (simulatedPlatform !== undefined) {
    merged.simulatedPlatform = simulatedPlatform;
  }

  const device = override?.device ?? base?.device;
  if (device !== undefined) merged.device = device;

  const devicePixelRatio =
    override?.devicePixelRatio ?? base?.devicePixelRatio;
  if (devicePixelRatio !== undefined) {
    merged.devicePixelRatio = devicePixelRatio;
  }

  const colorScheme = override?.colorScheme ?? base?.colorScheme;
  if (colorScheme !== undefined) merged.colorScheme = colorScheme;

  const locale = override?.locale ?? base?.locale;
  if (locale !== undefined) merged.locale = locale;

  const textDirection = override?.textDirection ?? base?.textDirection;
  if (textDirection !== undefined) merged.textDirection = textDirection;

  const textScaleFactor = override?.textScaleFactor ?? base?.textScaleFactor;
  if (textScaleFactor !== undefined) merged.textScaleFactor = textScaleFactor;

  return merged;
}

/**
 * Computes the effective {@link Environment} for `entry` by shallow-merging
 * `entry.environment` on top of `document.environment`.
 */
export function effectiveEnvironmentFor(
  document: OpenGoldenDocument,
  entry: ImageEntry,
): Environment | undefined {
  return mergeEnvironment(document.environment, entry.environment);
}
