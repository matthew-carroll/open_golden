#!/usr/bin/env python3
"""Verify OpenGolden specification, JSON Schema, and binary conformance suite.

Runs with the Python standard library alone, or with ``--require-jsonschema`` in CI
to enforce full JSON Schema Draft 2020-12 metaschema and document validation.

Usage:
    python3 tools/verify_repo.py
    python3 tools/verify_repo.py --require-jsonschema
"""

from __future__ import annotations

import argparse
import importlib
import json
import math
import re
import struct
import sys
import zlib
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[1]
SPEC_PATH = REPO_ROOT / "spec" / "SPEC.md"
SCHEMA_PATH = REPO_ROOT / "spec" / "schema" / "v0.1" / "opengolden.schema.json"
CONFORMANCE_DIR = REPO_ROOT / "conformance"
MANIFEST_PATH = CONFORMANCE_DIR / "tests.json"

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
KEYWORD = b"opengolden"

SEMVER_RE = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
V01_RE = re.compile(r"^0\.1\.(0|[1-9][0-9]*)$")
JSON_FENCE_RE = re.compile(r"```json\r?\n(.*?)\r?\n```", re.DOTALL)

VALID_SCENE_TYPES = frozenset({"golden", "candidate", "failure"})
VALID_FAILURE_REASONS = frozenset(
    {
        "pixel_mismatch",
        "size_mismatch",
        "missing_golden",
        "missing_candidate",
        "extra_candidate",
        "other",
    }
)
VALID_TEXT_DIRECTIONS = frozenset({"ltr", "rtl"})


def is_strict_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_finite_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(value)
    )


def load_jsonschema_validator(schema: dict[str, Any], *, require: bool) -> Any:
    try:
        jsonschema: Any = importlib.import_module("jsonschema")
    except ImportError:
        if require:
            raise RuntimeError(
                "jsonschema package is required (--require-jsonschema) but not installed."
            ) from None
        return None

    validator_cls = jsonschema.Draft202012Validator
    validator_cls.check_schema(schema)
    return validator_cls(schema, format_checker=validator_cls.FORMAT_CHECKER)


def verify_schema_refs(schema: dict[str, Any]) -> None:
    defs = schema.get("$defs")
    if not isinstance(defs, dict):
        raise AssertionError("Schema is missing top-level $defs object.")

    def walk(node: Any) -> None:
        if isinstance(node, dict):
            ref = node.get("$ref")
            if isinstance(ref, str):
                prefix = "#/$defs/"
                if not ref.startswith(prefix):
                    raise AssertionError(f"Unsupported $ref target: {ref}")
                target = ref[len(prefix) :]
                if target not in defs:
                    raise AssertionError(f"Dangling $ref target: {ref}")
            for val in node.values():
                walk(val)
        elif isinstance(node, list):
            for item in node:
                walk(item)

    walk(schema)


def check_pixel_rect(
    rect: Any, canvas: tuple[int, int] | None, label: str
) -> str | None:
    if not isinstance(rect, dict):
        return f"{label} must be an object"
    for key in ("x", "y", "width", "height"):
        if key not in rect or not is_strict_int(rect[key]):
            return f"{label}.{key} must be an integer"
    x = rect["x"]
    y = rect["y"]
    w = rect["width"]
    h = rect["height"]
    if x < 0 or y < 0 or w < 1 or h < 1:
        return f"{label} has out-of-range dimensions"
    if canvas is not None:
        canvas_w, canvas_h = canvas
        if x + w > canvas_w or y + h > canvas_h:
            return f"{label} exceeds PNG canvas ({canvas_w}x{canvas_h})"
    return None


def check_pixel_size(size: Any, label: str) -> str | None:
    if not isinstance(size, dict):
        return f"{label} must be an object"
    for key in ("width", "height"):
        if key not in size or not is_strict_int(size[key]) or size[key] < 1:
            return f"{label}.{key} must be an integer >= 1"
    return None


