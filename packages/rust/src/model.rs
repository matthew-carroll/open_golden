//! Data model types for the OpenGolden v0.1 protocol.

use std::collections::BTreeMap;
use std::fmt;
use std::str::FromStr;

use crate::error::OpenGoldenError;
use crate::json::JsonValue;
use crate::validator;

/// Current OpenGolden schema version produced by writers in this crate.
pub const SCHEMA_VERSION: &str = "0.1.0";

/// Canonical URI of the OpenGolden v0.1 JSON Schema.
pub const SCHEMA_URI: &str = "https://opengolden.org/schemas/v0.1/opengolden.schema.json";

/// Exact PNG `iTXt` keyword defined by the OpenGolden specification.
pub const CHUNK_KEYWORD: &str = "opengolden";

/// Default maximum decompressed payload size (64 MiB) for zlib `iTXt` chunks.
pub const DEFAULT_MAX_DECOMPRESSED_BYTES: usize = 64 * 1024 * 1024;

/// Namespaced custom or official extension metadata map.
pub type Extensions = BTreeMap<String, JsonValue>;

/// Role of a PNG scene in the OpenGolden protocol.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SceneType {
    /// Approved baseline golden scene.
    Golden,
    /// Newly captured test screenshot/candidate scene.
    Candidate,
    /// Failure comparison composite scene containing passes and failures.
    Failure,
}

impl SceneType {
    /// Wire string value used in JSON (`"golden"`, `"candidate"`, `"failure"`).
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Golden => "golden",
            Self::Candidate => "candidate",
            Self::Failure => "failure",
        }
    }

    /// Parses a wire string into a [`SceneType`].
    pub fn from_str_value(value: &str) -> Result<Self, OpenGoldenError> {
        match value {
            "golden" => Ok(Self::Golden),
            "candidate" => Ok(Self::Candidate),
            "failure" => Ok(Self::Failure),
            _ => Err(OpenGoldenError::ValidationError(format!(
                "Invalid sceneType \"{value}\". Expected one of: golden, candidate, failure."
            ))),
        }
    }
}

impl fmt::Display for SceneType {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

impl FromStr for SceneType {
    type Err = OpenGoldenError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        Self::from_str_value(s)
    }
}

/// Reading and layout direction for an [`Environment`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum TextDirection {
    /// Left-to-right text direction (`"ltr"`).
    Ltr,
    /// Right-to-left text direction (`"rtl"`).
    Rtl,
}

impl TextDirection {
    /// Wire string value used in JSON (`"ltr"` or `"rtl"`).
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Ltr => "ltr",
            Self::Rtl => "rtl",
        }
    }

    /// Parses a wire string into a [`TextDirection`].
    pub fn from_str_value(value: &str) -> Result<Self, OpenGoldenError> {
        match value {
            "ltr" => Ok(Self::Ltr),
            "rtl" => Ok(Self::Rtl),
            _ => Err(OpenGoldenError::ValidationError(format!(
                "Invalid textDirection \"{value}\". Expected \"ltr\" or \"rtl\"."
            ))),
        }
    }
}

impl fmt::Display for TextDirection {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

impl FromStr for TextDirection {
    type Err = OpenGoldenError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        Self::from_str_value(s)
    }
}

/// Categorized cause of a golden test failure.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum FailureReason {
    /// Pixels differed beyond configured tolerance.
    PixelMismatch,
    /// Candidate dimensions differed from expected golden dimensions.
    SizeMismatch,
    /// Expected golden baseline was missing.
    MissingGolden,
    /// Candidate image was missing.
    MissingCandidate,
    /// Unexpected extra candidate image was produced.
    ExtraCandidate,
    /// Other failure cause.
    Other,
}

impl FailureReason {
    /// Wire string value used in JSON.
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::PixelMismatch => "pixel_mismatch",
            Self::SizeMismatch => "size_mismatch",
            Self::MissingGolden => "missing_golden",
            Self::MissingCandidate => "missing_candidate",
            Self::ExtraCandidate => "extra_candidate",
            Self::Other => "other",
        }
    }

    /// Parses a wire string into a [`FailureReason`].
    pub fn from_str_value(value: &str) -> Result<Self, OpenGoldenError> {
        match value {
            "pixel_mismatch" => Ok(Self::PixelMismatch),
            "size_mismatch" => Ok(Self::SizeMismatch),
            "missing_golden" => Ok(Self::MissingGolden),
            "missing_candidate" => Ok(Self::MissingCandidate),
            "extra_candidate" => Ok(Self::ExtraCandidate),
            "other" => Ok(Self::Other),
            _ => Err(OpenGoldenError::ValidationError(format!(
                "Invalid failure reason \"{value}\"."
            ))),
        }
    }
}

