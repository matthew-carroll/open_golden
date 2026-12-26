using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace OpenGolden;

/// <summary>
/// Role of a PNG scene in the OpenGolden protocol.
/// </summary>
public enum SceneType
{
    /// <summary>
    /// Approved baseline golden scene.
    /// </summary>
    Golden,

    /// <summary>
    /// Newly captured test screenshot or candidate scene.
    /// </summary>
    Candidate,

    /// <summary>
    /// Failure comparison composite scene containing passes and failures.
    /// </summary>
    Failure,
}

/// <summary>
/// Wire-value conversion helpers for <see cref="SceneType"/>.
/// </summary>
public static class SceneTypeExtensions
{
    /// <summary>
    /// Returns the JSON wire string for <paramref name="value"/>.
    /// </summary>
    public static string ToWireValue(this SceneType value)
    {
        return value switch
        {
            SceneType.Golden => "golden",
            SceneType.Candidate => "candidate",
            SceneType.Failure => "failure",
            _ => throw new ArgumentOutOfRangeException(nameof(value), value, "Unknown SceneType value."),
        };
    }

    /// <summary>
    /// Parses a JSON wire string into a <see cref="SceneType"/>, throwing
    /// <see cref="ValidationException"/> if invalid.
    /// </summary>
    public static SceneType Parse(string value)
    {
        return value switch
        {
            "golden" => SceneType.Golden,
            "candidate" => SceneType.Candidate,
            "failure" => SceneType.Failure,
            _ => throw new ValidationException(
                $"Invalid sceneType \"{value}\". Expected one of: golden, candidate, failure."),
        };
    }
}

/// <summary>
/// Reading and layout direction for an <see cref="OpenGoldenEnvironment"/>.
/// </summary>
public enum TextDirection
{
    /// <summary>
    /// Left-to-right text direction.
    /// </summary>
    Ltr,

    /// <summary>
    /// Right-to-left text direction.
    /// </summary>
    Rtl,
}

/// <summary>
/// Wire-value conversion helpers for <see cref="TextDirection"/>.
/// </summary>
public static class TextDirectionExtensions
{
    /// <summary>
    /// Returns the JSON wire string for <paramref name="value"/> (<c>"ltr"</c> or <c>"rtl"</c>).
    /// </summary>
    public static string ToWireValue(this TextDirection value)
    {
        return value switch
        {
            TextDirection.Ltr => "ltr",
            TextDirection.Rtl => "rtl",
            _ => throw new ArgumentOutOfRangeException(nameof(value), value, "Unknown TextDirection value."),
        };
    }

    /// <summary>
    /// Parses a JSON wire string into a <see cref="TextDirection"/>, throwing
    /// <see cref="ValidationException"/> if invalid.
    /// </summary>
    public static TextDirection Parse(string value)
    {
        return value switch
        {
            "ltr" => TextDirection.Ltr,
            "rtl" => TextDirection.Rtl,
            _ => throw new ValidationException(
                $"Invalid textDirection \"{value}\". Expected \"ltr\" or \"rtl\"."),
        };
    }
}

/// <summary>
/// Categorized cause of a golden test failure.
/// </summary>
public enum FailureReason
{
    /// <summary>
    /// One or more pixels differed beyond tolerance.
    /// </summary>
    PixelMismatch,

    /// <summary>
    /// Expected and actual image dimensions differed.
    /// </summary>
    SizeMismatch,

    /// <summary>
    /// No baseline golden image was found.
    /// </summary>
    MissingGolden,

    /// <summary>
    /// Expected candidate image was not produced.
    /// </summary>
    MissingCandidate,

    /// <summary>
    /// An unexpected extra candidate image was produced.
    /// </summary>
    ExtraCandidate,

    /// <summary>
    /// Another uncategorized failure reason.
    /// </summary>
    Other,
}

/// <summary>
/// Wire-value conversion helpers for <see cref="FailureReason"/>.
/// </summary>
public static class FailureReasonExtensions
{
    /// <summary>
    /// Returns the JSON wire string for <paramref name="value"/>.
    /// </summary>
    public static string ToWireValue(this FailureReason value)
    {
        return value switch
        {
            FailureReason.PixelMismatch => "pixel_mismatch",
            FailureReason.SizeMismatch => "size_mismatch",
            FailureReason.MissingGolden => "missing_golden",
            FailureReason.MissingCandidate => "missing_candidate",
            FailureReason.ExtraCandidate => "extra_candidate",
            FailureReason.Other => "other",
            _ => throw new ArgumentOutOfRangeException(nameof(value), value, "Unknown FailureReason value."),
        };
    }

