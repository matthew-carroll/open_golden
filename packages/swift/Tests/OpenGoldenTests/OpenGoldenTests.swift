import Foundation
import XCTest
@testable import OpenGolden

final class OpenGoldenTests: XCTestCase {
    private func loadFixture(_ relativePath: String, filePath: StaticString = #filePath) throws -> Data {
        var dir = URL(fileURLWithPath: String(describing: filePath)).deletingLastPathComponent()
        for _ in 0..<10 {
            let candidate = dir.appendingPathComponent("conformance").appendingPathComponent(relativePath)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try Data(contentsOf: candidate)
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        XCTFail("Could not locate fixture \(relativePath)")
        return Data()
    }

    private func assertThrowsOpenGoldenError(
        _ expectedCode: OpenGoldenErrorCode,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ expression: () throws -> Void
    ) {
        do {
            try expression()
            XCTFail("Expected OpenGoldenError(\(expectedCode.wireName)), but no error was thrown.", file: file, line: line)
        } catch let error as OpenGoldenError {
            XCTAssertEqual(error.code, expectedCode, "Unexpected error code: \(error)", file: file, line: line)
        } catch {
            XCTFail("Unexpected non-OpenGoldenError: \(error)", file: file, line: line)
        }
    }

    // MARK: - Environment.merged(with:) & effectiveEnvironment(for:)

    func testEnvironmentShallowMergeAndEffectiveEnvironment() {
        let rootEnv = Environment(
            hostOs: "macos",
            simulatedPlatform: "ios",
            device: "iPhone 16 Pro",
            devicePixelRatio: 3.0,
            colorScheme: "light",
            locale: "en-US",
            textDirection: .ltr,
            textScaleFactor: 1.0
        )
        let overrideEnv = Environment(
            hostOs: "linux",
            colorScheme: "dark",
            textDirection: .rtl
        )

        let merged = rootEnv.merged(with: overrideEnv)
        XCTAssertEqual(
            merged,
            Environment(
                hostOs: "linux",
                simulatedPlatform: "ios",
                device: "iPhone 16 Pro",
                devicePixelRatio: 3.0,
                colorScheme: "dark",
                locale: "en-US",
                textDirection: .rtl,
                textScaleFactor: 1.0
            )
        )
        XCTAssertEqual(rootEnv.merged(with: nil), rootEnv)

        let doc = OpenGoldenDocument(
            sceneType: .failure,
            environment: rootEnv,
            failures: [
                FailureEntry(
                    id: "card",
                    candidate: ImageEntry(environment: overrideEnv)
                ),
            ]
        )
        XCTAssertEqual(
            doc.effectiveEnvironment(for: doc.failures![0].candidate!),
            merged
        )
    }

    func testEffectiveEnvironmentWhenRootIsNil() {
        let entry = ImageEntry(
            id: "a",
            environment: Environment(hostOs: "linux")
        )
        let doc = OpenGoldenDocument(
            sceneType: .golden,
            goldens: [entry]
        )
        XCTAssertEqual(doc.effectiveEnvironment(for: entry), Environment(hostOs: "linux"))

        let bareEntry = ImageEntry(id: "b")
        XCTAssertNil(doc.effectiveEnvironment(for: bareEntry))
    }

    // MARK: - Decompression Bomb Protection & Zlib Round-Trips

    func testDecompressionBombProtection() throws {
        let base = try loadFixture("fixtures/plain/minimal_1x1.png")
        let largeDoc = OpenGoldenDocument(
            sceneType: .golden,
            description: String(repeating: "A", count: 8192)
        )
        let compressedPNG = try OpenGolden.write(base, document: largeDoc, compress: true)

        // Verify compression actually shrank the payload dramatically.
        let uncompressedPNG = try OpenGolden.write(base, document: largeDoc, compress: false)
        XCTAssertLessThan(compressedPNG.count, uncompressedPNG.count / 10)

        // Reading with default limit succeeds.
        XCTAssertEqual(try OpenGolden.read(compressedPNG), largeDoc)

        // Reading with tight limit fails with decompressionError.
        assertThrowsOpenGoldenError(.decompressionError) {
            _ = try OpenGolden.read(compressedPNG, maxDecompressedBytes: 512)
        }
    }

    func testZlibEdgeCases() throws {
        // Empty payload
        let emptyCompressed = Zlib.compress([])
        XCTAssertEqual(try Zlib.decompress(emptyCompressed, maxDecompressedBytes: 64), [])

        // Incompressible pseudo-random bytes (exercises stored-block fallback if larger)
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        var randomBytes: [UInt8] = []
        randomBytes.reserveCapacity(1024)
        for _ in 0..<1024 {
            state = state &* 6364136223846793005 &+ 1
            randomBytes.append(UInt8((state >> 33) & 0xFF))
        }
        let compressedRandom = Zlib.compress(randomBytes)
        XCTAssertEqual(try Zlib.decompress(compressedRandom, maxDecompressedBytes: 4096), randomBytes)

        // Corrupted Adler-32 trailer must fail.
        var badAdler = compressedRandom
        badAdler[badAdler.count - 1] ^= 0xFF
        assertThrowsOpenGoldenError(.decompressionError) {
            _ = try Zlib.decompress(badAdler, maxDecompressedBytes: 4096)
        }

        // Invalid zlib header checksum must fail.
        var badHeader = compressedRandom
        badHeader[1] ^= 0x01
        assertThrowsOpenGoldenError(.decompressionError) {
            _ = try Zlib.decompress(badHeader, maxDecompressedBytes: 4096)
        }
    }

    // MARK: - Standalone Validation & Edge Cases

    func testStandaloneValidationErrors() {
        assertThrowsOpenGoldenError(.unsupportedVersion) {
            try OpenGolden.validate(
                OpenGoldenDocument(schemaVersion: "0.2.0", sceneType: .golden)
            )
        }

        assertThrowsOpenGoldenError(.unsupportedVersion) {
            try OpenGolden.validate(
                OpenGoldenDocument(schemaVersion: "1.0.0", sceneType: .golden)
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(schemaVersion: "0.1", sceneType: .golden)
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(sceneType: .golden, createdAt: "not-a-timestamp")
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(sceneType: .golden, createdAt: "2026-02-30T12:00:00Z")
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .golden,
                    environment: Environment(devicePixelRatio: .nan)
                )
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .golden,
                    environment: Environment(textScaleFactor: .infinity)
                )
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .failure,
                    failures: [
                        FailureEntry(id: "a", diffRatio: 1.01),
                    ]
                )
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .golden,
                    extensions: ["": .string("empty-key")]
                )
            )
        }

        assertThrowsOpenGoldenError(.validationError) {
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .golden,
                    extensions: ["com.example.bad": .double(.nan)]
                )
            )
        }

        // Valid RFC 3339 variants with fractional seconds & timezone offsets
        XCTAssertNoThrow(
            try OpenGolden.validate(
                OpenGoldenDocument(
                    sceneType: .golden,
                    createdAt: "2024-02-29T23:59:59.123456+05:30"
                )
            )
        )
    }

    func testWriteValidatesBoundsAgainstIHDR() throws {
        let base = try loadFixture("fixtures/plain/minimal_1x1.png")
        let outOfBounds = OpenGoldenDocument(
            sceneType: .golden,
            goldens: [
                ImageEntry(
                    id: "too_big",
                    bounds: PixelRect(x: 0, y: 0, width: 2, height: 1)
                ),
            ]
        )

        assertThrowsOpenGoldenError(.validationError) {
            _ = try OpenGolden.write(base, document: outOfBounds)
        }
    }

    func testHasMetadataRejectsInvalidPNGAndDuplicateChunks() throws {
        let notPNG = try loadFixture("fixtures/invalid/not_a_png.png")
        let dup = try loadFixture("fixtures/invalid/duplicate_chunks.png")

        assertThrowsOpenGoldenError(.invalidPng) {
            _ = try OpenGolden.hasMetadata(notPNG)
        }
        assertThrowsOpenGoldenError(.duplicateMetadata) {
            _ = try OpenGolden.hasMetadata(dup)
        }
    }

    // MARK: - Strict JSONValue Parsing & Serialization

    func testStrictJSONParsing() throws {
        // Surrogate pair decoding (U+1F600 grinning face)
        let emojiJSON = try JSONValue.parse(Data(#"{"emoji":"\uD83D\uDE00"}"#.utf8))
        XCTAssertEqual(emojiJSON, .object(["emoji": .string("😀")]))

        // Unpaired surrogate must fail
        assertThrowsOpenGoldenError(.invalidJson) {
            _ = try JSONValue.parse(Data(#"{"bad":"\uD83D"}"#.utf8))
        }

        // Leading zero number must fail
        assertThrowsOpenGoldenError(.invalidJson) {
            _ = try JSONValue.parse(Data(#"{"n":01}"#.utf8))
        }

        // Trailing comma must fail
        assertThrowsOpenGoldenError(.invalidJson) {
            _ = try JSONValue.parse(Data(#"{"a":1,}"#.utf8))
        }

        // Integer vs float preservation
        let numObj = try JSONValue.parse(Data(#"{"i":1,"f":1.0,"frac":1.5,"b":true}"#.utf8))
        XCTAssertEqual(
            numObj,
            .object([
                "i": .integer(1),
                "f": .double(1.0),
                "frac": .double(1.5),
                "b": .bool(true),
            ])
        )
    }

    // MARK: - URL File Helpers

    func testURLFileHelpersRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("open_golden_swift_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("sample.png")
        let original = try loadFixture("fixtures/plain/with_other_chunks.png")
        try original.write(to: fileURL)

        XCTAssertFalse(try OpenGolden.hasMetadata(at: fileURL))
        XCTAssertNil(try OpenGolden.read(contentsOf: fileURL))

        let doc = OpenGoldenDocument(
            sceneType: .golden,
            name: "File Round-Trip",
            extensions: [
                "com.example.nested": .object([
                    "tags": .array([.string("a"), .string("b")]),
                    "count": .integer(2),
                    "enabled": .bool(true),
                ]),
            ]
        )

        // Compressed write
        try OpenGolden.write(doc, to: fileURL, compress: true)
        XCTAssertTrue(try OpenGolden.hasMetadata(at: fileURL))
        XCTAssertEqual(try OpenGolden.read(contentsOf: fileURL), doc)

        // Strip restores original bytes
        try OpenGolden.strip(at: fileURL)
        XCTAssertFalse(try OpenGolden.hasMetadata(at: fileURL))
        XCTAssertEqual(try Data(contentsOf: fileURL), original)

        // Uncompressed write & strip
        try OpenGolden.write(doc, to: fileURL, compress: false)
        XCTAssertEqual(try OpenGolden.read(contentsOf: fileURL), doc)
        try OpenGolden.strip(at: fileURL)
        XCTAssertEqual(try Data(contentsOf: fileURL), original)
    }
}
