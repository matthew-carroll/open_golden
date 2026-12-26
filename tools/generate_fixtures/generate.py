#!/usr/bin/env python3
"""Deterministic generator for the OpenGolden v0.1.0 binary conformance suite.

Uses only the Python standard library so fixtures can be reproduced byte-for-byte
on any machine without third-party dependencies.

Usage:
    python3 tools/generate_fixtures/generate.py
"""

from __future__ import annotations

import json
import struct
import zlib
from pathlib import Path
from typing import Any

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
KEYWORD = b"opengolden"

REPO_ROOT = Path(__file__).resolve().parents[2]
CONFORMANCE_DIR = REPO_ROOT / "conformance"
FIXTURES_DIR = CONFORMANCE_DIR / "fixtures"
PLAIN_DIR = FIXTURES_DIR / "plain"
VALID_DIR = FIXTURES_DIR / "valid"
INVALID_DIR = FIXTURES_DIR / "invalid"


def make_chunk(chunk_type: bytes, data: bytes, *, crc_override: int | None = None) -> bytes:
    assert len(chunk_type) == 4
    crc = crc_override if crc_override is not None else (zlib.crc32(chunk_type + data) & 0xFFFFFFFF)
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def make_ihdr(width: int, height: int) -> bytes:
    # 8-bit grayscale (color type 0), compression 0, filter 0, interlace 0
    data = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    return make_chunk(b"IHDR", data)


def make_idat(width: int, height: int) -> bytes:
    # Minimal valid zlib-compressed scanlines (all zeros, filter byte 0 per row)
    raw = b"\x00" * ((width + 1) * height) if width > 0 and height > 0 else b"\x00"
    compressed = zlib.compress(raw, level=9)
    return make_chunk(b"IDAT", compressed)


def make_iend() -> bytes:
    return make_chunk(b"IEND", b"")


def make_plain_png(width: int, height: int, extra_chunks: list[bytes] | None = None) -> bytes:
    parts = [PNG_SIGNATURE, make_ihdr(width, height)]
    if extra_chunks:
        parts.extend(extra_chunks)
    parts.append(make_idat(width, height))
    parts.append(make_iend())
    return b"".join(parts)


def make_itxt_chunk(
    keyword: bytes,
    text_bytes: bytes,
    *,
    compression_flag: int = 0,
    compression_method: int = 0,
    language_tag: bytes = b"",
    translated_keyword: bytes = b"",
    crc_override: int | None = None,
) -> bytes:
    payload = (
        zlib.compress(text_bytes, level=9)
        if compression_flag == 1 and compression_method == 0
        else text_bytes
    )
    data = (
        keyword
        + b"\x00"
        + bytes([compression_flag, compression_method])
        + language_tag
        + b"\x00"
        + translated_keyword
        + b"\x00"
        + payload
    )
    return make_chunk(b"iTXt", data, crc_override=crc_override)


def make_opengolden_chunk(
    doc: Any,
    *,
    compress: bool = False,
    pretty: bool = False,
    language_tag: bytes = b"",
    translated_keyword: bytes = b"",
    crc_override: int | None = None,
) -> bytes:
    if pretty:
        json_text = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    else:
        json_text = json.dumps(doc, ensure_ascii=False, separators=(",", ":"))
    return make_itxt_chunk(
        KEYWORD,
        json_text.encode("utf-8"),
        compression_flag=1 if compress else 0,
        compression_method=0,
        language_tag=language_tag,
        translated_keyword=translated_keyword,
        crc_override=crc_override,
    )


def make_png_with_chunks(
    width: int,
    height: int,
    *,
    before_idat: list[bytes] | None = None,
    after_idat: list[bytes] | None = None,
    include_iend: bool = True,
) -> bytes:
    parts = [PNG_SIGNATURE, make_ihdr(width, height)]
    if before_idat:
        parts.extend(before_idat)
    parts.append(make_idat(width, height))
    if after_idat:
        parts.extend(after_idat)
    if include_iend:
        parts.append(make_iend())
    return b"".join(parts)


