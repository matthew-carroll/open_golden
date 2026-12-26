import { UnsupportedVersionError, ValidationError } from "./errors.js";
import type {
  Environment,
  Extensions,
  FailureEntry,
  FailureReason,
  Generator,
  ImageEntry,
  OpenGoldenDocument,
  PixelRect,
  PixelSize,
  SceneType,
  TestCase,
  TextDirection,
  ValidateOptions,
} from "./types.js";

const SEMVER_REGEX = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/;
const V01_REGEX = /^0\.1\.(0|[1-9][0-9]*)$/;
const RFC3339_REGEX =
  /^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})(?:\.\d+)?([Zz]|([+-])(\d{2}):(\d{2}))$/;

const VALID_SCENE_TYPES: ReadonlySet<string> = new Set<SceneType>([
  "golden",
  "candidate",
  "failure",
]);

const VALID_TEXT_DIRECTIONS: ReadonlySet<string> = new Set<TextDirection>([
  "ltr",
  "rtl",
]);

const VALID_FAILURE_REASONS: ReadonlySet<string> = new Set<FailureReason>([
  "pixel_mismatch",
  "size_mismatch",
  "missing_golden",
  "missing_candidate",
  "extra_candidate",
  "other",
]);

type PlainObject = Record<string, unknown>;