    /// <summary>
    /// Parses a JSON wire string into a <see cref="FailureReason"/>, throwing
    /// <see cref="ValidationException"/> if invalid.
    /// </summary>
    public static FailureReason Parse(string value)
    {
        return value switch
        {
            "pixel_mismatch" => FailureReason.PixelMismatch,
            "size_mismatch" => FailureReason.SizeMismatch,
            "missing_golden" => FailureReason.MissingGolden,
            "missing_candidate" => FailureReason.MissingCandidate,
            "extra_candidate" => FailureReason.ExtraCandidate,
            "other" => FailureReason.Other,
            _ => throw new ValidationException($"Invalid failure reason \"{value}\"."),
        };
    }
}

/// <summary>
/// Axis-aligned rectangle in physical PNG canvas pixels with top-left origin <c>(0, 0)</c>.
/// </summary>
public sealed record PixelRect(int X, int Y, int Width, int Height)
{
    /// <summary>
    /// Gets the right edge (<c>X + Width</c>) in physical pixels.
    /// </summary>
    public long Right => (long)X + Width;

    /// <summary>
    /// Gets the bottom edge (<c>Y + Height</c>) in physical pixels.
    /// </summary>
    public long Bottom => (long)Y + Height;

    /// <summary>
    /// Serializes this rectangle to a <see cref="JsonObject"/>.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        return new JsonObject
        {
            ["x"] = X,
            ["y"] = Y,
            ["width"] = Width,
            ["height"] = Height,
        };
    }

    /// <summary>
    /// Parses and validates a <see cref="PixelRect"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static PixelRect FromJsonElement(JsonElement element)
    {
        return Validator.ParsePixelRect(element, "bounds");
    }
}

/// <summary>
/// Dimensions in physical PNG pixels.
/// </summary>
public sealed record PixelSize(int Width, int Height)
{
    /// <summary>
    /// Serializes this size to a <see cref="JsonObject"/>.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        return new JsonObject
        {
            ["width"] = Width,
            ["height"] = Height,
        };
    }

    /// <summary>
    /// Parses and validates a <see cref="PixelSize"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static PixelSize FromJsonElement(JsonElement element)
    {
        return Validator.ParsePixelSize(element, "size");
    }
}

/// <summary>
/// Information about the software tool and UI framework that generated a scene.
/// </summary>
public sealed record Generator
{
    /// <summary>
    /// Gets the name of the snapshot/golden testing library or CLI.
    /// </summary>
    public string? Name { get; init; }

    /// <summary>
    /// Gets the version string of the generator tool.
    /// </summary>
    public string? Version { get; init; }

    /// <summary>
    /// Gets the UI framework or runtime used to render the target.
    /// </summary>
    public string? Framework { get; init; }

    /// <summary>
    /// Gets the version string of the UI framework or runtime.
    /// </summary>
    public string? FrameworkVersion { get; init; }

    /// <summary>
    /// Serializes this generator to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject();
        if (Name is not null)
        {
            obj["name"] = Name;
        }

        if (Version is not null)
        {
            obj["version"] = Version;
        }

        if (Framework is not null)
        {
            obj["framework"] = Framework;
        }

        if (FrameworkVersion is not null)
        {
            obj["frameworkVersion"] = FrameworkVersion;
        }

        return obj;
    }

    /// <summary>
    /// Parses and validates a <see cref="Generator"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static Generator FromJsonElement(JsonElement element)
    {
        return Validator.ParseGenerator(element, "generator");
    }
}

/// <summary>
/// Originating test case identity (<c>file</c>, <c>suite</c>, <c>name</c>).
/// </summary>
public sealed record TestCase
{
    /// <summary>
    /// Gets the repository-relative path to the test file.
    /// </summary>
    public string? File { get; init; }

    /// <summary>
    /// Gets the enclosing test group, class, or describe block name.
    /// </summary>
    public string? Suite { get; init; }

