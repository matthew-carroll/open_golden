package org.opengolden

import java.time.OffsetDateTime
import java.time.format.DateTimeParseException

private val SEMVER_REGEX =
    Regex("""^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$""")
private val V01_REGEX = Regex("""^0\.1\.(0|[1-9][0-9]*)$""")
private val RFC3339_REGEX = Regex(
    """^\d{4}-\d{2}-\d{2}[Tt ]\d{2}:\d{2}:\d{2}(\.\d+)?([Zz]|[+-]\d{2}:\d{2})$""",
)

/** Validates [schemaVersion] against 3-part SemVer and the `0.1.x` support line. */
internal fun validateSchemaVersion(schemaVersion: String) {
    if (!SEMVER_REGEX.matches(schemaVersion)) {
        throw ValidationException(
            "Invalid schemaVersion \"$schemaVersion\": expected 3-part SemVer (e.g. \"0.1.0\").",
        )
    }
    if (!V01_REGEX.matches(schemaVersion)) {
        throw UnsupportedVersionException(
            schemaVersion,
            "Unsupported schemaVersion \"$schemaVersion\": this reader supports 0.1.x.",
        )
    }
}

/**
 * Parses and validates a raw [JsonObject] into an [OpenGoldenDocument].
 *
 * Unrecognized properties are tolerated per OpenGolden forward-compatibility rules.
 */
internal fun parseAndValidateDocument(
    json: JsonObject,
    canvasSize: PixelSize? = null,
): OpenGoldenDocument {
    val rawVersion = (json["schemaVersion"] as? JsonString)?.value
        ?: throw ValidationException(
            "Missing or non-string required property \"schemaVersion\".",
        )
    validateSchemaVersion(rawVersion)

    val rawSceneType = (json["sceneType"] as? JsonString)?.value
        ?: throw ValidationException(
            "Missing or non-string required property \"sceneType\".",
        )
    val sceneType = SceneType.fromValue(rawSceneType)

    val schema = optionalNonEmptyString(json, "\$schema", "\$schema")
    val name = optionalNonEmptyString(json, "name", "name")
    val description = optionalString(json, "description", "description")
    val createdAt = optionalRfc3339(json, "createdAt", "createdAt")

    val generator = optionalObject(json, "generator", "generator", ::parseGenerator)
    val testCase = optionalObject(json, "testCase", "testCase", ::parseTestCase)
    val environment = optionalObject(json, "environment", "environment", ::parseEnvironment)
    val extensions = optionalExtensions(json, "extensions", "extensions")

    val goldens = optionalImageEntryList(json, "goldens", "goldens")
    val candidates = optionalImageEntryList(json, "candidates", "candidates")
    val passes = optionalImageEntryList(json, "passes", "passes")
    val failures = optionalFailureEntryList(json, "failures", "failures")

    val document = OpenGoldenDocument(
        schema = schema,
        schemaVersion = rawVersion,
        sceneType = sceneType,
        name = name,
        description = description,
        createdAt = createdAt,
        generator = generator,
        testCase = testCase,
        environment = environment,
        goldens = goldens,
        candidates = candidates,
        passes = passes,
        failures = failures,
        extensions = extensions,
    )

    validateDocument(document, canvasSize = canvasSize)
    return document
}

/**
 * Validates a typed [OpenGoldenDocument] against v0.1 schema, semantic, and
 * optional PNG [canvasSize] rules.
 */
