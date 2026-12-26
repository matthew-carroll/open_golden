import Foundation

/// Schema, semantic, and canvas-bounds validation for OpenGolden v0.1 documents.
internal enum Validator {
    // MARK: - Schema Version Validation

    /// Validates `schemaVersion` against 3-part SemVer and the `0.1.x` compatibility line.
    internal static func validateSchemaVersion(_ schemaVersion: String) throws {
        guard let parts = parseSemVer(schemaVersion) else {
            throw OpenGoldenError.validationError(
                "Invalid schemaVersion \"\(schemaVersion)\": expected 3-part SemVer (e.g. \"0.1.0\")."
            )
        }
        if parts.major != "0" || parts.minor != "1" {
            throw OpenGoldenError.unsupportedVersion(
                schemaVersion: schemaVersion,
                message: "Unsupported schemaVersion \"\(schemaVersion)\": this reader supports 0.1.x."
            )
        }
    }

    private static func parseSemVer(_ version: String) -> (major: String, minor: String, patch: String)? {
        let components = version.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 3 else { return nil }
        for part in components {
            guard isValidSemVerNumericIdentifier(part) else { return nil }
        }
        return (String(components[0]), String(components[1]), String(components[2]))
    }

    private static func isValidSemVerNumericIdentifier(_ part: Substring) -> Bool {
        let bytes = Array(part.utf8)
        guard !bytes.isEmpty else { return false }
        if bytes.count > 1 && bytes[0] == 0x30 { // no leading zero
            return false
        }
        for b in bytes {
            if b < 0x30 || b > 0x39 {
                return false
            }
        }
        return true
    }

    // MARK: - RFC 3339 Date-Time Validation

    internal static func validateRFC3339(_ value: String, label: String) throws {
        guard isValidRFC3339(value) else {
            throw OpenGoldenError.validationError(
                "\(label) must be a valid RFC 3339 / ISO 8601 date-time string."
            )
        }
    }