    /// <summary>
    /// Gets the name of the test case.
    /// </summary>
    public string? Name { get; init; }

    /// <summary>
    /// Serializes this test case to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject();
        if (File is not null)
        {
            obj["file"] = File;
        }

        if (Suite is not null)
        {
            obj["suite"] = Suite;
        }

        if (Name is not null)
        {
            obj["name"] = Name;
        }

        return obj;
    }

    /// <summary>
    /// Parses and validates a <see cref="TestCase"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static TestCase FromJsonElement(JsonElement element)
    {
        return Validator.ParseTestCase(element, "testCase");
    }
}

/// <summary>
/// Host and simulated rendering conditions under which an image was captured.
/// </summary>
public sealed record OpenGoldenEnvironment
{
    /// <summary>
    /// Gets the host operating system executing the test suite.
    /// </summary>
    public string? HostOs { get; init; }

    /// <summary>
    /// Gets the simulated or target UI platform rendered in the screenshot.
    /// </summary>
    public string? SimulatedPlatform { get; init; }

    /// <summary>
    /// Gets the device or form-factor profile name.
    /// </summary>
    public string? Device { get; init; }

    /// <summary>
    /// Gets the physical-to-logical pixel scale factor (must be finite and &gt; 0).
    /// </summary>
    public double? DevicePixelRatio { get; init; }

    /// <summary>
    /// Gets the UI brightness or contrast theme.
    /// </summary>
    public string? ColorScheme { get; init; }

    /// <summary>
    /// Gets the BCP 47 language/locale tag.
    /// </summary>
    public string? Locale { get; init; }

    /// <summary>
    /// Gets the reading and layout direction.
    /// </summary>
    public TextDirection? TextDirection { get; init; }

    /// <summary>
    /// Gets the accessibility text scaling multiplier (must be finite and &gt; 0).
    /// </summary>
    public double? TextScaleFactor { get; init; }

    /// <summary>
    /// Shallow-merges <paramref name="overrides"/> on top of this environment.
    /// Non-null fields in <paramref name="overrides"/> take precedence; null fields inherit from this instance.
    /// </summary>
    public OpenGoldenEnvironment Merge(OpenGoldenEnvironment? overrides)
    {
        if (overrides is null)
        {
            return this;
        }

        return new OpenGoldenEnvironment
        {
            HostOs = overrides.HostOs ?? HostOs,
            SimulatedPlatform = overrides.SimulatedPlatform ?? SimulatedPlatform,
            Device = overrides.Device ?? Device,
            DevicePixelRatio = overrides.DevicePixelRatio ?? DevicePixelRatio,
            ColorScheme = overrides.ColorScheme ?? ColorScheme,
            Locale = overrides.Locale ?? Locale,
            TextDirection = overrides.TextDirection ?? TextDirection,
            TextScaleFactor = overrides.TextScaleFactor ?? TextScaleFactor,
        };
    }

    /// <summary>
    /// Serializes this environment to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject();
        if (HostOs is not null)
        {
            obj["hostOs"] = HostOs;
        }

        if (SimulatedPlatform is not null)
        {
            obj["simulatedPlatform"] = SimulatedPlatform;
        }

        if (Device is not null)
        {
            obj["device"] = Device;
        }

        if (DevicePixelRatio is not null)
        {
            obj["devicePixelRatio"] = DevicePixelRatio.Value;
        }

        if (ColorScheme is not null)
        {
            obj["colorScheme"] = ColorScheme;
        }

        if (Locale is not null)
        {
            obj["locale"] = Locale;
        }

        if (TextDirection is not null)
        {
            obj["textDirection"] = TextDirection.Value.ToWireValue();
        }

        if (TextScaleFactor is not null)
        {
            obj["textScaleFactor"] = TextScaleFactor.Value;
        }

        return obj;
    }

    /// <summary>
    /// Parses and validates an <see cref="OpenGoldenEnvironment"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static OpenGoldenEnvironment FromJsonElement(JsonElement element)
    {
        return Validator.ParseEnvironment(element, "environment");
    }
}

