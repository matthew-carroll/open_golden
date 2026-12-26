using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace OpenGolden;

/// <summary>
/// Full OpenGolden v0.1 schema, semantic, and PNG canvas-bounds validator and strict JSON parser.
/// </summary>
internal static partial class Validator
{
    [GeneratedRegex(@"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$", RegexOptions.CultureInvariant)]
    private static partial Regex SemVerRegex();

    [GeneratedRegex(@"^0\.1\.(0|[1-9][0-9]*)$", RegexOptions.CultureInvariant)]
    private static partial Regex V01Regex();

    [GeneratedRegex(@"^\d{4}-\d{2}-\d{2}[Tt ]\d{2}:\d{2}:\d{2}(\.\d+)?([Zz]|[+-]\d{2}:\d{2})$", RegexOptions.CultureInvariant)]
    private static partial Regex Rfc3339Regex();

    /// <summary>
    /// Validates <paramref name="schemaVersion"/> against 3-part SemVer and the <c>0.1.x</c> support line.
    /// </summary>
    public static void ValidateSchemaVersion(string? schemaVersion)
    {
        if (string.IsNullOrEmpty(schemaVersion) || !SemVerRegex().IsMatch(schemaVersion))
        {
            throw new ValidationException(
                $"Invalid schemaVersion \"{schemaVersion}\": expected 3-part SemVer (e.g. \"0.1.0\").");
        }

        if (!V01Regex().IsMatch(schemaVersion))
        {
            throw new UnsupportedVersionException(
                schemaVersion,
                $"Unsupported schemaVersion \"{schemaVersion}\": this reader supports 0.1.x.");
        }
    }

    /// <summary>
    /// Parses and validates a JSON object <see cref="JsonElement"/> into an <see cref="OpenGoldenDocument"/>.
    /// Unrecognized properties are tolerated per OpenGolden forward-compatibility rules.
    /// </summary>
    public static OpenGoldenDocument ParseAndValidateDocument(JsonElement root, PixelSize? canvasSize = null)
    {
        if (root.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException("OpenGolden document must be a JSON object.");
        }

        if (!root.TryGetProperty("schemaVersion", out JsonElement rawVersionProp) ||
            rawVersionProp.ValueKind != JsonValueKind.String)
        {
            throw new ValidationException("Missing or non-string required property \"schemaVersion\".");
        }

        string rawVersion = rawVersionProp.GetString()!;
        ValidateSchemaVersion(rawVersion);

        if (!root.TryGetProperty("sceneType", out JsonElement rawSceneTypeProp) ||
            rawSceneTypeProp.ValueKind != JsonValueKind.String)
        {
            throw new ValidationException("Missing or non-string required property \"sceneType\".");
        }

        SceneType sceneType = SceneTypeExtensions.Parse(rawSceneTypeProp.GetString()!);

        string? schema = OptionalNonEmptyString(root, "$schema", "$schema");
        string? name = OptionalNonEmptyString(root, "name", "name");
        string? description = OptionalString(root, "description", "description");
        string? createdAt = OptionalRfc3339(root, "createdAt", "createdAt");

        Generator? generator = OptionalObject(root, "generator", "generator", ParseGenerator);
        TestCase? testCase = OptionalObject(root, "testCase", "testCase", ParseTestCase);
        OpenGoldenEnvironment? environment = OptionalObject(root, "environment", "environment", ParseEnvironment);
        IReadOnlyDictionary<string, JsonNode?>? extensions = OptionalExtensions(root, "extensions", "extensions");

        IReadOnlyList<ImageEntry>? goldens = OptionalImageEntryList(root, "goldens", "goldens");
        IReadOnlyList<ImageEntry>? candidates = OptionalImageEntryList(root, "candidates", "candidates");
        IReadOnlyList<ImageEntry>? passes = OptionalImageEntryList(root, "passes", "passes");
        IReadOnlyList<FailureEntry>? failures = OptionalFailureEntryList(root, "failures", "failures");

        var document = new OpenGoldenDocument
        {
            Schema = schema,
            SchemaVersion = rawVersion,
            SceneType = sceneType,
            Name = name,
            Description = description,
            CreatedAt = createdAt,
            Generator = generator,
            TestCase = testCase,
            Environment = environment,
            Goldens = goldens,
            Candidates = candidates,
            Passes = passes,
            Failures = failures,
            Extensions = extensions,
        };

        ValidateDocument(document, canvasSize);
        return document;
    }