def write_fixture(path: Path, data: bytes) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return path.relative_to(CONFORMANCE_DIR).as_posix()


def build_other_ancillary_chunks() -> list[bytes]:
    """Ancillary non-opengolden chunks to test skipping and byte-for-byte preservation."""
    srgb = make_chunk(b"sRGB", b"\x00")
    phys = make_chunk(b"pHYs", struct.pack(">IIB", 2835, 2835, 1))
    # tEXt with Latin-1 byte (0xE9 = 'é') that is NOT valid UTF-8
    text_latin1 = make_chunk(b"tEXt", b"Author\x00Jos\xe9")
    # zTXt compressed chunk
    ztxt = make_chunk(b"zTXt", b"Software\x00\x00" + zlib.compress(b"OpenGolden Fixture Gen", level=9))
    # Unrelated iTXt chunks, including wrong-case "OpenGolden" and prior-art keyword
    itxt_comment = make_itxt_chunk(b"Comment", b"Unrelated UTF-8 comment", compression_flag=0)
    itxt_prior_art = make_itxt_chunk(
        b"flutter_test_goldens",
        b'{"description":"prior art","images":[]}',
        compression_flag=0,
    )
    itxt_wrong_case = make_itxt_chunk(
        b"OpenGolden",
        b"not-json-and-wrong-case-keyword",
        compression_flag=0,
    )
    # Other iTXt chunk with non-UTF-8 raw payload (must be ignored because keyword != "opengolden")
    itxt_other_bad_bytes = make_chunk(b"iTXt", b"OtherBinary\x00\x00\x00\x00\x00\xff\xfe\xfd")
    return [
        srgb,
        phys,
        text_latin1,
        ztxt,
        itxt_comment,
        itxt_prior_art,
        itxt_wrong_case,
        itxt_other_bad_bytes,
    ]