/// <summary>
/// Universal descriptor for an individual image anywhere in an OpenGolden scene
/// (<c>goldens[*]</c>, <c>candidates[*]</c>, <c>passes[*]</c>, and failure sub-images).
/// </summary>
public sealed record ImageEntry
{
    /// <summary>
    /// Gets the stable identifier uniquely naming this image within a scene list.
    /// </summary>
    public string? Id { get; init; }

    /// <summary>
    /// Gets the optional short human-readable title.
    /// </summary>
    public string? Name { get; init; }

    /// <summary>
    /// Gets the optional human-readable description of this image or state.
    /// </summary>
    public string? Description { get; init; }

    /// <summary>
    /// Gets the bounding box of this image within the PNG canvas in physical pixels.
    /// </summary>
    public PixelRect? Bounds { get; init; }

    /// <summary>
    /// Gets the per-image environment overrides shallow-merged onto root <c>environment</c>.
    /// </summary>
    public OpenGoldenEnvironment? Environment { get; init; }

    /// <summary>
    /// Gets the custom namespaced extension metadata specific to this image.
    /// </summary>
    public IReadOnlyDictionary<string, JsonNode?>? Extensions { get; init; }

    /// <summary>
    /// Serializes this entry to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject();
        if (Id is not null)
        {
            obj["id"] = Id;
        }

        if (Name is not null)
        {
            obj["name"] = Name;
        }

        if (Description is not null)
        {
            obj["description"] = Description;
        }

        if (Bounds is not null)
        {
            obj["bounds"] = Bounds.ToJsonObject();
        }

        if (Environment is not null)
        {
            obj["environment"] = Environment.ToJsonObject();
        }

        if (Extensions is not null)
        {
            obj["extensions"] = JsonNodeHelpers.ToJsonObject(Extensions);
        }

        return obj;
    }

    /// <summary>
    /// Parses and validates an <see cref="ImageEntry"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static ImageEntry FromJsonElement(JsonElement element, bool requireId = false)
    {
        return Validator.ParseImageEntry(element, "image", requireId);
    }

    /// <inheritdoc />
    public bool Equals(ImageEntry? other)
    {
        if (ReferenceEquals(this, other))
        {
            return true;
        }

        if (other is null)
        {
            return false;
        }

        return string.Equals(Id, other.Id, StringComparison.Ordinal) &&
            string.Equals(Name, other.Name, StringComparison.Ordinal) &&
            string.Equals(Description, other.Description, StringComparison.Ordinal) &&
            Equals(Bounds, other.Bounds) &&
            Equals(Environment, other.Environment) &&
            JsonNodeHelpers.DictionaryEquals(Extensions, other.Extensions);
    }

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Id, StringComparer.Ordinal);
        hash.Add(Name, StringComparer.Ordinal);
        hash.Add(Description, StringComparer.Ordinal);
        hash.Add(Bounds);
        hash.Add(Environment);
        hash.Add(JsonNodeHelpers.DictionaryHashCode(Extensions));
        return hash.ToHashCode();
    }
}

/// <summary>
/// A single failed golden comparison within a <c>failure</c> scene.
/// </summary>
public sealed record FailureEntry
{
    /// <summary>
    /// Gets the stable identifier matching the golden's <c>id</c>, unique across <c>passes</c> and <c>failures</c>.
    /// </summary>
    public required string Id { get; init; }

    /// <summary>
    /// Gets the optional short human-readable title.
    /// </summary>
    public string? Name { get; init; }

    /// <summary>
    /// Gets the optional human-readable description.
    /// </summary>
    public string? Description { get; init; }

    /// <summary>
    /// Gets the categorized cause of the failure.
    /// </summary>
    public FailureReason? Reason { get; init; }

    /// <summary>
    /// Gets the count of pixels that differed between golden and candidate.
    /// </summary>
    public long? DiffPixels { get; init; }

    /// <summary>
    /// Gets the total number of pixels evaluated in the comparison.
    /// </summary>
    public long? TotalPixels { get; init; }

    /// <summary>
    /// Gets the fraction of differing pixels in <c>[0.0, 1.0]</c>.
    /// </summary>
    public double? DiffRatio { get; init; }

    /// <summary>
    /// Gets the configured mismatch tolerance threshold in <c>[0.0, 1.0]</c>.
    /// </summary>
    public double? Tolerance { get; init; }

