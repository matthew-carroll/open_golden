using System.Text;
using System.Text.Json.Nodes;
using Xunit;
using OpenGoldenApi = OpenGolden.OpenGolden;

namespace OpenGolden.Tests;

public sealed class OpenGoldenTests
{
    private static byte[] LoadFixture(string relativePath)
    {
        string conformanceDir = ConformanceTests.ResolveConformanceDirectory();
        string normalized = relativePath.Replace('/', Path.DirectorySeparatorChar);
        return File.ReadAllBytes(Path.Combine(conformanceDir, normalized));
    }

    [Fact]
    public void Crc32MatchesStandardVectors()
    {
        byte[] checkBytes = Encoding.ASCII.GetBytes("123456789");
        Assert.Equal(0xCBF43926u, Crc32.Compute(checkBytes));

        byte[] iendType = Encoding.ASCII.GetBytes("IEND");
        Assert.Equal(0xAE426082u, Crc32.Compute(iendType));
        Assert.Equal(0xAE426082u, Crc32.ComputeChunk(iendType, ReadOnlySpan<byte>.Empty));
    }

    [Fact]
    public void EnvironmentMergeAndEffectiveEnvironmentForShallowMergeOverrides()
    {
        var rootEnv = new OpenGoldenEnvironment
        {
            HostOs = "macos",
            SimulatedPlatform = "ios",
            Device = "iPhone 16 Pro",
            DevicePixelRatio = 3.0,
            ColorScheme = "light",
            Locale = "en-US",
            TextDirection = TextDirection.Ltr,
            TextScaleFactor = 1.0,
        };

        var overrideEnv = new OpenGoldenEnvironment
        {
            HostOs = "linux",
            ColorScheme = "dark",
            TextDirection = TextDirection.Rtl,
        };

        OpenGoldenEnvironment merged = rootEnv.Merge(overrideEnv);
        var expected = new OpenGoldenEnvironment
        {
            HostOs = "linux",
            SimulatedPlatform = "ios",
            Device = "iPhone 16 Pro",
            DevicePixelRatio = 3.0,
            ColorScheme = "dark",
            Locale = "en-US",
            TextDirection = TextDirection.Rtl,
            TextScaleFactor = 1.0,
        };
        Assert.Equal(expected, merged);
        Assert.Equal(rootEnv, rootEnv.Merge(null));

        var candidateEntry = new ImageEntry
        {
            Environment = overrideEnv,
        };
        var doc = new OpenGoldenDocument
        {
            SceneType = SceneType.Failure,
            Environment = rootEnv,
            Failures = new[]
            {
                new FailureEntry
                {
                    Id = "card",
                    Candidate = candidateEntry,
                },
            },
        };

        Assert.Equal(merged, doc.EffectiveEnvironmentFor(candidateEntry));
    }

    [Fact]
    public void EffectiveEnvironmentForReturnsOverrideWhenRootEnvironmentIsNull()
    {
        var entry = new ImageEntry
        {
            Id = "a",
            Environment = new OpenGoldenEnvironment
            {
                HostOs = "linux",
            },
        };

        var doc = new OpenGoldenDocument
        {
            SceneType = SceneType.Golden,
            Goldens = new[] { entry },
        };

        Assert.Equal(
            new OpenGoldenEnvironment
            {
                HostOs = "linux",
            },
            doc.EffectiveEnvironmentFor(entry));
    }

    [Fact]
    public void DecompressionBombLimitRejectsOversizedZlibPayload()
    {
        byte[] basePng = LoadFixture("fixtures/plain/minimal_1x1.png");
        var largeDoc = new OpenGoldenDocument
        {
            SceneType = SceneType.Golden,
            Description = new string('A', 8192),
        };

        byte[] compressedPng = OpenGoldenApi.Write(basePng, largeDoc, compress: true);

        // Reading with default limit succeeds.
        Assert.Equal(largeDoc, OpenGoldenApi.Read(compressedPng));

        // Reading with tight limit fails with DecompressionException.
        DecompressionException ex = Assert.Throws<DecompressionException>(
            () => OpenGoldenApi.Read(compressedPng, maxDecompressedBytes: 512));
        Assert.Equal(OpenGoldenErrorCode.DecompressionError, ex.Code);

        // Non-positive limits are rejected.
        Assert.Throws<ArgumentOutOfRangeException>(
            () => OpenGoldenApi.Read(compressedPng, maxDecompressedBytes: 0));
    }

