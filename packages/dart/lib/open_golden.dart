/// Pure-Dart, zero-dependency implementation of the OpenGolden v0.1.0 PNG
/// metadata protocol for golden and snapshot testing.
library;

export 'src/errors.dart'
    show
        DecompressionException,
        DuplicateMetadataException,
        InvalidCrcException,
        InvalidJsonException,
        InvalidPngException,
        MalformedChunkException,
        OpenGoldenErrorCode,
        OpenGoldenException,
        UnsupportedVersionException,
        ValidationException;
export 'src/models.dart'
    show
        Environment,
        FailureEntry,
        FailureReason,
        Generator,
        ImageEntry,
        OpenGoldenDocument,
        OpenGoldenTextDirection,
        PixelRect,
        PixelSize,
        SceneType,
        TestCase,
        openGoldenSchemaUri,
        openGoldenSchemaVersion;
export 'src/open_golden_api.dart' show OpenGolden;
export 'src/png_codec.dart'
    show defaultMaxDecompressedBytes, openGoldenChunkKeyword;