    /// <summary>
    /// Gets the expected (golden) pixel dimensions.
    /// </summary>
    public PixelSize? ExpectedSize { get; init; }

    /// <summary>
    /// Gets the actual (candidate) pixel dimensions.
    /// </summary>
    public PixelSize? ActualSize { get; init; }

    /// <summary>
    /// Gets the human-readable diagnostic summary.
    /// </summary>
    public string? Message { get; init; }

    /// <summary>
    /// Gets the expected baseline image descriptor.
    /// </summary>
    public ImageEntry? Golden { get; init; }

    /// <summary>
    /// Gets the actual candidate image descriptor.
    /// </summary>
    public ImageEntry? Candidate { get; init; }

    /// <summary>
    /// Gets the absolute/binary pixel diff image descriptor.
    /// </summary>
    public ImageEntry? DiffAbsolute { get; init; }

    /// <summary>
    /// Gets the relative/heatmap severity diff image descriptor.
    /// </summary>
    public ImageEntry? DiffRelative { get; init; }

    /// <summary>
    /// Gets the custom namespaced extension metadata specific to this failure.
    /// </summary>
    public IReadOnlyDictionary<string, JsonNode?>? Extensions { get; init; }

    /// <summary>
    /// Serializes this failure entry to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject
        {
            ["id"] = Id,
        };

        if (Name is not null)
        {
            obj["name"] = Name;
        }

        if (Description is not null)
        {
            obj["description"] = Description;
        }

        if (Reason is not null)
        {
            obj["reason"] = Reason.Value.ToWireValue();
        }

        if (DiffPixels is not null)
        {
            obj["diffPixels"] = DiffPixels.Value;
        }

        if (TotalPixels is not null)
        {
            obj["totalPixels"] = TotalPixels.Value;
        }

        if (DiffRatio is not null)
        {
            obj["diffRatio"] = DiffRatio.Value;
        }

        if (Tolerance is not null)
        {
            obj["tolerance"] = Tolerance.Value;
        }

        if (ExpectedSize is not null)
        {
            obj["expectedSize"] = ExpectedSize.ToJsonObject();
        }

        if (ActualSize is not null)
        {
            obj["actualSize"] = ActualSize.ToJsonObject();
        }

        if (Message is not null)
        {
            obj["message"] = Message;
        }

        if (Golden is not null)
        {
            obj["golden"] = Golden.ToJsonObject();
        }

        if (Candidate is not null)
        {
            obj["candidate"] = Candidate.ToJsonObject();
        }

        if (DiffAbsolute is not null)
        {
            obj["diffAbsolute"] = DiffAbsolute.ToJsonObject();
        }

        if (DiffRelative is not null)
        {
            obj["diffRelative"] = DiffRelative.ToJsonObject();
        }

        if (Extensions is not null)
        {
            obj["extensions"] = JsonNodeHelpers.ToJsonObject(Extensions);
        }

        return obj;
    }

    /// <summary>
    /// Parses and validates a <see cref="FailureEntry"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static FailureEntry FromJsonElement(JsonElement element)
    {
        return Validator.ParseFailureEntry(element, "failure");
    }

    /// <inheritdoc />
    public bool Equals(FailureEntry? other)
    {
        if (ReferenceEquals(this, other))
        {
            return true;
        }

        if (other is null)
        {
            return false;
        }

        return string.Equals(Id, other.Id, StringComparison.Ordinal) &&
            string.Equals(Name, other.Name, StringComparison.Ordinal) &&
            string.Equals(Description, other.Description, StringComparison.Ordinal) &&
            Reason == other.Reason &&
            DiffPixels == other.DiffPixels &&
            TotalPixels == other.TotalPixels &&
            EqualityComparer<double?>.Default.Equals(DiffRatio, other.DiffRatio) &&
            EqualityComparer<double?>.Default.Equals(Tolerance, other.Tolerance) &&
            Equals(ExpectedSize, other.ExpectedSize) &&
            Equals(ActualSize, other.ActualSize) &&
            string.Equals(Message, other.Message, StringComparison.Ordinal) &&
            Equals(Golden, other.Golden) &&
            Equals(Candidate, other.Candidate) &&
            Equals(DiffAbsolute, other.DiffAbsolute) &&
            Equals(DiffRelative, other.DiffRelative) &&
            JsonNodeHelpers.DictionaryEquals(Extensions, other.Extensions);
    }

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Id, StringComparer.Ordinal);
        hash.Add(Name, StringComparer.Ordinal);
        hash.Add(Description, StringComparer.Ordinal);
        hash.Add(Reason);
        hash.Add(DiffPixels);
        hash.Add(TotalPixels);
        hash.Add(DiffRatio);
        hash.Add(Tolerance);
        hash.Add(ExpectedSize);
        hash.Add(ActualSize);
        hash.Add(Message, StringComparer.Ordinal);
        hash.Add(Golden);
        hash.Add(Candidate);
        hash.Add(DiffAbsolute);
        hash.Add(DiffRelative);
        hash.Add(JsonNodeHelpers.DictionaryHashCode(Extensions));
        return hash.ToHashCode();
    }
}

