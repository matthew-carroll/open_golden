import 'equality.dart';
import 'errors.dart';
import 'validator.dart';

/// Current OpenGolden schema version produced by writers in this package.
const String openGoldenSchemaVersion = '0.1.0';

/// Canonical URI of the OpenGolden v0.1 JSON Schema.
const String openGoldenSchemaUri =
    'https://opengolden.org/schemas/v0.1/opengolden.schema.json';

/// Role of a PNG scene in the OpenGolden protocol.
enum SceneType {
  /// Approved baseline golden scene.
  golden('golden'),

  /// Newly captured test screenshot/candidate scene.
  candidate('candidate'),

  /// Failure comparison composite scene containing passes and failures.
  failure('failure');

  const SceneType(this.value);

  /// Wire string value used in JSON (`"golden"`, `"candidate"`, `"failure"`).
  final String value;

  /// Parses [value] into a [SceneType], throwing [ValidationException] if invalid.
  static SceneType fromValue(String value) {
    for (final candidate in SceneType.values) {
      if (candidate.value == value) return candidate;
    }
    throw ValidationException(
      'Invalid sceneType "$value". Expected one of: golden, candidate, failure.',
    );
  }
}

/// Reading and layout direction for an [Environment].
///
/// Named [OpenGoldenTextDirection] to avoid symbol collisions with Flutter's
/// `dart:ui` `TextDirection`.
enum OpenGoldenTextDirection {
  /// Left-to-right text direction.
  ltr('ltr'),

  /// Right-to-left text direction.
  rtl('rtl');

  const OpenGoldenTextDirection(this.value);

  /// Wire string value used in JSON (`"ltr"` or `"rtl"`).
  final String value;

  /// Parses [value] into an [OpenGoldenTextDirection], throwing
  /// [ValidationException] if invalid.
  static OpenGoldenTextDirection fromValue(String value) {
    for (final candidate in OpenGoldenTextDirection.values) {
      if (candidate.value == value) return candidate;
    }
    throw ValidationException(
      'Invalid textDirection "$value". Expected "ltr" or "rtl".',
    );
  }
}

/// Categorized cause of a golden test failure.
enum FailureReason {
  pixelMismatch('pixel_mismatch'),
  sizeMismatch('size_mismatch'),
  missingGolden('missing_golden'),
  missingCandidate('missing_candidate'),
  extraCandidate('extra_candidate'),
  other('other');

  const FailureReason(this.value);

  /// Wire string value used in JSON.
  final String value;

  /// Parses [value] into a [FailureReason], throwing [ValidationException] if invalid.
  static FailureReason fromValue(String value) {
    for (final candidate in FailureReason.values) {
      if (candidate.value == value) return candidate;
    }
    throw ValidationException('Invalid failure reason "$value".');
  }
}

/// Axis-aligned rectangle in physical PNG canvas pixels with top-left origin `(0, 0)`.
final class PixelRect {
  const PixelRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  /// Left edge offset in physical pixels (`>= 0`).
  final int x;

  /// Top edge offset in physical pixels (`>= 0`).
  final int y;

  /// Width in physical pixels (`>= 1`).
  final int width;

  /// Height in physical pixels (`>= 1`).
  final int height;

  /// Right edge (`x + width`) in physical pixels.
  int get right => x + width;

  /// Bottom edge (`y + height`) in physical pixels.
  int get bottom => y + height;

  Map<String, Object?> toJson() => <String, Object?>{
        'x': x,
        'y': y,
        'width': width,
        'height': height,
      };

  static PixelRect fromJson(Map<String, Object?> json) =>
      parsePixelRect(json, 'bounds');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PixelRect &&
          x == other.x &&
          y == other.y &&
          width == other.width &&
          height == other.height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() =>
      'PixelRect(x: $x, y: $y, width: $width, height: $height)';
}

/// Dimensions in physical PNG pixels.
final class PixelSize {
  const PixelSize({
    required this.width,
    required this.height,
  });

  /// Width in physical pixels (`>= 1`).
  final int width;

  /// Height in physical pixels (`>= 1`).
  final int height;

  Map<String, Object?> toJson() => <String, Object?>{
        'width': width,
        'height': height,
      };

