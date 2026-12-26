import 'errors.dart';
import 'models.dart';

final RegExp _semverRegex =
    RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$');
final RegExp _v01Regex = RegExp(r'^0\.1\.(0|[1-9][0-9]*)$');
final RegExp _rfc3339Regex = RegExp(
  r'^\d{4}-\d{2}-\d{2}[Tt ]\d{2}:\d{2}:\d{2}(\.\d+)?([Zz]|[+-]\d{2}:\d{2})$',
);

/// Validates [schemaVersion] against 3-part SemVer and the `0.1.x` support line.
void validateSchemaVersion(String schemaVersion) {
  if (!_semverRegex.hasMatch(schemaVersion)) {
    throw ValidationException(
      'Invalid schemaVersion "$schemaVersion": expected 3-part SemVer (e.g. "0.1.0").',
    );
  }
  if (!_v01Regex.hasMatch(schemaVersion)) {
    throw UnsupportedVersionException(
      schemaVersion,
      'Unsupported schemaVersion "$schemaVersion": this reader supports 0.1.x.',
    );
  }
}

/// Parses and validates a raw JSON object into an [OpenGoldenDocument].
///
/// Unrecognized properties are tolerated per OpenGolden forward-compatibility rules.
OpenGoldenDocument parseAndValidateDocument(
  Map<String, Object?> json, {
  PixelSize? canvasSize,
}) {
  final rawVersion = json['schemaVersion'];
  if (rawVersion is! String) {
    throw const ValidationException(
      'Missing or non-string required property "schemaVersion".',
    );
  }
  validateSchemaVersion(rawVersion);

  final rawSceneType = json['sceneType'];
  if (rawSceneType is! String) {
    throw const ValidationException(
      'Missing or non-string required property "sceneType".',
    );
  }
  final sceneType = SceneType.fromValue(rawSceneType);

  final schema = _optionalNonEmptyString(json, r'$schema', r'$schema');
  final name = _optionalNonEmptyString(json, 'name', 'name');
  final description = _optionalString(json, 'description', 'description');
  final createdAt = _optionalRfc3339(json, 'createdAt', 'createdAt');

  final generator = _optionalObject(
    json,
    'generator',
    'generator',
    parseGenerator,
  );
  final testCase = _optionalObject(
    json,
    'testCase',
    'testCase',
    parseTestCase,
  );
  final environment = _optionalObject(
    json,
    'environment',
    'environment',
    parseEnvironment,
  );
  final extensions = _optionalExtensions(json, 'extensions', 'extensions');

  final goldens = _optionalImageEntryList(json, 'goldens', 'goldens');
  final candidates = _optionalImageEntryList(json, 'candidates', 'candidates');
  final passes = _optionalImageEntryList(json, 'passes', 'passes');
  final failures = _optionalFailureEntryList(json, 'failures', 'failures');

  final document = OpenGoldenDocument(
    schema: schema,
    schemaVersion: rawVersion,
    sceneType: sceneType,
    name: name,
    description: description,
    createdAt: createdAt,
    generator: generator,
    testCase: testCase,
    environment: environment,
    goldens: goldens,
    candidates: candidates,
    passes: passes,
    failures: failures,
    extensions: extensions,
  );

  validateDocument(document, canvasSize: canvasSize);
  return document;
}

