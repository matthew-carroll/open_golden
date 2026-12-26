import Foundation

/// Current OpenGolden schema version produced by writers in this package.
public let openGoldenSchemaVersion = "0.1.0"

/// Canonical URI of the OpenGolden v0.1 JSON Schema.
public let openGoldenSchemaURI = "https://opengolden.org/schemas/v0.1/opengolden.schema.json"

/// Role of a PNG scene in the OpenGolden protocol.
public enum SceneType: String, Equatable, Hashable, Sendable, CaseIterable {
    /// Approved baseline golden scene.
    case golden = "golden"

    /// Newly captured test screenshot/candidate scene.
    case candidate = "candidate"

    /// Failure comparison composite scene containing passes and failures.
    case failure = "failure"

    /// Parses a wire string into a `SceneType`, throwing `OpenGoldenError.validationError` if invalid.
    public static func fromValue(_ value: String) throws -> SceneType {
        guard let result = SceneType(rawValue: value) else {
            throw OpenGoldenError.validationError(
                "Invalid sceneType \"\(value)\". Expected one of: golden, candidate, failure."
            )
        }
        return result
    }
}

/// Reading and layout direction for an `Environment`.
public enum TextDirection: String, Equatable, Hashable, Sendable, CaseIterable {
    /// Left-to-right text direction.
    case ltr = "ltr"

    /// Right-to-left text direction.
    case rtl = "rtl"

    /// Parses a wire string into a `TextDirection`, throwing `OpenGoldenError.validationError` if invalid.
    public static func fromValue(_ value: String) throws -> TextDirection {
        guard let result = TextDirection(rawValue: value) else {
            throw OpenGoldenError.validationError(
                "Invalid textDirection \"\(value)\". Expected \"ltr\" or \"rtl\"."
            )
        }
        return result
    }
}

/// Categorized cause of a golden test failure.
public enum FailureReason: String, Equatable, Hashable, Sendable, CaseIterable {
    case pixelMismatch = "pixel_mismatch"
    case sizeMismatch = "size_mismatch"
    case missingGolden = "missing_golden"
    case missingCandidate = "missing_candidate"
    case extraCandidate = "extra_candidate"
    case other = "other"

    /// Parses a wire string into a `FailureReason`, throwing `OpenGoldenError.validationError` if invalid.
    public static func fromValue(_ value: String) throws -> FailureReason {
        guard let result = FailureReason(rawValue: value) else {
            throw OpenGoldenError.validationError(
                "Invalid failure reason \"\(value)\"."
            )
        }
        return result
    }
}

/// Axis-aligned rectangle in physical PNG canvas pixels with top-left origin `(0, 0)`.
public struct PixelRect: Equatable, Hashable, Sendable {
    /// Left edge offset in physical pixels (`>= 0`).
    public let x: Int

    /// Top edge offset in physical pixels (`>= 0`).
    public let y: Int

    /// Width in physical pixels (`>= 1`).
    public let width: Int

    /// Height in physical pixels (`>= 1`).
    public let height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// Right edge (`x + width`) in physical pixels.
    public var right: Int { x + width }

    /// Bottom edge (`y + height`) in physical pixels.
    public var bottom: Int { y + height }

    public func toJSONValue() -> JSONValue {
        .object([
            "x": .integer(Int64(x)),
            "y": .integer(Int64(y)),
            "width": .integer(Int64(width)),
            "height": .integer(Int64(height)),
        ])
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> PixelRect {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("bounds must be a JSON object.")
        }
        return try Validator.parsePixelRect(dict, label: "bounds")
    }
}

/// Dimensions in physical PNG pixels.
public struct PixelSize: Equatable, Hashable, Sendable {
    /// Width in physical pixels (`>= 1`).
    public let width: Int

    /// Height in physical pixels (`>= 1`).
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public func toJSONValue() -> JSONValue {
        .object([
            "width": .integer(Int64(width)),
            "height": .integer(Int64(height)),
        ])
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> PixelSize {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("size must be a JSON object.")
        }
        return try Validator.parsePixelSize(dict, label: "size")
    }
}