  static PixelSize fromJson(Map<String, Object?> json) =>
      parsePixelSize(json, 'size');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PixelSize && width == other.width && height == other.height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'PixelSize(width: $width, height: $height)';
}

/// Information about the software tool and UI framework that generated a scene.
final class Generator {
  const Generator({
    this.name,
    this.version,
    this.framework,
    this.frameworkVersion,
  });

  final String? name;
  final String? version;
  final String? framework;
  final String? frameworkVersion;

  Map<String, Object?> toJson() => <String, Object?>{
        if (name != null) 'name': name,
        if (version != null) 'version': version,
        if (framework != null) 'framework': framework,
        if (frameworkVersion != null) 'frameworkVersion': frameworkVersion,
      };

  static Generator fromJson(Map<String, Object?> json) =>
      parseGenerator(json, 'generator');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Generator &&
          name == other.name &&
          version == other.version &&
          framework == other.framework &&
          frameworkVersion == other.frameworkVersion;

  @override
  int get hashCode => Object.hash(name, version, framework, frameworkVersion);

  @override
  String toString() =>
      'Generator(name: $name, version: $version, framework: $framework, '
      'frameworkVersion: $frameworkVersion)';
}

/// Originating test case identity (`file`, `suite`, `name`).
final class TestCase {
  const TestCase({
    this.file,
    this.suite,
    this.name,
  });

  final String? file;
  final String? suite;
  final String? name;

  Map<String, Object?> toJson() => <String, Object?>{
        if (file != null) 'file': file,
        if (suite != null) 'suite': suite,
        if (name != null) 'name': name,
      };

  static TestCase fromJson(Map<String, Object?> json) =>
      parseTestCase(json, 'testCase');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TestCase &&
          file == other.file &&
          suite == other.suite &&
          name == other.name;

  @override
  int get hashCode => Object.hash(file, suite, name);

  @override
  String toString() => 'TestCase(file: $file, suite: $suite, name: $name)';
}

/// Host and simulated rendering conditions under which an image was captured.
final class Environment {
  const Environment({
    this.hostOs,
    this.simulatedPlatform,
    this.device,
    this.devicePixelRatio,
    this.colorScheme,
    this.locale,
    this.textDirection,
    this.textScaleFactor,
  });

  final String? hostOs;
  final String? simulatedPlatform;
  final String? device;
  final double? devicePixelRatio;
  final String? colorScheme;
  final String? locale;
  final OpenGoldenTextDirection? textDirection;
  final double? textScaleFactor;

  /// Shallow-merges [override] on top of this [Environment].
  ///
  /// Non-null fields in [override] take precedence; omitted (`null`) fields
  /// inherit from `this`.
  Environment merge(Environment? override) {
    if (override == null) return this;
    return Environment(
      hostOs: override.hostOs ?? hostOs,
      simulatedPlatform: override.simulatedPlatform ?? simulatedPlatform,
      device: override.device ?? device,
      devicePixelRatio: override.devicePixelRatio ?? devicePixelRatio,
      colorScheme: override.colorScheme ?? colorScheme,
      locale: override.locale ?? locale,
      textDirection: override.textDirection ?? textDirection,
      textScaleFactor: override.textScaleFactor ?? textScaleFactor,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        if (hostOs != null) 'hostOs': hostOs,
        if (simulatedPlatform != null) 'simulatedPlatform': simulatedPlatform,
        if (device != null) 'device': device,
        if (devicePixelRatio != null) 'devicePixelRatio': devicePixelRatio,
        if (colorScheme != null) 'colorScheme': colorScheme,
        if (locale != null) 'locale': locale,
        if (textDirection != null) 'textDirection': textDirection!.value,
        if (textScaleFactor != null) 'textScaleFactor': textScaleFactor,
      };

  static Environment fromJson(Map<String, Object?> json) =>
      parseEnvironment(json, 'environment');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Environment &&
          hostOs == other.hostOs &&
          simulatedPlatform == other.simulatedPlatform &&
          device == other.device &&
          devicePixelRatio == other.devicePixelRatio &&
          colorScheme == other.colorScheme &&
          locale == other.locale &&
          textDirection == other.textDirection &&
          textScaleFactor == other.textScaleFactor;

  @override
  int get hashCode => Object.hash(
        hostOs,
        simulatedPlatform,
        device,
        devicePixelRatio,
        colorScheme,
        locale,
        textDirection,
        textScaleFactor,
      );

  @override
  String toString() => 'Environment(hostOs: $hostOs, '
      'simulatedPlatform: $simulatedPlatform, device: $device, '
      'devicePixelRatio: $devicePixelRatio, colorScheme: $colorScheme, '
      'locale: $locale, textDirection: $textDirection, '
      'textScaleFactor: $textScaleFactor)';
}

/// Universal descriptor for an individual image anywhere in an OpenGolden scene
/// (`goldens[*]`, `candidates[*]`, `passes[*]`, and failure sub-images).
final class ImageEntry {
  const ImageEntry({
    this.id,
    this.name,
    this.description,
    this.bounds,
    this.environment,
    this.extensions,
  });