/// Validates a typed [OpenGoldenDocument] against v0.1 schema, semantic, and
/// optional PNG [canvasSize] rules.
void validateDocument(
  OpenGoldenDocument document, {
  PixelSize? canvasSize,
}) {
  validateSchemaVersion(document.schemaVersion);

  if (document.schema != null && document.schema!.isEmpty) {
    throw const ValidationException(r'$schema must be a non-empty URI string.');
  }
  if (document.name != null && document.name!.isEmpty) {
    throw const ValidationException('name must be a non-empty string.');
  }
  if (document.createdAt != null) {
    _validateRfc3339(document.createdAt!, 'createdAt');
  }
  if (document.generator != null) {
    _validateGenerator(document.generator!, 'generator');
  }
  if (document.testCase != null) {
    _validateTestCase(document.testCase!, 'testCase');
  }
  if (document.environment != null) {
    _validateEnvironment(document.environment!, 'environment');
  }
  if (document.extensions != null) {
    _validateExtensions(document.extensions!, 'extensions');
  }

  switch (document.sceneType) {
    case SceneType.golden:
      if (document.candidates != null ||
          document.passes != null ||
          document.failures != null) {
        throw const ValidationException(
          'sceneType "golden" must not contain candidates, passes, or failures.',
        );
      }
      _validateSceneImageList(
        document.goldens,
        label: 'goldens',
        canvasSize: canvasSize,
      );
    case SceneType.candidate:
      if (document.goldens != null ||
          document.passes != null ||
          document.failures != null) {
        throw const ValidationException(
          'sceneType "candidate" must not contain goldens, passes, or failures.',
        );
      }
      _validateSceneImageList(
        document.candidates,
        label: 'candidates',
        canvasSize: canvasSize,
      );
    case SceneType.failure:
      if (document.goldens != null || document.candidates != null) {
        throw const ValidationException(
          'sceneType "failure" must not contain goldens or candidates.',
        );
      }
      final seenIds = <String>{};
      final passes = document.passes;
      if (passes != null) {
        for (var i = 0; i < passes.length; i++) {
          final entry = passes[i];
          final label = 'passes[$i]';
          _validateImageEntry(
            entry,
            label: label,
            requireId: true,
            requireBounds: false,
            canvasSize: canvasSize,
          );
          if (!seenIds.add(entry.id!)) {
            throw ValidationException(
              'Duplicate entry id "${entry.id}" in passes/failures.',
            );
          }
        }
      }
      final failures = document.failures;
      if (failures != null) {
        for (var i = 0; i < failures.length; i++) {
          final failure = failures[i];
          final label = 'failures[$i]';
          _validateFailureEntry(
            failure,
            label: label,
            canvasSize: canvasSize,
          );
          if (!seenIds.add(failure.id)) {
            throw ValidationException(
              'Duplicate entry id "${failure.id}" across passes and failures.',
            );
          }
        }
      }
  }
}

void _validateSceneImageList(
  List<ImageEntry>? entries, {
  required String label,
  required PixelSize? canvasSize,
}) {
  if (entries == null) return;
  final seenIds = <String>{};
  final requireBounds = entries.length >= 2;
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    _validateImageEntry(
      entry,
      label: '$label[$i]',
      requireId: true,
      requireBounds: requireBounds,
      canvasSize: canvasSize,
    );
    if (!seenIds.add(entry.id!)) {
      throw ValidationException('Duplicate entry id "${entry.id}" in $label.');
    }
  }
}

void _validateImageEntry(
  ImageEntry entry, {
  required String label,
  required bool requireId,
  required bool requireBounds,
  required PixelSize? canvasSize,
}) {
  if (requireId) {
    if (entry.id == null || entry.id!.isEmpty) {
      throw ValidationException('$label.id is required and must be non-empty.');
    }
  } else if (entry.id != null && entry.id!.isEmpty) {
    throw ValidationException('$label.id must be a non-empty string.');
  }
  if (entry.name != null && entry.name!.isEmpty) {
    throw ValidationException('$label.name must be a non-empty string.');
  }
  if (requireBounds && entry.bounds == null) {
    throw ValidationException(
      '$label.bounds is required when 2 or more entries are present.',
    );
  }
  if (entry.bounds != null) {
    _validatePixelRect(entry.bounds!, '$label.bounds', canvasSize: canvasSize);
  }
  if (entry.environment != null) {
    _validateEnvironment(entry.environment!, '$label.environment');
  }
  if (entry.extensions != null) {
    _validateExtensions(entry.extensions!, '$label.extensions');
  }
}

void _validateFailureEntry(
  FailureEntry failure, {
  required String label,
  required PixelSize? canvasSize,
}) {
  if (failure.id.isEmpty) {
    throw ValidationException('$label.id must be a non-empty string.');
  }
  if (failure.name != null && failure.name!.isEmpty) {
    throw ValidationException('$label.name must be a non-empty string.');
  }
  if (failure.diffPixels != null && failure.diffPixels! < 0) {
    throw ValidationException('$label.diffPixels must be >= 0.');
  }
  if (failure.totalPixels != null && failure.totalPixels! < 1) {
    throw ValidationException('$label.totalPixels must be >= 1.');
  }
  if (failure.diffPixels != null &&
      failure.totalPixels != null &&
      failure.diffPixels! > failure.totalPixels!) {
    throw ValidationException(
      '$label.diffPixels (${failure.diffPixels}) must be <= '
      'totalPixels (${failure.totalPixels}).',
    );
  }
  if (failure.diffRatio != null) {
    _validateUnitInterval(failure.diffRatio!, '$label.diffRatio');
  }
  if (failure.tolerance != null) {
    _validateUnitInterval(failure.tolerance!, '$label.tolerance');
  }
  if (failure.expectedSize != null) {
    _validatePixelSize(failure.expectedSize!, '$label.expectedSize');
  }
  if (failure.actualSize != null) {
    _validatePixelSize(failure.actualSize!, '$label.actualSize');
  }
  if (failure.golden != null) {
    _validateImageEntry(
      failure.golden!,
      label: '$label.golden',
      requireId: false,
      requireBounds: false,
      canvasSize: canvasSize,
    );
  }
  if (failure.candidate != null) {
    _validateImageEntry(
      failure.candidate!,
      label: '$label.candidate',
      requireId: false,
      requireBounds: false,
      canvasSize: canvasSize,
    );
  }
  if (failure.diffAbsolute != null) {
    _validateImageEntry(
      failure.diffAbsolute!,
      label: '$label.diffAbsolute',
      requireId: false,
      requireBounds: false,
      canvasSize: canvasSize,
    );
  }
  if (failure.diffRelative != null) {
    _validateImageEntry(
      failure.diffRelative!,
      label: '$label.diffRelative',
      requireId: false,
      requireBounds: false,
      canvasSize: canvasSize,
    );
  }
  if (failure.extensions != null) {
    _validateExtensions(failure.extensions!, '$label.extensions');
  }
}