/// <summary>
/// Root OpenGolden metadata document embedded in a PNG <c>"opengolden"</c> <c>iTXt</c> chunk.
/// </summary>
public sealed record OpenGoldenDocument
{
    /// <summary>
    /// Gets the optional <c>$schema</c> URI reference. Omitted by default to keep chunks compact.
    /// </summary>
    public string? Schema { get; init; }

    /// <summary>
    /// Gets the OpenGolden schema version in 3-part SemVer format (defaults to <c>"0.1.0"</c>).
    /// </summary>
    public string SchemaVersion { get; init; } = OpenGolden.SchemaVersion;

    /// <summary>
    /// Gets the role of this PNG scene (<c>golden</c>, <c>candidate</c>, or <c>failure</c>).
    /// </summary>
    public required SceneType SceneType { get; init; }

    /// <summary>
    /// Gets the optional short human-readable title.
    /// </summary>
    public string? Name { get; init; }

    /// <summary>
    /// Gets the optional human-readable description.
    /// </summary>
    public string? Description { get; init; }

    /// <summary>
    /// Gets the optional RFC 3339 / ISO 8601 creation timestamp.
    /// </summary>
    public string? CreatedAt { get; init; }

    /// <summary>
    /// Gets the optional generator tool and UI framework metadata.
    /// </summary>
    public Generator? Generator { get; init; }

    /// <summary>
    /// Gets the optional originating test case identity.
    /// </summary>
    public TestCase? TestCase { get; init; }

    /// <summary>
    /// Gets the optional default host and simulated rendering environment.
    /// </summary>
    public OpenGoldenEnvironment? Environment { get; init; }

    /// <summary>
    /// Gets the golden images (<see cref="SceneType.Golden"/> scenes only).
    /// </summary>
    public IReadOnlyList<ImageEntry>? Goldens { get; init; }

    /// <summary>
    /// Gets the candidate images (<see cref="SceneType.Candidate"/> scenes only).
    /// </summary>
    public IReadOnlyList<ImageEntry>? Candidates { get; init; }

    /// <summary>
    /// Gets the passing items (<see cref="SceneType.Failure"/> scenes only).
    /// </summary>
    public IReadOnlyList<ImageEntry>? Passes { get; init; }

    /// <summary>
    /// Gets the failing items (<see cref="SceneType.Failure"/> scenes only).
    /// </summary>
    public IReadOnlyList<FailureEntry>? Failures { get; init; }

    /// <summary>
    /// Gets the optional namespaced extension metadata map.
    /// </summary>
    public IReadOnlyDictionary<string, JsonNode?>? Extensions { get; init; }

    /// <summary>
    /// Computes the effective <see cref="OpenGoldenEnvironment"/> for <paramref name="entry"/>
    /// by shallow-merging <see cref="ImageEntry.Environment"/> onto the root <see cref="Environment"/>.
    /// </summary>
    public OpenGoldenEnvironment? EffectiveEnvironmentFor(ImageEntry entry)
    {
        ArgumentNullException.ThrowIfNull(entry);
        if (Environment is null)
        {
            return entry.Environment;
        }

        return Environment.Merge(entry.Environment);
    }

