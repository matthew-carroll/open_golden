use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};

use open_golden::{
    has_metadata, has_metadata_file, read, read_file, read_file_with_limit, read_with_limit,
    strip_file, validate, write, write_file, Environment, FailureEntry, ImageEntry, JsonValue,
    OpenGoldenDocument, OpenGoldenErrorCode, PixelRect, PixelSize, SceneType, TextDirection,
};

fn load_fixture(relative_path: &str) -> Vec<u8> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../conformance")
        .join(relative_path);
    fs::read(path).expect("failed to load conformance fixture")
}

fn unique_temp_path(label: &str) -> PathBuf {
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    let n = COUNTER.fetch_add(1, Ordering::Relaxed);
    std::env::temp_dir().join(format!(
        "open_golden_rust_{}_{}_{}.png",
        std::process::id(),
        n,
        label
    ))
}

#[test]
fn environment_merge_and_effective_environment_for() {
    let root_env = Environment {
        host_os: Some("macos".to_string()),
        simulated_platform: Some("ios".to_string()),
        device: Some("iPhone 16 Pro".to_string()),
        device_pixel_ratio: Some(3.0),
        color_scheme: Some("light".to_string()),
        locale: Some("en-US".to_string()),
        text_direction: Some(TextDirection::Ltr),
        text_scale_factor: Some(1.0),
    };
    let override_env = Environment {
        host_os: Some("linux".to_string()),
        color_scheme: Some("dark".to_string()),
        text_direction: Some(TextDirection::Rtl),
        ..Default::default()
    };

    let merged = root_env.merge(Some(&override_env));
    assert_eq!(
        merged,
        Environment {
            host_os: Some("linux".to_string()),
            simulated_platform: Some("ios".to_string()),
            device: Some("iPhone 16 Pro".to_string()),
            device_pixel_ratio: Some(3.0),
            color_scheme: Some("dark".to_string()),
            locale: Some("en-US".to_string()),
            text_direction: Some(TextDirection::Rtl),
            text_scale_factor: Some(1.0),
        }
    );
    assert_eq!(root_env.merge(None), root_env);

    let mut doc = OpenGoldenDocument::new(SceneType::Failure);
    doc.environment = Some(root_env);
    let mut failure = FailureEntry::new("card");
    failure.candidate = Some(ImageEntry {
        environment: Some(override_env),
        ..Default::default()
    });
    doc.failures = Some(vec![failure]);

    let candidate = doc.failures.as_ref().unwrap()[0]
        .candidate
        .as_ref()
        .unwrap();
    assert_eq!(doc.effective_environment_for(candidate), Some(merged));

    // When root environment is None, returns entry environment directly.
    let entry = ImageEntry {
        id: Some("a".to_string()),
        environment: Some(Environment {
            host_os: Some("linux".to_string()),
            ..Default::default()
        }),
        ..Default::default()
    };
    let mut no_root_doc = OpenGoldenDocument::new(SceneType::Golden);
    no_root_doc.goldens = Some(vec![entry.clone()]);
    assert_eq!(
        no_root_doc.effective_environment_for(&entry),
        entry.environment
    );
}

#[test]
fn decompression_bomb_limit_enforced() {
    let base = load_fixture("fixtures/plain/minimal_1x1.png");
    let mut large_doc = OpenGoldenDocument::new(SceneType::Golden);
    large_doc.description = Some("A".repeat(8192));

    let compressed_png = write(&base, &large_doc, true).expect("compressed write should succeed");
    assert!(
        compressed_png.len() < 1024,
        "repetitive payload should actually compress well (got {} bytes)",
        compressed_png.len()
    );

    // Default limit succeeds.
    assert_eq!(read(&compressed_png).unwrap(), Some(large_doc));

    // Tight limit fails with DecompressionError.
    let err = read_with_limit(&compressed_png, 512).unwrap_err();
    assert_eq!(err.code(), OpenGoldenErrorCode::DecompressionError);

    // Zero limit fails cleanly with DecompressionError.
    let zero_err = read_with_limit(&compressed_png, 0).unwrap_err();
    assert_eq!(zero_err.code(), OpenGoldenErrorCode::DecompressionError);
}

