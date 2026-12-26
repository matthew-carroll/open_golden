import Foundation
import XCTest
@testable import OpenGolden

final class ConformanceTests: XCTestCase {
    private struct RawChunk {
        let type: String
        let offset: Int
        let data: [UInt8]
    }

    private func resolveConformanceDir(filePath: StaticString = #filePath) throws -> URL {
        var dir = URL(fileURLWithPath: String(describing: filePath)).deletingLastPathComponent()
        for _ in 0..<10 {
            let candidate = dir.appendingPathComponent("conformance")
            let manifest = candidate.appendingPathComponent("tests.json")
            if FileManager.default.fileExists(atPath: manifest.path) {
                return candidate
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path {
                break
            }
            dir = parent
        }
        throw XCTSkip("Could not locate conformance/tests.json walking up from \(filePath)")
    }

    private func loadManifest(from conformanceDir: URL) throws -> [String: JSONValue] {
        let data = try Data(contentsOf: conformanceDir.appendingPathComponent("tests.json"))
        let parsed = try JSONValue.parse(data)
        guard case .object(let root) = parsed else {
            XCTFail("conformance/tests.json root must be a JSON object")
            return [:]
        }
        return root
    }

    private func readRawChunks(_ data: Data) -> [RawChunk] {
        let bytes = [UInt8](data)
        var result: [RawChunk] = []
        var offset = 8
        while offset + 12 <= bytes.count {
            let length = Int(
                (UInt32(bytes[offset]) << 24)
                    | (UInt32(bytes[offset + 1]) << 16)
                    | (UInt32(bytes[offset + 2]) << 8)
                    | UInt32(bytes[offset + 3])
            )
            let type = String(decoding: bytes[(offset + 4)..<(offset + 8)], as: UTF8.self)
            let chunkData = Array(bytes[(offset + 8)..<(offset + 8 + length)])
            result.append(RawChunk(type: type, offset: offset, data: chunkData))
            offset += 12 + length
            if type == "IEND" {
                break
            }
        }
        return result
    }

    private func isOpenGoldenChunk(_ chunk: RawChunk) -> Bool {
        guard chunk.type == "iTXt", let nul = chunk.data.firstIndex(of: 0) else {
            return false
        }
        let keyword = String(decoding: chunk.data[0..<nul], as: UTF8.self)
        return keyword == OpenGolden.chunkKeyword
    }

    private func isSubset(expected: JSONValue, actual: JSONValue) -> Bool {
        switch (expected, actual) {
        case (.object(let expDict), .object(let actDict)):
            for (k, expVal) in expDict {
                guard let actVal = actDict[k], isSubset(expected: expVal, actual: actVal) else {
                    return false
                }
            }
            return true
        case (.array(let expArr), .array(let actArr)):
            guard expArr.count == actArr.count else { return false }
            for (e, a) in zip(expArr, actArr) {
                if !isSubset(expected: e, actual: a) {
                    return false
                }
            }
            return true
        default:
            return expected == actual
        }
    }

    // MARK: - Conformance Categories

    func testPlainPNGs() throws {
        let conformanceDir = try resolveConformanceDir()
        let manifest = try loadManifest(from: conformanceDir)
        guard case .array(let cases)? = manifest["plain"] else {
            XCTFail("Missing 'plain' cases in conformance/tests.json")
            return
        }
        XCTAssertFalse(cases.isEmpty)

        for entry in cases {
            guard case .object(let testCase) = entry,
                  case .string(let id)? = testCase["id"],
                  case .string(let relFile)? = testCase["file"]
            else {
                XCTFail("Malformed plain test case entry")
                continue
            }

            let data = try Data(contentsOf: conformanceDir.appendingPathComponent(relFile))

            XCTAssertFalse(try OpenGolden.hasMetadata(data), "plain[\(id)]: hasMetadata must be false")
            XCTAssertNil(try OpenGolden.read(data), "plain[\(id)]: read must return nil")
            XCTAssertNoThrow(try OpenGolden.validatePng(data), "plain[\(id)]: validatePng must succeed")

            let stripped = try OpenGolden.strip(data)
            XCTAssertEqual(stripped, data, "plain[\(id)]: strip must equal original bytes")
        }
    }

    func testValidOpenGoldenPNGs() throws {
        let conformanceDir = try resolveConformanceDir()
        let manifest = try loadManifest(from: conformanceDir)
        guard case .array(let cases)? = manifest["valid"] else {
            XCTFail("Missing 'valid' cases in conformance/tests.json")
            return
        }
        XCTAssertFalse(cases.isEmpty)

        for entry in cases {
            guard case .object(let testCase) = entry,
                  case .string(let id)? = testCase["id"],
                  case .string(let relFile)? = testCase["file"],
                  let expectedJSON = testCase["expected"]
            else {
                XCTFail("Malformed valid test case entry")
                continue
            }
            let hasUnknownFields: Bool
            if case .bool(let flag)? = testCase["hasUnknownFields"] {
                hasUnknownFields = flag
            } else {
                hasUnknownFields = false
            }

            let data = try Data(contentsOf: conformanceDir.appendingPathComponent(relFile))

            XCTAssertTrue(try OpenGolden.hasMetadata(data), "valid[\(id)]: hasMetadata must be true")
            XCTAssertNoThrow(try OpenGolden.validatePng(data), "valid[\(id)]: validatePng must succeed")

            let doc = try OpenGolden.read(data)
            guard let doc else {
                XCTFail("valid[\(id)]: read returned nil")
                continue
            }

            if hasUnknownFields {
                XCTAssertTrue(
                    isSubset(expected: expectedJSON, actual: doc.toJSONValue()),
                    "valid[\(id)]: known fields did not match expected"
                )
            } else {
                let expectedDoc = try OpenGoldenDocument.fromJSONValue(expectedJSON)
                XCTAssertEqual(doc, expectedDoc, "valid[\(id)]: parsed document mismatch")
                XCTAssertEqual(doc.toJSONValue(), expectedJSON, "valid[\(id)]: JSON round-trip mismatch")
            }

            let stripped = try OpenGolden.strip(data)
            XCTAssertFalse(try OpenGolden.hasMetadata(stripped), "valid[\(id)]: stripped hasMetadata must be false")
            XCTAssertNil(try OpenGolden.read(stripped), "valid[\(id)]: stripped read must return nil")
        }
    }

    func testInvalidPNGsAndMetadata() throws {
        let conformanceDir = try resolveConformanceDir()
        let manifest = try loadManifest(from: conformanceDir)
        guard case .array(let cases)? = manifest["invalid"] else {
            XCTFail("Missing 'invalid' cases in conformance/tests.json")
            return
        }
        XCTAssertFalse(cases.isEmpty)

        for entry in cases {
            guard case .object(let testCase) = entry,
                  case .string(let id)? = testCase["id"],
                  case .string(let relFile)? = testCase["file"],
                  case .string(let expectedError)? = testCase["expectedError"]
            else {
                XCTFail("Malformed invalid test case entry")
                continue
            }

            let data = try Data(contentsOf: conformanceDir.appendingPathComponent(relFile))

            do {
                _ = try OpenGolden.read(data)
                XCTFail("invalid[\(id)]: expected error '\(expectedError)' but read succeeded")
            } catch let error as OpenGoldenError {
                XCTAssertEqual(
                    error.code.wireName,
                    expectedError,
                    "invalid[\(id)]: expected error '\(expectedError)', got '\(error.code.wireName)' (\(error.message))"
                )
            } catch {
                XCTFail("invalid[\(id)]: threw unexpected non-OpenGoldenError: \(error)")
            }
        }
    }

    func testRoundTripWriteReplaceAndStrip() throws {
        let conformanceDir = try resolveConformanceDir()
        let manifest = try loadManifest(from: conformanceDir)
        guard case .array(let cases)? = manifest["roundTrip"] else {
            XCTFail("Missing 'roundTrip' cases in conformance/tests.json")
            return
        }
        XCTAssertFalse(cases.isEmpty)

        for entry in cases {
            guard case .object(let testCase) = entry,
                  case .string(let id)? = testCase["id"],
                  case .string(let baseFile)? = testCase["baseFile"],
                  let docJSON = testCase["document"],
                  case .bool(let compress)? = testCase["compress"],
                  case .bool(let expectStripEqualsBase)? = testCase["expectStripEqualsBase"]
            else {
                XCTFail("Malformed roundTrip test case entry")
                continue
            }

            let baseData = try Data(contentsOf: conformanceDir.appendingPathComponent(baseFile))
            let document = try OpenGoldenDocument.fromJSONValue(docJSON)

            // 1. Write metadata and read back.
            let written = try OpenGolden.write(baseData, document: document, compress: compress)
            XCTAssertTrue(try OpenGolden.hasMetadata(written), "roundTrip[\(id)]: hasMetadata must be true")
            XCTAssertEqual(try OpenGolden.read(written), document, "roundTrip[\(id)]: read mismatch")

            // Verify exact chunk placement (immediately before IEND) and compressionFlag.
            let chunks = readRawChunks(written)
            let ogIndices = chunks.enumerated().compactMap { isOpenGoldenChunk($0.element) ? $0.offset : nil }
            XCTAssertEqual(ogIndices.count, 1, "roundTrip[\(id)]: expected exactly 1 opengolden chunk")
            XCTAssertEqual(chunks.last?.type, "IEND", "roundTrip[\(id)]: last chunk must be IEND")
            XCTAssertEqual(ogIndices.first, chunks.count - 2, "roundTrip[\(id)]: chunk must immediately precede IEND")

            if let ogIdx = ogIndices.first {
                let ogData = chunks[ogIdx].data
                let nul = try XCTUnwrap(ogData.firstIndex(of: 0))
                XCTAssertEqual(ogData[nul + 1], compress ? 1 : 0, "roundTrip[\(id)]: compressionFlag mismatch")
                XCTAssertEqual(ogData[nul + 2], 0, "roundTrip[\(id)]: compressionMethod must be 0")
            }

            // 2. Writing a second time replaces rather than duplicating.
            let rewritten = try OpenGolden.write(written, document: document, compress: !compress)
            XCTAssertEqual(try OpenGolden.read(rewritten), document, "roundTrip[\(id)]: rewrite read mismatch")
            let rewrittenChunks = readRawChunks(rewritten)
            XCTAssertEqual(
                rewrittenChunks.filter(isOpenGoldenChunk).count,
                1,
                "roundTrip[\(id)]: rewrite must replace rather than duplicate"
            )

            // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
            let stripped = try OpenGolden.strip(written)
            XCTAssertFalse(try OpenGolden.hasMetadata(stripped), "roundTrip[\(id)]: stripped hasMetadata must be false")
            XCTAssertNil(try OpenGolden.read(stripped), "roundTrip[\(id)]: stripped read must be nil")
            if expectStripEqualsBase {
                XCTAssertEqual(stripped, baseData, "roundTrip[\(id)]: strip must restore baseFile byte-for-byte")
            }
        }
    }
}