void _validatePixelRect(
  PixelRect rect,
  String label, {
  required PixelSize? canvasSize,
}) {
  if (rect.x < 0 || rect.y < 0 || rect.width < 1 || rect.height < 1) {
    throw ValidationException(
      '$label has invalid dimensions: $rect (require x >= 0, y >= 0, width >= 1, height >= 1).',
    );
  }
  if (canvasSize != null) {
    if (rect.x + rect.width > canvasSize.width ||
        rect.y + rect.height > canvasSize.height) {
      throw ValidationException(
        '$label ($rect) exceeds PNG canvas (${canvasSize.width}x${canvasSize.height}).',
      );
    }
  }
}

void _validatePixelSize(PixelSize size, String label) {
  if (size.width < 1 || size.height < 1) {
    throw ValidationException(
      '$label has invalid dimensions: $size (require width >= 1, height >= 1).',
    );
  }
}

void _validateGenerator(Generator generator, String label) {
  _validateOptionalNonEmpty(generator.name, '$label.name');
  _validateOptionalNonEmpty(generator.version, '$label.version');
  _validateOptionalNonEmpty(generator.framework, '$label.framework');
  _validateOptionalNonEmpty(
    generator.frameworkVersion,
    '$label.frameworkVersion',
  );
}

void _validateTestCase(TestCase testCase, String label) {
  _validateOptionalNonEmpty(testCase.file, '$label.file');
  _validateOptionalNonEmpty(testCase.suite, '$label.suite');
  _validateOptionalNonEmpty(testCase.name, '$label.name');
}

void _validateEnvironment(Environment environment, String label) {
  _validateOptionalNonEmpty(environment.hostOs, '$label.hostOs');
  _validateOptionalNonEmpty(
    environment.simulatedPlatform,
    '$label.simulatedPlatform',
  );
  _validateOptionalNonEmpty(environment.device, '$label.device');
  _validateOptionalNonEmpty(environment.colorScheme, '$label.colorScheme');
  _validateOptionalNonEmpty(environment.locale, '$label.locale');
  if (environment.devicePixelRatio != null) {
    _validatePositiveFinite(
      environment.devicePixelRatio!,
      '$label.devicePixelRatio',
    );
  }
  if (environment.textScaleFactor != null) {
    _validatePositiveFinite(
      environment.textScaleFactor!,
      '$label.textScaleFactor',
    );
  }
}

void _validateExtensions(Map<String, Object?> extensions, String label) {
  for (final key in extensions.keys) {
    if (key.isEmpty) {
      throw ValidationException('$label keys must be non-empty strings.');
    }
  }
}

void _validateOptionalNonEmpty(String? value, String label) {
  if (value != null && value.isEmpty) {
    throw ValidationException('$label must be a non-empty string.');
  }
}

void _validatePositiveFinite(double value, String label) {
  if (!value.isFinite || value <= 0) {
    throw ValidationException('$label must be a finite number > 0.');
  }
}

void _validateUnitInterval(double value, String label) {
  if (!value.isFinite || value < 0.0 || value > 1.0) {
    throw ValidationException('$label must be a finite number in [0.0, 1.0].');
  }
}

void _validateRfc3339(String value, String label) {
  if (!_rfc3339Regex.hasMatch(value) || DateTime.tryParse(value) == null) {
    throw ValidationException(
      '$label must be a valid RFC 3339 / ISO 8601 date-time string.',
    );
  }
}