    /// <summary>
    /// Serializes this document to a <see cref="JsonObject"/>, omitting null fields.
    /// </summary>
    public JsonObject ToJsonObject()
    {
        var obj = new JsonObject();
        if (Schema is not null)
        {
            obj["$schema"] = Schema;
        }

        obj["schemaVersion"] = SchemaVersion;
        obj["sceneType"] = SceneType.ToWireValue();

        if (Name is not null)
        {
            obj["name"] = Name;
        }

        if (Description is not null)
        {
            obj["description"] = Description;
        }

        if (CreatedAt is not null)
        {
            obj["createdAt"] = CreatedAt;
        }

        if (Generator is not null)
        {
            obj["generator"] = Generator.ToJsonObject();
        }

        if (TestCase is not null)
        {
            obj["testCase"] = TestCase.ToJsonObject();
        }

        if (Environment is not null)
        {
            obj["environment"] = Environment.ToJsonObject();
        }

        if (Goldens is not null)
        {
            obj["goldens"] = ToJsonArray(Goldens);
        }

        if (Candidates is not null)
        {
            obj["candidates"] = ToJsonArray(Candidates);
        }

        if (Passes is not null)
        {
            obj["passes"] = ToJsonArray(Passes);
        }

        if (Failures is not null)
        {
            var array = new JsonArray();
            foreach (FailureEntry failure in Failures)
            {
                array.Add(failure.ToJsonObject());
            }

            obj["failures"] = array;
        }

        if (Extensions is not null)
        {
            obj["extensions"] = JsonNodeHelpers.ToJsonObject(Extensions);
        }

        return obj;
    }

    /// <summary>
    /// Serializes this document to a compact JSON string.
    /// </summary>
    public string ToJsonString()
    {
        return ToJsonObject().ToJsonString();
    }

    /// <summary>
    /// Parses and validates an <see cref="OpenGoldenDocument"/> from a <see cref="JsonElement"/>.
    /// </summary>
    public static OpenGoldenDocument FromJsonElement(JsonElement element, PixelSize? canvasSize = null)
    {
        return Validator.ParseAndValidateDocument(element, canvasSize);
    }

    /// <inheritdoc />
    public bool Equals(OpenGoldenDocument? other)
    {
        if (ReferenceEquals(this, other))
        {
            return true;
        }

        if (other is null)
        {
            return false;
        }

        return string.Equals(Schema, other.Schema, StringComparison.Ordinal) &&
            string.Equals(SchemaVersion, other.SchemaVersion, StringComparison.Ordinal) &&
            SceneType == other.SceneType &&
            string.Equals(Name, other.Name, StringComparison.Ordinal) &&
            string.Equals(Description, other.Description, StringComparison.Ordinal) &&
            string.Equals(CreatedAt, other.CreatedAt, StringComparison.Ordinal) &&
            Equals(Generator, other.Generator) &&
            Equals(TestCase, other.TestCase) &&
            Equals(Environment, other.Environment) &&
            JsonNodeHelpers.ListEquals(Goldens, other.Goldens) &&
            JsonNodeHelpers.ListEquals(Candidates, other.Candidates) &&
            JsonNodeHelpers.ListEquals(Passes, other.Passes) &&
            JsonNodeHelpers.ListEquals(Failures, other.Failures) &&
            JsonNodeHelpers.DictionaryEquals(Extensions, other.Extensions);
    }

    /// <inheritdoc />
    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(Schema, StringComparer.Ordinal);
        hash.Add(SchemaVersion, StringComparer.Ordinal);
        hash.Add(SceneType);
        hash.Add(Name, StringComparer.Ordinal);
        hash.Add(Description, StringComparer.Ordinal);
        hash.Add(CreatedAt, StringComparer.Ordinal);
        hash.Add(Generator);
        hash.Add(TestCase);
        hash.Add(Environment);
        hash.Add(JsonNodeHelpers.ListHashCode(Goldens));
        hash.Add(JsonNodeHelpers.ListHashCode(Candidates));
        hash.Add(JsonNodeHelpers.ListHashCode(Passes));
        hash.Add(JsonNodeHelpers.ListHashCode(Failures));
        hash.Add(JsonNodeHelpers.DictionaryHashCode(Extensions));
        return hash.ToHashCode();
    }

    private static JsonArray ToJsonArray(IReadOnlyList<ImageEntry> entries)
    {
        var array = new JsonArray();
        foreach (ImageEntry entry in entries)
        {
            array.Add(entry.ToJsonObject());
        }

        return array;
    }
}

