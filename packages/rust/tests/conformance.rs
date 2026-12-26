use std::fs;
use std::path::{Path, PathBuf};

use open_golden::{
    has_metadata, read, strip, validate_png, write, JsonValue, OpenGoldenDocument, CHUNK_KEYWORD,
};

fn resolve_conformance_dir() -> PathBuf {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let candidates = [
        manifest_dir.join("../../conformance"),
        PathBuf::from("../../conformance"),
        PathBuf::from("conformance"),
    ];
    for candidate in candidates {
        if candidate.join("tests.json").is_file() {
            return candidate;
        }
    }
    panic!(
        "Could not locate conformance/tests.json from {:?}",
        manifest_dir
    );
}

fn load_manifest(conformance_dir: &Path) -> JsonValue {
    let text = fs::read_to_string(conformance_dir.join("tests.json"))
        .expect("failed to read conformance/tests.json");
    JsonValue::parse(&text).expect("failed to parse conformance/tests.json")
}

struct RawChunk {
    chunk_type: [u8; 4],
    data: Vec<u8>,
}

fn read_raw_chunks(bytes: &[u8]) -> Vec<RawChunk> {
    let mut chunks = Vec::new();
    let mut offset = 8usize;
    while offset < bytes.len() {
        let len = u32::from_be_bytes([
            bytes[offset],
            bytes[offset + 1],
            bytes[offset + 2],
            bytes[offset + 3],
        ]) as usize;
        let chunk_type: [u8; 4] = bytes[offset + 4..offset + 8].try_into().unwrap();
        let data = bytes[offset + 8..offset + 8 + len].to_vec();
        let is_iend = &chunk_type == b"IEND";
        chunks.push(RawChunk { chunk_type, data });
        offset += 12 + len;
        if is_iend {
            break;
        }
    }
    chunks
}

fn is_open_golden_chunk(chunk: &RawChunk) -> bool {
    if &chunk.chunk_type != b"iTXt" {
        return false;
    }
    let Some(nul) = chunk.data.iter().position(|&b| b == 0x00) else {
        return false;
    };
    &chunk.data[..nul] == CHUNK_KEYWORD.as_bytes()
}

fn json_is_subset(expected: &JsonValue, actual: &JsonValue) -> bool {
    match (expected, actual) {
        (JsonValue::Object(exp_map), JsonValue::Object(act_map)) => {
            for (k, exp_v) in exp_map {
                let Some(act_v) = act_map.get(k) else {
                    return false;
                };
                if !json_is_subset(exp_v, act_v) {
                    return false;
                }
            }
            true
        }
        (JsonValue::Array(exp_arr), JsonValue::Array(act_arr)) => {
            exp_arr.len() == act_arr.len()
                && exp_arr
                    .iter()
                    .zip(act_arr.iter())
                    .all(|(e, a)| json_is_subset(e, a))
        }
        _ => expected == actual,
    }
}

#[test]
fn conformance_plain_pngs() {
    let dir = resolve_conformance_dir();
    let manifest = load_manifest(&dir);
    let cases = manifest
        .as_object()
        .unwrap()
        .get("plain")
        .unwrap()
        .as_array()
        .unwrap();
    assert!(!cases.is_empty());

    for case in cases {
        let obj = case.as_object().unwrap();
        let id = obj.get("id").unwrap().as_str().unwrap();
        let rel_file = obj.get("file").unwrap().as_str().unwrap();
        let bytes = fs::read(dir.join(rel_file)).unwrap_or_else(|e| panic!("{id}: {e}"));

        assert!(
            !has_metadata(&bytes).unwrap_or_else(|e| panic!("{id}: {e}")),
            "{id}: expected has_metadata == false"
        );
        assert!(
            read(&bytes)
                .unwrap_or_else(|e| panic!("{id}: {e}"))
                .is_none(),
            "{id}: expected read == None"
        );
        validate_png(&bytes).unwrap_or_else(|e| panic!("{id}: validate_png failed: {e}"));

        let stripped = strip(&bytes).unwrap_or_else(|e| panic!("{id}: strip failed: {e}"));
        assert_eq!(
            stripped, bytes,
            "{id}: strip must equal input byte-for-byte"
        );
    }
}

#[test]
fn conformance_valid_pngs() {
    let dir = resolve_conformance_dir();
    let manifest = load_manifest(&dir);
    let cases = manifest
        .as_object()
        .unwrap()
        .get("valid")
        .unwrap()
        .as_array()
        .unwrap();
    assert!(!cases.is_empty());

    for case in cases {
        let obj = case.as_object().unwrap();
        let id = obj.get("id").unwrap().as_str().unwrap();
        let rel_file = obj.get("file").unwrap().as_str().unwrap();
        let expected_json = obj.get("expected").unwrap();
        let has_unknown_fields = obj
            .get("hasUnknownFields")
            .and_then(JsonValue::as_bool)
            .unwrap_or(false);

        let bytes = fs::read(dir.join(rel_file)).unwrap_or_else(|e| panic!("{id}: {e}"));

        assert!(
            has_metadata(&bytes).unwrap_or_else(|e| panic!("{id}: {e}")),
            "{id}: expected has_metadata == true"
        );
        validate_png(&bytes).unwrap_or_else(|e| panic!("{id}: validate_png failed: {e}"));

        let doc = read(&bytes)
            .unwrap_or_else(|e| panic!("{id}: read failed: {e}"))
            .unwrap_or_else(|| panic!("{id}: expected Some(document)"));

        if has_unknown_fields {
            assert!(
                json_is_subset(expected_json, &doc.to_json()),
                "{id}: expected JSON subset mismatch.\nexpected: {expected_json}\nactual: {}",
                doc.to_json()
            );
        } else {
            let expected_doc = OpenGoldenDocument::from_json(expected_json)
                .unwrap_or_else(|e| panic!("{id}: expected doc failed parse: {e}"));
            assert_eq!(doc, expected_doc, "{id}: document mismatch");
            assert_eq!(doc.to_json(), *expected_json, "{id}: JSON mismatch");
        }

        let stripped = strip(&bytes).unwrap_or_else(|e| panic!("{id}: strip failed: {e}"));
        assert!(
            !has_metadata(&stripped).unwrap_or_else(|e| panic!("{id}: {e}")),
            "{id}: stripped PNG should not have metadata"
        );
        assert!(
            read(&stripped)
                .unwrap_or_else(|e| panic!("{id}: {e}"))
                .is_none(),
            "{id}: stripped PNG should read as None"
        );
    }
}