    /// <summary>
    /// Validates a typed <see cref="OpenGoldenDocument"/> against v0.1 schema, semantic,
    /// and optional PNG <paramref name="canvasSize"/> rules.
    /// </summary>
    public static void ValidateDocument(OpenGoldenDocument document, PixelSize? canvasSize = null)
    {
        ArgumentNullException.ThrowIfNull(document);

        ValidateSchemaVersion(document.SchemaVersion);

        if (document.Schema is not null && document.Schema.Length == 0)
        {
            throw new ValidationException("$schema must be a non-empty URI string.");
        }

        if (document.Name is not null && document.Name.Length == 0)
        {
            throw new ValidationException("name must be a non-empty string.");
        }

        if (document.CreatedAt is not null)
        {
            ValidateRfc3339(document.CreatedAt, "createdAt");
        }

        if (document.Generator is not null)
        {
            ValidateGenerator(document.Generator, "generator");
        }

        if (document.TestCase is not null)
        {
            ValidateTestCase(document.TestCase, "testCase");
        }

        if (document.Environment is not null)
        {
            ValidateEnvironment(document.Environment, "environment");
        }

        if (document.Extensions is not null)
        {
            ValidateExtensions(document.Extensions, "extensions");
        }

        switch (document.SceneType)
        {
            case SceneType.Golden:
                if (document.Candidates is not null ||
                    document.Passes is not null ||
                    document.Failures is not null)
                {
                    throw new ValidationException(
                        "sceneType \"golden\" must not contain candidates, passes, or failures.");
                }

                ValidateSceneImageList(document.Goldens, "goldens", canvasSize);
                break;

            case SceneType.Candidate:
                if (document.Goldens is not null ||
                    document.Passes is not null ||
                    document.Failures is not null)
                {
                    throw new ValidationException(
                        "sceneType \"candidate\" must not contain goldens, passes, or failures.");
                }

                ValidateSceneImageList(document.Candidates, "candidates", canvasSize);
                break;

            case SceneType.Failure:
                if (document.Goldens is not null || document.Candidates is not null)
                {
                    throw new ValidationException(
                        "sceneType \"failure\" must not contain goldens or candidates.");
                }

                var seenIds = new HashSet<string>(StringComparer.Ordinal);
                if (document.Passes is not null)
                {
                    for (int i = 0; i < document.Passes.Count; i++)
                    {
                        ImageEntry entry = document.Passes[i]
                            ?? throw new ValidationException($"passes[{i}] must not be null.");
                        ValidateImageEntry(
                            entry,
                            $"passes[{i}]",
                            requireId: true,
                            requireBounds: false,
                            canvasSize);
                        if (!seenIds.Add(entry.Id!))
                        {
                            throw new ValidationException(
                                $"Duplicate entry id \"{entry.Id}\" in passes/failures.");
                        }
                    }
                }

                if (document.Failures is not null)
                {
                    for (int i = 0; i < document.Failures.Count; i++)
                    {
                        FailureEntry failure = document.Failures[i]
                            ?? throw new ValidationException($"failures[{i}] must not be null.");
                        ValidateFailureEntry(failure, $"failures[{i}]", canvasSize);
                        if (!seenIds.Add(failure.Id))
                        {
                            throw new ValidationException(
                                $"Duplicate entry id \"{failure.Id}\" across passes and failures.");
                        }
                    }
                }

                break;

            default:
                throw new ValidationException($"Invalid sceneType \"{document.SceneType}\".");
        }
    }

    public static PixelRect ParsePixelRect(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        int x = RequiredStrictInt32(element, "x", $"{label}.x");
        int y = RequiredStrictInt32(element, "y", $"{label}.y");
        int width = RequiredStrictInt32(element, "width", $"{label}.width");
        int height = RequiredStrictInt32(element, "height", $"{label}.height");

        var rect = new PixelRect(x, y, width, height);
        ValidatePixelRect(rect, label, canvasSize: null);
        return rect;
    }

    public static PixelSize ParsePixelSize(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        int width = RequiredStrictInt32(element, "width", $"{label}.width");
        int height = RequiredStrictInt32(element, "height", $"{label}.height");

        var size = new PixelSize(width, height);
        ValidatePixelSize(size, label);
        return size;
    }