/// <summary>
/// Internal value equality, hashing, and safe cloning helpers for lists and JSON extension maps.
/// </summary>
internal static class JsonNodeHelpers
{
    public static JsonObject ToJsonObject(IReadOnlyDictionary<string, JsonNode?> extensions)
    {
        var obj = new JsonObject();
        foreach (KeyValuePair<string, JsonNode?> kvp in extensions)
        {
            obj[kvp.Key] = kvp.Value?.DeepClone();
        }

        return obj;
    }

    public static bool ListEquals<T>(IReadOnlyList<T>? a, IReadOnlyList<T>? b)
    {
        if (ReferenceEquals(a, b))
        {
            return true;
        }

        if (a is null || b is null || a.Count != b.Count)
        {
            return false;
        }

        var comparer = EqualityComparer<T>.Default;
        for (int i = 0; i < a.Count; i++)
        {
            if (!comparer.Equals(a[i], b[i]))
            {
                return false;
            }
        }

        return true;
    }

    public static int ListHashCode<T>(IReadOnlyList<T>? list)
    {
        if (list is null)
        {
            return 0;
        }

        var hash = new HashCode();
        for (int i = 0; i < list.Count; i++)
        {
            hash.Add(list[i]);
        }

        return hash.ToHashCode();
    }

    public static bool DictionaryEquals(
        IReadOnlyDictionary<string, JsonNode?>? a,
        IReadOnlyDictionary<string, JsonNode?>? b)
    {
        if (ReferenceEquals(a, b))
        {
            return true;
        }

        if (a is null || b is null || a.Count != b.Count)
        {
            return false;
        }

        foreach (KeyValuePair<string, JsonNode?> kvp in a)
        {
            if (!b.TryGetValue(kvp.Key, out JsonNode? otherValue))
            {
                return false;
            }

            if (!JsonNode.DeepEquals(kvp.Value, otherValue))
            {
                return false;
            }
        }

        return true;
    }

    public static int DictionaryHashCode(IReadOnlyDictionary<string, JsonNode?>? dictionary)
    {
        if (dictionary is null)
        {
            return 0;
        }

        int hash = 0;
        foreach (KeyValuePair<string, JsonNode?> kvp in dictionary)
        {
            hash ^= HashCode.Combine(
                kvp.Key.GetHashCode(StringComparison.Ordinal),
                NodeHashCode(kvp.Value));
        }

        return hash;
    }

    public static int NodeHashCode(JsonNode? node)
    {
        if (node is null)
        {
            return 0;
        }

        if (node is JsonObject obj)
        {
            int hash = 0;
            foreach (KeyValuePair<string, JsonNode?> kvp in obj)
            {
                hash ^= HashCode.Combine(
                    kvp.Key.GetHashCode(StringComparison.Ordinal),
                    NodeHashCode(kvp.Value));
            }

            return hash;
        }

        if (node is JsonArray arr)
        {
            var hash = new HashCode();
            foreach (JsonNode? item in arr)
            {
                hash.Add(NodeHashCode(item));
            }

            return hash.ToHashCode();
        }

        if (node is JsonValue val)
        {
            JsonValueKind kind = val.GetValueKind();
            return kind switch
            {
                JsonValueKind.Null => 0,
                JsonValueKind.True => true.GetHashCode(),
                JsonValueKind.False => false.GetHashCode(),
                JsonValueKind.String => val.TryGetValue(out string? str)
                    ? str.GetHashCode(StringComparison.Ordinal)
                    : val.ToJsonString().GetHashCode(StringComparison.Ordinal),
                JsonValueKind.Number => NumberHashCode(val),
                _ => val.ToJsonString().GetHashCode(StringComparison.Ordinal),
            };
        }

        return node.ToJsonString().GetHashCode(StringComparison.Ordinal);
    }

    private static int NumberHashCode(JsonValue value)
    {
        string raw = value.ToJsonString();
        if (double.TryParse(raw, NumberStyles.Float, CultureInfo.InvariantCulture, out double number))
        {
            if (number == 0.0)
            {
                number = 0.0;
            }

            return number.GetHashCode();
        }

        return raw.GetHashCode(StringComparison.Ordinal);
    }
}