#[test]
fn conformance_invalid_pngs() {
    let dir = resolve_conformance_dir();
    let manifest = load_manifest(&dir);
    let cases = manifest
        .as_object()
        .unwrap()
        .get("invalid")
        .unwrap()
        .as_array()
        .unwrap();
    assert!(!cases.is_empty());

    for case in cases {
        let obj = case.as_object().unwrap();
        let id = obj.get("id").unwrap().as_str().unwrap();
        let rel_file = obj.get("file").unwrap().as_str().unwrap();
        let expected_error = obj.get("expectedError").unwrap().as_str().unwrap();

        let bytes = fs::read(dir.join(rel_file)).unwrap_or_else(|e| panic!("{id}: {e}"));
        let err = read(&bytes).expect_err(&format!(
            "{id}: expected error '{expected_error}', but read succeeded"
        ));
        assert_eq!(
            err.code().wire_name(),
            expected_error,
            "{id}: unexpected error code (message: {err})"
        );
    }
}

#[test]
fn conformance_round_trip() {
    let dir = resolve_conformance_dir();
    let manifest = load_manifest(&dir);
    let cases = manifest
        .as_object()
        .unwrap()
        .get("roundTrip")
        .unwrap()
        .as_array()
        .unwrap();
    assert!(!cases.is_empty());

    for case in cases {
        let obj = case.as_object().unwrap();
        let id = obj.get("id").unwrap().as_str().unwrap();
        let base_file = obj.get("baseFile").unwrap().as_str().unwrap();
        let doc_json = obj.get("document").unwrap();
        let compress = obj.get("compress").unwrap().as_bool().unwrap();
        let expect_strip_equals_base = obj.get("expectStripEqualsBase").unwrap().as_bool().unwrap();

        let base_bytes = fs::read(dir.join(base_file)).unwrap_or_else(|e| panic!("{id}: {e}"));
        let document = OpenGoldenDocument::from_json(doc_json)
            .unwrap_or_else(|e| panic!("{id}: document parse failed: {e}"));

        // 1. Write metadata and read back.
        let written = write(&base_bytes, &document, compress)
            .unwrap_or_else(|e| panic!("{id}: write failed: {e}"));
        assert!(has_metadata(&written).unwrap(), "{id}: has_metadata");
        assert_eq!(
            read(&written).unwrap(),
            Some(document.clone()),
            "{id}: read"
        );

        // Verify exact chunk placement (immediately before IEND) and compression flags.
        let chunks = read_raw_chunks(&written);
        let og_indices: Vec<usize> = chunks
            .iter()
            .enumerate()
            .filter_map(|(i, c)| {
                if is_open_golden_chunk(c) {
                    Some(i)
                } else {
                    None
                }
            })
            .collect();
        assert_eq!(
            og_indices.len(),
            1,
            "{id}: expected exactly 1 opengolden chunk"
        );
        assert_eq!(&chunks.last().unwrap().chunk_type, b"IEND");
        assert_eq!(
            og_indices[0],
            chunks.len() - 2,
            "{id}: opengolden chunk must be immediately before IEND"
        );

        let og_data = &chunks[og_indices[0]].data;
        let nul = og_data.iter().position(|&b| b == 0).unwrap();
        assert_eq!(
            og_data[nul + 1],
            u8::from(compress),
            "{id}: compressionFlag"
        );
        assert_eq!(og_data[nul + 2], 0, "{id}: compressionMethod");

        // 2. Writing a second time replaces rather than duplicating (also exercises
        // the opposite compression mode on every case).
        let rewritten = write(&written, &document, !compress)
            .unwrap_or_else(|e| panic!("{id}: rewrite failed: {e}"));
        assert_eq!(
            read(&rewritten).unwrap(),
            Some(document.clone()),
            "{id}: read after rewrite"
        );
        let rewritten_chunks = read_raw_chunks(&rewritten);
        let rewritten_og_count = rewritten_chunks
            .iter()
            .filter(|c| is_open_golden_chunk(c))
            .count();
        assert_eq!(
            rewritten_og_count, 1,
            "{id}: rewrite must replace, not duplicate"
        );

        // 3. Stripping removes metadata and preserves all other chunks byte-for-byte.
        let stripped = strip(&written).unwrap_or_else(|e| panic!("{id}: strip failed: {e}"));
        assert!(!has_metadata(&stripped).unwrap());
        assert!(read(&stripped).unwrap().is_none());
        if expect_strip_equals_base {
            assert_eq!(
                stripped, base_bytes,
                "{id}: stripped bytes must equal base PNG byte-for-byte"
            );
        }
    }
}