// ---------------------------------------------------------------------------
// Strict JSON parsers (preserve integer vs float checks and tolerate unknown keys)
// ---------------------------------------------------------------------------

PixelRect parsePixelRect(Map<String, Object?> json, String label) {
  final x = _requiredStrictInt(json, 'x', '$label.x');
  final y = _requiredStrictInt(json, 'y', '$label.y');
  final width = _requiredStrictInt(json, 'width', '$label.width');
  final height = _requiredStrictInt(json, 'height', '$label.height');
  final rect = PixelRect(x: x, y: y, width: width, height: height);
  _validatePixelRect(rect, label, canvasSize: null);
  return rect;
}

PixelSize parsePixelSize(Map<String, Object?> json, String label) {
  final width = _requiredStrictInt(json, 'width', '$label.width');
  final height = _requiredStrictInt(json, 'height', '$label.height');
  final size = PixelSize(width: width, height: height);
  _validatePixelSize(size, label);
  return size;
}

Generator parseGenerator(Map<String, Object?> json, String label) {
  final generator = Generator(
    name: _optionalNonEmptyString(json, 'name', '$label.name'),
    version: _optionalNonEmptyString(json, 'version', '$label.version'),
    framework: _optionalNonEmptyString(json, 'framework', '$label.framework'),
    frameworkVersion: _optionalNonEmptyString(
      json,
      'frameworkVersion',
      '$label.frameworkVersion',
    ),
  );
  _validateGenerator(generator, label);
  return generator;
}

TestCase parseTestCase(Map<String, Object?> json, String label) {
  final testCase = TestCase(
    file: _optionalNonEmptyString(json, 'file', '$label.file'),
    suite: _optionalNonEmptyString(json, 'suite', '$label.suite'),
    name: _optionalNonEmptyString(json, 'name', '$label.name'),
  );
  _validateTestCase(testCase, label);
  return testCase;
}

Environment parseEnvironment(Map<String, Object?> json, String label) {
  final rawTextDir =
      _optionalNonEmptyString(json, 'textDirection', '$label.textDirection');
  final env = Environment(
    hostOs: _optionalNonEmptyString(json, 'hostOs', '$label.hostOs'),
    simulatedPlatform: _optionalNonEmptyString(
      json,
      'simulatedPlatform',
      '$label.simulatedPlatform',
    ),
    device: _optionalNonEmptyString(json, 'device', '$label.device'),
    devicePixelRatio: _optionalFiniteDouble(
      json,
      'devicePixelRatio',
      '$label.devicePixelRatio',
    ),
    colorScheme:
        _optionalNonEmptyString(json, 'colorScheme', '$label.colorScheme'),
    locale: _optionalNonEmptyString(json, 'locale', '$label.locale'),
    textDirection: rawTextDir != null
        ? OpenGoldenTextDirection.fromValue(rawTextDir)
        : null,
    textScaleFactor: _optionalFiniteDouble(
      json,
      'textScaleFactor',
      '$label.textScaleFactor',
    ),
  );
  _validateEnvironment(env, label);
  return env;
}

ImageEntry parseImageEntry(
  Map<String, Object?> json,
  String label, {
  required bool requireId,
}) {
  final id = requireId
      ? _requiredNonEmptyString(json, 'id', '$label.id')
      : _optionalNonEmptyString(json, 'id', '$label.id');
  return ImageEntry(
    id: id,
    name: _optionalNonEmptyString(json, 'name', '$label.name'),
    description: _optionalString(json, 'description', '$label.description'),
    bounds: _optionalObject(json, 'bounds', '$label.bounds', parsePixelRect),
    environment: _optionalObject(
      json,
      'environment',
      '$label.environment',
      parseEnvironment,
    ),
    extensions: _optionalExtensions(json, 'extensions', '$label.extensions'),
  );
}

