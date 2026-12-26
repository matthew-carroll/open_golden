//! Schema, SemVer, RFC 3339, semantic, and PNG canvas-bounds validation for
//! OpenGolden v0.1 documents.

use std::collections::{BTreeMap, HashSet};

use crate::error::OpenGoldenError;
use crate::json::JsonValue;
use crate::model::{
    Environment, Extensions, FailureEntry, FailureReason, Generator, ImageEntry,
    OpenGoldenDocument, PixelRect, PixelSize, SceneType, TestCase, TextDirection,
};

fn is_semver_part(part: &str) -> bool {
    if part.is_empty() {
        return false;
    }
    if part.len() > 1 && part.starts_with('0') {
        return false;
    }
    part.bytes().all(|b| b.is_ascii_digit())
}

/// Validates `schema_version` against 3-part SemVer and the `0.1.x` compatibility line.
pub(crate) fn validate_schema_version(schema_version: &str) -> Result<(), OpenGoldenError> {
    let mut parts = schema_version.split('.');
    let Some(major) = parts.next() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Invalid schemaVersion \"{schema_version}\": expected 3-part SemVer (e.g. \"0.1.0\")."
        )));
    };
    let Some(minor) = parts.next() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Invalid schemaVersion \"{schema_version}\": expected 3-part SemVer (e.g. \"0.1.0\")."
        )));
    };
    let Some(patch) = parts.next() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Invalid schemaVersion \"{schema_version}\": expected 3-part SemVer (e.g. \"0.1.0\")."
        )));
    };
    if parts.next().is_some()
        || !is_semver_part(major)
        || !is_semver_part(minor)
        || !is_semver_part(patch)
    {
        return Err(OpenGoldenError::ValidationError(format!(
            "Invalid schemaVersion \"{schema_version}\": expected 3-part SemVer (e.g. \"0.1.0\")."
        )));
    }

    if major != "0" || minor != "1" {
        return Err(OpenGoldenError::UnsupportedVersion {
            schema_version: schema_version.to_string(),
            message: format!(
                "Unsupported schemaVersion \"{schema_version}\": this reader supports 0.1.x."
            ),
        });
    }

    Ok(())
}

fn parse_ascii_digits(bytes: &[u8]) -> Option<u32> {
    if bytes.is_empty() {
        return None;
    }
    let mut val: u32 = 0;
    for &b in bytes {
        if !b.is_ascii_digit() {
            return None;
        }
        val = val * 10 + u32::from(b - b'0');
    }
    Some(val)
}

fn days_in_month(year: u32, month: u32) -> u32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            let is_leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
            if is_leap {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

fn is_valid_rfc3339(value: &str) -> bool {
    let b = value.as_bytes();
    // Minimum length: "YYYY-MM-DDTHH:MM:SSZ" = 20 bytes.
    if b.len() < 20 {
        return false;
    }
    if b[4] != b'-'
        || b[7] != b'-'
        || !matches!(b[10], b'T' | b't' | b' ')
        || b[13] != b':'
        || b[16] != b':'
    {
        return false;
    }

    let Some(year) = parse_ascii_digits(&b[0..4]) else {
        return false;
    };
    let Some(month) = parse_ascii_digits(&b[5..7]) else {
        return false;
    };
    let Some(day) = parse_ascii_digits(&b[8..10]) else {
        return false;
    };
    let Some(hour) = parse_ascii_digits(&b[11..13]) else {
        return false;
    };
    let Some(minute) = parse_ascii_digits(&b[14..16]) else {
        return false;
    };
    let Some(second) = parse_ascii_digits(&b[17..19]) else {
        return false;
    };

    if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
        return false;
    }
    if hour > 23 || minute > 59 || second > 60 {
        return false;
    }

    let mut pos = 19;
    if pos < b.len() && b[pos] == b'.' {
        pos += 1;
        let frac_start = pos;
        while pos < b.len() && b[pos].is_ascii_digit() {
            pos += 1;
        }
        if pos == frac_start {
            return false;
        }
    }

    if pos >= b.len() {
        return false;
    }
    match b[pos] {
        b'Z' | b'z' => pos + 1 == b.len(),
        b'+' | b'-' => {
            if pos + 6 != b.len() || b[pos + 3] != b':' {
                return false;
            }
            let Some(tz_h) = parse_ascii_digits(&b[pos + 1..pos + 3]) else {
                return false;
            };
            let Some(tz_m) = parse_ascii_digits(&b[pos + 4..pos + 6]) else {
                return false;
            };
            tz_h <= 23 && tz_m <= 59
        }
        _ => false,
    }
}