function isPlainObject(value: unknown): value is PlainObject {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function getOwn(obj: PlainObject, key: string): unknown {
  return Object.prototype.hasOwnProperty.call(obj, key) ? obj[key] : undefined;
}

function isLeapYear(year: number): boolean {
  return (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
}

function daysInMonth(year: number, month: number): number {
  switch (month) {
    case 2:
      return isLeapYear(year) ? 29 : 28;
    case 4:
    case 6:
    case 9:
    case 11:
      return 30;
    default:
      return 31;
  }
}

function validateRfc3339(value: string, label: string): void {
  const match = RFC3339_REGEX.exec(value);
  if (match === null) {
    throw new ValidationError(
      `${label} must be a valid RFC 3339 / ISO 8601 date-time string.`,
    );
  }

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const hour = Number(match[4]);
  const minute = Number(match[5]);
  const second = Number(match[6]);

  if (
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > daysInMonth(year, month) ||
    hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 60
  ) {
    throw new ValidationError(
      `${label} must be a valid RFC 3339 / ISO 8601 date-time string.`,
    );
  }

  const tzHourStr = match[9];
  const tzMinuteStr = match[10];
  if (tzHourStr !== undefined && tzMinuteStr !== undefined) {
    const tzHour = Number(tzHourStr);
    const tzMinute = Number(tzMinuteStr);
    if (tzHour > 23 || tzMinute > 59) {
      throw new ValidationError(
        `${label} must have a valid RFC 3339 timezone offset.`,
      );
    }
  }
}

/**
 * Validates `schemaVersion` against 3-part SemVer and the supported `0.1.x` line.
 *
 * Throws {@link ValidationError} if `schemaVersion` is not valid 3-part SemVer,
 * or {@link UnsupportedVersionError} if it is valid SemVer outside `0.1.x`.
 */
export function validateSchemaVersion(schemaVersion: string): void {
  if (!SEMVER_REGEX.test(schemaVersion)) {
    throw new ValidationError(
      `Invalid schemaVersion "${schemaVersion}": expected 3-part SemVer (e.g. "0.1.0").`,
    );
  }
  if (!V01_REGEX.test(schemaVersion)) {
    throw new UnsupportedVersionError(
      schemaVersion,
      `Unsupported schemaVersion "${schemaVersion}": this reader supports 0.1.x.`,
    );
  }
}

function requiredNonEmptyString(
  obj: PlainObject,
  key: string,
  label: string,
): string {
  const value = getOwn(obj, key);
  if (value === undefined) {
    throw new ValidationError(`Missing required property "${label}".`);
  }
  if (typeof value !== "string" || value.length === 0) {
    throw new ValidationError(`${label} must be a non-empty string.`);
  }
  return value;
}

function optionalNonEmptyString(
  obj: PlainObject,
  key: string,
  label: string,
): string | undefined {
  const value = getOwn(obj, key);
  if (value === undefined) return undefined;
  if (typeof value !== "string" || value.length === 0) {
    throw new ValidationError(`${label} must be a non-empty string.`);
  }
  return value;
}

function optionalString(
  obj: PlainObject,
  key: string,
  label: string,
): string | undefined {
  const value = getOwn(obj, key);
  if (value === undefined) return undefined;
  if (typeof value !== "string") {
    throw new ValidationError(`${label} must be a string.`);
  }
  return value;
}

function requiredStrictInt(
  obj: PlainObject,
  key: string,
  label: string,
): number {
  const value = getOwn(obj, key);
  if (value === undefined) {
    throw new ValidationError(`Missing required integer property "${label}".`);
  }
  if (typeof value !== "number" || !Number.isInteger(value)) {
    throw new ValidationError(`${label} must be an integer.`);
  }
  return value;
}

function optionalStrictInt(
  obj: PlainObject,
  key: string,
  label: string,
): number | undefined {
  const value = getOwn(obj, key);
  if (value === undefined) return undefined;
  if (typeof value !== "number" || !Number.isInteger(value)) {
    throw new ValidationError(`${label} must be an integer.`);
  }
  return value;
}

function optionalFiniteNumber(
  obj: PlainObject,
  key: string,
  label: string,
): number | undefined {
  const value = getOwn(obj, key);
  if (value === undefined) return undefined;
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new ValidationError(`${label} must be a finite number.`);
  }
  return value;
}

function validatePositiveFinite(value: number, label: string): number {
  if (!Number.isFinite(value) || value <= 0) {
    throw new ValidationError(`${label} must be a finite number > 0.`);
  }
  return value;
}

function validateUnitInterval(value: number, label: string): number {
  if (!Number.isFinite(value) || value < 0 || value > 1) {
    throw new ValidationError(
      `${label} must be a finite number in [0.0, 1.0].`,
    );
  }
  return value;
}

function parsePixelSize(raw: unknown, label: string): PixelSize {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const width = requiredStrictInt(raw, "width", `${label}.width`);
  const height = requiredStrictInt(raw, "height", `${label}.height`);
  if (width < 1 || height < 1) {
    throw new ValidationError(
      `${label} has invalid dimensions (${width}x${height}); require width >= 1 and height >= 1.`,
    );
  }
  return { width, height };
}

function parsePixelRect(
  raw: unknown,
  label: string,
  canvasSize: PixelSize | undefined,
): PixelRect {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const x = requiredStrictInt(raw, "x", `${label}.x`);
  const y = requiredStrictInt(raw, "y", `${label}.y`);
  const width = requiredStrictInt(raw, "width", `${label}.width`);
  const height = requiredStrictInt(raw, "height", `${label}.height`);

  if (x < 0 || y < 0 || width < 1 || height < 1) {
    throw new ValidationError(
      `${label} has invalid dimensions (x=${x}, y=${y}, width=${width}, height=${height}); require x >= 0, y >= 0, width >= 1, height >= 1.`,
    );
  }

  if (canvasSize !== undefined) {
    if (x + width > canvasSize.width || y + height > canvasSize.height) {
      throw new ValidationError(
        `${label} (x=${x}, y=${y}, width=${width}, height=${height}) exceeds PNG canvas (${canvasSize.width}x${canvasSize.height}).`,
      );
    }
  }

  return { x, y, width, height };
}

function parseGenerator(raw: unknown, label: string): Generator {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const result: Generator = {};
  const name = optionalNonEmptyString(raw, "name", `${label}.name`);
  if (name !== undefined) result.name = name;
  const version = optionalNonEmptyString(raw, "version", `${label}.version`);
  if (version !== undefined) result.version = version;
  const framework = optionalNonEmptyString(
    raw,
    "framework",
    `${label}.framework`,
  );
  if (framework !== undefined) result.framework = framework;
  const frameworkVersion = optionalNonEmptyString(
    raw,
    "frameworkVersion",
    `${label}.frameworkVersion`,
  );
  if (frameworkVersion !== undefined) {
    result.frameworkVersion = frameworkVersion;
  }
  return result;
}

function parseTestCase(raw: unknown, label: string): TestCase {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const result: TestCase = {};
  const file = optionalNonEmptyString(raw, "file", `${label}.file`);
  if (file !== undefined) result.file = file;
  const suite = optionalNonEmptyString(raw, "suite", `${label}.suite`);
  if (suite !== undefined) result.suite = suite;
  const name = optionalNonEmptyString(raw, "name", `${label}.name`);
  if (name !== undefined) result.name = name;
  return result;
}

function parseEnvironment(raw: unknown, label: string): Environment {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const result: Environment = {};

  const hostOs = optionalNonEmptyString(raw, "hostOs", `${label}.hostOs`);
  if (hostOs !== undefined) result.hostOs = hostOs;

  const simulatedPlatform = optionalNonEmptyString(
    raw,
    "simulatedPlatform",
    `${label}.simulatedPlatform`,
  );
  if (simulatedPlatform !== undefined) {
    result.simulatedPlatform = simulatedPlatform;
  }

  const device = optionalNonEmptyString(raw, "device", `${label}.device`);
  if (device !== undefined) result.device = device;

  const devicePixelRatio = optionalFiniteNumber(
    raw,
    "devicePixelRatio",
    `${label}.devicePixelRatio`,
  );
  if (devicePixelRatio !== undefined) {
    result.devicePixelRatio = validatePositiveFinite(
      devicePixelRatio,
      `${label}.devicePixelRatio`,
    );
  }

  const colorScheme = optionalNonEmptyString(
    raw,
    "colorScheme",
    `${label}.colorScheme`,
  );
  if (colorScheme !== undefined) result.colorScheme = colorScheme;

  const locale = optionalNonEmptyString(raw, "locale", `${label}.locale`);
  if (locale !== undefined) result.locale = locale;

  const textDirection = optionalNonEmptyString(
    raw,
    "textDirection",
    `${label}.textDirection`,
  );
  if (textDirection !== undefined) {
    if (!VALID_TEXT_DIRECTIONS.has(textDirection)) {
      throw new ValidationError(
        `Invalid ${label}.textDirection "${textDirection}". Expected "ltr" or "rtl".`,
      );
    }
    result.textDirection = textDirection as TextDirection;
  }

  const textScaleFactor = optionalFiniteNumber(
    raw,
    "textScaleFactor",
    `${label}.textScaleFactor`,
  );
  if (textScaleFactor !== undefined) {
    result.textScaleFactor = validatePositiveFinite(
      textScaleFactor,
      `${label}.textScaleFactor`,
    );
  }

  return result;
}

function parseExtensions(raw: unknown, label: string): Extensions {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }
  const result: Extensions = {};
  for (const key of Object.keys(raw)) {
    if (key.length === 0) {
      throw new ValidationError(`${label} keys must be non-empty strings.`);
    }
    result[key] = raw[key];
  }
  return result;
}

