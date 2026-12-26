package org.opengolden

/** Current OpenGolden schema version produced by writers in this package. */
const val OPEN_GOLDEN_SCHEMA_VERSION: String = "0.1.0"

/** Canonical URI of the OpenGolden v0.1 JSON Schema. */
const val OPEN_GOLDEN_SCHEMA_URI: String =
    "https://opengolden.org/schemas/v0.1/opengolden.schema.json"

/** Role of a PNG scene in the OpenGolden protocol. */
enum class SceneType(
    /** Wire string value used in JSON (`"golden"`, `"candidate"`, `"failure"`). */
    val value: String,
) {
    /** Approved baseline golden scene. */
    GOLDEN("golden"),

    /** Newly captured test screenshot/candidate scene. */
    CANDIDATE("candidate"),

    /** Failure comparison composite scene containing passes and failures. */
    FAILURE("failure"),
    ;

    companion object {
        /** Parses [value] into a [SceneType], throwing [ValidationException] if invalid. */
        @JvmStatic
        fun fromValue(value: String): SceneType =
            entries.firstOrNull { it.value == value }
                ?: throw ValidationException(
                    "Invalid sceneType \"$value\". Expected one of: golden, candidate, failure.",
                )
    }
}

/** Reading and layout direction for an [Environment]. */
enum class TextDirection(
    /** Wire string value used in JSON (`"ltr"` or `"rtl"`). */
    val value: String,
) {
    /** Left-to-right text direction. */
    LTR("ltr"),

    /** Right-to-left text direction. */
    RTL("rtl"),
    ;

    companion object {
        /** Parses [value] into a [TextDirection], throwing [ValidationException] if invalid. */
        @JvmStatic
        fun fromValue(value: String): TextDirection =
            entries.firstOrNull { it.value == value }
                ?: throw ValidationException(
                    "Invalid textDirection \"$value\". Expected \"ltr\" or \"rtl\".",
                )
    }
}

/** Categorized cause of a golden test failure. */
enum class FailureReason(
    /** Wire string value used in JSON. */
    val value: String,
) {
    PIXEL_MISMATCH("pixel_mismatch"),
    SIZE_MISMATCH("size_mismatch"),
    MISSING_GOLDEN("missing_golden"),
    MISSING_CANDIDATE("missing_candidate"),
    EXTRA_CANDIDATE("extra_candidate"),
    OTHER("other"),
    ;

    companion object {
        /** Parses [value] into a [FailureReason], throwing [ValidationException] if invalid. */
        @JvmStatic
        fun fromValue(value: String): FailureReason =
            entries.firstOrNull { it.value == value }
                ?: throw ValidationException("Invalid failure reason \"$value\".")
    }
}

/** Axis-aligned rectangle in physical PNG canvas pixels with top-left origin `(0, 0)`. */
data class PixelRect(
    /** Left edge offset in physical pixels (`>= 0`). */
    val x: Int,
    /** Top edge offset in physical pixels (`>= 0`). */
    val y: Int,
    /** Width in physical pixels (`>= 1`). */
    val width: Int,
    /** Height in physical pixels (`>= 1`). */
    val height: Int,
) {
    /** Right edge (`x + width`) in physical pixels. */
    val right: Int get() = x + width

    /** Bottom edge (`y + height`) in physical pixels. */
    val bottom: Int get() = y + height

    fun toJson(): JsonObject = JsonObject(
        buildMap {
            put("x", JsonLong(x.toLong()))
            put("y", JsonLong(y.toLong()))
            put("width", JsonLong(width.toLong()))
            put("height", JsonLong(height.toLong()))
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): PixelRect = parsePixelRect(json, "bounds")
    }
}

/** Dimensions in physical PNG pixels. */
data class PixelSize(
    /** Width in physical pixels (`>= 1`). */
    val width: Int,
    /** Height in physical pixels (`>= 1`). */
    val height: Int,
) {
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            put("width", JsonLong(width.toLong()))
            put("height", JsonLong(height.toLong()))
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): PixelSize = parsePixelSize(json, "size")
    }
}

/** Information about the software tool and UI framework that generated a scene. */
data class Generator(
    val name: String? = null,
    val version: String? = null,
    val framework: String? = null,
    val frameworkVersion: String? = null,
) {
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            name?.let { put("name", JsonString(it)) }
            version?.let { put("version", JsonString(it)) }
            framework?.let { put("framework", JsonString(it)) }
            frameworkVersion?.let { put("frameworkVersion", JsonString(it)) }
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): Generator = parseGenerator(json, "generator")
    }
}