fn validate_rfc3339(value: &str, label: &str) -> Result<(), OpenGoldenError> {
    if !is_valid_rfc3339(value) {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a valid RFC 3339 / ISO 8601 date-time string."
        )));
    }
    Ok(())
}

/// Parses and validates a raw JSON object into an [`OpenGoldenDocument`].
///
/// Unrecognized properties are tolerated per OpenGolden forward-compatibility rules.
pub(crate) fn parse_and_validate_document(
    json: &BTreeMap<String, JsonValue>,
    canvas_size: Option<PixelSize>,
) -> Result<OpenGoldenDocument, OpenGoldenError> {
    let raw_version = match json.get("schemaVersion") {
        Some(JsonValue::String(s)) => s.clone(),
        _ => {
            return Err(OpenGoldenError::ValidationError(
                "Missing or non-string required property \"schemaVersion\".".to_string(),
            ));
        }
    };
    validate_schema_version(&raw_version)?;

    let raw_scene_type = match json.get("sceneType") {
        Some(JsonValue::String(s)) => s.as_str(),
        _ => {
            return Err(OpenGoldenError::ValidationError(
                "Missing or non-string required property \"sceneType\".".to_string(),
            ));
        }
    };
    let scene_type = SceneType::from_str_value(raw_scene_type)?;

    let schema = optional_non_empty_string(json, "$schema", "$schema")?;
    let name = optional_non_empty_string(json, "name", "name")?;
    let description = optional_string(json, "description", "description")?;
    let created_at = optional_rfc3339(json, "createdAt", "createdAt")?;

    let generator = optional_object(json, "generator", "generator", parse_generator)?;
    let test_case = optional_object(json, "testCase", "testCase", parse_test_case)?;
    let environment = optional_object(json, "environment", "environment", parse_environment)?;
    let extensions = optional_extensions(json, "extensions", "extensions")?;

    let goldens = optional_image_entry_list(json, "goldens", "goldens")?;
    let candidates = optional_image_entry_list(json, "candidates", "candidates")?;
    let passes = optional_image_entry_list(json, "passes", "passes")?;
    let failures = optional_failure_entry_list(json, "failures", "failures")?;

    let document = OpenGoldenDocument {
        schema,
        schema_version: raw_version,
        scene_type,
        name,
        description,
        created_at,
        generator,
        test_case,
        environment,
        goldens,
        candidates,
        passes,
        failures,
        extensions,
    };

    validate_document(&document, canvas_size)?;
    Ok(document)
}