function parseImageEntry(
  raw: unknown,
  label: string,
  requireId: boolean,
  requireBounds: boolean,
  canvasSize: PixelSize | undefined,
): ImageEntry {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }

  const result: ImageEntry = {};
  const id = requireId
    ? requiredNonEmptyString(raw, "id", `${label}.id`)
    : optionalNonEmptyString(raw, "id", `${label}.id`);
  if (id !== undefined) result.id = id;

  const name = optionalNonEmptyString(raw, "name", `${label}.name`);
  if (name !== undefined) result.name = name;

  const description = optionalString(
    raw,
    "description",
    `${label}.description`,
  );
  if (description !== undefined) result.description = description;

  const rawBounds = getOwn(raw, "bounds");
  if (rawBounds === undefined) {
    if (requireBounds) {
      throw new ValidationError(
        `${label}.bounds is required when 2 or more entries are present.`,
      );
    }
  } else {
    result.bounds = parsePixelRect(rawBounds, `${label}.bounds`, canvasSize);
  }

  const rawEnv = getOwn(raw, "environment");
  if (rawEnv !== undefined) {
    result.environment = parseEnvironment(rawEnv, `${label}.environment`);
  }

  const rawExt = getOwn(raw, "extensions");
  if (rawExt !== undefined) {
    result.extensions = parseExtensions(rawExt, `${label}.extensions`);
  }

  return result;
}