def generate() -> dict[str, Any]:
    # Clean existing fixture PNGs so deleted cases don't linger.
    for directory in (PLAIN_DIR, VALID_DIR, INVALID_DIR):
        directory.mkdir(parents=True, exist_ok=True)
        for existing in directory.glob("*.png"):
            existing.unlink()

    manifest: dict[str, Any] = {
        "specVersion": "0.1.0",
        "plain": [],
        "valid": [],
        "invalid": [],
        "roundTrip": [],
    }

    # ------------------------------------------------------------------
    # 1. Plain PNGs (valid PNGs with zero "opengolden" chunks)
    # ------------------------------------------------------------------
    plain_cases: list[tuple[str, str, int, int, bytes]] = [
        (
            "minimal_1x1",
            "Minimal 1x1 grayscale PNG with no OpenGolden metadata.",
            1,
            1,
            make_plain_png(1, 1),
        ),
        (
            "with_other_chunks",
            "100x80 PNG containing sRGB, pHYs, Latin-1 tEXt, zTXt, and non-opengolden iTXt chunks (including wrong-case 'OpenGolden').",
            100,
            80,
            make_plain_png(100, 80, build_other_ancillary_chunks()),
        ),
    ]

    for case_id, desc, w, h, data in plain_cases:
        rel = write_fixture(PLAIN_DIR / f"{case_id}.png", data)
        manifest["plain"].append(
            {
                "id": case_id,
                "file": rel,
                "description": desc,
                "width": w,
                "height": h,
            }
        )

    # ------------------------------------------------------------------
    # 2. Valid OpenGolden PNGs
    # ------------------------------------------------------------------
    doc_minimal_golden = {
        "schemaVersion": "0.1.0",
        "sceneType": "golden",
    }

    doc_single_candidate = {
        "schemaVersion": "0.1.0",
        "sceneType": "candidate",
        "name": "Primary Checkout Button",
        "description": "Default state of primary CTA button",
        "createdAt": "2026-01-15T12:00:00Z",
        "generator": {
            "name": "playwright",
            "version": "1.52.0",
            "framework": "web",
            "frameworkVersion": "chromium-134",
        },
        "testCase": {
            "file": "tests/checkout/button.spec.ts",
            "suite": "CheckoutButton",
            "name": "renders primary CTA",
        },
        "environment": {
            "hostOs": "linux",
            "simulatedPlatform": "web",
            "device": "Desktop 1440p",
            "devicePixelRatio": 2.0,
            "colorScheme": "light",
            "locale": "en-US",
            "textDirection": "ltr",
            "textScaleFactor": 1.0,
        },
    }

    doc_gallery_golden = {
        "schemaVersion": "0.1.0",
        "sceneType": "golden",
        "name": "Login Screen States — ログイン",
        "description": "Default and error states across light/dark themes ✨",
        "generator": {
            "name": "flutter_test_goldens",
            "version": "0.2.0",
            "framework": "flutter",
            "frameworkVersion": "3.29.0",
        },
        "testCase": {
            "file": "test/auth/login_golden_test.dart",
            "suite": "LoginScreen",
            "name": "renders light and dark states",
        },
        "environment": {
            "hostOs": "macos",
            "devicePixelRatio": 3.0,
            "locale": "en-US",
        },
        "goldens": [
            {
                "id": "ios_light_default",
                "name": "iOS Light",
                "description": "iOS light theme default state",
                "bounds": {"x": 24, "y": 24, "width": 390, "height": 844},
                "environment": {
                    "simulatedPlatform": "ios",
                    "device": "iPhone 16 Pro",
                    "colorScheme": "light",
                },
                "extensions": {
                    "com.example.ui": {"variant": "default", "count": 1},
                },
            },
            {
                "id": "android_dark_error",
                "name": "Android Dark Error",
                "description": "Android dark theme invalid credentials state",
                "bounds": {"x": 438, "y": 24, "width": 412, "height": 915},
                "environment": {
                    "simulatedPlatform": "android",
                    "device": "Pixel 9",
                    "colorScheme": "dark",
                    "textDirection": "rtl",
                    "textScaleFactor": 1.5,
                },
            },
        ],
        "extensions": {
            "dev.flutter.flutter_test_goldens": {
                "theme": "standard",
                "pixelSnapped": True,
            }
        },
    }

    doc_candidate_gallery_exact = {
        "schemaVersion": "0.1.0",
        "sceneType": "candidate",
        "name": "Tiled Candidate Pair",
        "candidates": [
            {
                "id": "left",
                "bounds": {"x": 0, "y": 0, "width": 32, "height": 48},
            },
            {
                "id": "right",
                "bounds": {"x": 32, "y": 0, "width": 32, "height": 48},
            },
        ],
    }

    doc_failure_scene = {
        "schemaVersion": "0.1.0",
        "sceneType": "failure",
        "name": "Login Screen States (Failure)",
        "environment": {
            "devicePixelRatio": 3.0,
            "locale": "en-US",
        },
        "passes": [
            {
                "id": "android_dark_error",
                "description": "Android dark theme invalid credentials state",
            },
            {
                "id": "web_light_painted_pass",
                "bounds": {"x": 840, "y": 48, "width": 120, "height": 200},
            },
        ],
        "failures": [
            {
                "id": "ios_light_default",
                "name": "iOS Light",
                "description": "iOS light theme default state",
                "reason": "pixel_mismatch",
                "diffPixels": 142,
                "totalPixels": 329160,
                "diffRatio": 0.0004314,
                "tolerance": 0.0,
                "expectedSize": {"width": 390, "height": 844},
                "actualSize": {"width": 390, "height": 844},
                "message": "142 pixels differed (0.04%)",
                "golden": {
                    "bounds": {"x": 24, "y": 48, "width": 390, "height": 844},
                    "environment": {
                        "hostOs": "macos",
                        "simulatedPlatform": "ios",
                        "colorScheme": "light",
                    },
                },
                "candidate": {
                    "bounds": {"x": 418, "y": 48, "width": 390, "height": 844},
                    "environment": {
                        "hostOs": "linux",
                        "simulatedPlatform": "ios",
                        "colorScheme": "light",
                    },
                },
                "diffAbsolute": {
                    "bounds": {"x": 24, "y": 896, "width": 390, "height": 844},
                },
                "diffRelative": {
                    "bounds": {"x": 418, "y": 896, "width": 390, "height": 844},
                },
                "extensions": {
                    "io.goldeneye.triage": {"suspectedCause": "font_rasterization"},
                },
            }
        ],
    }

    # Forward-compatibility document embedded in PNG includes unknown fields + $schema;
    # expected holds the known v0.1 fields for typed comparisons.
    doc_forward_compat_embedded = {
        "$schema": "https://opengolden.org/schemas/v0.1/opengolden.schema.json",
        "schemaVersion": "0.1.9",
        "sceneType": "golden",
        "name": "Forward Compatible Scene",
        "futureRootField": {"nested": [1, 2, 3]},
        "environment": {
            "hostOs": "macos",
            "futureEnvField": "ignored-by-0.1.0",
        },
        "goldens": [
            {
                "id": "main",
                "bounds": {"x": 0, "y": 0, "width": 16, "height": 16},
                "futureEntryField": True,
            }
        ],
    }
    doc_forward_compat_expected = {
        "schemaVersion": "0.1.9",
        "sceneType": "golden",
        "name": "Forward Compatible Scene",
        "environment": {
            "hostOs": "macos",
        },
        "goldens": [
            {
                "id": "main",
                "bounds": {"x": 0, "y": 0, "width": 16, "height": 16},
            }
        ],
    }

    doc_before_idat = {
        "schemaVersion": "0.1.0",
        "sceneType": "golden",
        "name": "Chunk Before IDAT",
        "description": "Pretty-printed JSON with non-empty iTXt languageTag and translatedKeyword.",
    }

    doc_single_golden_no_bounds = {
        "schemaVersion": "0.1.0",
        "sceneType": "golden",
        "goldens": [
            {
                "id": "full_canvas",
                "description": "Single entry omitting bounds defaults to full canvas",
            }
        ],
    }

    valid_cases: list[dict[str, Any]] = [
        {
            "id": "minimal_golden",
            "description": "Minimal uncompressed single-shot golden.",
            "width": 10,
            "height": 10,
            "compressed": False,
            "expected": doc_minimal_golden,
            "bytes": make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk(doc_minimal_golden, compress=False)],
            ),
        },
        {
            "id": "single_candidate_compressed",
            "description": "Zlib-compressed single-shot candidate with generator, testCase, environment, and createdAt.",
            "width": 32,
            "height": 32,
            "compressed": True,
            "expected": doc_single_candidate,
            "bytes": make_png_with_chunks(
                32,
                32,
                after_idat=[make_opengolden_chunk(doc_single_candidate, compress=True)],
            ),
        },
        {
            "id": "gallery_golden",
            "description": "Multi-image golden gallery with per-image environment overrides, extensions, and multi-byte UTF-8 text.",
            "width": 900,
            "height": 1000,
            "compressed": False,
            "expected": doc_gallery_golden,
            "bytes": make_png_with_chunks(
                900,
                1000,
                after_idat=[make_opengolden_chunk(doc_gallery_golden, compress=False)],
            ),
        },
        {
            "id": "candidate_gallery_exact_bounds",
            "description": "Compressed 2-image candidate gallery whose bounds fit flush against the 64x48 canvas edges.",
            "width": 64,
            "height": 48,
            "compressed": True,
            "expected": doc_candidate_gallery_exact,
            "bytes": make_png_with_chunks(
                64,
                48,
                after_idat=[make_opengolden_chunk(doc_candidate_gallery_exact, compress=True)],
            ),
        },
        {
            "id": "failure_scene",
            "description": "Failure scene with passes (unpainted and painted) and a failure comparing macOS golden vs Linux candidate with diffAbsolute and diffRelative.",
            "width": 1000,
            "height": 1800,
            "compressed": False,
            "expected": doc_failure_scene,
            "bytes": make_png_with_chunks(
                1000,
                1800,
                after_idat=[make_opengolden_chunk(doc_failure_scene, compress=False)],
            ),
        },
        {
            "id": "forward_compat_0_1_patch",
            "description": "Forward-compatible 0.1.9 patch version with $schema and unrecognized properties on root, environment, and goldens[0].",
            "width": 32,
            "height": 32,
            "compressed": False,
            "hasUnknownFields": True,
            "expected": doc_forward_compat_expected,
            "bytes": make_png_with_chunks(
                32,
                32,
                after_idat=[make_opengolden_chunk(doc_forward_compat_embedded, compress=False)],
            ),
        },
        {
            "id": "chunk_before_idat_and_lang_tag",
            "description": "OpenGolden chunk placed before IDAT, pretty-printed JSON, non-empty languageTag and UTF-8 translatedKeyword, alongside non-opengolden chunks.",
            "width": 20,
            "height": 20,
            "compressed": False,
            "expected": doc_before_idat,
            "bytes": make_png_with_chunks(
                20,
                20,
                before_idat=[
                    *build_other_ancillary_chunks()[:4],
                    make_opengolden_chunk(
                        doc_before_idat,
                        compress=False,
                        pretty=True,
                        language_tag=b"en-US",
                        translated_keyword="ゴールデン".encode("utf-8"),
                    ),
                ],
                after_idat=build_other_ancillary_chunks()[4:],
            ),
        },
        {
            "id": "single_golden_without_bounds",
            "description": "Single-entry goldens array omitting bounds (defaults to full PNG canvas).",
            "width": 24,
            "height": 24,
            "compressed": False,
            "expected": doc_single_golden_no_bounds,
            "bytes": make_png_with_chunks(
                24,
                24,
                after_idat=[make_opengolden_chunk(doc_single_golden_no_bounds, compress=False)],
            ),
        },
    ]

    for case in valid_cases:
        rel = write_fixture(VALID_DIR / f"{case['id']}.png", case["bytes"])
        entry: dict[str, Any] = {
            "id": case["id"],
            "file": rel,
            "description": case["description"],
            "width": case["width"],
            "height": case["height"],
            "compressed": case["compressed"],
            "expected": case["expected"],
        }
        if case.get("hasUnknownFields"):
            entry["hasUnknownFields"] = True
        manifest["valid"].append(entry)

    # ------------------------------------------------------------------
    # 3. Invalid PNGs and invalid OpenGolden metadata
    # ------------------------------------------------------------------
    minimal_bytes = json.dumps(doc_minimal_golden, separators=(",", ":")).encode("utf-8")
    valid_og_chunk = make_opengolden_chunk(doc_minimal_golden)
    # Flip lowest bit of CRC-32
    good_crc = struct.unpack(">I", valid_og_chunk[-4:])[0]
    bad_crc_chunk = valid_og_chunk[:-4] + struct.pack(">I", good_crc ^ 0x00000001)

    # Truncated chunk: valid PNG header + IHDR + chunk claiming length 9999 with only 4 bytes left
    truncated_png = (
        PNG_SIGNATURE
        + make_ihdr(10, 10)
        + struct.pack(">I", 9999)
        + b"iTXt"
        + b"open"
    )

    # Missing IHDR: PNG signature followed directly by IDAT + IEND
    missing_ihdr_png = PNG_SIGNATURE + make_idat(1, 1) + make_iend()

    # IHDR with zero width
    zero_dim_ihdr_png = PNG_SIGNATURE + make_ihdr(0, 10) + make_idat(1, 1) + make_iend()

    # Missing IEND
    missing_iend_png = make_png_with_chunks(10, 10, after_idat=[valid_og_chunk], include_iend=False)

    # Invalid compression flag (2)
    bad_comp_flag_chunk = make_itxt_chunk(KEYWORD, minimal_bytes, compression_flag=2, compression_method=0)

    # Invalid compression method (1) with compression flag 1
    bad_comp_method_data = KEYWORD + b"\x00\x01\x01\x00\x00" + zlib.compress(minimal_bytes)
    bad_comp_method_chunk = make_chunk(b"iTXt", bad_comp_method_data)

    # Truncated iTXt header (missing language tag & translated keyword null terminators)
    truncated_itxt_chunk = make_chunk(b"iTXt", KEYWORD + b"\x00\x00")

    # Corrupt zlib stream (compressionFlag=1, compressionMethod=0, garbage payload)
    corrupt_zlib_data = KEYWORD + b"\x00\x01\x00\x00\x00" + b"\x78\x9c\xff\xff\x00\x00"
    corrupt_zlib_chunk = make_chunk(b"iTXt", corrupt_zlib_data)

    # Invalid UTF-8 bytes
    invalid_utf8_chunk = make_itxt_chunk(KEYWORD, b'{"schemaVersion":"0.1.0","name":"\xff\xfe"}')

    # UTF-8 BOM prefix
    utf8_bom_chunk = make_itxt_chunk(KEYWORD, b"\xef\xbb\xbf" + minimal_bytes)

    # Malformed JSON syntax
    malformed_json_chunk = make_itxt_chunk(KEYWORD, b'{"schemaVersion":"0.1.0",')

    # JSON root is an array instead of object
    json_root_array_chunk = make_itxt_chunk(KEYWORD, b'["not","an","object"]')

    invalid_cases: list[tuple[str, str, str, bytes]] = [
        # Wire-level PNG framing
        (
            "not_a_png",
            "invalid_png",
            "Input does not start with the 8-byte PNG signature.",
            b"NOT_A_PNG_FILE_AT_ALL",
        ),
        (
            "truncated_chunk",
            "invalid_png",
            "Chunk header declares more bytes than remain in the file.",
            truncated_png,
        ),
        (
            "missing_ihdr",
            "invalid_png",
            "First chunk after PNG signature is IDAT instead of IHDR.",
            missing_ihdr_png,
        ),
        (
            "zero_dimension_ihdr",
            "invalid_png",
            "IHDR chunk declares width == 0.",
            zero_dim_ihdr_png,
        ),
        (
            "missing_iend",
            "invalid_png",
            "Valid chunks but missing terminating IEND chunk.",
            missing_iend_png,
        ),
        # Chunk integrity & encoding
        (
            "bad_crc",
            "invalid_crc",
            "OpenGolden iTXt chunk has a corrupted CRC-32.",
            make_png_with_chunks(10, 10, after_idat=[bad_crc_chunk]),
        ),
        (
            "bad_compression_flag",
            "malformed_chunk",
            "OpenGolden iTXt chunk has invalid compressionFlag == 2.",
            make_png_with_chunks(10, 10, after_idat=[bad_comp_flag_chunk]),
        ),
        (
            "bad_compression_method",
            "malformed_chunk",
            "OpenGolden iTXt chunk has non-zero compressionMethod == 1.",
            make_png_with_chunks(10, 10, after_idat=[bad_comp_method_chunk]),
        ),
        (
            "truncated_itxt_header",
            "malformed_chunk",
            "OpenGolden iTXt chunk ends before languageTag and translatedKeyword null terminators.",
            make_png_with_chunks(10, 10, after_idat=[truncated_itxt_chunk]),
        ),
        (
            "corrupt_zlib",
            "decompression_error",
            "OpenGolden iTXt chunk has compressionFlag == 1 with corrupted zlib data.",
            make_png_with_chunks(10, 10, after_idat=[corrupt_zlib_chunk]),
        ),
        (
            "duplicate_chunks",
            "duplicate_metadata",
            "PNG contains two 'opengolden' iTXt chunks.",
            make_png_with_chunks(10, 10, after_idat=[valid_og_chunk, valid_og_chunk]),
        ),
        (
            "invalid_utf8",
            "invalid_json",
            "OpenGolden iTXt payload contains invalid UTF-8 byte sequences.",
            make_png_with_chunks(10, 10, after_idat=[invalid_utf8_chunk]),
        ),
        (
            "utf8_bom",
            "invalid_json",
            "OpenGolden iTXt payload starts with a forbidden UTF-8 BOM.",
            make_png_with_chunks(10, 10, after_idat=[utf8_bom_chunk]),
        ),
        (
            "malformed_json",
            "invalid_json",
            "OpenGolden iTXt payload is syntactically invalid JSON.",
            make_png_with_chunks(10, 10, after_idat=[malformed_json_chunk]),
        ),
        (
            "json_root_array",
            "invalid_json",
            "OpenGolden iTXt JSON root is an array rather than an object.",
            make_png_with_chunks(10, 10, after_idat=[json_root_array_chunk]),
        ),
        # Schema versioning
        (
            "unsupported_version_0_2_0",
            "unsupported_version",
            "Breaking pre-1.0 minor version 0.2.0 must be rejected by v0.1 readers.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk({"schemaVersion": "0.2.0", "sceneType": "golden"})],
            ),
        ),
        (
            "unsupported_version_1_0_0",
            "unsupported_version",
            "Major version 1.0.0 must be rejected by v0.1 readers.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk({"schemaVersion": "1.0.0", "sceneType": "golden"})],
            ),
        ),
        # Schema, semantic, and canvas bounds validation
        (
            "malformed_version_string",
            "validation_error",
            "schemaVersion '0.1' is not valid 3-part SemVer.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk({"schemaVersion": "0.1", "sceneType": "golden"})],
            ),
        ),
        (
            "missing_scene_type",
            "validation_error",
            "Required root property 'sceneType' is missing.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk({"schemaVersion": "0.1.0"})],
            ),
        ),
        (
            "invalid_scene_type",
            "validation_error",
            "sceneType 'snapshot' is not one of golden, candidate, failure.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[make_opengolden_chunk({"schemaVersion": "0.1.0", "sceneType": "snapshot"})],
            ),
        ),
        (
            "mismatched_scene_array",
            "validation_error",
            "sceneType 'golden' must not contain 'failures' array.",
            make_png_with_chunks(
                10,
                10,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "failures": [{"id": "a"}],
                        }
                    )
                ],
            ),
        ),
        (
            "gallery_missing_bounds",
            "validation_error",
            "goldens array with >= 2 entries must specify bounds on every entry.",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "goldens": [
                                {"id": "a", "bounds": {"x": 0, "y": 0, "width": 10, "height": 10}},
                                {"id": "b"},
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "missing_golden_id",
            "validation_error",
            "Entry in goldens array is missing required 'id'.",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "goldens": [
                                {"bounds": {"x": 0, "y": 0, "width": 10, "height": 10}},
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "duplicate_golden_ids",
            "validation_error",
            "goldens array contains duplicate entry id 'dup'.",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "goldens": [
                                {"id": "dup", "bounds": {"x": 0, "y": 0, "width": 10, "height": 10}},
                                {"id": "dup", "bounds": {"x": 20, "y": 0, "width": 10, "height": 10}},
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "duplicate_pass_failure_ids",
            "validation_error",
            "Failure scene reuses id 'shared' across both passes and failures.",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "failure",
                            "passes": [{"id": "shared"}],
                            "failures": [{"id": "shared", "reason": "pixel_mismatch"}],
                        }
                    )
                ],
            ),
        ),
        (
            "bounds_out_of_canvas",
            "validation_error",
            "goldens[0].bounds extends past PNG width (80 + 21 > 100).",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "goldens": [
                                {"id": "overflow", "bounds": {"x": 80, "y": 0, "width": 21, "height": 10}},
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "failure_subimage_out_of_canvas",
            "validation_error",
            "failures[0].candidate.bounds extends past PNG height (90 + 11 > 100).",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "failure",
                            "failures": [
                                {
                                    "id": "btn",
                                    "candidate": {
                                        "bounds": {"x": 0, "y": 90, "width": 10, "height": 11},
                                    },
                                }
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "non_integer_bounds",
            "validation_error",
            "PixelRect coordinate x is a fractional float (1.5) instead of an integer.",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "golden",
                            "goldens": [
                                {"id": "frac", "bounds": {"x": 1.5, "y": 0, "width": 10, "height": 10}},
                            ],
                        }
                    )
                ],
            ),
        ),
        (
            "diff_pixels_exceeds_total",
            "validation_error",
            "FailureEntry has diffPixels (101) > totalPixels (100).",
            make_png_with_chunks(
                100,
                100,
                after_idat=[
                    make_opengolden_chunk(
                        {
                            "schemaVersion": "0.1.0",
                            "sceneType": "failure",
                            "failures": [
                                {
                                    "id": "bad_counts",
                                    "reason": "pixel_mismatch",
                                    "diffPixels": 101,
                                    "totalPixels": 100,
                                }
                            ],
                        }
                    )
                ],
            ),
        ),
    ]

    for case_id, expected_error, desc, data in invalid_cases:
        rel = write_fixture(INVALID_DIR / f"{case_id}.png", data)
        manifest["invalid"].append(
            {
                "id": case_id,
                "file": rel,
                "expectedError": expected_error,
                "description": desc,
            }
        )

    # ------------------------------------------------------------------
    # 4. Round-trip / mutation test scenarios
    # ------------------------------------------------------------------
    manifest["roundTrip"] = [
        {
            "id": "write_uncompressed_and_strip_preserves_chunks",
            "baseFile": "fixtures/plain/with_other_chunks.png",
            "document": {
                "schemaVersion": "0.1.0",
                "sceneType": "golden",
                "name": "Round-trip Uncompressed",
                "goldens": [
                    {"id": "a", "bounds": {"x": 0, "y": 0, "width": 50, "height": 40}},
                    {"id": "b", "bounds": {"x": 50, "y": 40, "width": 50, "height": 40}},
                ],
            },
            "compress": False,
            "expectStripEqualsBase": True,
        },
        {
            "id": "write_compressed_and_strip_preserves_chunks",
            "baseFile": "fixtures/plain/with_other_chunks.png",
            "document": {
                "schemaVersion": "0.1.0",
                "sceneType": "candidate",
                "name": "Round-trip Compressed",
                "environment": {"hostOs": "linux", "simulatedPlatform": "ios"},
            },
            "compress": True,
            "expectStripEqualsBase": True,
        },
        {
            "id": "replace_existing_metadata_without_duplicating",
            "baseFile": "fixtures/valid/chunk_before_idat_and_lang_tag.png",
            "document": {
                "schemaVersion": "0.1.0",
                "sceneType": "golden",
                "name": "Replaced Metadata",
            },
            "compress": False,
            "expectStripEqualsBase": False,
        },
    ]

    manifest_path = CONFORMANCE_DIR / "tests.json"
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return manifest


if __name__ == "__main__":
    result = generate()
    print(
        f"Generated conformance suite v{result['specVersion']}: "
        f"{len(result['plain'])} plain, "
        f"{len(result['valid'])} valid, "
        f"{len(result['invalid'])} invalid, "
        f"{len(result['roundTrip'])} round-trip cases."
    )