/// Validates a typed [`OpenGoldenDocument`] against v0.1 schema, semantic, and
/// optional PNG `canvas_size` rules.
pub(crate) fn validate_document(
    document: &OpenGoldenDocument,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    validate_schema_version(&document.schema_version)?;

    if let Some(ref s) = document.schema {
        if s.is_empty() {
            return Err(OpenGoldenError::ValidationError(
                "$schema must be a non-empty URI string.".to_string(),
            ));
        }
    }
    if let Some(ref s) = document.name {
        if s.is_empty() {
            return Err(OpenGoldenError::ValidationError(
                "name must be a non-empty string.".to_string(),
            ));
        }
    }
    if let Some(ref ts) = document.created_at {
        validate_rfc3339(ts, "createdAt")?;
    }
    if let Some(ref g) = document.generator {
        validate_generator(g, "generator")?;
    }
    if let Some(ref tc) = document.test_case {
        validate_test_case(tc, "testCase")?;
    }
    if let Some(ref env) = document.environment {
        validate_environment(env, "environment")?;
    }
    if let Some(ref ext) = document.extensions {
        validate_extensions(ext, "extensions")?;
    }

    match document.scene_type {
        SceneType::Golden => {
            if document.candidates.is_some()
                || document.passes.is_some()
                || document.failures.is_some()
            {
                return Err(OpenGoldenError::ValidationError(
                    "sceneType \"golden\" must not contain candidates, passes, or failures."
                        .to_string(),
                ));
            }
            if let Some(ref entries) = document.goldens {
                validate_scene_image_list(entries, "goldens", canvas_size)?;
            }
        }
        SceneType::Candidate => {
            if document.goldens.is_some()
                || document.passes.is_some()
                || document.failures.is_some()
            {
                return Err(OpenGoldenError::ValidationError(
                    "sceneType \"candidate\" must not contain goldens, passes, or failures."
                        .to_string(),
                ));
            }
            if let Some(ref entries) = document.candidates {
                validate_scene_image_list(entries, "candidates", canvas_size)?;
            }
        }
        SceneType::Failure => {
            if document.goldens.is_some() || document.candidates.is_some() {
                return Err(OpenGoldenError::ValidationError(
                    "sceneType \"failure\" must not contain goldens or candidates.".to_string(),
                ));
            }
            let mut seen_ids = HashSet::new();
            if let Some(ref passes) = document.passes {
                for (i, entry) in passes.iter().enumerate() {
                    let label = format!("passes[{i}]");
                    validate_image_entry(entry, &label, true, false, canvas_size)?;
                    let id = entry.id.as_deref().expect("validated required id");
                    if !seen_ids.insert(id) {
                        return Err(OpenGoldenError::ValidationError(format!(
                            "Duplicate entry id \"{id}\" in passes/failures."
                        )));
                    }
                }
            }
            if let Some(ref failures) = document.failures {
                for (i, failure) in failures.iter().enumerate() {
                    let label = format!("failures[{i}]");
                    validate_failure_entry(failure, &label, canvas_size)?;
                    if !seen_ids.insert(failure.id.as_str()) {
                        return Err(OpenGoldenError::ValidationError(format!(
                            "Duplicate entry id \"{}\" across passes and failures.",
                            failure.id
                        )));
                    }
                }
            }
        }
    }

    Ok(())
}

fn validate_scene_image_list(
    entries: &[ImageEntry],
    label: &str,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    let mut seen_ids = HashSet::new();
    let require_bounds = entries.len() >= 2;
    for (i, entry) in entries.iter().enumerate() {
        let entry_label = format!("{label}[{i}]");
        validate_image_entry(entry, &entry_label, true, require_bounds, canvas_size)?;
        let id = entry.id.as_deref().expect("validated required id");
        if !seen_ids.insert(id) {
            return Err(OpenGoldenError::ValidationError(format!(
                "Duplicate entry id \"{id}\" in {label}."
            )));
        }
    }
    Ok(())
}

fn validate_image_entry(
    entry: &ImageEntry,
    label: &str,
    require_id: bool,
    require_bounds: bool,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    if require_id {
        match entry.id.as_deref() {
            Some(id) if !id.is_empty() => {}
            _ => {
                return Err(OpenGoldenError::ValidationError(format!(
                    "{label}.id is required and must be non-empty."
                )));
            }
        }
    } else if let Some(ref id) = entry.id {
        if id.is_empty() {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label}.id must be a non-empty string."
            )));
        }
    }

    validate_optional_non_empty(entry.name.as_deref(), &format!("{label}.name"))?;

    if require_bounds && entry.bounds.is_none() {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label}.bounds is required when 2 or more entries are present."
        )));
    }
    if let Some(bounds) = entry.bounds {
        validate_pixel_rect(bounds, &format!("{label}.bounds"), canvas_size)?;
    }
    if let Some(ref env) = entry.environment {
        validate_environment(env, &format!("{label}.environment"))?;
    }
    if let Some(ref ext) = entry.extensions {
        validate_extensions(ext, &format!("{label}.extensions"))?;
    }
    Ok(())
}