function parseFailureEntry(
  raw: unknown,
  label: string,
  canvasSize: PixelSize | undefined,
): FailureEntry {
  if (!isPlainObject(raw)) {
    throw new ValidationError(`${label} must be a JSON object.`);
  }

  const id = requiredNonEmptyString(raw, "id", `${label}.id`);
  const result: FailureEntry = { id };

  const name = optionalNonEmptyString(raw, "name", `${label}.name`);
  if (name !== undefined) result.name = name;

  const description = optionalString(
    raw,
    "description",
    `${label}.description`,
  );
  if (description !== undefined) result.description = description;

  const reason = optionalNonEmptyString(raw, "reason", `${label}.reason`);
  if (reason !== undefined) {
    if (!VALID_FAILURE_REASONS.has(reason)) {
      throw new ValidationError(
        `Invalid ${label}.reason "${reason}".`,
      );
    }
    result.reason = reason as FailureReason;
  }

  const diffPixels = optionalStrictInt(
    raw,
    "diffPixels",
    `${label}.diffPixels`,
  );
  if (diffPixels !== undefined) {
    if (diffPixels < 0) {
      throw new ValidationError(`${label}.diffPixels must be >= 0.`);
    }
    result.diffPixels = diffPixels;
  }

  const totalPixels = optionalStrictInt(
    raw,
    "totalPixels",
    `${label}.totalPixels`,
  );
  if (totalPixels !== undefined) {
    if (totalPixels < 1) {
      throw new ValidationError(`${label}.totalPixels must be >= 1.`);
    }
    result.totalPixels = totalPixels;
  }

  if (
    diffPixels !== undefined &&
    totalPixels !== undefined &&
    diffPixels > totalPixels
  ) {
    throw new ValidationError(
      `${label}.diffPixels (${diffPixels}) must be <= totalPixels (${totalPixels}).`,
    );
  }

  const diffRatio = optionalFiniteNumber(
    raw,
    "diffRatio",
    `${label}.diffRatio`,
  );
  if (diffRatio !== undefined) {
    result.diffRatio = validateUnitInterval(diffRatio, `${label}.diffRatio`);
  }

  const tolerance = optionalFiniteNumber(
    raw,
    "tolerance",
    `${label}.tolerance`,
  );
  if (tolerance !== undefined) {
    result.tolerance = validateUnitInterval(tolerance, `${label}.tolerance`);
  }

  const rawExpectedSize = getOwn(raw, "expectedSize");
  if (rawExpectedSize !== undefined) {
    result.expectedSize = parsePixelSize(
      rawExpectedSize,
      `${label}.expectedSize`,
    );
  }

  const rawActualSize = getOwn(raw, "actualSize");
  if (rawActualSize !== undefined) {
    result.actualSize = parsePixelSize(rawActualSize, `${label}.actualSize`);
  }

  const message = optionalString(raw, "message", `${label}.message`);
  if (message !== undefined) result.message = message;

  const rawGolden = getOwn(raw, "golden");
  if (rawGolden !== undefined) {
    result.golden = parseImageEntry(
      rawGolden,
      `${label}.golden`,
      false,
      false,
      canvasSize,
    );
  }

  const rawCandidate = getOwn(raw, "candidate");
  if (rawCandidate !== undefined) {
    result.candidate = parseImageEntry(
      rawCandidate,
      `${label}.candidate`,
      false,
      false,
      canvasSize,
    );
  }

  const rawDiffAbsolute = getOwn(raw, "diffAbsolute");
  if (rawDiffAbsolute !== undefined) {
    result.diffAbsolute = parseImageEntry(
      rawDiffAbsolute,
      `${label}.diffAbsolute`,
      false,
      false,
      canvasSize,
    );
  }

  const rawDiffRelative = getOwn(raw, "diffRelative");
  if (rawDiffRelative !== undefined) {
    result.diffRelative = parseImageEntry(
      rawDiffRelative,
      `${label}.diffRelative`,
      false,
      false,
      canvasSize,
    );
  }

  const rawExt = getOwn(raw, "extensions");
  if (rawExt !== undefined) {
    result.extensions = parseExtensions(rawExt, `${label}.extensions`);
  }

  return result;
}