    private static func isValidRFC3339(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        // Minimum: YYYY-MM-DDTHH:MM:SSZ (20 bytes)
        guard bytes.count >= 20 else { return false }

        func parseDigits(_ start: Int, _ count: Int) -> Int? {
            guard start + count <= bytes.count else { return nil }
            var acc = 0
            for i in start..<(start + count) {
                let b = bytes[i]
                guard b >= 0x30 && b <= 0x39 else { return nil }
                acc = acc * 10 + Int(b - 0x30)
            }
            return acc
        }

        guard let year = parseDigits(0, 4),
              bytes[4] == 0x2D, // '-'
              let month = parseDigits(5, 2),
              bytes[7] == 0x2D, // '-'
              let day = parseDigits(8, 2),
              (bytes[10] == 0x54 || bytes[10] == 0x74 || bytes[10] == 0x20), // T, t, space
              let hour = parseDigits(11, 2),
              bytes[13] == 0x3A, // ':'
              let minute = parseDigits(14, 2),
              bytes[16] == 0x3A, // ':'
              let second = parseDigits(17, 2)
        else {
            return false
        }

        guard (1...12).contains(month),
              (1...daysInMonth(year: year, month: month)).contains(day),
              (0...23).contains(hour),
              (0...59).contains(minute),
              (0...60).contains(second)
        else {
            return false
        }

        var idx = 19
        // Optional fractional seconds: '.' followed by 1+ ASCII digits.
        if idx < bytes.count && bytes[idx] == 0x2E {
            idx += 1
            let fracStart = idx
            while idx < bytes.count && bytes[idx] >= 0x30 && bytes[idx] <= 0x39 {
                idx += 1
            }
            if idx == fracStart {
                return false
            }
        }

        guard idx < bytes.count else { return false }
        let tz = bytes[idx]
        if tz == 0x5A || tz == 0x7A { // 'Z' or 'z'
            return idx + 1 == bytes.count
        }
        if tz == 0x2B || tz == 0x2D { // '+' or '-'
            guard idx + 6 == bytes.count,
                  let tzHour = parseDigits(idx + 1, 2),
                  bytes[idx + 3] == 0x3A,
                  let tzMinute = parseDigits(idx + 4, 2)
            else {
                return false
            }
            return (0...23).contains(tzHour) && (0...59).contains(tzMinute)
        }
        return false
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12:
            return 31
        case 4, 6, 9, 11:
            return 30
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
            return isLeap ? 29 : 28
        default:
            return 0
        }
    }

    // MARK: - Document Parsing & Validation

    internal static func parseAndValidateDocument(
        _ json: [String: JSONValue],
        canvasSize: PixelSize?
    ) throws -> OpenGoldenDocument {
        guard let rawVersionVal = json["schemaVersion"],
              case .string(let rawVersion) = rawVersionVal
        else {
            throw OpenGoldenError.validationError(
                "Missing or non-string required property \"schemaVersion\"."
            )
        }
        try validateSchemaVersion(rawVersion)

        guard let rawSceneTypeVal = json["sceneType"],
              case .string(let rawSceneType) = rawSceneTypeVal
        else {
            throw OpenGoldenError.validationError(
                "Missing or non-string required property \"sceneType\"."
            )
        }
        let sceneType = try SceneType.fromValue(rawSceneType)

        let schema = try optionalNonEmptyString(json, key: "$schema", label: "$schema")
        let name = try optionalNonEmptyString(json, key: "name", label: "name")
        let description = try optionalString(json, key: "description", label: "description")
        let createdAt = try optionalRFC3339(json, key: "createdAt", label: "createdAt")

        let generator = try optionalObject(json, key: "generator", label: "generator", parseGenerator)
        let testCase = try optionalObject(json, key: "testCase", label: "testCase", parseTestCase)
        let environment = try optionalObject(json, key: "environment", label: "environment", parseEnvironment)
        let extensions = try optionalExtensions(json, key: "extensions", label: "extensions")

        let goldens = try optionalImageEntryList(json, key: "goldens", label: "goldens")
        let candidates = try optionalImageEntryList(json, key: "candidates", label: "candidates")
        let passes = try optionalImageEntryList(json, key: "passes", label: "passes")
        let failures = try optionalFailureEntryList(json, key: "failures", label: "failures")

        let document = OpenGoldenDocument(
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
            extensions: extensions
        )

        try validateDocument(document, canvasSize: canvasSize)
        return document
    }

    internal static func validateDocument(
        _ document: OpenGoldenDocument,
        canvasSize: PixelSize?
    ) throws {
        try validateSchemaVersion(document.schemaVersion)

        if let schema = document.schema, schema.isEmpty {
            throw OpenGoldenError.validationError("$schema must be a non-empty URI string.")
        }
        if let name = document.name, name.isEmpty {
            throw OpenGoldenError.validationError("name must be a non-empty string.")
        }
        if let createdAt = document.createdAt {
            try validateRFC3339(createdAt, label: "createdAt")
        }
        if let generator = document.generator {
            try validateGenerator(generator, label: "generator")
        }
        if let testCase = document.testCase {
            try validateTestCase(testCase, label: "testCase")
        }
        if let environment = document.environment {
            try validateEnvironment(environment, label: "environment")
        }
        if let extensions = document.extensions {
            try validateExtensions(extensions, label: "extensions")
        }

        switch document.sceneType {
        case .golden:
            if document.candidates != nil || document.passes != nil || document.failures != nil {
                throw OpenGoldenError.validationError(
                    "sceneType \"golden\" must not contain candidates, passes, or failures."
                )
            }
            try validateSceneImageList(
                document.goldens,
                label: "goldens",
                canvasSize: canvasSize
            )

        case .candidate:
            if document.goldens != nil || document.passes != nil || document.failures != nil {
                throw OpenGoldenError.validationError(
                    "sceneType \"candidate\" must not contain goldens, passes, or failures."
                )
            }
            try validateSceneImageList(
                document.candidates,
                label: "candidates",
                canvasSize: canvasSize
            )

        case .failure:
            if document.goldens != nil || document.candidates != nil {
                throw OpenGoldenError.validationError(
                    "sceneType \"failure\" must not contain goldens or candidates."
                )
            }
            var seenIds = Set<String>()
            if let passes = document.passes {
                for (i, entry) in passes.enumerated() {
                    try validateImageEntry(
                        entry,
                        label: "passes[\(i)]",
                        requireId: true,
                        requireBounds: false,
                        canvasSize: canvasSize
                    )
                    let entryId = entry.id!
                    if !seenIds.insert(entryId).inserted {
                        throw OpenGoldenError.validationError(
                            "Duplicate entry id \"\(entryId)\" in passes/failures."
                        )
                    }
                }
            }
            if let failures = document.failures {
                for (i, failure) in failures.enumerated() {
                    try validateFailureEntry(
                        failure,
                        label: "failures[\(i)]",
                        canvasSize: canvasSize
                    )
                    if !seenIds.insert(failure.id).inserted {
                        throw OpenGoldenError.validationError(
                            "Duplicate entry id \"\(failure.id)\" across passes and failures."
                        )
                    }
                }
            }
        }
    }

    // MARK: - Sub-Model Validation

    private static func validateSceneImageList(
        _ entries: [ImageEntry]?,
        label: String,
        canvasSize: PixelSize?
    ) throws {
        guard let entries else { return }
        var seenIds = Set<String>()
        let requireBounds = entries.count >= 2
        for (i, entry) in entries.enumerated() {
            try validateImageEntry(
                entry,
                label: "\(label)[\(i)]",
                requireId: true,
                requireBounds: requireBounds,
                canvasSize: canvasSize
            )
            let entryId = entry.id!
            if !seenIds.insert(entryId).inserted {
                throw OpenGoldenError.validationError(
                    "Duplicate entry id \"\(entryId)\" in \(label)."
                )
            }
        }
    }

    private static func validateImageEntry(
        _ entry: ImageEntry,
        label: String,
        requireId: Bool,
        requireBounds: Bool,
        canvasSize: PixelSize?
    ) throws {
        if requireId {
            guard let id = entry.id, !id.isEmpty else {
                throw OpenGoldenError.validationError(
                    "\(label).id is required and must be non-empty."
                )
            }
        } else if let id = entry.id, id.isEmpty {
            throw OpenGoldenError.validationError("\(label).id must be a non-empty string.")
        }

        if let name = entry.name, name.isEmpty {
            throw OpenGoldenError.validationError("\(label).name must be a non-empty string.")
        }
        if requireBounds && entry.bounds == nil {
            throw OpenGoldenError.validationError(
                "\(label).bounds is required when 2 or more entries are present."
            )
        }
        if let bounds = entry.bounds {
            try validatePixelRect(bounds, label: "\(label).bounds", canvasSize: canvasSize)
        }
        if let environment = entry.environment {
            try validateEnvironment(environment, label: "\(label).environment")
        }
        if let extensions = entry.extensions {
            try validateExtensions(extensions, label: "\(label).extensions")
        }
    }

    private static func validateFailureEntry(
        _ failure: FailureEntry,
        label: String,
        canvasSize: PixelSize?
    ) throws {
        if failure.id.isEmpty {
            throw OpenGoldenError.validationError("\(label).id must be a non-empty string.")
        }
        if let name = failure.name, name.isEmpty {
            throw OpenGoldenError.validationError("\(label).name must be a non-empty string.")
        }
        if let diffPixels = failure.diffPixels, diffPixels < 0 {
            throw OpenGoldenError.validationError("\(label).diffPixels must be >= 0.")
        }
        if let totalPixels = failure.totalPixels, totalPixels < 1 {
            throw OpenGoldenError.validationError("\(label).totalPixels must be >= 1.")
        }
        if let diffPixels = failure.diffPixels,
           let totalPixels = failure.totalPixels,
           diffPixels > totalPixels
        {
            throw OpenGoldenError.validationError(
                "\(label).diffPixels (\(diffPixels)) must be <= totalPixels (\(totalPixels))."
            )
        }
        if let diffRatio = failure.diffRatio {
            try validateUnitInterval(diffRatio, label: "\(label).diffRatio")
        }
        if let tolerance = failure.tolerance {
            try validateUnitInterval(tolerance, label: "\(label).tolerance")
        }
        if let expectedSize = failure.expectedSize {
            try validatePixelSize(expectedSize, label: "\(label).expectedSize")
        }
        if let actualSize = failure.actualSize {
            try validatePixelSize(actualSize, label: "\(label).actualSize")
        }
        if let golden = failure.golden {
            try validateImageEntry(
                golden,
                label: "\(label).golden",
                requireId: false,
                requireBounds: false,
                canvasSize: canvasSize
            )
        }
        if let candidate = failure.candidate {
            try validateImageEntry(
                candidate,
                label: "\(label).candidate",
                requireId: false,
                requireBounds: false,
                canvasSize: canvasSize
            )
        }
        if let diffAbsolute = failure.diffAbsolute {
            try validateImageEntry(
                diffAbsolute,
                label: "\(label).diffAbsolute",
                requireId: false,
                requireBounds: false,
                canvasSize: canvasSize
            )
        }
        if let diffRelative = failure.diffRelative {
            try validateImageEntry(
                diffRelative,
                label: "\(label).diffRelative",
                requireId: false,
                requireBounds: false,
                canvasSize: canvasSize
            )
        }
        if let extensions = failure.extensions {
            try validateExtensions(extensions, label: "\(label).extensions")
        }
    }

    private static func validatePixelRect(
        _ rect: PixelRect,
        label: String,
        canvasSize: PixelSize?
    ) throws {
        if rect.x < 0 || rect.y < 0 || rect.width < 1 || rect.height < 1 {
            throw OpenGoldenError.validationError(
                "\(label) has invalid dimensions: \(rect) (require x >= 0, y >= 0, width >= 1, height >= 1)."
            )
        }
        if let canvasSize {
            let right = Int64(rect.x) + Int64(rect.width)
            let bottom = Int64(rect.y) + Int64(rect.height)
            if right > Int64(canvasSize.width) || bottom > Int64(canvasSize.height) {
                throw OpenGoldenError.validationError(
                    "\(label) (\(rect)) exceeds PNG canvas (\(canvasSize.width)x\(canvasSize.height))."
                )
            }
        }
    }

    private static func validatePixelSize(_ size: PixelSize, label: String) throws {
        if size.width < 1 || size.height < 1 {
            throw OpenGoldenError.validationError(
                "\(label) has invalid dimensions: \(size) (require width >= 1, height >= 1)."
            )
        }
    }

    private static func validateGenerator(_ generator: Generator, label: String) throws {
        try validateOptionalNonEmpty(generator.name, label: "\(label).name")
        try validateOptionalNonEmpty(generator.version, label: "\(label).version")
        try validateOptionalNonEmpty(generator.framework, label: "\(label).framework")
        try validateOptionalNonEmpty(generator.frameworkVersion, label: "\(label).frameworkVersion")
    }

    private static func validateTestCase(_ testCase: TestCase, label: String) throws {
        try validateOptionalNonEmpty(testCase.file, label: "\(label).file")
        try validateOptionalNonEmpty(testCase.suite, label: "\(label).suite")
        try validateOptionalNonEmpty(testCase.name, label: "\(label).name")
    }

    private static func validateEnvironment(_ environment: Environment, label: String) throws {
        try validateOptionalNonEmpty(environment.hostOs, label: "\(label).hostOs")
        try validateOptionalNonEmpty(environment.simulatedPlatform, label: "\(label).simulatedPlatform")
        try validateOptionalNonEmpty(environment.device, label: "\(label).device")
        try validateOptionalNonEmpty(environment.colorScheme, label: "\(label).colorScheme")
        try validateOptionalNonEmpty(environment.locale, label: "\(label).locale")
        if let dpr = environment.devicePixelRatio {
            try validatePositiveFinite(dpr, label: "\(label).devicePixelRatio")
        }
        if let tsf = environment.textScaleFactor {
            try validatePositiveFinite(tsf, label: "\(label).textScaleFactor")
        }
    }

    private static func validateExtensions(_ extensions: [String: JSONValue], label: String) throws {
        for (key, value) in extensions {
            if key.isEmpty {
                throw OpenGoldenError.validationError("\(label) keys must be non-empty strings.")
            }
            try validateFiniteJSONValue(value, label: "\(label).\(key)")
        }
    }

    private static func validateFiniteJSONValue(_ value: JSONValue, label: String) throws {
        switch value {
        case .double(let d):
            guard d.isFinite else {
                throw OpenGoldenError.validationError("\(label) contains a non-finite number.")
            }
        case .array(let items):
            for (i, item) in items.enumerated() {
                try validateFiniteJSONValue(item, label: "\(label)[\(i)]")
            }
        case .object(let dict):
            for (k, v) in dict {
                try validateFiniteJSONValue(v, label: "\(label).\(k)")
            }
        case .null, .bool, .integer, .string:
            break
        }
    }

    private static func validateOptionalNonEmpty(_ value: String?, label: String) throws {
        if let value, value.isEmpty {
            throw OpenGoldenError.validationError("\(label) must be a non-empty string.")
        }
    }

    private static func validatePositiveFinite(_ value: Double, label: String) throws {
        if !value.isFinite || value <= 0 {
            throw OpenGoldenError.validationError("\(label) must be a finite number > 0.")
        }
    }

    private static func validateUnitInterval(_ value: Double, label: String) throws {
        if !value.isFinite || value < 0.0 || value > 1.0 {
            throw OpenGoldenError.validationError("\(label) must be a finite number in [0.0, 1.0].")
        }
    }

    // MARK: - Strict JSON Parsers

    internal static func parsePixelRect(_ json: [String: JSONValue], label: String) throws -> PixelRect {
        let x = try requiredStrictInt(json, key: "x", label: "\(label).x")
        let y = try requiredStrictInt(json, key: "y", label: "\(label).y")
        let width = try requiredStrictInt(json, key: "width", label: "\(label).width")
        let height = try requiredStrictInt(json, key: "height", label: "\(label).height")
        let rect = PixelRect(x: x, y: y, width: width, height: height)
        try validatePixelRect(rect, label: label, canvasSize: nil)
        return rect
    }

    internal static func parsePixelSize(_ json: [String: JSONValue], label: String) throws -> PixelSize {
        let width = try requiredStrictInt(json, key: "width", label: "\(label).width")
        let height = try requiredStrictInt(json, key: "height", label: "\(label).height")
        let size = PixelSize(width: width, height: height)
        try validatePixelSize(size, label: label)
        return size
    }

    internal static func parseGenerator(_ json: [String: JSONValue], label: String) throws -> Generator {
        let generator = Generator(
            name: try optionalNonEmptyString(json, key: "name", label: "\(label).name"),
            version: try optionalNonEmptyString(json, key: "version", label: "\(label).version"),
            framework: try optionalNonEmptyString(json, key: "framework", label: "\(label).framework"),
            frameworkVersion: try optionalNonEmptyString(
                json,
                key: "frameworkVersion",
                label: "\(label).frameworkVersion"
            )
        )
        try validateGenerator(generator, label: label)
        return generator
    }

    internal static func parseTestCase(_ json: [String: JSONValue], label: String) throws -> TestCase {
        let testCase = TestCase(
            file: try optionalNonEmptyString(json, key: "file", label: "\(label).file"),
            suite: try optionalNonEmptyString(json, key: "suite", label: "\(label).suite"),
            name: try optionalNonEmptyString(json, key: "name", label: "\(label).name")
        )
        try validateTestCase(testCase, label: label)
        return testCase
    }

    internal static func parseEnvironment(_ json: [String: JSONValue], label: String) throws -> Environment {
        let rawTextDir = try optionalNonEmptyString(json, key: "textDirection", label: "\(label).textDirection")
        let env = Environment(
            hostOs: try optionalNonEmptyString(json, key: "hostOs", label: "\(label).hostOs"),
            simulatedPlatform: try optionalNonEmptyString(
                json,
                key: "simulatedPlatform",
                label: "\(label).simulatedPlatform"
            ),
            device: try optionalNonEmptyString(json, key: "device", label: "\(label).device"),
            devicePixelRatio: try optionalFiniteDouble(
                json,
                key: "devicePixelRatio",
                label: "\(label).devicePixelRatio"
            ),
            colorScheme: try optionalNonEmptyString(json, key: "colorScheme", label: "\(label).colorScheme"),
            locale: try optionalNonEmptyString(json, key: "locale", label: "\(label).locale"),
            textDirection: try rawTextDir.map { try TextDirection.fromValue($0) },
            textScaleFactor: try optionalFiniteDouble(
                json,
                key: "textScaleFactor",
                label: "\(label).textScaleFactor"
            )
        )
        try validateEnvironment(env, label: label)
        return env
    }

    internal static func parseImageEntry(
        _ json: [String: JSONValue],
        label: String,
        requireId: Bool
    ) throws -> ImageEntry {
        let id: String?
        if requireId {
            id = try requiredNonEmptyString(json, key: "id", label: "\(label).id")
        } else {
            id = try optionalNonEmptyString(json, key: "id", label: "\(label).id")
        }
        return ImageEntry(
            id: id,
            name: try optionalNonEmptyString(json, key: "name", label: "\(label).name"),
            description: try optionalString(json, key: "description", label: "\(label).description"),
            bounds: try optionalObject(json, key: "bounds", label: "\(label).bounds", parsePixelRect),
            environment: try optionalObject(
                json,
                key: "environment",
                label: "\(label).environment",
                parseEnvironment
            ),
            extensions: try optionalExtensions(json, key: "extensions", label: "\(label).extensions")
        )
    }

    internal static func parseFailureEntry(_ json: [String: JSONValue], label: String) throws -> FailureEntry {
        let id = try requiredNonEmptyString(json, key: "id", label: "\(label).id")
        let rawReason = try optionalNonEmptyString(json, key: "reason", label: "\(label).reason")
        return FailureEntry(
            id: id,
            name: try optionalNonEmptyString(json, key: "name", label: "\(label).name"),
            description: try optionalString(json, key: "description", label: "\(label).description"),
            reason: try rawReason.map { try FailureReason.fromValue($0) },
            diffPixels: try optionalStrictInt(json, key: "diffPixels", label: "\(label).diffPixels"),
            totalPixels: try optionalStrictInt(json, key: "totalPixels", label: "\(label).totalPixels"),
            diffRatio: try optionalFiniteDouble(json, key: "diffRatio", label: "\(label).diffRatio"),
            tolerance: try optionalFiniteDouble(json, key: "tolerance", label: "\(label).tolerance"),
            expectedSize: try optionalObject(
                json,
                key: "expectedSize",
                label: "\(label).expectedSize",
                parsePixelSize
            ),
            actualSize: try optionalObject(
                json,
                key: "actualSize",
                label: "\(label).actualSize",
                parsePixelSize
            ),
            message: try optionalString(json, key: "message", label: "\(label).message"),
            golden: try optionalObject(json, key: "golden", label: "\(label).golden") { dict, lbl in
                try parseImageEntry(dict, label: lbl, requireId: false)
            },
            candidate: try optionalObject(json, key: "candidate", label: "\(label).candidate") { dict, lbl in
                try parseImageEntry(dict, label: lbl, requireId: false)
            },
            diffAbsolute: try optionalObject(json, key: "diffAbsolute", label: "\(label).diffAbsolute") { dict, lbl in
                try parseImageEntry(dict, label: lbl, requireId: false)
            },
            diffRelative: try optionalObject(json, key: "diffRelative", label: "\(label).diffRelative") { dict, lbl in
                try parseImageEntry(dict, label: lbl, requireId: false)
            },
            extensions: try optionalExtensions(json, key: "extensions", label: "\(label).extensions")
        )
    }

    // MARK: - Field Helpers

    private static func requiredNonEmptyString(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> String {
        guard let value = json[key] else {
            throw OpenGoldenError.validationError("Missing required property \"\(label)\".")
        }
        guard case .string(let str) = value, !str.isEmpty else {
            throw OpenGoldenError.validationError("\(label) must be a non-empty string.")
        }
        return str
    }

    private static func optionalNonEmptyString(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> String? {
        guard let value = json[key] else { return nil }
        guard case .string(let str) = value, !str.isEmpty else {
            throw OpenGoldenError.validationError("\(label) must be a non-empty string.")
        }
        return str
    }

    private static func optionalString(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> String? {
        guard let value = json[key] else { return nil }
        guard case .string(let str) = value else {
            throw OpenGoldenError.validationError("\(label) must be a string.")
        }
        return str
    }

    private static func optionalRFC3339(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> String? {
        guard let str = try optionalNonEmptyString(json, key: key, label: label) else {
            return nil
        }
        try validateRFC3339(str, label: label)
        return str
    }

    private static func requiredStrictInt(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> Int {
        guard let value = json[key] else {
            throw OpenGoldenError.validationError("Missing required integer property \"\(label)\".")
        }
        guard case .integer(let int64Val) = value, let intVal = Int(exactly: int64Val) else {
            throw OpenGoldenError.validationError("\(label) must be an integer.")
        }
        return intVal
    }

    private static func optionalStrictInt(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> Int? {
        guard let value = json[key] else { return nil }
        guard case .integer(let int64Val) = value, let intVal = Int(exactly: int64Val) else {
            throw OpenGoldenError.validationError("\(label) must be an integer.")
        }
        return intVal
    }

    private static func optionalFiniteDouble(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> Double? {
        guard let value = json[key] else { return nil }
        switch value {
        case .integer(let intVal):
            return Double(intVal)
        case .double(let doubleVal) where doubleVal.isFinite:
            return doubleVal
        default:
            throw OpenGoldenError.validationError("\(label) must be a finite number.")
        }
    }

    private static func optionalObject<T>(
        _ json: [String: JSONValue],
        key: String,
        label: String,
        _ parser: ([String: JSONValue], String) throws -> T
    ) throws -> T? {
        guard let value = json[key] else { return nil }
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("\(label) must be a JSON object.")
        }
        return try parser(dict, label)
    }

    private static func optionalExtensions(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> [String: JSONValue]? {
        guard let value = json[key] else { return nil }
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("\(label) must be a JSON object.")
        }
        try validateExtensions(dict, label: label)
        return dict
    }

    private static func optionalImageEntryList(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> [ImageEntry]? {
        guard let value = json[key] else { return nil }
        guard case .array(let items) = value else {
            throw OpenGoldenError.validationError("\(label) must be a JSON array.")
        }
        var result: [ImageEntry] = []
        result.reserveCapacity(items.count)
        for (i, item) in items.enumerated() {
            guard case .object(let dict) = item else {
                throw OpenGoldenError.validationError("\(label)[\(i)] must be a JSON object.")
            }
            result.append(try parseImageEntry(dict, label: "\(label)[\(i)]", requireId: true))
        }
        return result
    }

    private static func optionalFailureEntryList(
        _ json: [String: JSONValue],
        key: String,
        label: String
    ) throws -> [FailureEntry]? {
        guard let value = json[key] else { return nil }
        guard case .array(let items) = value else {
            throw OpenGoldenError.validationError("\(label) must be a JSON array.")
        }
        var result: [FailureEntry] = []
        result.reserveCapacity(items.count)
        for (i, item) in items.enumerated() {
            guard case .object(let dict) = item else {
                throw OpenGoldenError.validationError("\(label)[\(i)] must be a JSON object.")
            }
            result.append(try parseFailureEntry(dict, label: "\(label)[\(i)]"))
        }
        return result
    }
}