/** Originating test case identity (`file`, `suite`, `name`). */
data class TestCase(
    val file: String? = null,
    val suite: String? = null,
    val name: String? = null,
) {
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            file?.let { put("file", JsonString(it)) }
            suite?.let { put("suite", JsonString(it)) }
            name?.let { put("name", JsonString(it)) }
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): TestCase = parseTestCase(json, "testCase")
    }
}

/** Host and simulated rendering conditions under which an image was captured. */
data class Environment(
    val hostOs: String? = null,
    val simulatedPlatform: String? = null,
    val device: String? = null,
    val devicePixelRatio: Double? = null,
    val colorScheme: String? = null,
    val locale: String? = null,
    val textDirection: TextDirection? = null,
    val textScaleFactor: Double? = null,
) {
    /**
     * Shallow-merges [override] on top of this [Environment].
     *
     * Non-null fields in [override] take precedence; omitted (`null`) fields
     * inherit from `this`.
     */
    fun merge(override: Environment?): Environment {
        if (override == null) return this
        return Environment(
            hostOs = override.hostOs ?: hostOs,
            simulatedPlatform = override.simulatedPlatform ?: simulatedPlatform,
            device = override.device ?: device,
            devicePixelRatio = override.devicePixelRatio ?: devicePixelRatio,
            colorScheme = override.colorScheme ?: colorScheme,
            locale = override.locale ?: locale,
            textDirection = override.textDirection ?: textDirection,
            textScaleFactor = override.textScaleFactor ?: textScaleFactor,
        )
    }

    fun toJson(): JsonObject = JsonObject(
        buildMap {
            hostOs?.let { put("hostOs", JsonString(it)) }
            simulatedPlatform?.let { put("simulatedPlatform", JsonString(it)) }
            device?.let { put("device", JsonString(it)) }
            devicePixelRatio?.let { put("devicePixelRatio", JsonDouble(it)) }
            colorScheme?.let { put("colorScheme", JsonString(it)) }
            locale?.let { put("locale", JsonString(it)) }
            textDirection?.let { put("textDirection", JsonString(it.value)) }
            textScaleFactor?.let { put("textScaleFactor", JsonDouble(it)) }
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): Environment = parseEnvironment(json, "environment")
    }
}

/**
 * Universal descriptor for an individual image anywhere in an OpenGolden scene
 * (`goldens[*]`, `candidates[*]`, `passes[*]`, and failure sub-images).
 */
data class ImageEntry(
    val id: String? = null,
    val name: String? = null,
    val description: String? = null,
    val bounds: PixelRect? = null,
    val environment: Environment? = null,
    val extensions: Map<String, JsonValue>? = null,
) {
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            id?.let { put("id", JsonString(it)) }
            name?.let { put("name", JsonString(it)) }
            description?.let { put("description", JsonString(it)) }
            bounds?.let { put("bounds", it.toJson()) }
            environment?.let { put("environment", it.toJson()) }
            extensions?.let { put("extensions", JsonObject(it)) }
        },
    )

    companion object {
        @JvmStatic
        @JvmOverloads
        fun fromJson(json: JsonObject, requireId: Boolean = false): ImageEntry =
            parseImageEntry(json, "image", requireId = requireId)
    }
}