FailureEntry parseFailureEntry(Map<String, Object?> json, String label) {
  final id = _requiredNonEmptyString(json, 'id', '$label.id');
  final rawReason = _optionalNonEmptyString(json, 'reason', '$label.reason');
  return FailureEntry(
    id: id,
    name: _optionalNonEmptyString(json, 'name', '$label.name'),
    description: _optionalString(json, 'description', '$label.description'),
    reason: rawReason != null ? FailureReason.fromValue(rawReason) : null,
    diffPixels: _optionalStrictInt(json, 'diffPixels', '$label.diffPixels'),
    totalPixels: _optionalStrictInt(json, 'totalPixels', '$label.totalPixels'),
    diffRatio: _optionalFiniteDouble(json, 'diffRatio', '$label.diffRatio'),
    tolerance: _optionalFiniteDouble(json, 'tolerance', '$label.tolerance'),
    expectedSize: _optionalObject(
      json,
      'expectedSize',
      '$label.expectedSize',
      parsePixelSize,
    ),
    actualSize: _optionalObject(
      json,
      'actualSize',
      '$label.actualSize',
      parsePixelSize,
    ),
    message: _optionalString(json, 'message', '$label.message'),
    golden: _optionalObject(
      json,
      'golden',
      '$label.golden',
      (map, l) => parseImageEntry(map, l, requireId: false),
    ),
    candidate: _optionalObject(
      json,
      'candidate',
      '$label.candidate',
      (map, l) => parseImageEntry(map, l, requireId: false),
    ),
    diffAbsolute: _optionalObject(
      json,
      'diffAbsolute',
      '$label.diffAbsolute',
      (map, l) => parseImageEntry(map, l, requireId: false),
    ),
    diffRelative: _optionalObject(
      json,
      'diffRelative',
      '$label.diffRelative',
      (map, l) => parseImageEntry(map, l, requireId: false),
    ),
    extensions: _optionalExtensions(json, 'extensions', '$label.extensions'),
  );
}

String _requiredNonEmptyString(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) {
    throw ValidationException('Missing required property "$label".');
  }
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw ValidationException('$label must be a non-empty string.');
  }
  return value;
}

String? _optionalNonEmptyString(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw ValidationException('$label must be a non-empty string.');
  }
  return value;
}

String? _optionalString(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! String) {
    throw ValidationException('$label must be a string.');
  }
  return value;
}

String? _optionalRfc3339(
  Map<String, Object?> json,
  String key,
  String label,
) {
  final value = _optionalNonEmptyString(json, key, label);
  if (value != null) {
    _validateRfc3339(value, label);
  }
  return value;
}

int _requiredStrictInt(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) {
    throw ValidationException('Missing required integer property "$label".');
  }
  final value = json[key];
  if (value is! int) {
    throw ValidationException('$label must be an integer.');
  }
  return value;
}

int? _optionalStrictInt(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! int) {
    throw ValidationException('$label must be an integer.');
  }
  return value;
}

double? _optionalFiniteDouble(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! num || !value.isFinite) {
    throw ValidationException('$label must be a finite number.');
  }
  return value.toDouble();
}

T? _optionalObject<T>(
  Map<String, Object?> json,
  String key,
  String label,
  T Function(Map<String, Object?> map, String label) parser,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! Map<Object?, Object?>) {
    throw ValidationException('$label must be a JSON object.');
  }
  return parser(_asStringKeyedMap(value, label), label);
}

Map<String, Object?>? _optionalExtensions(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! Map<Object?, Object?>) {
    throw ValidationException('$label must be a JSON object.');
  }
  final map = _asStringKeyedMap(value, label);
  _validateExtensions(map, label);
  return map;
}

List<ImageEntry>? _optionalImageEntryList(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! List<Object?>) {
    throw ValidationException('$label must be a JSON array.');
  }
  return List<ImageEntry>.generate(value.length, (i) {
    final item = value[i];
    if (item is! Map<Object?, Object?>) {
      throw ValidationException('$label[$i] must be a JSON object.');
    }
    return parseImageEntry(
      _asStringKeyedMap(item, '$label[$i]'),
      '$label[$i]',
      requireId: true,
    );
  }, growable: false);
}

List<FailureEntry>? _optionalFailureEntryList(
  Map<String, Object?> json,
  String key,
  String label,
) {
  if (!json.containsKey(key)) return null;
  final value = json[key];
  if (value is! List<Object?>) {
    throw ValidationException('$label must be a JSON array.');
  }
  return List<FailureEntry>.generate(value.length, (i) {
    final item = value[i];
    if (item is! Map<Object?, Object?>) {
      throw ValidationException('$label[$i] must be a JSON object.');
    }
    return parseFailureEntry(
      _asStringKeyedMap(item, '$label[$i]'),
      '$label[$i]',
    );
  }, growable: false);
}

Map<String, Object?> _asStringKeyedMap(
  Map<Object?, Object?> raw,
  String label,
) {
  final result = <String, Object?>{};
  for (final entry in raw.entries) {
    final k = entry.key;
    if (k is! String) {
      throw ValidationException('$label must have string keys.');
    }
    result[k] = entry.value;
  }
  return result;
}