internal fun validateDocument(
    document: OpenGoldenDocument,
    canvasSize: PixelSize? = null,
) {
    validateSchemaVersion(document.schemaVersion)

    if (document.schema != null && document.schema.isEmpty()) {
        throw ValidationException("\$schema must be a non-empty URI string.")
    }
    if (document.name != null && document.name.isEmpty()) {
        throw ValidationException("name must be a non-empty string.")
    }
    document.createdAt?.let { validateRfc3339(it, "createdAt") }
    document.generator?.let { validateGenerator(it, "generator") }
    document.testCase?.let { validateTestCase(it, "testCase") }
    document.environment?.let { validateEnvironment(it, "environment") }
    document.extensions?.let { validateExtensions(it, "extensions") }

    when (document.sceneType) {
        SceneType.GOLDEN -> {
            if (document.candidates != null ||
                document.passes != null ||
                document.failures != null
            ) {
                throw ValidationException(
                    "sceneType \"golden\" must not contain candidates, passes, or failures.",
                )
            }
            validateSceneImageList(
                entries = document.goldens,
                label = "goldens",
                canvasSize = canvasSize,
            )
        }
        SceneType.CANDIDATE -> {
            if (document.goldens != null ||
                document.passes != null ||
                document.failures != null
            ) {
                throw ValidationException(
                    "sceneType \"candidate\" must not contain goldens, passes, or failures.",
                )
            }
            validateSceneImageList(
                entries = document.candidates,
                label = "candidates",
                canvasSize = canvasSize,
            )
        }
        SceneType.FAILURE -> {
            if (document.goldens != null || document.candidates != null) {
                throw ValidationException(
                    "sceneType \"failure\" must not contain goldens or candidates.",
                )
            }
            val seenIds = HashSet<String>()
            document.passes?.forEachIndexed { i, entry ->
                validateImageEntry(
                    entry = entry,
                    label = "passes[$i]",
                    requireId = true,
                    requireBounds = false,
                    canvasSize = canvasSize,
                )
                val entryId = entry.id
                    ?: throw ValidationException("passes[$i].id is required and must be non-empty.")
                if (!seenIds.add(entryId)) {
                    throw ValidationException(
                        "Duplicate entry id \"$entryId\" in passes/failures.",
                    )
                }
            }
            document.failures?.forEachIndexed { i, failure ->
                validateFailureEntry(
                    failure = failure,
                    label = "failures[$i]",
                    canvasSize = canvasSize,
                )
                if (!seenIds.add(failure.id)) {
                    throw ValidationException(
                        "Duplicate entry id \"${failure.id}\" across passes and failures.",
                    )
                }
            }
        }
    }
}

private fun validateSceneImageList(
    entries: List<ImageEntry>?,
    label: String,
    canvasSize: PixelSize?,
) {
    if (entries == null) return
    val seenIds = HashSet<String>()
    val requireBounds = entries.size >= 2
    entries.forEachIndexed { i, entry ->
        validateImageEntry(
            entry = entry,
            label = "$label[$i]",
            requireId = true,
            requireBounds = requireBounds,
            canvasSize = canvasSize,
        )
        val entryId = entry.id
            ?: throw ValidationException("$label[$i].id is required and must be non-empty.")
        if (!seenIds.add(entryId)) {
            throw ValidationException("Duplicate entry id \"$entryId\" in $label.")
        }
    }
}

private fun validateImageEntry(
    entry: ImageEntry,
    label: String,
    requireId: Boolean,
    requireBounds: Boolean,
    canvasSize: PixelSize?,
) {
    if (requireId) {
        if (entry.id.isNullOrEmpty()) {
            throw ValidationException("$label.id is required and must be non-empty.")
        }
    } else if (entry.id != null && entry.id.isEmpty()) {
        throw ValidationException("$label.id must be a non-empty string.")
    }
    if (entry.name != null && entry.name.isEmpty()) {
        throw ValidationException("$label.name must be a non-empty string.")
    }
    if (requireBounds && entry.bounds == null) {
        throw ValidationException(
            "$label.bounds is required when 2 or more entries are present.",
        )
    }
    entry.bounds?.let { validatePixelRect(it, "$label.bounds", canvasSize = canvasSize) }
    entry.environment?.let { validateEnvironment(it, "$label.environment") }
    entry.extensions?.let { validateExtensions(it, "$label.extensions") }
}