fn validate_failure_entry(
    failure: &FailureEntry,
    label: &str,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    if failure.id.is_empty() {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label}.id must be a non-empty string."
        )));
    }
    validate_optional_non_empty(failure.name.as_deref(), &format!("{label}.name"))?;

    if let Some(diff) = failure.diff_pixels {
        if diff < 0 {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label}.diffPixels must be >= 0."
            )));
        }
    }
    if let Some(total) = failure.total_pixels {
        if total < 1 {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label}.totalPixels must be >= 1."
            )));
        }
    }
    if let (Some(diff), Some(total)) = (failure.diff_pixels, failure.total_pixels) {
        if diff > total {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label}.diffPixels ({diff}) must be <= totalPixels ({total})."
            )));
        }
    }
    if let Some(ratio) = failure.diff_ratio {
        validate_unit_interval(ratio, &format!("{label}.diffRatio"))?;
    }
    if let Some(tol) = failure.tolerance {
        validate_unit_interval(tol, &format!("{label}.tolerance"))?;
    }
    if let Some(size) = failure.expected_size {
        validate_pixel_size(size, &format!("{label}.expectedSize"))?;
    }
    if let Some(size) = failure.actual_size {
        validate_pixel_size(size, &format!("{label}.actualSize"))?;
    }
    if let Some(ref img) = failure.golden {
        validate_image_entry(img, &format!("{label}.golden"), false, false, canvas_size)?;
    }
    if let Some(ref img) = failure.candidate {
        validate_image_entry(
            img,
            &format!("{label}.candidate"),
            false,
            false,
            canvas_size,
        )?;
    }
    if let Some(ref img) = failure.diff_absolute {
        validate_image_entry(
            img,
            &format!("{label}.diffAbsolute"),
            false,
            false,
            canvas_size,
        )?;
    }
    if let Some(ref img) = failure.diff_relative {
        validate_image_entry(
            img,
            &format!("{label}.diffRelative"),
            false,
            false,
            canvas_size,
        )?;
    }
    if let Some(ref ext) = failure.extensions {
        validate_extensions(ext, &format!("{label}.extensions"))?;
    }
    Ok(())
}

fn validate_pixel_rect(
    rect: PixelRect,
    label: &str,
    canvas_size: Option<PixelSize>,
) -> Result<(), OpenGoldenError> {
    if rect.x < 0 || rect.y < 0 || rect.width < 1 || rect.height < 1 {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} has invalid dimensions: {rect:?} (require x >= 0, y >= 0, width >= 1, height >= 1)."
        )));
    }
    if let Some(canvas) = canvas_size {
        let right = i128::from(rect.x) + i128::from(rect.width);
        let bottom = i128::from(rect.y) + i128::from(rect.height);
        if right > i128::from(canvas.width) || bottom > i128::from(canvas.height) {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label} ({rect:?}) exceeds PNG canvas ({}x{}).",
                canvas.width, canvas.height
            )));
        }
    }
    Ok(())
}

fn validate_pixel_size(size: PixelSize, label: &str) -> Result<(), OpenGoldenError> {
    if size.width < 1 || size.height < 1 {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} has invalid dimensions: {size:?} (require width >= 1, height >= 1)."
        )));
    }
    Ok(())
}

fn validate_generator(generator: &Generator, label: &str) -> Result<(), OpenGoldenError> {
    validate_optional_non_empty(generator.name.as_deref(), &format!("{label}.name"))?;
    validate_optional_non_empty(generator.version.as_deref(), &format!("{label}.version"))?;
    validate_optional_non_empty(
        generator.framework.as_deref(),
        &format!("{label}.framework"),
    )?;
    validate_optional_non_empty(
        generator.framework_version.as_deref(),
        &format!("{label}.frameworkVersion"),
    )?;
    Ok(())
}

fn validate_test_case(test_case: &TestCase, label: &str) -> Result<(), OpenGoldenError> {
    validate_optional_non_empty(test_case.file.as_deref(), &format!("{label}.file"))?;
    validate_optional_non_empty(test_case.suite.as_deref(), &format!("{label}.suite"))?;
    validate_optional_non_empty(test_case.name.as_deref(), &format!("{label}.name"))?;
    Ok(())
}