/// Information about the software tool and UI framework that generated a scene.
public struct Generator: Equatable, Hashable, Sendable {
    public let name: String?
    public let version: String?
    public let framework: String?
    public let frameworkVersion: String?

    public init(
        name: String? = nil,
        version: String? = nil,
        framework: String? = nil,
        frameworkVersion: String? = nil
    ) {
        self.name = name
        self.version = version
        self.framework = framework
        self.frameworkVersion = frameworkVersion
    }

    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [:]
        if let name { dict["name"] = .string(name) }
        if let version { dict["version"] = .string(version) }
        if let framework { dict["framework"] = .string(framework) }
        if let frameworkVersion { dict["frameworkVersion"] = .string(frameworkVersion) }
        return .object(dict)
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> Generator {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("generator must be a JSON object.")
        }
        return try Validator.parseGenerator(dict, label: "generator")
    }
}

/// Originating test case identity (`file`, `suite`, `name`).
public struct TestCase: Equatable, Hashable, Sendable {
    public let file: String?
    public let suite: String?
    public let name: String?

    public init(
        file: String? = nil,
        suite: String? = nil,
        name: String? = nil
    ) {
        self.file = file
        self.suite = suite
        self.name = name
    }

    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [:]
        if let file { dict["file"] = .string(file) }
        if let suite { dict["suite"] = .string(suite) }
        if let name { dict["name"] = .string(name) }
        return .object(dict)
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> TestCase {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("testCase must be a JSON object.")
        }
        return try Validator.parseTestCase(dict, label: "testCase")
    }
}

/// Host and simulated rendering conditions under which an image was captured.
public struct Environment: Equatable, Hashable, Sendable {
    public let hostOs: String?
    public let simulatedPlatform: String?
    public let device: String?
    public let devicePixelRatio: Double?
    public let colorScheme: String?
    public let locale: String?
    public let textDirection: TextDirection?
    public let textScaleFactor: Double?

    public init(
        hostOs: String? = nil,
        simulatedPlatform: String? = nil,
        device: String? = nil,
        devicePixelRatio: Double? = nil,
        colorScheme: String? = nil,
        locale: String? = nil,
        textDirection: TextDirection? = nil,
        textScaleFactor: Double? = nil
    ) {
        self.hostOs = hostOs
        self.simulatedPlatform = simulatedPlatform
        self.device = device
        self.devicePixelRatio = devicePixelRatio
        self.colorScheme = colorScheme
        self.locale = locale
        self.textDirection = textDirection
        self.textScaleFactor = textScaleFactor
    }

    /// Shallow-merges `override` on top of `self`.
    ///
    /// Non-nil fields in `override` take precedence; omitted (`nil`) fields
    /// inherit from `self`.
    public func merged(with override: Environment?) -> Environment {
        guard let override else { return self }
        return Environment(
            hostOs: override.hostOs ?? hostOs,
            simulatedPlatform: override.simulatedPlatform ?? simulatedPlatform,
            device: override.device ?? device,
            devicePixelRatio: override.devicePixelRatio ?? devicePixelRatio,
            colorScheme: override.colorScheme ?? colorScheme,
            locale: override.locale ?? locale,
            textDirection: override.textDirection ?? textDirection,
            textScaleFactor: override.textScaleFactor ?? textScaleFactor
        )
    }

    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [:]
        if let hostOs { dict["hostOs"] = .string(hostOs) }
        if let simulatedPlatform { dict["simulatedPlatform"] = .string(simulatedPlatform) }
        if let device { dict["device"] = .string(device) }
        if let devicePixelRatio { dict["devicePixelRatio"] = .double(devicePixelRatio) }
        if let colorScheme { dict["colorScheme"] = .string(colorScheme) }
        if let locale { dict["locale"] = .string(locale) }
        if let textDirection { dict["textDirection"] = .string(textDirection.rawValue) }
        if let textScaleFactor { dict["textScaleFactor"] = .double(textScaleFactor) }
        return .object(dict)
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> Environment {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("environment must be a JSON object.")
        }
        return try Validator.parseEnvironment(dict, label: "environment")
    }
}