private fun validateFailureEntry(
    failure: FailureEntry,
    label: String,
    canvasSize: PixelSize?,
) {
    if (failure.id.isEmpty()) {
        throw ValidationException("$label.id must be a non-empty string.")
    }
    if (failure.name != null && failure.name.isEmpty()) {
        throw ValidationException("$label.name must be a non-empty string.")
    }
    if (failure.diffPixels != null && failure.diffPixels < 0L) {
        throw ValidationException("$label.diffPixels must be >= 0.")
    }
    if (failure.totalPixels != null && failure.totalPixels < 1L) {
        throw ValidationException("$label.totalPixels must be >= 1.")
    }
    if (failure.diffPixels != null &&
        failure.totalPixels != null &&
        failure.diffPixels > failure.totalPixels
    ) {
        throw ValidationException(
            "$label.diffPixels (${failure.diffPixels}) must be <= totalPixels (${failure.totalPixels}).",
        )
    }
    failure.diffRatio?.let { validateUnitInterval(it, "$label.diffRatio") }
    failure.tolerance?.let { validateUnitInterval(it, "$label.tolerance") }
    failure.expectedSize?.let { validatePixelSize(it, "$label.expectedSize") }
    failure.actualSize?.let { validatePixelSize(it, "$label.actualSize") }
    failure.golden?.let {
        validateImageEntry(
            entry = it,
            label = "$label.golden",
            requireId = false,
            requireBounds = false,
            canvasSize = canvasSize,
        )
    }
    failure.candidate?.let {
        validateImageEntry(
            entry = it,
            label = "$label.candidate",
            requireId = false,
            requireBounds = false,
            canvasSize = canvasSize,
        )
    }
    failure.diffAbsolute?.let {
        validateImageEntry(
            entry = it,
            label = "$label.diffAbsolute",
            requireId = false,
            requireBounds = false,
            canvasSize = canvasSize,
        )
    }
    failure.diffRelative?.let {
        validateImageEntry(
            entry = it,
            label = "$label.diffRelative",
            requireId = false,
            requireBounds = false,
            canvasSize = canvasSize,
        )
    }
    failure.extensions?.let { validateExtensions(it, "$label.extensions") }
}

private fun validatePixelRect(
    rect: PixelRect,
    label: String,
    canvasSize: PixelSize?,
) {
    if (rect.x < 0 || rect.y < 0 || rect.width < 1 || rect.height < 1) {
        throw ValidationException(
            "$label has invalid dimensions: $rect (require x >= 0, y >= 0, width >= 1, height >= 1).",
        )
    }
    if (canvasSize != null) {
        if (rect.x.toLong() + rect.width.toLong() > canvasSize.width.toLong() ||
            rect.y.toLong() + rect.height.toLong() > canvasSize.height.toLong()
        ) {
            throw ValidationException(
                "$label ($rect) exceeds PNG canvas (${canvasSize.width}x${canvasSize.height}).",
            )
        }
    }
}

private fun validatePixelSize(size: PixelSize, label: String) {
    if (size.width < 1 || size.height < 1) {
        throw ValidationException(
            "$label has invalid dimensions: $size (require width >= 1, height >= 1).",
        )
    }
}

private fun validateGenerator(generator: Generator, label: String) {
    validateOptionalNonEmpty(generator.name, "$label.name")
    validateOptionalNonEmpty(generator.version, "$label.version")
    validateOptionalNonEmpty(generator.framework, "$label.framework")
    validateOptionalNonEmpty(generator.frameworkVersion, "$label.frameworkVersion")
}

private fun validateTestCase(testCase: TestCase, label: String) {
    validateOptionalNonEmpty(testCase.file, "$label.file")
    validateOptionalNonEmpty(testCase.suite, "$label.suite")
    validateOptionalNonEmpty(testCase.name, "$label.name")
}