    public static Generator ParseGenerator(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        var generator = new Generator
        {
            Name = OptionalNonEmptyString(element, "name", $"{label}.name"),
            Version = OptionalNonEmptyString(element, "version", $"{label}.version"),
            Framework = OptionalNonEmptyString(element, "framework", $"{label}.framework"),
            FrameworkVersion = OptionalNonEmptyString(element, "frameworkVersion", $"{label}.frameworkVersion"),
        };

        ValidateGenerator(generator, label);
        return generator;
    }

    public static TestCase ParseTestCase(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        var testCase = new TestCase
        {
            File = OptionalNonEmptyString(element, "file", $"{label}.file"),
            Suite = OptionalNonEmptyString(element, "suite", $"{label}.suite"),
            Name = OptionalNonEmptyString(element, "name", $"{label}.name"),
        };

        ValidateTestCase(testCase, label);
        return testCase;
    }

    public static OpenGoldenEnvironment ParseEnvironment(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        string? rawTextDirection = OptionalNonEmptyString(element, "textDirection", $"{label}.textDirection");
        var environment = new OpenGoldenEnvironment
        {
            HostOs = OptionalNonEmptyString(element, "hostOs", $"{label}.hostOs"),
            SimulatedPlatform = OptionalNonEmptyString(element, "simulatedPlatform", $"{label}.simulatedPlatform"),
            Device = OptionalNonEmptyString(element, "device", $"{label}.device"),
            DevicePixelRatio = OptionalFiniteDouble(element, "devicePixelRatio", $"{label}.devicePixelRatio"),
            ColorScheme = OptionalNonEmptyString(element, "colorScheme", $"{label}.colorScheme"),
            Locale = OptionalNonEmptyString(element, "locale", $"{label}.locale"),
            TextDirection = rawTextDirection is not null ? TextDirectionExtensions.Parse(rawTextDirection) : null,
            TextScaleFactor = OptionalFiniteDouble(element, "textScaleFactor", $"{label}.textScaleFactor"),
        };

        ValidateEnvironment(environment, label);
        return environment;
    }

    public static ImageEntry ParseImageEntry(JsonElement element, string label, bool requireId)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        string? id = requireId
            ? RequiredNonEmptyString(element, "id", $"{label}.id")
            : OptionalNonEmptyString(element, "id", $"{label}.id");