/** A single failed golden comparison within a `failure` scene. */
data class FailureEntry(
    val id: String,
    val name: String? = null,
    val description: String? = null,
    val reason: FailureReason? = null,
    val diffPixels: Long? = null,
    val totalPixels: Long? = null,
    val diffRatio: Double? = null,
    val tolerance: Double? = null,
    val expectedSize: PixelSize? = null,
    val actualSize: PixelSize? = null,
    val message: String? = null,
    val golden: ImageEntry? = null,
    val candidate: ImageEntry? = null,
    val diffAbsolute: ImageEntry? = null,
    val diffRelative: ImageEntry? = null,
    val extensions: Map<String, JsonValue>? = null,
) {
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            put("id", JsonString(id))
            name?.let { put("name", JsonString(it)) }
            description?.let { put("description", JsonString(it)) }
            reason?.let { put("reason", JsonString(it.value)) }
            diffPixels?.let { put("diffPixels", JsonLong(it)) }
            totalPixels?.let { put("totalPixels", JsonLong(it)) }
            diffRatio?.let { put("diffRatio", JsonDouble(it)) }
            tolerance?.let { put("tolerance", JsonDouble(it)) }
            expectedSize?.let { put("expectedSize", it.toJson()) }
            actualSize?.let { put("actualSize", it.toJson()) }
            message?.let { put("message", JsonString(it)) }
            golden?.let { put("golden", it.toJson()) }
            candidate?.let { put("candidate", it.toJson()) }
            diffAbsolute?.let { put("diffAbsolute", it.toJson()) }
            diffRelative?.let { put("diffRelative", it.toJson()) }
            extensions?.let { put("extensions", JsonObject(it)) }
        },
    )

    companion object {
        @JvmStatic
        fun fromJson(json: JsonObject): FailureEntry = parseFailureEntry(json, "failure")
    }
}

/** Root OpenGolden metadata document embedded in a PNG `"opengolden"` `iTXt` chunk. */
data class OpenGoldenDocument(
    /** Optional `$schema` URI reference. Omitted by default to keep chunks compact. */
    val schema: String? = null,
    /** OpenGolden schema version in 3-part SemVer format (defaults to `"0.1.0"`). */
    val schemaVersion: String = OPEN_GOLDEN_SCHEMA_VERSION,
    /** Role of this PNG scene (`golden`, `candidate`, or `failure`). */
    val sceneType: SceneType,
    val name: String? = null,
    val description: String? = null,
    val createdAt: String? = null,
    val generator: Generator? = null,
    val testCase: TestCase? = null,
    val environment: Environment? = null,
    val goldens: List<ImageEntry>? = null,
    val candidates: List<ImageEntry>? = null,
    val passes: List<ImageEntry>? = null,
    val failures: List<FailureEntry>? = null,
    val extensions: Map<String, JsonValue>? = null,
) {
    /**
     * Computes the effective [Environment] for [entry] by shallow-merging
     * `entry.environment` on top of the root [environment].
     */
    fun effectiveEnvironmentFor(entry: ImageEntry): Environment? {
        val rootEnv = environment ?: return entry.environment
        return rootEnv.merge(entry.environment)
    }

    /** Serializes this document to a [JsonObject], omitting `null` fields. */
    fun toJson(): JsonObject = JsonObject(
        buildMap {
            schema?.let { put("\$schema", JsonString(it)) }
            put("schemaVersion", JsonString(schemaVersion))
            put("sceneType", JsonString(sceneType.value))
            name?.let { put("name", JsonString(it)) }
            description?.let { put("description", JsonString(it)) }
            createdAt?.let { put("createdAt", JsonString(it)) }
            generator?.let { put("generator", it.toJson()) }
            testCase?.let { put("testCase", it.toJson()) }
            environment?.let { put("environment", it.toJson()) }
            goldens?.let { list -> put("goldens", JsonArray(list.map { it.toJson() })) }
            candidates?.let { list -> put("candidates", JsonArray(list.map { it.toJson() })) }
            passes?.let { list -> put("passes", JsonArray(list.map { it.toJson() })) }
            failures?.let { list -> put("failures", JsonArray(list.map { it.toJson() })) }
            extensions?.let { put("extensions", JsonObject(it)) }
        },
    )

    /** Serializes this document to compact RFC 8259 JSON text. */
    fun toJsonString(): String = toJson().toJsonString()

    companion object {
        /**
         * Parses and validates an [OpenGoldenDocument] from a decoded [JsonObject].
         *
         * Throws [UnsupportedVersionException] for valid SemVer versions outside
         * `0.1.x`, and [ValidationException] for schema or semantic violations.
         */
        @JvmStatic
        @JvmOverloads
        fun fromJson(
            json: JsonObject,
            canvasSize: PixelSize? = null,
        ): OpenGoldenDocument = parseAndValidateDocument(json, canvasSize = canvasSize)

        /** Parses and validates an [OpenGoldenDocument] from JSON text. */
        @JvmStatic
        @JvmOverloads
        fun fromJsonString(
            jsonText: String,
            canvasSize: PixelSize? = null,
        ): OpenGoldenDocument =
            parseAndValidateDocument(JsonParser.parseObject(jsonText), canvasSize = canvasSize)
    }
}