fn validate_environment(environment: &Environment, label: &str) -> Result<(), OpenGoldenError> {
    validate_optional_non_empty(environment.host_os.as_deref(), &format!("{label}.hostOs"))?;
    validate_optional_non_empty(
        environment.simulated_platform.as_deref(),
        &format!("{label}.simulatedPlatform"),
    )?;
    validate_optional_non_empty(environment.device.as_deref(), &format!("{label}.device"))?;
    validate_optional_non_empty(
        environment.color_scheme.as_deref(),
        &format!("{label}.colorScheme"),
    )?;
    validate_optional_non_empty(environment.locale.as_deref(), &format!("{label}.locale"))?;
    if let Some(dpr) = environment.device_pixel_ratio {
        validate_positive_finite(dpr, &format!("{label}.devicePixelRatio"))?;
    }
    if let Some(tsf) = environment.text_scale_factor {
        validate_positive_finite(tsf, &format!("{label}.textScaleFactor"))?;
    }
    Ok(())
}

fn validate_extensions(extensions: &Extensions, label: &str) -> Result<(), OpenGoldenError> {
    for (key, value) in extensions {
        if key.is_empty() {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label} keys must be non-empty strings."
            )));
        }
        validate_finite_json(value, label)?;
    }
    Ok(())
}

fn validate_finite_json(value: &JsonValue, label: &str) -> Result<(), OpenGoldenError> {
    match value {
        JsonValue::Float(f) if !f.is_finite() => Err(OpenGoldenError::ValidationError(format!(
            "{label} contains a non-finite number."
        ))),
        JsonValue::Array(items) => {
            for item in items {
                validate_finite_json(item, label)?;
            }
            Ok(())
        }
        JsonValue::Object(map) => {
            for v in map.values() {
                validate_finite_json(v, label)?;
            }
            Ok(())
        }
        _ => Ok(()),
    }
}

fn validate_optional_non_empty(value: Option<&str>, label: &str) -> Result<(), OpenGoldenError> {
    if let Some(s) = value {
        if s.is_empty() {
            return Err(OpenGoldenError::ValidationError(format!(
                "{label} must be a non-empty string."
            )));
        }
    }
    Ok(())
}

fn validate_positive_finite(value: f64, label: &str) -> Result<(), OpenGoldenError> {
    if !value.is_finite() || value <= 0.0 {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a finite number > 0."
        )));
    }
    Ok(())
}

fn validate_unit_interval(value: f64, label: &str) -> Result<(), OpenGoldenError> {
    if !value.is_finite() || !(0.0..=1.0).contains(&value) {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a finite number in [0.0, 1.0]."
        )));
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Strict JSON parsers (preserve integer vs float checks and tolerate unknown keys)
// ---------------------------------------------------------------------------