  final String? id;
  final String? name;
  final String? description;
  final PixelRect? bounds;
  final Environment? environment;
  final Map<String, Object?>? extensions;

  Map<String, Object?> toJson() => <String, Object?>{
        if (id != null) 'id': id,
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (bounds != null) 'bounds': bounds!.toJson(),
        if (environment != null) 'environment': environment!.toJson(),
        if (extensions != null) 'extensions': extensions,
      };

  static ImageEntry fromJson(
    Map<String, Object?> json, {
    bool requireId = false,
  }) =>
      parseImageEntry(json, 'image', requireId: requireId);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImageEntry &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          bounds == other.bounds &&
          environment == other.environment &&
          deepEquals(extensions, other.extensions);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        bounds,
        environment,
        deepHash(extensions),
      );

  @override
  String toString() => 'ImageEntry(id: $id, name: $name, '
      'description: $description, bounds: $bounds, environment: $environment, '
      'extensions: $extensions)';
}

/// A single failed golden comparison within a `failure` scene.
final class FailureEntry {
  const FailureEntry({
    required this.id,
    this.name,
    this.description,
    this.reason,
    this.diffPixels,
    this.totalPixels,
    this.diffRatio,
    this.tolerance,
    this.expectedSize,
    this.actualSize,
    this.message,
    this.golden,
    this.candidate,
    this.diffAbsolute,
    this.diffRelative,
    this.extensions,
  });

  final String id;
  final String? name;
  final String? description;
  final FailureReason? reason;
  final int? diffPixels;
  final int? totalPixels;
  final double? diffRatio;
  final double? tolerance;
  final PixelSize? expectedSize;
  final PixelSize? actualSize;
  final String? message;
  final ImageEntry? golden;
  final ImageEntry? candidate;
  final ImageEntry? diffAbsolute;
  final ImageEntry? diffRelative;
  final Map<String, Object?>? extensions;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (reason != null) 'reason': reason!.value,
        if (diffPixels != null) 'diffPixels': diffPixels,
        if (totalPixels != null) 'totalPixels': totalPixels,
        if (diffRatio != null) 'diffRatio': diffRatio,
        if (tolerance != null) 'tolerance': tolerance,
        if (expectedSize != null) 'expectedSize': expectedSize!.toJson(),
        if (actualSize != null) 'actualSize': actualSize!.toJson(),
        if (message != null) 'message': message,
        if (golden != null) 'golden': golden!.toJson(),
        if (candidate != null) 'candidate': candidate!.toJson(),
        if (diffAbsolute != null) 'diffAbsolute': diffAbsolute!.toJson(),
        if (diffRelative != null) 'diffRelative': diffRelative!.toJson(),
        if (extensions != null) 'extensions': extensions,
      };

  static FailureEntry fromJson(Map<String, Object?> json) =>
      parseFailureEntry(json, 'failure');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FailureEntry &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          reason == other.reason &&
          diffPixels == other.diffPixels &&
          totalPixels == other.totalPixels &&
          diffRatio == other.diffRatio &&
          tolerance == other.tolerance &&
          expectedSize == other.expectedSize &&
          actualSize == other.actualSize &&
          message == other.message &&
          golden == other.golden &&
          candidate == other.candidate &&
          diffAbsolute == other.diffAbsolute &&
          diffRelative == other.diffRelative &&
          deepEquals(extensions, other.extensions);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        reason,
        diffPixels,
        totalPixels,
        diffRatio,
        tolerance,
        expectedSize,
        actualSize,
        message,
        golden,
        candidate,
        diffAbsolute,
        diffRelative,
        deepHash(extensions),
      );

  @override
  String toString() => 'FailureEntry(id: $id, reason: $reason, '
      'diffPixels: $diffPixels, totalPixels: $totalPixels)';
}