private fun validateEnvironment(environment: Environment, label: String) {
    validateOptionalNonEmpty(environment.hostOs, "$label.hostOs")
    validateOptionalNonEmpty(environment.simulatedPlatform, "$label.simulatedPlatform")
    validateOptionalNonEmpty(environment.device, "$label.device")
    validateOptionalNonEmpty(environment.colorScheme, "$label.colorScheme")
    validateOptionalNonEmpty(environment.locale, "$label.locale")
    environment.devicePixelRatio?.let { validatePositiveFinite(it, "$label.devicePixelRatio") }
    environment.textScaleFactor?.let { validatePositiveFinite(it, "$label.textScaleFactor") }
}

private fun validateExtensions(extensions: Map<String, JsonValue>, label: String) {
    for (key in extensions.keys) {
        if (key.isEmpty()) {
            throw ValidationException("$label keys must be non-empty strings.")
        }
    }
}

private fun validateOptionalNonEmpty(value: String?, label: String) {
    if (value != null && value.isEmpty()) {
        throw ValidationException("$label must be a non-empty string.")
    }
}

private fun validatePositiveFinite(value: Double, label: String) {
    if (!value.isFinite() || value <= 0.0) {
        throw ValidationException("$label must be a finite number > 0.")
    }
}

private fun validateUnitInterval(value: Double, label: String) {
    if (!value.isFinite() || value < 0.0 || value > 1.0) {
        throw ValidationException("$label must be a finite number in [0.0, 1.0].")
    }
}

private fun validateRfc3339(value: String, label: String) {
    if (!RFC3339_REGEX.matches(value)) {
        throw ValidationException(
            "$label must be a valid RFC 3339 / ISO 8601 date-time string.",
        )
    }
    val normalized = normalizeRfc3339ForJavaTime(value)
    try {
        OffsetDateTime.parse(normalized)
    } catch (e: DateTimeParseException) {
        throw ValidationException(
            "$label must be a valid RFC 3339 / ISO 8601 date-time string: ${e.message}",
            e,
        )
    }
}

private fun normalizeRfc3339ForJavaTime(value: String): String {
    val chars = value.toCharArray()
    // Normalize date/time separator ('t' or ' ') to 'T' for OffsetDateTime.parse.
    chars[10] = 'T'
    // Normalize trailing lowercase 'z' to 'Z'.
    if (chars[chars.lastIndex] == 'z') {
        chars[chars.lastIndex] = 'Z'
    }
    val normalized = String(chars)
    // Java's OffsetDateTime supports up to 9 fractional second digits (nanoseconds).
    val dotIdx = normalized.indexOf('.')
    if (dotIdx == -1) return normalized
    var tzIdx = dotIdx + 1
    while (tzIdx < normalized.length && normalized[tzIdx] in '0'..'9') {
        tzIdx++
    }
    val fracDigits = tzIdx - (dotIdx + 1)
    return if (fracDigits <= 9) {
        normalized
    } else {
        normalized.substring(0, dotIdx + 10) + normalized.substring(tzIdx)
    }
}

// ---------------------------------------------------------------------------
// Strict JSON parsers (preserve integer vs float checks and tolerate unknown keys)
// ---------------------------------------------------------------------------

internal fun parsePixelRect(json: JsonObject, label: String): PixelRect {
    val x = requiredStrictInt(json, "x", "$label.x")
    val y = requiredStrictInt(json, "y", "$label.y")
    val width = requiredStrictInt(json, "width", "$label.width")
    val height = requiredStrictInt(json, "height", "$label.height")
    val rect = PixelRect(x = x, y = y, width = width, height = height)
    validatePixelRect(rect, label, canvasSize = null)
    return rect
}

internal fun parsePixelSize(json: JsonObject, label: String): PixelSize {
    val width = requiredStrictInt(json, "width", "$label.width")
    val height = requiredStrictInt(json, "height", "$label.height")
    val size = PixelSize(width = width, height = height)
    validatePixelSize(size, label)
    return size
}