/// Universal descriptor for an individual image anywhere in an OpenGolden scene
/// (`goldens[*]`, `candidates[*]`, `passes[*]`, and failure sub-images).
public struct ImageEntry: Equatable, Hashable, Sendable {
    public let id: String?
    public let name: String?
    public let description: String?
    public let bounds: PixelRect?
    public let environment: Environment?
    public let extensions: [String: JSONValue]?

    public init(
        id: String? = nil,
        name: String? = nil,
        description: String? = nil,
        bounds: PixelRect? = nil,
        environment: Environment? = nil,
        extensions: [String: JSONValue]? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.bounds = bounds
        self.environment = environment
        self.extensions = extensions
    }

    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [:]
        if let id { dict["id"] = .string(id) }
        if let name { dict["name"] = .string(name) }
        if let description { dict["description"] = .string(description) }
        if let bounds { dict["bounds"] = bounds.toJSONValue() }
        if let environment { dict["environment"] = environment.toJSONValue() }
        if let extensions { dict["extensions"] = .object(extensions) }
        return .object(dict)
    }

    public static func fromJSONValue(
        _ value: JSONValue,
        requireId: Bool = false
    ) throws -> ImageEntry {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("image must be a JSON object.")
        }
        return try Validator.parseImageEntry(dict, label: "image", requireId: requireId)
    }
}

/// A single failed golden comparison within a `failure` scene.
public struct FailureEntry: Equatable, Hashable, Sendable {
    public let id: String
    public let name: String?
    public let description: String?
    public let reason: FailureReason?
    public let diffPixels: Int?
    public let totalPixels: Int?
    public let diffRatio: Double?
    public let tolerance: Double?
    public let expectedSize: PixelSize?
    public let actualSize: PixelSize?
    public let message: String?
    public let golden: ImageEntry?
    public let candidate: ImageEntry?
    public let diffAbsolute: ImageEntry?
    public let diffRelative: ImageEntry?
    public let extensions: [String: JSONValue]?

    public init(
        id: String,
        name: String? = nil,
        description: String? = nil,
        reason: FailureReason? = nil,
        diffPixels: Int? = nil,
        totalPixels: Int? = nil,
        diffRatio: Double? = nil,
        tolerance: Double? = nil,
        expectedSize: PixelSize? = nil,
        actualSize: PixelSize? = nil,
        message: String? = nil,
        golden: ImageEntry? = nil,
        candidate: ImageEntry? = nil,
        diffAbsolute: ImageEntry? = nil,
        diffRelative: ImageEntry? = nil,
        extensions: [String: JSONValue]? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.reason = reason
        self.diffPixels = diffPixels
        self.totalPixels = totalPixels
        self.diffRatio = diffRatio
        self.tolerance = tolerance
        self.expectedSize = expectedSize
        self.actualSize = actualSize
        self.message = message
        self.golden = golden
        self.candidate = candidate
        self.diffAbsolute = diffAbsolute
        self.diffRelative = diffRelative
        self.extensions = extensions
    }

    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [
            "id": .string(id),
        ]
        if let name { dict["name"] = .string(name) }
        if let description { dict["description"] = .string(description) }
        if let reason { dict["reason"] = .string(reason.rawValue) }
        if let diffPixels { dict["diffPixels"] = .integer(Int64(diffPixels)) }
        if let totalPixels { dict["totalPixels"] = .integer(Int64(totalPixels)) }
        if let diffRatio { dict["diffRatio"] = .double(diffRatio) }
        if let tolerance { dict["tolerance"] = .double(tolerance) }
        if let expectedSize { dict["expectedSize"] = expectedSize.toJSONValue() }
        if let actualSize { dict["actualSize"] = actualSize.toJSONValue() }
        if let message { dict["message"] = .string(message) }
        if let golden { dict["golden"] = golden.toJSONValue() }
        if let candidate { dict["candidate"] = candidate.toJSONValue() }
        if let diffAbsolute { dict["diffAbsolute"] = diffAbsolute.toJSONValue() }
        if let diffRelative { dict["diffRelative"] = diffRelative.toJSONValue() }
        if let extensions { dict["extensions"] = .object(extensions) }
        return .object(dict)
    }

    public static func fromJSONValue(_ value: JSONValue) throws -> FailureEntry {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.validationError("failure must be a JSON object.")
        }
        return try Validator.parseFailureEntry(dict, label: "failure")
    }
}