impl fmt::Display for FailureReason {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

impl FromStr for FailureReason {
    type Err = OpenGoldenError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        Self::from_str_value(s)
    }
}

/// Axis-aligned rectangle in physical PNG canvas pixels with top-left origin `(0, 0)`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct PixelRect {
    /// Left edge offset in physical pixels (`>= 0`).
    pub x: i64,
    /// Top edge offset in physical pixels (`>= 0`).
    pub y: i64,
    /// Width in physical pixels (`>= 1`).
    pub width: i64,
    /// Height in physical pixels (`>= 1`).
    pub height: i64,
}

impl PixelRect {
    /// Creates a new [`PixelRect`].
    pub const fn new(x: i64, y: i64, width: i64, height: i64) -> Self {
        Self {
            x,
            y,
            width,
            height,
        }
    }

    /// Right edge (`x + width`) in physical pixels.
    pub const fn right(&self) -> i64 {
        self.x + self.width
    }

    /// Bottom edge (`y + height`) in physical pixels.
    pub const fn bottom(&self) -> i64 {
        self.y + self.height
    }

    /// Serializes this rectangle into a [`JsonValue::Object`].
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        map.insert("x".to_string(), JsonValue::Integer(self.x));
        map.insert("y".to_string(), JsonValue::Integer(self.y));
        map.insert("width".to_string(), JsonValue::Integer(self.width));
        map.insert("height".to_string(), JsonValue::Integer(self.height));
        JsonValue::Object(map)
    }

    /// Parses and validates a [`PixelRect`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("bounds must be a JSON object.".into())
        })?;
        validator::parse_pixel_rect(obj, "bounds")
    }
}

/// Dimensions in physical PNG pixels.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct PixelSize {
    /// Width in physical pixels (`>= 1`).
    pub width: i64,
    /// Height in physical pixels (`>= 1`).
    pub height: i64,
}

impl PixelSize {
    /// Creates a new [`PixelSize`].
    pub const fn new(width: i64, height: i64) -> Self {
        Self { width, height }
    }

    /// Serializes this size into a [`JsonValue::Object`].
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        map.insert("width".to_string(), JsonValue::Integer(self.width));
        map.insert("height".to_string(), JsonValue::Integer(self.height));
        JsonValue::Object(map)
    }

    /// Parses and validates a [`PixelSize`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("size must be a JSON object.".into())
        })?;
        validator::parse_pixel_size(obj, "size")
    }
}

/// Information about the software tool and UI framework that generated a scene.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Generator {
    /// Name of the snapshot/golden testing library or CLI.
    pub name: Option<String>,
    /// Version string of the generator tool.
    pub version: Option<String>,
    /// UI framework or runtime used to render the target.
    pub framework: Option<String>,
    /// Version string of the UI framework or runtime.
    pub framework_version: Option<String>,
}