pub(crate) fn parse_pixel_rect(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<PixelRect, OpenGoldenError> {
    let rect = PixelRect {
        x: required_strict_int(json, "x", &format!("{label}.x"))?,
        y: required_strict_int(json, "y", &format!("{label}.y"))?,
        width: required_strict_int(json, "width", &format!("{label}.width"))?,
        height: required_strict_int(json, "height", &format!("{label}.height"))?,
    };
    validate_pixel_rect(rect, label, None)?;
    Ok(rect)
}

pub(crate) fn parse_pixel_size(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<PixelSize, OpenGoldenError> {
    let size = PixelSize {
        width: required_strict_int(json, "width", &format!("{label}.width"))?,
        height: required_strict_int(json, "height", &format!("{label}.height"))?,
    };
    validate_pixel_size(size, label)?;
    Ok(size)
}

pub(crate) fn parse_generator(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<Generator, OpenGoldenError> {
    let generator = Generator {
        name: optional_non_empty_string(json, "name", &format!("{label}.name"))?,
        version: optional_non_empty_string(json, "version", &format!("{label}.version"))?,
        framework: optional_non_empty_string(json, "framework", &format!("{label}.framework"))?,
        framework_version: optional_non_empty_string(
            json,
            "frameworkVersion",
            &format!("{label}.frameworkVersion"),
        )?,
    };
    validate_generator(&generator, label)?;
    Ok(generator)
}

pub(crate) fn parse_test_case(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<TestCase, OpenGoldenError> {
    let test_case = TestCase {
        file: optional_non_empty_string(json, "file", &format!("{label}.file"))?,
        suite: optional_non_empty_string(json, "suite", &format!("{label}.suite"))?,
        name: optional_non_empty_string(json, "name", &format!("{label}.name"))?,
    };
    validate_test_case(&test_case, label)?;
    Ok(test_case)
}

pub(crate) fn parse_environment(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<Environment, OpenGoldenError> {
    let raw_text_dir =
        optional_non_empty_string(json, "textDirection", &format!("{label}.textDirection"))?;
    let text_direction = match raw_text_dir {
        Some(ref s) => Some(TextDirection::from_str_value(s)?),
        None => None,
    };
    let env = Environment {
        host_os: optional_non_empty_string(json, "hostOs", &format!("{label}.hostOs"))?,
        simulated_platform: optional_non_empty_string(
            json,
            "simulatedPlatform",
            &format!("{label}.simulatedPlatform"),
        )?,
        device: optional_non_empty_string(json, "device", &format!("{label}.device"))?,
        device_pixel_ratio: optional_finite_f64(
            json,
            "devicePixelRatio",
            &format!("{label}.devicePixelRatio"),
        )?,
        color_scheme: optional_non_empty_string(
            json,
            "colorScheme",
            &format!("{label}.colorScheme"),
        )?,
        locale: optional_non_empty_string(json, "locale", &format!("{label}.locale"))?,
        text_direction,
        text_scale_factor: optional_finite_f64(
            json,
            "textScaleFactor",
            &format!("{label}.textScaleFactor"),
        )?,
    };
    validate_environment(&env, label)?;
    Ok(env)
}

pub(crate) fn parse_image_entry(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
    require_id: bool,
) -> Result<ImageEntry, OpenGoldenError> {
    let id = if require_id {
        Some(required_non_empty_string(
            json,
            "id",
            &format!("{label}.id"),
        )?)
    } else {
        optional_non_empty_string(json, "id", &format!("{label}.id"))?
    };
    Ok(ImageEntry {
        id,
        name: optional_non_empty_string(json, "name", &format!("{label}.name"))?,
        description: optional_string(json, "description", &format!("{label}.description"))?,
        bounds: optional_object(json, "bounds", &format!("{label}.bounds"), parse_pixel_rect)?,
        environment: optional_object(
            json,
            "environment",
            &format!("{label}.environment"),
            parse_environment,
        )?,
        extensions: optional_extensions(json, "extensions", &format!("{label}.extensions"))?,
    })
}

pub(crate) fn parse_failure_entry(
    json: &BTreeMap<String, JsonValue>,
    label: &str,
) -> Result<FailureEntry, OpenGoldenError> {
    let id = required_non_empty_string(json, "id", &format!("{label}.id"))?;
    let raw_reason = optional_non_empty_string(json, "reason", &format!("{label}.reason"))?;
    let reason = match raw_reason {
        Some(ref s) => Some(FailureReason::from_str_value(s)?),
        None => None,
    };
    Ok(FailureEntry {
        id,
        name: optional_non_empty_string(json, "name", &format!("{label}.name"))?,
        description: optional_string(json, "description", &format!("{label}.description"))?,
        reason,
        diff_pixels: optional_strict_int(json, "diffPixels", &format!("{label}.diffPixels"))?,
        total_pixels: optional_strict_int(json, "totalPixels", &format!("{label}.totalPixels"))?,
        diff_ratio: optional_finite_f64(json, "diffRatio", &format!("{label}.diffRatio"))?,
        tolerance: optional_finite_f64(json, "tolerance", &format!("{label}.tolerance"))?,
        expected_size: optional_object(
            json,
            "expectedSize",
            &format!("{label}.expectedSize"),
            parse_pixel_size,
        )?,
        actual_size: optional_object(
            json,
            "actualSize",
            &format!("{label}.actualSize"),
            parse_pixel_size,
        )?,
        message: optional_string(json, "message", &format!("{label}.message"))?,
        golden: optional_object(json, "golden", &format!("{label}.golden"), |map, l| {
            parse_image_entry(map, l, false)
        })?,
        candidate: optional_object(
            json,
            "candidate",
            &format!("{label}.candidate"),
            |map, l| parse_image_entry(map, l, false),
        )?,
        diff_absolute: optional_object(
            json,
            "diffAbsolute",
            &format!("{label}.diffAbsolute"),
            |map, l| parse_image_entry(map, l, false),
        )?,
        diff_relative: optional_object(
            json,
            "diffRelative",
            &format!("{label}.diffRelative"),
            |map, l| parse_image_entry(map, l, false),
        )?,
        extensions: optional_extensions(json, "extensions", &format!("{label}.extensions"))?,
    })
}

fn required_non_empty_string(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<String, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Missing required property \"{label}\"."
        )));
    };
    match value {
        JsonValue::String(s) if !s.is_empty() => Ok(s.clone()),
        _ => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a non-empty string."
        ))),
    }
}