def check_environment(env: Any, label: str) -> str | None:
    if not isinstance(env, dict):
        return f"{label} must be an object"
    for str_key in ("hostOs", "simulatedPlatform", "device", "colorScheme", "locale"):
        if str_key in env:
            val = env[str_key]
            if not isinstance(val, str) or len(val) < 1:
                return f"{label}.{str_key} must be a non-empty string"
    for pos_key in ("devicePixelRatio", "textScaleFactor"):
        if pos_key in env:
            val = env[pos_key]
            if not is_finite_number(val) or val <= 0:
                return f"{label}.{pos_key} must be > 0"
    if "textDirection" in env and env["textDirection"] not in VALID_TEXT_DIRECTIONS:
        return f"{label}.textDirection must be 'ltr' or 'rtl'"
    return None


def check_extensions(ext: Any, label: str) -> str | None:
    if not isinstance(ext, dict):
        return f"{label} must be an object"
    for key in ext:
        if not isinstance(key, str) or len(key) < 1:
            return f"{label} keys must be non-empty strings"
    return None


def check_image_entry(
    entry: Any,
    canvas: tuple[int, int] | None,
    *,
    require_id: bool,
    require_bounds: bool,
    label: str,
) -> str | None:
    if not isinstance(entry, dict):
        return f"{label} must be an object"
    if require_id:
        eid = entry.get("id")
        if not isinstance(eid, str) or len(eid) < 1:
            return f"{label}.id is required and must be a non-empty string"
    elif "id" in entry:
        if not isinstance(entry["id"], str) or len(entry["id"]) < 1:
            return f"{label}.id must be a non-empty string"
    if "name" in entry and (not isinstance(entry["name"], str) or len(entry["name"]) < 1):
        return f"{label}.name must be a non-empty string"
    if "description" in entry and not isinstance(entry["description"], str):
        return f"{label}.description must be a string"
    if require_bounds and "bounds" not in entry:
        return f"{label}.bounds is required"
    if "bounds" in entry:
        err = check_pixel_rect(entry["bounds"], canvas, f"{label}.bounds")
        if err:
            return err
    if "environment" in entry:
        err = check_environment(entry["environment"], f"{label}.environment")
        if err:
            return err
    if "extensions" in entry:
        err = check_extensions(entry["extensions"], f"{label}.extensions")
        if err:
            return err
    return None


def validate_document(
    doc: dict[str, Any],
    *,
    canvas: tuple[int, int] | None,
    schema_validator: Any | None,
) -> str | None:
    schema_version = doc.get("schemaVersion")
    if not isinstance(schema_version, str) or not SEMVER_RE.match(schema_version):
        return "validation_error"
    if not V01_RE.match(schema_version):
        return "unsupported_version"

    if schema_validator is not None:
        errors = list(schema_validator.iter_errors(doc))
        if errors:
            return "validation_error"

    scene_type = doc.get("sceneType")
    if scene_type not in VALID_SCENE_TYPES:
        return "validation_error"

    allowed_arrays = {
        "golden": {"goldens"},
        "candidate": {"candidates"},
        "failure": {"passes", "failures"},
    }[scene_type]
    for arr_key in ("goldens", "candidates", "passes", "failures"):
        if arr_key in doc and arr_key not in allowed_arrays:
            return "validation_error"

    if "environment" in doc and check_environment(doc["environment"], "environment"):
        return "validation_error"
    if "extensions" in doc and check_extensions(doc["extensions"], "extensions"):
        return "validation_error"

    if scene_type in ("golden", "candidate"):
        key = "goldens" if scene_type == "golden" else "candidates"
        entries = doc.get(key)
        if entries is not None:
            if not isinstance(entries, list):
                return "validation_error"
            seen_ids: set[str] = set()
            require_bounds = len(entries) >= 2
            for idx, entry in enumerate(entries):
                err = check_image_entry(
                    entry,
                    canvas,
                    require_id=True,
                    require_bounds=require_bounds,
                    label=f"{key}[{idx}]",
                )
                if err:
                    return "validation_error"
                entry_id = entry["id"]
                if entry_id in seen_ids:
                    return "validation_error"
                seen_ids.add(entry_id)
    else:
        seen_ids = set()
        passes = doc.get("passes")
        if passes is not None:
            if not isinstance(passes, list):
                return "validation_error"
            for idx, entry in enumerate(passes):
                err = check_image_entry(
                    entry,
                    canvas,
                    require_id=True,
                    require_bounds=False,
                    label=f"passes[{idx}]",
                )
                if err:
                    return "validation_error"
                entry_id = entry["id"]
                if entry_id in seen_ids:
                    return "validation_error"
                seen_ids.add(entry_id)

        failures = doc.get("failures")
        if failures is not None:
            if not isinstance(failures, list):
                return "validation_error"
            for idx, failure in enumerate(failures):
                if not isinstance(failure, dict):
                    return "validation_error"
                fid = failure.get("id")
                if not isinstance(fid, str) or len(fid) < 1 or fid in seen_ids:
                    return "validation_error"
                seen_ids.add(fid)

                if "reason" in failure and failure["reason"] not in VALID_FAILURE_REASONS:
                    return "validation_error"
                if "diffPixels" in failure:
                    dp = failure["diffPixels"]
                    if not is_strict_int(dp) or dp < 0:
                        return "validation_error"
                if "totalPixels" in failure:
                    tp = failure["totalPixels"]
                    if not is_strict_int(tp) or tp < 1:
                        return "validation_error"
                if "diffPixels" in failure and "totalPixels" in failure:
                    if failure["diffPixels"] > failure["totalPixels"]:
                        return "validation_error"
                for ratio_key in ("diffRatio", "tolerance"):
                    if ratio_key in failure:
                        val = failure[ratio_key]
                        if not is_finite_number(val) or val < 0.0 or val > 1.0:
                            return "validation_error"
                for size_key in ("expectedSize", "actualSize"):
                    if size_key in failure and check_pixel_size(
                        failure[size_key], f"failures[{idx}].{size_key}"
                    ):
                        return "validation_error"
                for sub_key in ("golden", "candidate", "diffAbsolute", "diffRelative"):
                    if sub_key in failure:
                        err = check_image_entry(
                            failure[sub_key],
                            canvas,
                            require_id=False,
                            require_bounds=False,
                            label=f"failures[{idx}].{sub_key}",
                        )
                        if err:
                            return "validation_error"
                if "extensions" in failure and check_extensions(
                    failure["extensions"], f"failures[{idx}].extensions"
                ):
                    return "validation_error"

    return None