internal fun parseGenerator(json: JsonObject, label: String): Generator {
    val generator = Generator(
        name = optionalNonEmptyString(json, "name", "$label.name"),
        version = optionalNonEmptyString(json, "version", "$label.version"),
        framework = optionalNonEmptyString(json, "framework", "$label.framework"),
        frameworkVersion = optionalNonEmptyString(
            json,
            "frameworkVersion",
            "$label.frameworkVersion",
        ),
    )
    validateGenerator(generator, label)
    return generator
}

internal fun parseTestCase(json: JsonObject, label: String): TestCase {
    val testCase = TestCase(
        file = optionalNonEmptyString(json, "file", "$label.file"),
        suite = optionalNonEmptyString(json, "suite", "$label.suite"),
        name = optionalNonEmptyString(json, "name", "$label.name"),
    )
    validateTestCase(testCase, label)
    return testCase
}

internal fun parseEnvironment(json: JsonObject, label: String): Environment {
    val rawTextDir = optionalNonEmptyString(json, "textDirection", "$label.textDirection")
    val env = Environment(
        hostOs = optionalNonEmptyString(json, "hostOs", "$label.hostOs"),
        simulatedPlatform = optionalNonEmptyString(
            json,
            "simulatedPlatform",
            "$label.simulatedPlatform",
        ),
        device = optionalNonEmptyString(json, "device", "$label.device"),
        devicePixelRatio = optionalFiniteDouble(
            json,
            "devicePixelRatio",
            "$label.devicePixelRatio",
        ),
        colorScheme = optionalNonEmptyString(json, "colorScheme", "$label.colorScheme"),
        locale = optionalNonEmptyString(json, "locale", "$label.locale"),
        textDirection = rawTextDir?.let { TextDirection.fromValue(it) },
        textScaleFactor = optionalFiniteDouble(
            json,
            "textScaleFactor",
            "$label.textScaleFactor",
        ),
    )
    validateEnvironment(env, label)
    return env
}

internal fun parseImageEntry(
    json: JsonObject,
    label: String,
    requireId: Boolean,
): ImageEntry {
    val id = if (requireId) {
        requiredNonEmptyString(json, "id", "$label.id")
    } else {
        optionalNonEmptyString(json, "id", "$label.id")
    }
    return ImageEntry(
        id = id,
        name = optionalNonEmptyString(json, "name", "$label.name"),
        description = optionalString(json, "description", "$label.description"),
        bounds = optionalObject(json, "bounds", "$label.bounds", ::parsePixelRect),
        environment = optionalObject(json, "environment", "$label.environment", ::parseEnvironment),
        extensions = optionalExtensions(json, "extensions", "$label.extensions"),
    )
}

internal fun parseFailureEntry(json: JsonObject, label: String): FailureEntry {
    val id = requiredNonEmptyString(json, "id", "$label.id")
    val rawReason = optionalNonEmptyString(json, "reason", "$label.reason")
    return FailureEntry(
        id = id,
        name = optionalNonEmptyString(json, "name", "$label.name"),
        description = optionalString(json, "description", "$label.description"),
        reason = rawReason?.let { FailureReason.fromValue(it) },
        diffPixels = optionalStrictLong(json, "diffPixels", "$label.diffPixels"),
        totalPixels = optionalStrictLong(json, "totalPixels", "$label.totalPixels"),
        diffRatio = optionalFiniteDouble(json, "diffRatio", "$label.diffRatio"),
        tolerance = optionalFiniteDouble(json, "tolerance", "$label.tolerance"),
        expectedSize = optionalObject(json, "expectedSize", "$label.expectedSize", ::parsePixelSize),
        actualSize = optionalObject(json, "actualSize", "$label.actualSize", ::parsePixelSize),
        message = optionalString(json, "message", "$label.message"),
        golden = optionalObject(json, "golden", "$label.golden") { obj, l ->
            parseImageEntry(obj, l, requireId = false)
        },
        candidate = optionalObject(json, "candidate", "$label.candidate") { obj, l ->
            parseImageEntry(obj, l, requireId = false)
        },
        diffAbsolute = optionalObject(json, "diffAbsolute", "$label.diffAbsolute") { obj, l ->
            parseImageEntry(obj, l, requireId = false)
        },
        diffRelative = optionalObject(json, "diffRelative", "$label.diffRelative") { obj, l ->
            parseImageEntry(obj, l, requireId = false)
        },
        extensions = optionalExtensions(json, "extensions", "$label.extensions"),
    )
}

