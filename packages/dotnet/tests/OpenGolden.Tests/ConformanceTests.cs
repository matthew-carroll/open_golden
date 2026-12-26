using System.Buffers.Binary;
using System.Text;
using System.Text.Json;
using Xunit;
using OpenGoldenApi = OpenGolden.OpenGolden;

namespace OpenGolden.Tests;

public sealed class ConformanceTests
{
    private static readonly Lazy<ConformanceManifest> Manifest = new(LoadManifest);

    public static IEnumerable<object[]> PlainCaseIds =>
        Manifest.Value.Plain.Keys.Select(id => new object[] { id });

    public static IEnumerable<object[]> ValidCaseIds =>
        Manifest.Value.Valid.Keys.Select(id => new object[] { id });

    public static IEnumerable<object[]> InvalidCaseIds =>
        Manifest.Value.Invalid.Keys.Select(id => new object[] { id });

    public static IEnumerable<object[]> RoundTripCaseIds =>
        Manifest.Value.RoundTrip.Keys.Select(id => new object[] { id });

    [Fact]
    public void ManifestContainsAllConformanceCategories()
    {
        ConformanceManifest manifest = Manifest.Value;
        Assert.NotEmpty(manifest.Plain);
        Assert.NotEmpty(manifest.Valid);
        Assert.NotEmpty(manifest.Invalid);
        Assert.NotEmpty(manifest.RoundTrip);
    }

    [Theory]
    [MemberData(nameof(PlainCaseIds))]
    public void PlainPngCases(string id)
    {
        PlainCase testCase = Manifest.Value.Plain[id];
        byte[] bytes = ReadFixture(testCase.File);

        Assert.False(OpenGoldenApi.HasMetadata(bytes));
        Assert.Null(OpenGoldenApi.Read(bytes));
        OpenGoldenApi.ValidatePng(bytes);

        byte[] stripped = OpenGoldenApi.Strip(bytes);
        Assert.Equal(bytes, stripped);
    }

    [Theory]
    [MemberData(nameof(ValidCaseIds))]
    public void ValidOpenGoldenPngCases(string id)
    {
        ValidCase testCase = Manifest.Value.Valid[id];
        byte[] bytes = ReadFixture(testCase.File);

        Assert.True(OpenGoldenApi.HasMetadata(bytes));
        OpenGoldenApi.ValidatePng(bytes);

        OpenGoldenDocument? document = OpenGoldenApi.Read(bytes);
        Assert.NotNull(document);

        using JsonDocument expectedJsonDoc = JsonDocument.Parse(testCase.ExpectedJson);
        using JsonDocument actualJsonDoc = JsonDocument.Parse(document.ToJsonString());

        if (testCase.HasUnknownFields)
        {
            Assert.True(JsonElementIsSubset(expectedJsonDoc.RootElement, actualJsonDoc.RootElement));
        }
        else
        {
            OpenGoldenDocument expectedDoc = OpenGoldenDocument.FromJsonElement(expectedJsonDoc.RootElement);
            Assert.Equal(expectedDoc, document);
            Assert.Equal(expectedDoc.GetHashCode(), document.GetHashCode());
            Assert.True(JsonElementsEqual(expectedJsonDoc.RootElement, actualJsonDoc.RootElement));
        }

        byte[] stripped = OpenGoldenApi.Strip(bytes);
        Assert.False(OpenGoldenApi.HasMetadata(stripped));
        Assert.Null(OpenGoldenApi.Read(stripped));
    }

    [Theory]
    [MemberData(nameof(InvalidCaseIds))]
    public void InvalidPngAndMetadataCases(string id)
    {
        InvalidCase testCase = Manifest.Value.Invalid[id];
        byte[] bytes = ReadFixture(testCase.File);

        OpenGoldenException ex = Assert.ThrowsAny<OpenGoldenException>(() => OpenGoldenApi.Read(bytes));
        Assert.Equal(testCase.ExpectedError, ex.Code.ToWireName());
        Assert.Equal(testCase.ExpectedError, ex.WireCode);
    }