        return new ImageEntry
        {
            Id = id,
            Name = OptionalNonEmptyString(element, "name", $"{label}.name"),
            Description = OptionalString(element, "description", $"{label}.description"),
            Bounds = OptionalObject(element, "bounds", $"{label}.bounds", ParsePixelRect),
            Environment = OptionalObject(element, "environment", $"{label}.environment", ParseEnvironment),
            Extensions = OptionalExtensions(element, "extensions", $"{label}.extensions"),
        };
    }

    public static FailureEntry ParseFailureEntry(JsonElement element, string label)
    {
        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        string id = RequiredNonEmptyString(element, "id", $"{label}.id");
        string? rawReason = OptionalNonEmptyString(element, "reason", $"{label}.reason");

        return new FailureEntry
        {
            Id = id,
            Name = OptionalNonEmptyString(element, "name", $"{label}.name"),
            Description = OptionalString(element, "description", $"{label}.description"),
            Reason = rawReason is not null ? FailureReasonExtensions.Parse(rawReason) : null,
            DiffPixels = OptionalStrictInt64(element, "diffPixels", $"{label}.diffPixels"),
            TotalPixels = OptionalStrictInt64(element, "totalPixels", $"{label}.totalPixels"),
            DiffRatio = OptionalFiniteDouble(element, "diffRatio", $"{label}.diffRatio"),
            Tolerance = OptionalFiniteDouble(element, "tolerance", $"{label}.tolerance"),
            ExpectedSize = OptionalObject(element, "expectedSize", $"{label}.expectedSize", ParsePixelSize),
            ActualSize = OptionalObject(element, "actualSize", $"{label}.actualSize", ParsePixelSize),
            Message = OptionalString(element, "message", $"{label}.message"),
            Golden = OptionalObject(element, "golden", $"{label}.golden", ParseSubImageEntry),
            Candidate = OptionalObject(element, "candidate", $"{label}.candidate", ParseSubImageEntry),
            DiffAbsolute = OptionalObject(element, "diffAbsolute", $"{label}.diffAbsolute", ParseSubImageEntry),
            DiffRelative = OptionalObject(element, "diffRelative", $"{label}.diffRelative", ParseSubImageEntry),
            Extensions = OptionalExtensions(element, "extensions", $"{label}.extensions"),
        };
    }

    private static ImageEntry ParseSubImageEntry(JsonElement element, string label)
    {
        return ParseImageEntry(element, label, requireId: false);
    }

    private static void ValidateSceneImageList(
        IReadOnlyList<ImageEntry>? entries,
        string label,
        PixelSize? canvasSize)
    {
        if (entries is null)
        {
            return;
        }

        var seenIds = new HashSet<string>(StringComparer.Ordinal);
        bool requireBounds = entries.Count >= 2;
        for (int i = 0; i < entries.Count; i++)
        {
            ImageEntry entry = entries[i]
                ?? throw new ValidationException($"{label}[{i}] must not be null.");
            ValidateImageEntry(entry, $"{label}[{i}]", requireId: true, requireBounds, canvasSize);
            if (!seenIds.Add(entry.Id!))
            {
                throw new ValidationException($"Duplicate entry id \"{entry.Id}\" in {label}.");
            }
        }
    }

    private static void ValidateImageEntry(
        ImageEntry entry,
        string label,
        bool requireId,
        bool requireBounds,
        PixelSize? canvasSize)
    {
        if (requireId)
        {
            if (string.IsNullOrEmpty(entry.Id))
            {
                throw new ValidationException($"{label}.id is required and must be non-empty.");
            }
        }
        else if (entry.Id is not null && entry.Id.Length == 0)
        {
            throw new ValidationException($"{label}.id must be a non-empty string.");
        }

        if (entry.Name is not null && entry.Name.Length == 0)
        {
            throw new ValidationException($"{label}.name must be a non-empty string.");
        }

        if (requireBounds && entry.Bounds is null)
        {
            throw new ValidationException(
                $"{label}.bounds is required when 2 or more entries are present.");
        }

        if (entry.Bounds is not null)
        {
            ValidatePixelRect(entry.Bounds, $"{label}.bounds", canvasSize);
        }

        if (entry.Environment is not null)
        {
            ValidateEnvironment(entry.Environment, $"{label}.environment");
        }

        if (entry.Extensions is not null)
        {
            ValidateExtensions(entry.Extensions, $"{label}.extensions");
        }
    }

    private static void ValidateFailureEntry(
        FailureEntry failure,
        string label,
        PixelSize? canvasSize)
    {
        if (string.IsNullOrEmpty(failure.Id))
        {
            throw new ValidationException($"{label}.id must be a non-empty string.");
        }

        if (failure.Name is not null && failure.Name.Length == 0)
        {
            throw new ValidationException($"{label}.name must be a non-empty string.");
        }

        if (failure.Reason is not null && !Enum.IsDefined(failure.Reason.Value))
        {
            throw new ValidationException($"{label}.reason has invalid enum value \"{failure.Reason.Value}\".");
        }

        if (failure.DiffPixels is not null && failure.DiffPixels.Value < 0)
        {
            throw new ValidationException($"{label}.diffPixels must be >= 0.");
        }

        if (failure.TotalPixels is not null && failure.TotalPixels.Value < 1)
        {
            throw new ValidationException($"{label}.totalPixels must be >= 1.");
        }

        if (failure.DiffPixels is not null &&
            failure.TotalPixels is not null &&
            failure.DiffPixels.Value > failure.TotalPixels.Value)
        {
            throw new ValidationException(
                $"{label}.diffPixels ({failure.DiffPixels.Value}) must be <= totalPixels ({failure.TotalPixels.Value}).");
        }

        if (failure.DiffRatio is not null)
        {
            ValidateUnitInterval(failure.DiffRatio.Value, $"{label}.diffRatio");
        }

        if (failure.Tolerance is not null)
        {
            ValidateUnitInterval(failure.Tolerance.Value, $"{label}.tolerance");
        }

        if (failure.ExpectedSize is not null)
        {
            ValidatePixelSize(failure.ExpectedSize, $"{label}.expectedSize");
        }

        if (failure.ActualSize is not null)
        {
            ValidatePixelSize(failure.ActualSize, $"{label}.actualSize");
        }

        if (failure.Golden is not null)
        {
            ValidateImageEntry(failure.Golden, $"{label}.golden", requireId: false, requireBounds: false, canvasSize);
        }

        if (failure.Candidate is not null)
        {
            ValidateImageEntry(failure.Candidate, $"{label}.candidate", requireId: false, requireBounds: false, canvasSize);
        }

        if (failure.DiffAbsolute is not null)
        {
            ValidateImageEntry(failure.DiffAbsolute, $"{label}.diffAbsolute", requireId: false, requireBounds: false, canvasSize);
        }

        if (failure.DiffRelative is not null)
        {
            ValidateImageEntry(failure.DiffRelative, $"{label}.diffRelative", requireId: false, requireBounds: false, canvasSize);
        }

        if (failure.Extensions is not null)
        {
            ValidateExtensions(failure.Extensions, $"{label}.extensions");
        }
    }

    private static void ValidatePixelRect(PixelRect rect, string label, PixelSize? canvasSize)
    {
        if (rect.X < 0 || rect.Y < 0 || rect.Width < 1 || rect.Height < 1)
        {
            throw new ValidationException(
                $"{label} has invalid dimensions: {rect} (require x >= 0, y >= 0, width >= 1, height >= 1).");
        }

        if (canvasSize is not null)
        {
            if (rect.Right > canvasSize.Width || rect.Bottom > canvasSize.Height)
            {
                throw new ValidationException(
                    $"{label} ({rect}) exceeds PNG canvas ({canvasSize.Width}x{canvasSize.Height}).");
            }
        }
    }

    private static void ValidatePixelSize(PixelSize size, string label)
    {
        if (size.Width < 1 || size.Height < 1)
        {
            throw new ValidationException(
                $"{label} has invalid dimensions: {size} (require width >= 1, height >= 1).");
        }
    }

    private static void ValidateGenerator(Generator generator, string label)
    {
        ValidateOptionalNonEmpty(generator.Name, $"{label}.name");
        ValidateOptionalNonEmpty(generator.Version, $"{label}.version");
        ValidateOptionalNonEmpty(generator.Framework, $"{label}.framework");
        ValidateOptionalNonEmpty(generator.FrameworkVersion, $"{label}.frameworkVersion");
    }

    private static void ValidateTestCase(TestCase testCase, string label)
    {
        ValidateOptionalNonEmpty(testCase.File, $"{label}.file");
        ValidateOptionalNonEmpty(testCase.Suite, $"{label}.suite");
        ValidateOptionalNonEmpty(testCase.Name, $"{label}.name");
    }

    private static void ValidateEnvironment(OpenGoldenEnvironment environment, string label)
    {
        ValidateOptionalNonEmpty(environment.HostOs, $"{label}.hostOs");
        ValidateOptionalNonEmpty(environment.SimulatedPlatform, $"{label}.simulatedPlatform");
        ValidateOptionalNonEmpty(environment.Device, $"{label}.device");
        ValidateOptionalNonEmpty(environment.ColorScheme, $"{label}.colorScheme");
        ValidateOptionalNonEmpty(environment.Locale, $"{label}.locale");

        if (environment.TextDirection is not null && !Enum.IsDefined(environment.TextDirection.Value))
        {
            throw new ValidationException(
                $"{label}.textDirection has invalid enum value \"{environment.TextDirection.Value}\".");
        }

        if (environment.DevicePixelRatio is not null)
        {
            ValidatePositiveFinite(environment.DevicePixelRatio.Value, $"{label}.devicePixelRatio");
        }

        if (environment.TextScaleFactor is not null)
        {
            ValidatePositiveFinite(environment.TextScaleFactor.Value, $"{label}.textScaleFactor");
        }
    }

    private static void ValidateExtensions(IReadOnlyDictionary<string, JsonNode?> extensions, string label)
    {
        foreach (string key in extensions.Keys)
        {
            if (string.IsNullOrEmpty(key))
            {
                throw new ValidationException($"{label} keys must be non-empty strings.");
            }
        }
    }

    private static void ValidateOptionalNonEmpty(string? value, string label)
    {
        if (value is not null && value.Length == 0)
        {
            throw new ValidationException($"{label} must be a non-empty string.");
        }
    }

    private static void ValidatePositiveFinite(double value, string label)
    {
        if (!double.IsFinite(value) || value <= 0.0)
        {
            throw new ValidationException($"{label} must be a finite number > 0.");
        }
    }

    private static void ValidateUnitInterval(double value, string label)
    {
        if (!double.IsFinite(value) || value < 0.0 || value > 1.0)
        {
            throw new ValidationException($"{label} must be a finite number in [0.0, 1.0].");
        }
    }

    private static void ValidateRfc3339(string value, string label)
    {
        if (!Rfc3339Regex().IsMatch(value) ||
            !DateTimeOffset.TryParse(
                value,
                CultureInfo.InvariantCulture,
                DateTimeStyles.RoundtripKind,
                out _))
        {
            throw new ValidationException(
                $"{label} must be a valid RFC 3339 / ISO 8601 date-time string.");
        }
    }

    private static string RequiredNonEmptyString(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            throw new ValidationException($"Missing required property \"{label}\".");
        }

        if (prop.ValueKind != JsonValueKind.String)
        {
            throw new ValidationException($"{label} must be a non-empty string.");
        }

        string value = prop.GetString()!;
        if (value.Length == 0)
        {
            throw new ValidationException($"{label} must be a non-empty string.");
        }

        return value;
    }

    private static string? OptionalNonEmptyString(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.String)
        {
            throw new ValidationException($"{label} must be a non-empty string.");
        }

        string value = prop.GetString()!;
        if (value.Length == 0)
        {
            throw new ValidationException($"{label} must be a non-empty string.");
        }

        return value;
    }

    private static string? OptionalString(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.String)
        {
            throw new ValidationException($"{label} must be a string.");
        }

        return prop.GetString()!;
    }

    private static string? OptionalRfc3339(JsonElement obj, string key, string label)
    {
        string? value = OptionalNonEmptyString(obj, key, label);
        if (value is not null)
        {
            ValidateRfc3339(value, label);
        }

        return value;
    }

    private static int RequiredStrictInt32(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            throw new ValidationException($"Missing required integer property \"{label}\".");
        }

        if (prop.ValueKind != JsonValueKind.Number ||
            !prop.TryGetInt64(out long raw) ||
            raw < int.MinValue ||
            raw > int.MaxValue)
        {
            throw new ValidationException($"{label} must be an integer.");
        }

        return (int)raw;
    }

    private static long? OptionalStrictInt64(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Number || !prop.TryGetInt64(out long value))
        {
            throw new ValidationException($"{label} must be an integer.");
        }

        return value;
    }

    private static double? OptionalFiniteDouble(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Number ||
            !prop.TryGetDouble(out double value) ||
            !double.IsFinite(value))
        {
            throw new ValidationException($"{label} must be a finite number.");
        }

        return value;
    }

    private static T? OptionalObject<T>(
        JsonElement obj,
        string key,
        string label,
        Func<JsonElement, string, T> parser)
        where T : class
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        return parser(prop, label);
    }

    private static Dictionary<string, JsonNode?>? OptionalExtensions(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Object)
        {
            throw new ValidationException($"{label} must be a JSON object.");
        }

        var result = new Dictionary<string, JsonNode?>(StringComparer.Ordinal);
        foreach (JsonProperty entry in prop.EnumerateObject())
        {
            if (entry.Name.Length == 0)
            {
                throw new ValidationException($"{label} keys must be non-empty strings.");
            }

            result[entry.Name] = JsonNode.Parse(entry.Value.GetRawText());
        }

        return result;
    }

    private static List<ImageEntry>? OptionalImageEntryList(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Array)
        {
            throw new ValidationException($"{label} must be a JSON array.");
        }

        var list = new List<ImageEntry>(prop.GetArrayLength());
        int index = 0;
        foreach (JsonElement item in prop.EnumerateArray())
        {
            if (item.ValueKind != JsonValueKind.Object)
            {
                throw new ValidationException($"{label}[{index}] must be a JSON object.");
            }

            list.Add(ParseImageEntry(item, $"{label}[{index}]", requireId: true));
            index++;
        }

        return list;
    }

    private static List<FailureEntry>? OptionalFailureEntryList(JsonElement obj, string key, string label)
    {
        if (!obj.TryGetProperty(key, out JsonElement prop))
        {
            return null;
        }

        if (prop.ValueKind != JsonValueKind.Array)
        {
            throw new ValidationException($"{label} must be a JSON array.");
        }

        var list = new List<FailureEntry>(prop.GetArrayLength());
        int index = 0;
        foreach (JsonElement item in prop.EnumerateArray())
        {
            if (item.ValueKind != JsonValueKind.Object)
            {
                throw new ValidationException($"{label}[{index}] must be a JSON object.");
            }

            list.Add(ParseFailureEntry(item, $"{label}[{index}]"));
            index++;
        }

        return list;
    }
}