/// Root OpenGolden metadata document embedded in a PNG `"opengolden"` `iTXt` chunk.
public struct OpenGoldenDocument: Equatable, Hashable, Sendable {
    /// Optional `$schema` URI reference. Omitted by default to keep chunks compact.
    public let schema: String?

    /// OpenGolden schema version in 3-part SemVer format (defaults to `"0.1.0"`).
    public let schemaVersion: String

    /// Role of this PNG scene (`golden`, `candidate`, or `failure`).
    public let sceneType: SceneType

    public let name: String?
    public let description: String?
    public let createdAt: String?
    public let generator: Generator?
    public let testCase: TestCase?
    public let environment: Environment?
    public let goldens: [ImageEntry]?
    public let candidates: [ImageEntry]?
    public let passes: [ImageEntry]?
    public let failures: [FailureEntry]?
    public let extensions: [String: JSONValue]?

    public init(
        schema: String? = nil,
        schemaVersion: String = openGoldenSchemaVersion,
        sceneType: SceneType,
        name: String? = nil,
        description: String? = nil,
        createdAt: String? = nil,
        generator: Generator? = nil,
        testCase: TestCase? = nil,
        environment: Environment? = nil,
        goldens: [ImageEntry]? = nil,
        candidates: [ImageEntry]? = nil,
        passes: [ImageEntry]? = nil,
        failures: [FailureEntry]? = nil,
        extensions: [String: JSONValue]? = nil
    ) {
        self.schema = schema
        self.schemaVersion = schemaVersion
        self.sceneType = sceneType
        self.name = name
        self.description = description
        self.createdAt = createdAt
        self.generator = generator
        self.testCase = testCase
        self.environment = environment
        self.goldens = goldens
        self.candidates = candidates
        self.passes = passes
        self.failures = failures
        self.extensions = extensions
    }

    /// Computes the effective `Environment` for `entry` by shallow-merging
    /// `entry.environment` on top of the root `environment`.
    public func effectiveEnvironment(for entry: ImageEntry) -> Environment? {
        guard let rootEnv = environment else {
            return entry.environment
        }
        return rootEnv.merged(with: entry.environment)
    }

    /// Serializes this document to a `JSONValue.object`, omitting `nil` fields.
    public func toJSONValue() -> JSONValue {
        var dict: [String: JSONValue] = [
            "schemaVersion": .string(schemaVersion),
            "sceneType": .string(sceneType.rawValue),
        ]
        if let schema { dict["$schema"] = .string(schema) }
        if let name { dict["name"] = .string(name) }
        if let description { dict["description"] = .string(description) }
        if let createdAt { dict["createdAt"] = .string(createdAt) }
        if let generator { dict["generator"] = generator.toJSONValue() }
        if let testCase { dict["testCase"] = testCase.toJSONValue() }
        if let environment { dict["environment"] = environment.toJSONValue() }
        if let goldens { dict["goldens"] = .array(goldens.map { $0.toJSONValue() }) }
        if let candidates { dict["candidates"] = .array(candidates.map { $0.toJSONValue() }) }
        if let passes { dict["passes"] = .array(passes.map { $0.toJSONValue() }) }
        if let failures { dict["failures"] = .array(failures.map { $0.toJSONValue() }) }
        if let extensions { dict["extensions"] = .object(extensions) }
        return .object(dict)
    }

    /// Parses and validates an `OpenGoldenDocument` from a `JSONValue`.
    ///
    /// Throws `OpenGoldenError.unsupportedVersion` for valid SemVer versions
    /// outside `0.1.x`, and `OpenGoldenError.validationError` for schema,
    /// semantic, or canvas-bounds violations.
    public static func fromJSONValue(
        _ value: JSONValue,
        canvasSize: PixelSize? = nil
    ) throws -> OpenGoldenDocument {
        guard case .object(let dict) = value else {
            throw OpenGoldenError.invalidJson("OpenGolden JSON root value must be an object.")
        }
        return try Validator.parseAndValidateDocument(dict, canvasSize: canvasSize)
    }
}