fn optional_non_empty_string(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<String>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    match value {
        JsonValue::String(s) if !s.is_empty() => Ok(Some(s.clone())),
        _ => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a non-empty string."
        ))),
    }
}

fn optional_string(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<String>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    match value {
        JsonValue::String(s) => Ok(Some(s.clone())),
        _ => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a string."
        ))),
    }
}

fn optional_rfc3339(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<String>, OpenGoldenError> {
    let value = optional_non_empty_string(json, key, label)?;
    if let Some(ref ts) = value {
        validate_rfc3339(ts, label)?;
    }
    Ok(value)
}

fn required_strict_int(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<i64, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Err(OpenGoldenError::ValidationError(format!(
            "Missing required integer property \"{label}\"."
        )));
    };
    match value {
        JsonValue::Integer(n) => Ok(*n),
        _ => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be an integer."
        ))),
    }
}

fn optional_strict_int(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<i64>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    match value {
        JsonValue::Integer(n) => Ok(Some(*n)),
        _ => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be an integer."
        ))),
    }
}

fn optional_finite_f64(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<f64>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    match value.as_finite_f64() {
        Some(f) => Ok(Some(f)),
        None => Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a finite number."
        ))),
    }
}

fn optional_object<T, F>(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
    parser: F,
) -> Result<Option<T>, OpenGoldenError>
where
    F: FnOnce(&BTreeMap<String, JsonValue>, &str) -> Result<T, OpenGoldenError>,
{
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    let Some(obj) = value.as_object() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a JSON object."
        )));
    };
    parser(obj, label).map(Some)
}

fn optional_extensions(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<Extensions>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    let Some(obj) = value.as_object() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a JSON object."
        )));
    };
    validate_extensions(obj, label)?;
    Ok(Some(obj.clone()))
}

fn optional_image_entry_list(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<Vec<ImageEntry>>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    let Some(items) = value.as_array() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a JSON array."
        )));
    };
    let mut result = Vec::with_capacity(items.len());
    for (i, item) in items.iter().enumerate() {
        let item_label = format!("{label}[{i}]");
        let Some(obj) = item.as_object() else {
            return Err(OpenGoldenError::ValidationError(format!(
                "{item_label} must be a JSON object."
            )));
        };
        result.push(parse_image_entry(obj, &item_label, true)?);
    }
    Ok(Some(result))
}

fn optional_failure_entry_list(
    json: &BTreeMap<String, JsonValue>,
    key: &str,
    label: &str,
) -> Result<Option<Vec<FailureEntry>>, OpenGoldenError> {
    let Some(value) = json.get(key) else {
        return Ok(None);
    };
    let Some(items) = value.as_array() else {
        return Err(OpenGoldenError::ValidationError(format!(
            "{label} must be a JSON array."
        )));
    };
    let mut result = Vec::with_capacity(items.len());
    for (i, item) in items.iter().enumerate() {
        let item_label = format!("{label}[{i}]");
        let Some(obj) = item.as_object() else {
            return Err(OpenGoldenError::ValidationError(format!(
                "{item_label} must be a JSON object."
            )));
        };
        result.push(parse_failure_entry(obj, &item_label)?);
    }
    Ok(Some(result))
}