def parse_png(
    data: bytes, *, schema_validator: Any | None
) -> tuple[dict[str, Any] | None, str | None, tuple[int, int] | None, bool | None]:
    if len(data) < 8 or data[:8] != PNG_SIGNATURE:
        return None, "invalid_png", None, None

    pos = 8
    ihdr_dims: tuple[int, int] | None = None
    seen_iend = False
    first_chunk = True
    og_chunks: list[bytes] = []

    while pos < len(data):
        if pos + 12 > len(data):
            return None, "invalid_png", None, None
        length = int(struct.unpack(">I", data[pos : pos + 4])[0])
        if length > 0x7FFFFFFF:
            return None, "invalid_png", None, None
        chunk_type = data[pos + 4 : pos + 8]
        if pos + 12 + length > len(data):
            return None, "invalid_png", None, None
        chunk_data = data[pos + 8 : pos + 8 + length]
        stored_crc = int(
            struct.unpack(">I", data[pos + 8 + length : pos + 12 + length])[0]
        )
        pos += 12 + length

        if first_chunk:
            first_chunk = False
            if chunk_type != b"IHDR" or length != 13:
                return None, "invalid_png", None, None
            raw_w, raw_h = struct.unpack(">II", chunk_data[:8])
            width, height = int(raw_w), int(raw_h)
            if width < 1 or height < 1:
                return None, "invalid_png", None, None
            ihdr_dims = (width, height)

        if chunk_type == b"iTXt":
            nul = chunk_data.find(b"\x00")
            if nul != -1 and chunk_data[:nul] == KEYWORD:
                computed_crc = zlib.crc32(chunk_type + chunk_data) & 0xFFFFFFFF
                if stored_crc != computed_crc:
                    return None, "invalid_crc", None, None
                og_chunks.append(chunk_data)

        if chunk_type == b"IEND":
            if length != 0:
                return None, "invalid_png", None, None
            seen_iend = True
            break

    if ihdr_dims is None or not seen_iend:
        return None, "invalid_png", None, None
    if len(og_chunks) == 0:
        return None, None, ihdr_dims, None
    if len(og_chunks) > 1:
        return None, "duplicate_metadata", None, None

    cdata = og_chunks[0]
    nul1 = cdata.find(b"\x00")
    if nul1 + 3 > len(cdata):
        return None, "malformed_chunk", None, None
    comp_flag = cdata[nul1 + 1]
    comp_method = cdata[nul1 + 2]
    if comp_flag not in (0, 1) or comp_method != 0:
        return None, "malformed_chunk", None, None
    nul2 = cdata.find(b"\x00", nul1 + 3)
    if nul2 == -1:
        return None, "malformed_chunk", None, None
    nul3 = cdata.find(b"\x00", nul2 + 1)
    if nul3 == -1:
        return None, "malformed_chunk", None, None

    payload = cdata[nul3 + 1 :]
    compressed = comp_flag == 1
    if compressed:
        try:
            payload = zlib.decompress(payload)
        except zlib.error:
            return None, "decompression_error", None, None

    if payload.startswith(b"\xef\xbb\xbf"):
        return None, "invalid_json", None, None
    try:
        text = payload.decode("utf-8")
    except UnicodeDecodeError:
        return None, "invalid_json", None, None
    try:
        parsed = json.loads(text)
    except json.JSONDecodeError:
        return None, "invalid_json", None, None
    if not isinstance(parsed, dict):
        return None, "invalid_json", None, None

    err = validate_document(parsed, canvas=ihdr_dims, schema_validator=schema_validator)
    if err is not None:
        return None, err, None, None

    return parsed, None, ihdr_dims, compressed