#[test]
fn standalone_validation_edge_cases() {
    // Unsupported valid SemVer
    let mut v02 = OpenGoldenDocument::new(SceneType::Golden);
    v02.schema_version = "0.2.0".to_string();
    assert_eq!(
        validate(&v02, None).unwrap_err().code(),
        OpenGoldenErrorCode::UnsupportedVersion
    );

    // Malformed SemVer
    let mut bad_ver = OpenGoldenDocument::new(SceneType::Golden);
    bad_ver.schema_version = "0.01.0".to_string();
    assert_eq!(
        validate(&bad_ver, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    // Invalid RFC 3339 timestamps
    for bad_ts in [
        "not-a-timestamp",
        "2026-13-01T00:00:00Z",
        "2025-02-29T00:00:00Z",
        "2026-01-15T24:00:00Z",
        "2026-01-15T12:00:00",
        "2026-01-15T12:00:00.Z",
    ] {
        let mut doc = OpenGoldenDocument::new(SceneType::Golden);
        doc.created_at = Some(bad_ts.to_string());
        assert_eq!(
            validate(&doc, None).unwrap_err().code(),
            OpenGoldenErrorCode::ValidationError,
            "expected invalid RFC 3339 for {bad_ts}"
        );
    }

    // Valid RFC 3339 timestamps (leap year, fractional seconds, offsets)
    for good_ts in [
        "2024-02-29T23:59:59Z",
        "2026-01-15t12:30:45.123456+05:30",
        "2026-01-15 00:00:00-08:00",
    ] {
        let mut doc = OpenGoldenDocument::new(SceneType::Golden);
        doc.created_at = Some(good_ts.to_string());
        validate(&doc, None).unwrap_or_else(|e| panic!("expected valid RFC 3339 {good_ts}: {e}"));
    }

    // Non-finite numbers
    let mut nan_doc = OpenGoldenDocument::new(SceneType::Golden);
    nan_doc.environment = Some(Environment {
        device_pixel_ratio: Some(f64::NAN),
        ..Default::default()
    });
    assert_eq!(
        validate(&nan_doc, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    let mut inf_doc = OpenGoldenDocument::new(SceneType::Golden);
    inf_doc.environment = Some(Environment {
        text_scale_factor: Some(f64::INFINITY),
        ..Default::default()
    });
    assert_eq!(
        validate(&inf_doc, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    // diffRatio > 1.0
    let mut bad_ratio = OpenGoldenDocument::new(SceneType::Failure);
    let mut f = FailureEntry::new("a");
    f.diff_ratio = Some(1.01);
    bad_ratio.failures = Some(vec![f]);
    assert_eq!(
        validate(&bad_ratio, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    // Empty extension key
    let mut empty_ext = OpenGoldenDocument::new(SceneType::Golden);
    let mut ext = BTreeMap::new();
    ext.insert(String::new(), JsonValue::String("empty-key".to_string()));
    empty_ext.extensions = Some(ext);
    assert_eq!(
        validate(&empty_ext, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    // Non-finite float inside extensions
    let mut nan_ext = OpenGoldenDocument::new(SceneType::Golden);
    let mut ext2 = BTreeMap::new();
    ext2.insert("com.example.bad".to_string(), JsonValue::Float(f64::NAN));
    nan_ext.extensions = Some(ext2);
    assert_eq!(
        validate(&nan_ext, None).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );

    // Canvas bounds check in standalone validate and in write()
    let mut out_of_bounds = OpenGoldenDocument::new(SceneType::Golden);
    out_of_bounds.goldens = Some(vec![ImageEntry {
        id: Some("too_big".to_string()),
        bounds: Some(PixelRect::new(0, 0, 2, 1)),
        ..Default::default()
    }]);
    validate(&out_of_bounds, None).unwrap();
    assert_eq!(
        validate(&out_of_bounds, Some(PixelSize::new(1, 1)))
            .unwrap_err()
            .code(),
        OpenGoldenErrorCode::ValidationError
    );

    let base = load_fixture("fixtures/plain/minimal_1x1.png");
    assert_eq!(
        write(&base, &out_of_bounds, false).unwrap_err().code(),
        OpenGoldenErrorCode::ValidationError
    );
}

#[test]
fn has_metadata_rejects_invalid_png_and_duplicates() {
    let not_png = load_fixture("fixtures/invalid/not_a_png.png");
    let dup = load_fixture("fixtures/invalid/duplicate_chunks.png");

    assert_eq!(
        has_metadata(&not_png).unwrap_err().code(),
        OpenGoldenErrorCode::InvalidPng
    );
    assert_eq!(
        has_metadata(&dup).unwrap_err().code(),
        OpenGoldenErrorCode::DuplicateMetadata
    );
}

#[test]
fn file_helpers_round_trip() {
    let path = unique_temp_path("roundtrip");
    let original = load_fixture("fixtures/plain/with_other_chunks.png");
    fs::write(&path, &original).expect("write temp png");

    assert!(!has_metadata_file(&path).unwrap());
    assert!(read_file(&path).unwrap().is_none());

    let mut nested = BTreeMap::new();
    nested.insert(
        "tags".to_string(),
        JsonValue::Array(vec![
            JsonValue::String("a".to_string()),
            JsonValue::String("b".to_string()),
        ]),
    );
    nested.insert("count".to_string(), JsonValue::Integer(2));

    let mut extensions = BTreeMap::new();
    extensions.insert("com.example.nested".to_string(), JsonValue::Object(nested));

    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.name = Some("File Round-Trip".to_string());
    doc.extensions = Some(extensions);

    // Compressed file round-trip
    write_file(&path, &doc, true).unwrap();
    assert!(has_metadata_file(&path).unwrap());
    assert_eq!(read_file(&path).unwrap(), Some(doc.clone()));
    assert_eq!(
        read_file_with_limit(&path, 1024 * 1024).unwrap(),
        Some(doc.clone())
    );

    // Strip restores exact original bytes
    strip_file(&path).unwrap();
    assert!(!has_metadata_file(&path).unwrap());
    assert_eq!(fs::read(&path).unwrap(), original);

    // Uncompressed file round-trip
    write_file(&path, &doc, false).unwrap();
    assert_eq!(read_file(&path).unwrap(), Some(doc));
    strip_file(&path).unwrap();
    assert_eq!(fs::read(&path).unwrap(), original);

    let _ = fs::remove_file(&path);
}

#[test]
fn json_utf16_surrogates_and_strict_parsing() {
    // Valid surrogate pairs: rocket (U+1F680), treble clef (U+1D11E)
    let parsed =
        JsonValue::parse(r#"{"rocket":"\uD83D\uDE80","clef":"\uD834\uDD1E","esc":"a\nb\tc\"\\"}"#)
            .unwrap();
    let obj = parsed.as_object().unwrap();
    assert_eq!(obj.get("rocket").unwrap().as_str(), Some("🚀"));
    assert_eq!(obj.get("clef").unwrap().as_str(), Some("𝄞"));
    assert_eq!(obj.get("esc").unwrap().as_str(), Some("a\nb\tc\"\\"));

    // Compact serialization round-trip preserves exact values
    let compact = parsed.to_compact_string().unwrap();
    assert_eq!(JsonValue::parse(&compact).unwrap(), parsed);

    // Invalid surrogate sequences and malformed syntax must fail with InvalidJson
    for bad in [
        r#""\uD83D""#,       // lone high surrogate
        r#""\uDE80""#,       // lone low surrogate
        r#""\uDE80\uD83D""#, // reversed surrogates
        r#""\uD83D\u0020""#, // high surrogate followed by BMP char
        r#""\u123""#,        // truncated hex escape
        r#""\x41""#,         // non-JSON escape
        r#"{"a": 1,}"#,      // trailing comma
        r#"[1, 2,]"#,        // trailing comma
        r#"{"a": 01}"#,      // leading zero
        r#"{"a": .5}"#,      // missing leading digit
        r#"{"a": 1.} "#,     // missing fractional digit
        r#"{"a": 1} extra"#, // trailing token
    ] {
        let err = JsonValue::parse(bad).unwrap_err();
        assert_eq!(
            err.code(),
            OpenGoldenErrorCode::InvalidJson,
            "expected InvalidJson for {bad}"
        );
    }
}