function parseSceneImageArray(
  raw: unknown,
  label: string,
  canvasSize: PixelSize | undefined,
): ImageEntry[] {
  if (!Array.isArray(raw)) {
    throw new ValidationError(`${label} must be a JSON array.`);
  }
  const seenIds = new Set<string>();
  const requireBounds = raw.length >= 2;
  const entries: ImageEntry[] = [];
  for (let i = 0; i < raw.length; i++) {
    const entry = parseImageEntry(
      raw[i],
      `${label}[${i}]`,
      true,
      requireBounds,
      canvasSize,
    );
    const id = entry.id!;
    if (seenIds.has(id)) {
      throw new ValidationError(`Duplicate entry id "${id}" in ${label}.`);
    }
    seenIds.add(id);
    entries.push(entry);
  }
  return entries;
}

/**
 * Parses and validates an unknown decoded JSON object into a typed
 * {@link OpenGoldenDocument}.
 *
 * Tolerates unrecognized properties per OpenGolden forward-compatibility rules.
 * Throws {@link UnsupportedVersionError} for valid SemVer versions outside
 * `0.1.x`, and {@link ValidationError} for schema, semantic, or canvas-bounds
 * violations.
 */
export function parseAndValidateDocument(
  raw: unknown,
  options?: ValidateOptions,
): OpenGoldenDocument {
  if (!isPlainObject(raw)) {
    throw new ValidationError("OpenGolden document must be a JSON object.");
  }

  let canvasSize: PixelSize | undefined;
  if (options?.canvasSize !== undefined) {
    canvasSize = parsePixelSize(options.canvasSize, "canvasSize");
  }

  const rawVersion = getOwn(raw, "schemaVersion");
  if (typeof rawVersion !== "string") {
    throw new ValidationError(
      'Missing or non-string required property "schemaVersion".',
    );
  }
  validateSchemaVersion(rawVersion);

  const rawSceneType = getOwn(raw, "sceneType");
  if (typeof rawSceneType !== "string") {
    throw new ValidationError(
      'Missing or non-string required property "sceneType".',
    );
  }
  if (!VALID_SCENE_TYPES.has(rawSceneType)) {
    throw new ValidationError(
      `Invalid sceneType "${rawSceneType}". Expected one of: golden, candidate, failure.`,
    );
  }
  const sceneType = rawSceneType as SceneType;

  const doc: OpenGoldenDocument = {
    schemaVersion: rawVersion,
    sceneType,
  };

  const schema = optionalNonEmptyString(raw, "$schema", "$schema");
  if (schema !== undefined) doc.$schema = schema;

  const name = optionalNonEmptyString(raw, "name", "name");
  if (name !== undefined) doc.name = name;

  const description = optionalString(raw, "description", "description");
  if (description !== undefined) doc.description = description;

  const createdAt = optionalNonEmptyString(raw, "createdAt", "createdAt");
  if (createdAt !== undefined) {
    validateRfc3339(createdAt, "createdAt");
    doc.createdAt = createdAt;
  }

  const rawGenerator = getOwn(raw, "generator");
  if (rawGenerator !== undefined) {
    doc.generator = parseGenerator(rawGenerator, "generator");
  }

  const rawTestCase = getOwn(raw, "testCase");
  if (rawTestCase !== undefined) {
    doc.testCase = parseTestCase(rawTestCase, "testCase");
  }

  const rawEnvironment = getOwn(raw, "environment");
  if (rawEnvironment !== undefined) {
    doc.environment = parseEnvironment(rawEnvironment, "environment");
  }

  const rawGoldens = getOwn(raw, "goldens");
  const rawCandidates = getOwn(raw, "candidates");
  const rawPasses = getOwn(raw, "passes");
  const rawFailures = getOwn(raw, "failures");

  switch (sceneType) {
    case "golden": {
      if (
        rawCandidates !== undefined ||
        rawPasses !== undefined ||
        rawFailures !== undefined
      ) {
        throw new ValidationError(
          'sceneType "golden" must not contain candidates, passes, or failures.',
        );
      }
      if (rawGoldens !== undefined) {
        doc.goldens = parseSceneImageArray(rawGoldens, "goldens", canvasSize);
      }
      break;
    }
    case "candidate": {
      if (
        rawGoldens !== undefined ||
        rawPasses !== undefined ||
        rawFailures !== undefined
      ) {
        throw new ValidationError(
          'sceneType "candidate" must not contain goldens, passes, or failures.',
        );
      }
      if (rawCandidates !== undefined) {
        doc.candidates = parseSceneImageArray(
          rawCandidates,
          "candidates",
          canvasSize,
        );
      }
      break;
    }
    case "failure": {
      if (rawGoldens !== undefined || rawCandidates !== undefined) {
        throw new ValidationError(
          'sceneType "failure" must not contain goldens or candidates.',
        );
      }
      const seenIds = new Set<string>();
      if (rawPasses !== undefined) {
        if (!Array.isArray(rawPasses)) {
          throw new ValidationError("passes must be a JSON array.");
        }
        const passes: ImageEntry[] = [];
        for (let i = 0; i < rawPasses.length; i++) {
          const entry = parseImageEntry(
            rawPasses[i],
            `passes[${i}]`,
            true,
            false,
            canvasSize,
          );
          const id = entry.id!;
          if (seenIds.has(id)) {
            throw new ValidationError(
              `Duplicate entry id "${id}" in passes/failures.`,
            );
          }
          seenIds.add(id);
          passes.push(entry);
        }
        doc.passes = passes;
      }
      if (rawFailures !== undefined) {
        if (!Array.isArray(rawFailures)) {
          throw new ValidationError("failures must be a JSON array.");
        }
        const failures: FailureEntry[] = [];
        for (let i = 0; i < rawFailures.length; i++) {
          const entry = parseFailureEntry(
            rawFailures[i],
            `failures[${i}]`,
            canvasSize,
          );
          if (seenIds.has(entry.id)) {
            throw new ValidationError(
              `Duplicate entry id "${entry.id}" across passes and failures.`,
            );
          }
          seenIds.add(entry.id);
          failures.push(entry);
        }
        doc.failures = failures;
      }
      break;
    }
  }

  const rawExtensions = getOwn(raw, "extensions");
  if (rawExtensions !== undefined) {
    doc.extensions = parseExtensions(rawExtensions, "extensions");
  }

  return doc;
}

/**
 * Validates an {@link OpenGoldenDocument} against OpenGolden v0.1 schema,
 * semantic, and optional PNG `IHDR` canvas-bounds rules.
 */
export function validateDocument(
  document: OpenGoldenDocument,
  options?: ValidateOptions,
): void {
  parseAndValidateDocument(document, options);
}