def write_or_strip_png(
    data: bytes, doc: dict[str, Any] | None, *, compress: bool = False
) -> bytes:
    pos = 8
    out_chunks: list[bytes] = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        chunk_type = data[pos + 4 : pos + 8]
        chunk_data = data[pos + 8 : pos + 8 + length]
        raw = data[pos : pos + 12 + length]
        pos += 12 + length

        if chunk_type == b"iTXt":
            nul = chunk_data.find(b"\x00")
            if nul != -1 and chunk_data[:nul] == KEYWORD:
                continue

        if chunk_type == b"IEND":
            if doc is not None:
                payload = json.dumps(
                    doc, ensure_ascii=False, separators=(",", ":")
                ).encode("utf-8")
                if compress:
                    payload = zlib.compress(payload)
                    header = KEYWORD + b"\x00\x01\x00\x00\x00"
                else:
                    header = KEYWORD + b"\x00\x00\x00\x00\x00"
                body = header + payload
                crc = zlib.crc32(b"iTXt" + body) & 0xFFFFFFFF
                out_chunks.append(
                    struct.pack(">I", len(body))
                    + b"iTXt"
                    + body
                    + struct.pack(">I", crc)
                )
            out_chunks.append(raw)
            break

        out_chunks.append(raw)

    return PNG_SIGNATURE + b"".join(out_chunks)


def subset_match(expected: Any, actual: Any) -> bool:
    if isinstance(expected, dict):
        if not isinstance(actual, dict):
            return False
        return all(
            key in actual and subset_match(val, actual[key])
            for key, val in expected.items()
        )
    if isinstance(expected, list):
        if not isinstance(actual, list) or len(expected) != len(actual):
            return False
        return all(subset_match(e, a) for e, a in zip(expected, actual))
    return bool(expected == actual)


def verify_spec_examples(schema_validator: Any | None) -> int:
    spec_text = SPEC_PATH.read_text(encoding="utf-8")
    blocks = JSON_FENCE_RE.findall(spec_text)
    if not blocks:
        raise AssertionError("No fenced JSON examples found in spec/SPEC.md.")

    for idx, block in enumerate(blocks, start=1):
        parsed = json.loads(block)
        if not isinstance(parsed, dict):
            raise AssertionError(f"spec/SPEC.md JSON example #{idx} is not an object.")
        err = validate_document(
            parsed, canvas=None, schema_validator=schema_validator
        )
        if err is not None:
            raise AssertionError(
                f"spec/SPEC.md JSON example #{idx} failed validation: {err}"
            )
    return len(blocks)