    [Theory]
    [MemberData(nameof(RoundTripCaseIds))]
    public void RoundTripWriteReplaceAndStripCases(string id)
    {
        RoundTripCase testCase = Manifest.Value.RoundTrip[id];
        byte[] baseBytes = ReadFixture(testCase.BaseFile);

        using JsonDocument docJson = JsonDocument.Parse(testCase.DocumentJson);
        OpenGoldenDocument document = OpenGoldenDocument.FromJsonElement(docJson.RootElement);

        // 1. Write metadata and read back.
        byte[] written = OpenGoldenApi.Write(baseBytes, document, compress: testCase.Compress);
        Assert.True(OpenGoldenApi.HasMetadata(written));
        Assert.Equal(document, OpenGoldenApi.Read(written));

        // Verify exact chunk placement (immediately before IEND) and compression fields.
        List<RawChunk> chunks = ReadRawChunks(written);
        var ogIndices = new List<int>();
        for (int i = 0; i < chunks.Count; i++)
        {
            if (IsOpenGoldenChunk(chunks[i]))
            {
                ogIndices.Add(i);
            }
        }

        int ogIndex = Assert.Single(ogIndices);
        Assert.Equal("IEND", chunks[^1].Type);
        Assert.Equal(chunks.Count - 2, ogIndex);

        byte[] ogData = chunks[ogIndex].Data;
        int nul = Array.IndexOf(ogData, (byte)0x00);
        Assert.InRange(nul, 0, ogData.Length - 3);
        Assert.Equal(testCase.Compress ? (byte)1 : (byte)0, ogData[nul + 1]);
        Assert.Equal((byte)0, ogData[nul + 2]);

        // 2. Writing a second time replaces rather than duplicating.
        byte[] rewritten = OpenGoldenApi.Write(written, document, compress: !testCase.Compress);
        Assert.Equal(document, OpenGoldenApi.Read(rewritten));
        List<RawChunk> rewrittenChunks = ReadRawChunks(rewritten);
        Assert.Single(rewrittenChunks, IsOpenGoldenChunk);

        // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
        byte[] stripped = OpenGoldenApi.Strip(written);
        Assert.False(OpenGoldenApi.HasMetadata(stripped));
        Assert.Null(OpenGoldenApi.Read(stripped));
        if (testCase.ExpectStripEqualsBase)
        {
            Assert.Equal(baseBytes, stripped);
        }
    }

    internal static string ResolveConformanceDirectory()
    {
        string? fromCurrent = FindConformanceDirectoryUpwards(Directory.GetCurrentDirectory());
        if (fromCurrent is not null)
        {
            return fromCurrent;
        }

        string? fromBase = FindConformanceDirectoryUpwards(AppContext.BaseDirectory);
        if (fromBase is not null)
        {
            return fromBase;
        }

        throw new DirectoryNotFoundException(
            $"Could not locate conformance/tests.json from '{Directory.GetCurrentDirectory()}' or '{AppContext.BaseDirectory}'.");
    }

    private static string? FindConformanceDirectoryUpwards(string startDirectory)
    {
        DirectoryInfo? current = new DirectoryInfo(startDirectory);
        while (current is not null)
        {
            string candidate = Path.Combine(current.FullName, "conformance");
            if (File.Exists(Path.Combine(candidate, "tests.json")))
            {
                return candidate;
            }

            current = current.Parent;
        }

        return null;
    }

    private static byte[] ReadFixture(string relativePath)
    {
        string normalized = relativePath.Replace('/', Path.DirectorySeparatorChar);
        return File.ReadAllBytes(Path.Combine(Manifest.Value.ConformanceDir, normalized));
    }

    private static ConformanceManifest LoadManifest()
    {
        string conformanceDir = ResolveConformanceDirectory();
        string manifestJson = File.ReadAllText(Path.Combine(conformanceDir, "tests.json"), Encoding.UTF8);

        using JsonDocument doc = JsonDocument.Parse(manifestJson);
        JsonElement root = doc.RootElement;

        var plain = new Dictionary<string, PlainCase>(StringComparer.Ordinal);
        foreach (JsonElement item in root.GetProperty("plain").EnumerateArray())
        {
            string id = item.GetProperty("id").GetString()!;
            string file = item.GetProperty("file").GetString()!;
            plain[id] = new PlainCase(id, file);
        }

        var valid = new Dictionary<string, ValidCase>(StringComparer.Ordinal);
        foreach (JsonElement item in root.GetProperty("valid").EnumerateArray())
        {
            string id = item.GetProperty("id").GetString()!;
            string file = item.GetProperty("file").GetString()!;
            string expectedJson = item.GetProperty("expected").GetRawText();
            bool hasUnknownFields = item.TryGetProperty("hasUnknownFields", out JsonElement unknownProp) &&
                unknownProp.GetBoolean();
            valid[id] = new ValidCase(id, file, expectedJson, hasUnknownFields);
        }

        var invalid = new Dictionary<string, InvalidCase>(StringComparer.Ordinal);
        foreach (JsonElement item in root.GetProperty("invalid").EnumerateArray())
        {
            string id = item.GetProperty("id").GetString()!;
            string file = item.GetProperty("file").GetString()!;
            string expectedError = item.GetProperty("expectedError").GetString()!;
            invalid[id] = new InvalidCase(id, file, expectedError);
        }

        var roundTrip = new Dictionary<string, RoundTripCase>(StringComparer.Ordinal);
        foreach (JsonElement item in root.GetProperty("roundTrip").EnumerateArray())
        {
            string id = item.GetProperty("id").GetString()!;
            string baseFile = item.GetProperty("baseFile").GetString()!;
            string documentJson = item.GetProperty("document").GetRawText();
            bool compress = item.GetProperty("compress").GetBoolean();
            bool expectStripEqualsBase = item.GetProperty("expectStripEqualsBase").GetBoolean();
            roundTrip[id] = new RoundTripCase(id, baseFile, documentJson, compress, expectStripEqualsBase);
        }

        return new ConformanceManifest(conformanceDir, plain, valid, invalid, roundTrip);
    }