    [Fact]
    public void ValidateRejectsInvalidStandaloneDocuments()
    {
        UnsupportedVersionException versionEx = Assert.Throws<UnsupportedVersionException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SchemaVersion = "0.2.0",
                    SceneType = SceneType.Golden,
                }));
        Assert.Equal("0.2.0", versionEx.SchemaVersion);
        Assert.Equal(OpenGoldenErrorCode.UnsupportedVersion, versionEx.Code);

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SchemaVersion = "0.1",
                    SceneType = SceneType.Golden,
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    CreatedAt = "not-a-timestamp",
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    CreatedAt = "2026-02-30T12:00:00Z",
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    Environment = new OpenGoldenEnvironment
                    {
                        DevicePixelRatio = double.NaN,
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    Environment = new OpenGoldenEnvironment
                    {
                        TextScaleFactor = double.PositiveInfinity,
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    Environment = new OpenGoldenEnvironment
                    {
                        DevicePixelRatio = 0.0,
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Failure,
                    Failures = new[]
                    {
                        new FailureEntry
                        {
                            Id = "a",
                            DiffRatio = 1.01,
                        },
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Failure,
                    Failures = new[]
                    {
                        new FailureEntry
                        {
                            Id = "a",
                            DiffPixels = 10,
                            TotalPixels = 5,
                        },
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    Extensions = new Dictionary<string, JsonNode?>
                    {
                        [string.Empty] = JsonValue.Create("empty-key"),
                    },
                }));

        Assert.Throws<ValidationException>(
            () => OpenGoldenApi.Validate(
                new OpenGoldenDocument
                {
                    SceneType = SceneType.Golden,
                    Name = string.Empty,
                }));
    }

    [Fact]
    public void WriteValidatesBoundsAgainstPngIhdrDimensions()
    {
        byte[] basePng = LoadFixture("fixtures/plain/minimal_1x1.png");
        var outOfBounds = new OpenGoldenDocument
        {
            SceneType = SceneType.Golden,
            Goldens = new[]
            {
                new ImageEntry
                {
                    Id = "too_big",
                    Bounds = new PixelRect(0, 0, 2, 1),
                },
            },
        };

        Assert.Throws<ValidationException>(() => OpenGoldenApi.Write(basePng, outOfBounds));
    }

    [Fact]
    public void HasMetadataRejectsInvalidPngAndDuplicateChunks()
    {
        byte[] notPng = LoadFixture("fixtures/invalid/not_a_png.png");
        byte[] duplicate = LoadFixture("fixtures/invalid/duplicate_chunks.png");

        Assert.Throws<InvalidPngException>(() => OpenGoldenApi.HasMetadata(notPng));
        Assert.Throws<DuplicateMetadataException>(() => OpenGoldenApi.HasMetadata(duplicate));
    }

    [Fact]
    public void RepeatedSerializationAndValueEqualityWithExtensionsSucceed()
    {
        var doc1 = new OpenGoldenDocument
        {
            SceneType = SceneType.Golden,
            Name = "Equality Test",
            Extensions = new Dictionary<string, JsonNode?>
            {
                ["com.example.nested"] = new JsonObject
                {
                    ["tags"] = new JsonArray("a", "b"),
                    ["count"] = 2,
                    ["empty"] = null,
                },
            },
        };

        var doc2 = new OpenGoldenDocument
        {
            SceneType = SceneType.Golden,
            Name = "Equality Test",
            Extensions = new Dictionary<string, JsonNode?>
            {
                ["com.example.nested"] = new JsonObject
                {
                    ["count"] = 2,
                    ["empty"] = null,
                    ["tags"] = new JsonArray("a", "b"),
                },
            },
        };

        Assert.Equal(doc1, doc2);
        Assert.Equal(doc1.GetHashCode(), doc2.GetHashCode());

        // Calling ToJsonObject() repeatedly must safely clone extension JsonNodes.
        string first = doc1.ToJsonString();
        string second = doc1.ToJsonString();
        Assert.Equal(first, second);
    }

    [Fact]
    public async Task FileHelpersRoundTripSyncAndAsync()
    {
        string tempDir = Path.Combine(Path.GetTempPath(), $"open_golden_test_{Guid.NewGuid():N}");
        Directory.CreateDirectory(tempDir);

        try
        {
            string filePath = Path.Combine(tempDir, "sample.png");
            byte[] original = LoadFixture("fixtures/plain/with_other_chunks.png");
            await File.WriteAllBytesAsync(filePath, original);

            Assert.False(await OpenGoldenApi.HasMetadataFileAsync(filePath));
            Assert.Null(await OpenGoldenApi.ReadFileAsync(filePath));

            var doc = new OpenGoldenDocument
            {
                SceneType = SceneType.Golden,
                Name = "File Round-Trip",
                Extensions = new Dictionary<string, JsonNode?>
                {
                    ["com.example.nested"] = new JsonObject
                    {
                        ["tags"] = new JsonArray("a", "b"),
                        ["count"] = 2,
                    },
                },
            };

            await OpenGoldenApi.WriteFileAsync(filePath, doc, compress: true);
            Assert.True(await OpenGoldenApi.HasMetadataFileAsync(filePath));
            Assert.Equal(doc, await OpenGoldenApi.ReadFileAsync(filePath));
            Assert.Equal(doc, OpenGoldenApi.ReadFile(filePath));
            Assert.True(OpenGoldenApi.HasMetadataFile(filePath));

            await OpenGoldenApi.StripFileAsync(filePath);
            Assert.False(await OpenGoldenApi.HasMetadataFileAsync(filePath));
            Assert.Equal(original, await File.ReadAllBytesAsync(filePath));

            OpenGoldenApi.WriteFile(filePath, doc);
            Assert.Equal(doc, OpenGoldenApi.ReadFile(filePath));
            OpenGoldenApi.StripFile(filePath);
            Assert.Equal(original, File.ReadAllBytes(filePath));
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }
}