def verify_conformance_suite(schema_validator: Any | None) -> dict[str, int]:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    referenced: set[Path] = set()

    for case in manifest["plain"]:
        path = CONFORMANCE_DIR / case["file"]
        referenced.add(path.resolve())
        doc, err, dims, _ = parse_png(
            path.read_bytes(), schema_validator=schema_validator
        )
        if err is not None or doc is not None:
            raise AssertionError(f"plain/{case['id']} failed: doc={doc}, err={err}")
        if dims != (case["width"], case["height"]):
            raise AssertionError(f"plain/{case['id']} dimension mismatch: {dims}")

    for case in manifest["valid"]:
        path = CONFORMANCE_DIR / case["file"]
        referenced.add(path.resolve())
        doc, err, dims, compressed = parse_png(
            path.read_bytes(), schema_validator=schema_validator
        )
        if err is not None or doc is None:
            raise AssertionError(f"valid/{case['id']} failed: err={err}")
        if dims != (case["width"], case["height"]):
            raise AssertionError(f"valid/{case['id']} dimension mismatch: {dims}")
        if compressed != case["compressed"]:
            raise AssertionError(
                f"valid/{case['id']} compressed mismatch: got {compressed}"
            )
        if case.get("hasUnknownFields"):
            if not subset_match(case["expected"], doc):
                raise AssertionError(f"valid/{case['id']} subset mismatch")
        elif doc != case["expected"]:
            raise AssertionError(f"valid/{case['id']} exact document mismatch")

    for case in manifest["invalid"]:
        path = CONFORMANCE_DIR / case["file"]
        referenced.add(path.resolve())
        _, err, _, _ = parse_png(
            path.read_bytes(), schema_validator=schema_validator
        )
        if err != case["expectedError"]:
            raise AssertionError(
                f"invalid/{case['id']}: expected {case['expectedError']}, got {err}"
            )

    for case in manifest["roundTrip"]:
        base_path = CONFORMANCE_DIR / case["baseFile"]
        base_bytes = base_path.read_bytes()
        written = write_or_strip_png(
            base_bytes, case["document"], compress=case["compress"]
        )
        doc, err, _, compressed = parse_png(
            written, schema_validator=schema_validator
        )
        if err is not None or doc != case["document"]:
            raise AssertionError(
                f"roundTrip/{case['id']} readback failed: err={err}"
            )
        if compressed != case["compress"]:
            raise AssertionError(
                f"roundTrip/{case['id']} compression flag mismatch"
            )
        stripped = write_or_strip_png(written, None)
        doc2, err2, _, _ = parse_png(
            stripped, schema_validator=schema_validator
        )
        if err2 is not None or doc2 is not None:
            raise AssertionError(f"roundTrip/{case['id']} strip failed: err={err2}")
        if case["expectStripEqualsBase"] and stripped != base_bytes:
            raise AssertionError(
                f"roundTrip/{case['id']} stripped bytes did not match baseFile"
            )

    on_disk = {p.resolve() for p in CONFORMANCE_DIR.glob("fixtures/**/*.png")}
    if referenced != on_disk:
        diff = sorted(str(p) for p in (referenced ^ on_disk))
        raise AssertionError(f"Unaccounted or missing fixture files: {diff}")

    return {
        "plain": len(manifest["plain"]),
        "valid": len(manifest["valid"]),
        "invalid": len(manifest["invalid"]),
        "roundTrip": len(manifest["roundTrip"]),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Verify OpenGolden schema, spec examples, and conformance suite."
    )
    parser.add_argument(
        "--require-jsonschema",
        action="store_true",
        help="Fail if the third-party 'jsonschema' package is not installed.",
    )
    args = parser.parse_args(argv)

    schema = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
    verify_schema_refs(schema)
    schema_validator = load_jsonschema_validator(
        schema, require=args.require_jsonschema
    )

    spec_example_count = verify_spec_examples(schema_validator)
    counts = verify_conformance_suite(schema_validator)

    mode = "Draft 2020-12 jsonschema + semantic" if schema_validator else "stdlib semantic"
    print(f"Schema validation ({mode}): PASS")
    print(f"SPEC.md JSON examples: {spec_example_count} PASS")
    print(
        "Conformance suite: "
        f"{counts['plain']} plain, "
        f"{counts['valid']} valid, "
        f"{counts['invalid']} invalid, "
        f"{counts['roundTrip']} roundTrip — ALL PASS"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