    private static List<RawChunk> ReadRawChunks(byte[] bytes)
    {
        var result = new List<RawChunk>();
        int offset = 8;
        while (offset < bytes.Length)
        {
            int length = (int)BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(offset, 4));
            string type = Encoding.ASCII.GetString(bytes, offset + 4, 4);
            byte[] data = bytes.AsSpan(offset + 8, length).ToArray();
            result.Add(new RawChunk(type, data));
            offset += 12 + length;
            if (string.Equals(type, "IEND", StringComparison.Ordinal))
            {
                break;
            }
        }

        return result;
    }

    private static bool IsOpenGoldenChunk(RawChunk chunk)
    {
        if (!string.Equals(chunk.Type, "iTXt", StringComparison.Ordinal))
        {
            return false;
        }

        int nul = Array.IndexOf(chunk.Data, (byte)0x00);
        if (nul < 0)
        {
            return false;
        }

        string keyword = Encoding.ASCII.GetString(chunk.Data, 0, nul);
        return string.Equals(keyword, OpenGoldenApi.ChunkKeyword, StringComparison.Ordinal);
    }

    private static bool JsonElementsEqual(JsonElement expected, JsonElement actual)
    {
        if (expected.ValueKind != actual.ValueKind)
        {
            return false;
        }

        if (expected.ValueKind == JsonValueKind.Object)
        {
            int expectedCount = 0;
            foreach (JsonProperty prop in expected.EnumerateObject())
            {
                expectedCount++;
                if (!actual.TryGetProperty(prop.Name, out JsonElement actualValue) ||
                    !JsonElementsEqual(prop.Value, actualValue))
                {
                    return false;
                }
            }

            int actualCount = 0;
            foreach (JsonProperty _ in actual.EnumerateObject())
            {
                actualCount++;
            }

            return expectedCount == actualCount;
        }

        if (expected.ValueKind == JsonValueKind.Array)
        {
            int count = expected.GetArrayLength();
            if (count != actual.GetArrayLength())
            {
                return false;
            }

            for (int i = 0; i < count; i++)
            {
                if (!JsonElementsEqual(expected[i], actual[i]))
                {
                    return false;
                }
            }

            return true;
        }

        if (expected.ValueKind == JsonValueKind.String)
        {
            return string.Equals(expected.GetString(), actual.GetString(), StringComparison.Ordinal);
        }

        if (expected.ValueKind == JsonValueKind.Number)
        {
            if (expected.TryGetInt64(out long expectedInt) && actual.TryGetInt64(out long actualInt))
            {
                return expectedInt == actualInt;
            }

            return expected.GetDouble().Equals(actual.GetDouble());
        }

        return expected.ValueKind is JsonValueKind.True or JsonValueKind.False or JsonValueKind.Null;
    }

    private static bool JsonElementIsSubset(JsonElement expected, JsonElement actual)
    {
        if (expected.ValueKind != actual.ValueKind)
        {
            return false;
        }

        if (expected.ValueKind == JsonValueKind.Object)
        {
            foreach (JsonProperty prop in expected.EnumerateObject())
            {
                if (!actual.TryGetProperty(prop.Name, out JsonElement actualValue) ||
                    !JsonElementIsSubset(prop.Value, actualValue))
                {
                    return false;
                }
            }

            return true;
        }

        if (expected.ValueKind == JsonValueKind.Array)
        {
            int count = expected.GetArrayLength();
            if (count != actual.GetArrayLength())
            {
                return false;
            }

            for (int i = 0; i < count; i++)
            {
                if (!JsonElementIsSubset(expected[i], actual[i]))
                {
                    return false;
                }
            }

            return true;
        }

        return JsonElementsEqual(expected, actual);
    }

    private sealed record RawChunk(string Type, byte[] Data);

    private sealed record PlainCase(string Id, string File);

    private sealed record ValidCase(string Id, string File, string ExpectedJson, bool HasUnknownFields);

    private sealed record InvalidCase(string Id, string File, string ExpectedError);

    private sealed record RoundTripCase(
        string Id,
        string BaseFile,
        string DocumentJson,
        bool Compress,
        bool ExpectStripEqualsBase);

    private sealed record ConformanceManifest(
        string ConformanceDir,
        Dictionary<string, PlainCase> Plain,
        Dictionary<string, ValidCase> Valid,
        Dictionary<string, InvalidCase> Invalid,
        Dictionary<string, RoundTripCase> RoundTrip);
}