/// Root OpenGolden metadata document embedded in a PNG `"opengolden"` `iTXt` chunk.
final class OpenGoldenDocument {
  const OpenGoldenDocument({
    this.schema,
    this.schemaVersion = openGoldenSchemaVersion,
    required this.sceneType,
    this.name,
    this.description,
    this.createdAt,
    this.generator,
    this.testCase,
    this.environment,
    this.goldens,
    this.candidates,
    this.passes,
    this.failures,
    this.extensions,
  });

  /// Optional `$schema` URI reference. Omitted by default to keep chunks compact.
  final String? schema;

  /// OpenGolden schema version in 3-part SemVer format (defaults to `"0.1.0"`).
  final String schemaVersion;

  /// Role of this PNG scene (`golden`, `candidate`, or `failure`).
  final SceneType sceneType;

  final String? name;
  final String? description;
  final String? createdAt;
  final Generator? generator;
  final TestCase? testCase;
  final Environment? environment;
  final List<ImageEntry>? goldens;
  final List<ImageEntry>? candidates;
  final List<ImageEntry>? passes;
  final List<FailureEntry>? failures;
  final Map<String, Object?>? extensions;

  /// Computes the effective [Environment] for [entry] by shallow-merging
  /// `entry.environment` on top of the root [environment].
  Environment? effectiveEnvironmentFor(ImageEntry entry) {
    if (environment == null) return entry.environment;
    return environment!.merge(entry.environment);
  }

  /// Serializes this document to a JSON-compatible map, omitting `null` fields.
  Map<String, Object?> toJson() => <String, Object?>{
        if (schema != null) r'$schema': schema,
        'schemaVersion': schemaVersion,
        'sceneType': sceneType.value,
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (createdAt != null) 'createdAt': createdAt,
        if (generator != null) 'generator': generator!.toJson(),
        if (testCase != null) 'testCase': testCase!.toJson(),
        if (environment != null) 'environment': environment!.toJson(),
        if (goldens != null)
          'goldens': goldens!.map((e) => e.toJson()).toList(growable: false),
        if (candidates != null)
          'candidates':
              candidates!.map((e) => e.toJson()).toList(growable: false),
        if (passes != null)
          'passes': passes!.map((e) => e.toJson()).toList(growable: false),
        if (failures != null)
          'failures': failures!.map((e) => e.toJson()).toList(growable: false),
        if (extensions != null) 'extensions': extensions,
      };

  /// Parses and validates an [OpenGoldenDocument] from a decoded JSON object.
  ///
  /// Throws [UnsupportedVersionException] for valid SemVer versions outside
  /// `0.1.x`, and [ValidationException] for schema or semantic violations.
  static OpenGoldenDocument fromJson(
    Map<String, Object?> json, {
    PixelSize? canvasSize,
  }) =>
      parseAndValidateDocument(json, canvasSize: canvasSize);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenGoldenDocument &&
          schema == other.schema &&
          schemaVersion == other.schemaVersion &&
          sceneType == other.sceneType &&
          name == other.name &&
          description == other.description &&
          createdAt == other.createdAt &&
          generator == other.generator &&
          testCase == other.testCase &&
          environment == other.environment &&
          deepEquals(goldens, other.goldens) &&
          deepEquals(candidates, other.candidates) &&
          deepEquals(passes, other.passes) &&
          deepEquals(failures, other.failures) &&
          deepEquals(extensions, other.extensions);

  @override
  int get hashCode => Object.hash(
        schema,
        schemaVersion,
        sceneType,
        name,
        description,
        createdAt,
        generator,
        testCase,
        environment,
        deepHash(goldens),
        deepHash(candidates),
        deepHash(passes),
        deepHash(failures),
        deepHash(extensions),
      );

  @override
  String toString() => 'OpenGoldenDocument(schemaVersion: $schemaVersion, '
      'sceneType: ${sceneType.value}, name: $name)';
}