private fun requiredNonEmptyString(
    json: JsonObject,
    key: String,
    label: String,
): String {
    if (!json.containsKey(key)) {
        throw ValidationException("Missing required property \"$label\".")
    }
    val value = json[key]
    if (value !is JsonString || value.value.isEmpty()) {
        throw ValidationException("$label must be a non-empty string.")
    }
    return value.value
}

private fun optionalNonEmptyString(
    json: JsonObject,
    key: String,
    label: String,
): String? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonString || value.value.isEmpty()) {
        throw ValidationException("$label must be a non-empty string.")
    }
    return value.value
}

private fun optionalString(
    json: JsonObject,
    key: String,
    label: String,
): String? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonString) {
        throw ValidationException("$label must be a string.")
    }
    return value.value
}

private fun optionalRfc3339(
    json: JsonObject,
    key: String,
    label: String,
): String? {
    val value = optionalNonEmptyString(json, key, label)
    if (value != null) {
        validateRfc3339(value, label)
    }
    return value
}

private fun requiredStrictInt(
    json: JsonObject,
    key: String,
    label: String,
): Int {
    if (!json.containsKey(key)) {
        throw ValidationException("Missing required integer property \"$label\".")
    }
    val value = json[key]
    if (value !is JsonLong) {
        throw ValidationException("$label must be an integer.")
    }
    if (value.value < Int.MIN_VALUE || value.value > Int.MAX_VALUE) {
        throw ValidationException("$label value ${value.value} is out of 32-bit integer range.")
    }
    return value.value.toInt()
}

private fun optionalStrictLong(
    json: JsonObject,
    key: String,
    label: String,
): Long? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonLong) {
        throw ValidationException("$label must be an integer.")
    }
    return value.value
}

private fun optionalFiniteDouble(
    json: JsonObject,
    key: String,
    label: String,
): Double? {
    if (!json.containsKey(key)) return null
    return when (val value = json[key]) {
        is JsonLong -> value.value.toDouble()
        is JsonDouble -> {
            if (!value.value.isFinite()) {
                throw ValidationException("$label must be a finite number.")
            }
            value.value
        }
        else -> throw ValidationException("$label must be a finite number.")
    }
}

private fun <T> optionalObject(
    json: JsonObject,
    key: String,
    label: String,
    parser: (JsonObject, String) -> T,
): T? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonObject) {
        throw ValidationException("$label must be a JSON object.")
    }
    return parser(value, label)
}

private fun optionalExtensions(
    json: JsonObject,
    key: String,
    label: String,
): Map<String, JsonValue>? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonObject) {
        throw ValidationException("$label must be a JSON object.")
    }
    validateExtensions(value.fields, label)
    return value.fields
}

private fun optionalImageEntryList(
    json: JsonObject,
    key: String,
    label: String,
): List<ImageEntry>? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonArray) {
        throw ValidationException("$label must be a JSON array.")
    }
    return value.elements.mapIndexed { i, item ->
        if (item !is JsonObject) {
            throw ValidationException("$label[$i] must be a JSON object.")
        }
        parseImageEntry(item, "$label[$i]", requireId = true)
    }
}

private fun optionalFailureEntryList(
    json: JsonObject,
    key: String,
    label: String,
): List<FailureEntry>? {
    if (!json.containsKey(key)) return null
    val value = json[key]
    if (value !is JsonArray) {
        throw ValidationException("$label must be a JSON array.")
    }
    return value.elements.mapIndexed { i, item ->
        if (item !is JsonObject) {
            throw ValidationException("$label[$i] must be a JSON object.")
        }
        parseFailureEntry(item, "$label[$i]")
    }
}