impl Generator {
    /// Serializes this generator into a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        if let Some(ref v) = self.name {
            map.insert("name".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.version {
            map.insert("version".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.framework {
            map.insert("framework".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.framework_version {
            map.insert("frameworkVersion".to_string(), JsonValue::String(v.clone()));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates a [`Generator`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("generator must be a JSON object.".into())
        })?;
        validator::parse_generator(obj, "generator")
    }
}

/// Originating test case identity (`file`, `suite`, `name`).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct TestCase {
    /// Repository-relative path to the test file.
    pub file: Option<String>,
    /// Enclosing test group, class, or describe block name.
    pub suite: Option<String>,
    /// Name of the test case that produced this scene.
    pub name: Option<String>,
}

impl TestCase {
    /// Serializes this test case into a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        if let Some(ref v) = self.file {
            map.insert("file".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.suite {
            map.insert("suite".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.name {
            map.insert("name".to_string(), JsonValue::String(v.clone()));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates a [`TestCase`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("testCase must be a JSON object.".into())
        })?;
        validator::parse_test_case(obj, "testCase")
    }
}

/// Host and simulated rendering conditions under which an image was captured.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Environment {
    /// Operating system executing the test suite (e.g., `"macos"`, `"linux"`, `"windows"`).
    pub host_os: Option<String>,
    /// Simulated or target UI platform rendered in the screenshot.
    pub simulated_platform: Option<String>,
    /// Device or form-factor profile name.
    pub device: Option<String>,
    /// Physical-to-logical pixel scale factor (`> 0`).
    pub device_pixel_ratio: Option<f64>,
    /// UI brightness or contrast theme (e.g., `"light"`, `"dark"`).
    pub color_scheme: Option<String>,
    /// BCP 47 language/locale tag (e.g., `"en-US"`).
    pub locale: Option<String>,
    /// Reading and layout direction (`ltr` or `rtl`).
    pub text_direction: Option<TextDirection>,
    /// Accessibility text scaling multiplier (`> 0`).
    pub text_scale_factor: Option<f64>,
}

impl Environment {
    /// Shallow-merges `overrides` on top of `self`.
    ///
    /// Non-`None` fields in `overrides` take precedence; omitted (`None`) fields
    /// inherit from `self`.
    pub fn merge(&self, overrides: Option<&Environment>) -> Environment {
        let Some(over) = overrides else {
            return self.clone();
        };
        Environment {
            host_os: over.host_os.clone().or_else(|| self.host_os.clone()),
            simulated_platform: over
                .simulated_platform
                .clone()
                .or_else(|| self.simulated_platform.clone()),
            device: over.device.clone().or_else(|| self.device.clone()),
            device_pixel_ratio: over.device_pixel_ratio.or(self.device_pixel_ratio),
            color_scheme: over
                .color_scheme
                .clone()
                .or_else(|| self.color_scheme.clone()),
            locale: over.locale.clone().or_else(|| self.locale.clone()),
            text_direction: over.text_direction.or(self.text_direction),
            text_scale_factor: over.text_scale_factor.or(self.text_scale_factor),
        }
    }

    /// Serializes this environment into a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        if let Some(ref v) = self.host_os {
            map.insert("hostOs".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.simulated_platform {
            map.insert(
                "simulatedPlatform".to_string(),
                JsonValue::String(v.clone()),
            );
        }
        if let Some(ref v) = self.device {
            map.insert("device".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(v) = self.device_pixel_ratio {
            map.insert("devicePixelRatio".to_string(), JsonValue::Float(v));
        }
        if let Some(ref v) = self.color_scheme {
            map.insert("colorScheme".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.locale {
            map.insert("locale".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(v) = self.text_direction {
            map.insert(
                "textDirection".to_string(),
                JsonValue::String(v.as_str().to_string()),
            );
        }
        if let Some(v) = self.text_scale_factor {
            map.insert("textScaleFactor".to_string(), JsonValue::Float(v));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates an [`Environment`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("environment must be a JSON object.".into())
        })?;
        validator::parse_environment(obj, "environment")
    }
}

/// Universal descriptor for an individual image anywhere in an OpenGolden scene
/// (`goldens[*]`, `candidates[*]`, `passes[*]`, and failure sub-images).
#[derive(Debug, Clone, Default, PartialEq)]
pub struct ImageEntry {
    /// Stable identifier uniquely naming this image within a scene list.
    pub id: Option<String>,
    /// Optional short human-readable title.
    pub name: Option<String>,
    /// Optional human-readable description of this image or state.
    pub description: Option<String>,
    /// Bounding box of this image within the PNG canvas in physical pixels.
    pub bounds: Option<PixelRect>,
    /// Per-image environment overrides shallow-merged onto root `environment`.
    pub environment: Option<Environment>,
    /// Namespaced extension metadata for this image.
    pub extensions: Option<Extensions>,
}

impl ImageEntry {
    /// Serializes this entry into a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        if let Some(ref v) = self.id {
            map.insert("id".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.name {
            map.insert("name".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.description {
            map.insert("description".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(v) = self.bounds {
            map.insert("bounds".to_string(), v.to_json());
        }
        if let Some(ref v) = self.environment {
            map.insert("environment".to_string(), v.to_json());
        }
        if let Some(ref v) = self.extensions {
            map.insert("extensions".to_string(), JsonValue::Object(v.clone()));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates an [`ImageEntry`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue, require_id: bool) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("image must be a JSON object.".into())
        })?;
        validator::parse_image_entry(obj, "image", require_id)
    }
}

/// A single failed golden comparison within a `failure` scene.
#[derive(Debug, Clone, PartialEq)]
pub struct FailureEntry {
    /// Stable identifier matching the golden's `id`, unique across `passes` and `failures`.
    pub id: String,
    /// Optional short human-readable title.
    pub name: Option<String>,
    /// Optional human-readable description of this image or state.
    pub description: Option<String>,
    /// Categorized cause of the failure.
    pub reason: Option<FailureReason>,
    /// Count of differing pixels (`>= 0`; `<= total_pixels` if both present).
    pub diff_pixels: Option<i64>,
    /// Total pixels evaluated (`>= 1`).
    pub total_pixels: Option<i64>,
    /// Fraction of differing pixels in `[0.0, 1.0]`.
    pub diff_ratio: Option<f64>,
    /// Configured mismatch tolerance threshold in `[0.0, 1.0]`.
    pub tolerance: Option<f64>,
    /// Expected (golden) pixel dimensions.
    pub expected_size: Option<PixelSize>,
    /// Actual (candidate) pixel dimensions.
    pub actual_size: Option<PixelSize>,
    /// Human-readable diagnostic summary.
    pub message: Option<String>,
    /// Expected golden image descriptor.
    pub golden: Option<ImageEntry>,
    /// Actual candidate image descriptor.
    pub candidate: Option<ImageEntry>,
    /// Absolute/binary pixel diff image descriptor.
    pub diff_absolute: Option<ImageEntry>,
    /// Relative/heatmap severity diff image descriptor.
    pub diff_relative: Option<ImageEntry>,
    /// Namespaced extension metadata for this failure.
    pub extensions: Option<Extensions>,
}

impl FailureEntry {
    /// Creates a minimal [`FailureEntry`] with the given `id` and all optional fields unset.
    pub fn new(id: impl Into<String>) -> Self {
        Self {
            id: id.into(),
            name: None,
            description: None,
            reason: None,
            diff_pixels: None,
            total_pixels: None,
            diff_ratio: None,
            tolerance: None,
            expected_size: None,
            actual_size: None,
            message: None,
            golden: None,
            candidate: None,
            diff_absolute: None,
            diff_relative: None,
            extensions: None,
        }
    }

    /// Serializes this failure entry into a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        map.insert("id".to_string(), JsonValue::String(self.id.clone()));
        if let Some(ref v) = self.name {
            map.insert("name".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.description {
            map.insert("description".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(v) = self.reason {
            map.insert(
                "reason".to_string(),
                JsonValue::String(v.as_str().to_string()),
            );
        }
        if let Some(v) = self.diff_pixels {
            map.insert("diffPixels".to_string(), JsonValue::Integer(v));
        }
        if let Some(v) = self.total_pixels {
            map.insert("totalPixels".to_string(), JsonValue::Integer(v));
        }
        if let Some(v) = self.diff_ratio {
            map.insert("diffRatio".to_string(), JsonValue::Float(v));
        }
        if let Some(v) = self.tolerance {
            map.insert("tolerance".to_string(), JsonValue::Float(v));
        }
        if let Some(v) = self.expected_size {
            map.insert("expectedSize".to_string(), v.to_json());
        }
        if let Some(v) = self.actual_size {
            map.insert("actualSize".to_string(), v.to_json());
        }
        if let Some(ref v) = self.message {
            map.insert("message".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.golden {
            map.insert("golden".to_string(), v.to_json());
        }
        if let Some(ref v) = self.candidate {
            map.insert("candidate".to_string(), v.to_json());
        }
        if let Some(ref v) = self.diff_absolute {
            map.insert("diffAbsolute".to_string(), v.to_json());
        }
        if let Some(ref v) = self.diff_relative {
            map.insert("diffRelative".to_string(), v.to_json());
        }
        if let Some(ref v) = self.extensions {
            map.insert("extensions".to_string(), JsonValue::Object(v.clone()));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates a [`FailureEntry`] from a [`JsonValue`].
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::ValidationError("failure must be a JSON object.".into())
        })?;
        validator::parse_failure_entry(obj, "failure")
    }
}

/// Root OpenGolden metadata document embedded in a PNG `"opengolden"` `iTXt` chunk.
#[derive(Debug, Clone, PartialEq)]
pub struct OpenGoldenDocument {
    /// Optional `$schema` URI reference. Omitted by default to keep chunks compact.
    pub schema: Option<String>,
    /// OpenGolden schema version in 3-part SemVer format (defaults to `"0.1.0"`).
    pub schema_version: String,
    /// Role of this PNG scene (`golden`, `candidate`, or `failure`).
    pub scene_type: SceneType,
    /// Optional short human-readable title.
    pub name: Option<String>,
    /// Optional human-readable description.
    pub description: Option<String>,
    /// Optional RFC 3339 / ISO 8601 creation timestamp.
    pub created_at: Option<String>,
    /// Tool and UI framework that produced the scene.
    pub generator: Option<Generator>,
    /// Originating test case identity.
    pub test_case: Option<TestCase>,
    /// Default host and simulated rendering environment for the scene.
    pub environment: Option<Environment>,
    /// Golden images (`scene_type == SceneType::Golden` only).
    pub goldens: Option<Vec<ImageEntry>>,
    /// Candidate images (`scene_type == SceneType::Candidate` only).
    pub candidates: Option<Vec<ImageEntry>>,
    /// Passing items (`scene_type == SceneType::Failure` only).
    pub passes: Option<Vec<ImageEntry>>,
    /// Failing items (`scene_type == SceneType::Failure` only).
    pub failures: Option<Vec<FailureEntry>>,
    /// Namespaced custom or official extension metadata map.
    pub extensions: Option<Extensions>,
}

impl OpenGoldenDocument {
    /// Creates a new [`OpenGoldenDocument`] with `schema_version = "0.1.0"` and
    /// all optional fields unset.
    pub fn new(scene_type: SceneType) -> Self {
        Self {
            schema: None,
            schema_version: SCHEMA_VERSION.to_string(),
            scene_type,
            name: None,
            description: None,
            created_at: None,
            generator: None,
            test_case: None,
            environment: None,
            goldens: None,
            candidates: None,
            passes: None,
            failures: None,
            extensions: None,
        }
    }

    /// Computes the effective [`Environment`] for `entry` by shallow-merging
    /// `entry.environment` on top of the root `environment`.
    pub fn effective_environment_for(&self, entry: &ImageEntry) -> Option<Environment> {
        match &self.environment {
            None => entry.environment.clone(),
            Some(root_env) => Some(root_env.merge(entry.environment.as_ref())),
        }
    }

    /// Serializes this document to a [`JsonValue::Object`], omitting `None` fields.
    pub fn to_json(&self) -> JsonValue {
        let mut map = BTreeMap::new();
        if let Some(ref v) = self.schema {
            map.insert("$schema".to_string(), JsonValue::String(v.clone()));
        }
        map.insert(
            "schemaVersion".to_string(),
            JsonValue::String(self.schema_version.clone()),
        );
        map.insert(
            "sceneType".to_string(),
            JsonValue::String(self.scene_type.as_str().to_string()),
        );
        if let Some(ref v) = self.name {
            map.insert("name".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.description {
            map.insert("description".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.created_at {
            map.insert("createdAt".to_string(), JsonValue::String(v.clone()));
        }
        if let Some(ref v) = self.generator {
            map.insert("generator".to_string(), v.to_json());
        }
        if let Some(ref v) = self.test_case {
            map.insert("testCase".to_string(), v.to_json());
        }
        if let Some(ref v) = self.environment {
            map.insert("environment".to_string(), v.to_json());
        }
        if let Some(ref list) = self.goldens {
            map.insert(
                "goldens".to_string(),
                JsonValue::Array(list.iter().map(ImageEntry::to_json).collect()),
            );
        }
        if let Some(ref list) = self.candidates {
            map.insert(
                "candidates".to_string(),
                JsonValue::Array(list.iter().map(ImageEntry::to_json).collect()),
            );
        }
        if let Some(ref list) = self.passes {
            map.insert(
                "passes".to_string(),
                JsonValue::Array(list.iter().map(ImageEntry::to_json).collect()),
            );
        }
        if let Some(ref list) = self.failures {
            map.insert(
                "failures".to_string(),
                JsonValue::Array(list.iter().map(FailureEntry::to_json).collect()),
            );
        }
        if let Some(ref v) = self.extensions {
            map.insert("extensions".to_string(), JsonValue::Object(v.clone()));
        }
        JsonValue::Object(map)
    }

    /// Parses and validates an [`OpenGoldenDocument`] from a decoded JSON object.
    pub fn from_json(value: &JsonValue) -> Result<Self, OpenGoldenError> {
        Self::from_json_with_canvas(value, None)
    }

    /// Parses and validates an [`OpenGoldenDocument`] from a decoded JSON object,
    /// optionally checking all `PixelRect` bounds against `canvas_size`.
    pub fn from_json_with_canvas(
        value: &JsonValue,
        canvas_size: Option<PixelSize>,
    ) -> Result<Self, OpenGoldenError> {
        let obj = value.as_object().ok_or_else(|| {
            OpenGoldenError::InvalidJson("OpenGolden JSON root value must be an object.".into())
        })?;
        validator::parse_and_validate_document(obj, canvas_size)
    }
}
