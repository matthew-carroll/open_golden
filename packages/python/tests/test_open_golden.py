"""Unit tests for open_golden models, validation edge cases, safety, and I/O."""

from __future__ import annotations

import math
import tempfile
import unittest
import zlib
from pathlib import Path
from typing import Any

import open_golden
from open_golden import (
    DecompressionError,
    DuplicateMetadataError,
    Environment,
    FailureEntry,
    FailureReason,
    Generator,
    ImageEntry,
    InvalidJsonError,
    InvalidPngError,
    OpenGoldenDocument,
    PixelRect,
    PixelSize,
    SceneType,
    TestCase,
    TextDirection,
    UnsupportedVersionError,
    ValidationError,
)


def _load_fixture(relative_path: str) -> bytes:
    conformance_dir = Path(__file__).resolve().parents[3] / "conformance"
    return (conformance_dir / relative_path).read_bytes()


def _make_custom_opengolden_png(raw_payload: bytes, *, compress: bool = False) -> bytes:
    base = _load_fixture("fixtures/plain/minimal_1x1.png")
    payload = zlib.compress(raw_payload) if compress else raw_payload
    body = b"opengolden\x00" + bytes([1 if compress else 0, 0, 0, 0]) + payload
    crc = zlib.crc32(b"iTXt" + body) & 0xFFFFFFFF
    chunk = len(body).to_bytes(4, "big") + b"iTXt" + body + crc.to_bytes(4, "big")
    # Insert immediately before the 12-byte IEND chunk.
    return base[:-12] + chunk + base[-12:]


class EnvironmentMergeTest(unittest.TestCase):
    """Tests for Environment.merge and OpenGoldenDocument.effective_environment_for."""

    def test_shallow_merges_per_image_overrides_onto_root(self) -> None:
        root_env = Environment(
            host_os="macos",
            simulated_platform="ios",
            device="iPhone 16 Pro",
            device_pixel_ratio=3.0,
            color_scheme="light",
            locale="en-US",
            text_direction=TextDirection.LTR,
            text_scale_factor=1.0,
        )
        override_env = Environment(
            host_os="linux",
            color_scheme="dark",
            text_direction=TextDirection.RTL,
        )

        merged = root_env.merge(override_env)
        expected = Environment(
            host_os="linux",
            simulated_platform="ios",
            device="iPhone 16 Pro",
            device_pixel_ratio=3.0,
            color_scheme="dark",
            locale="en-US",
            text_direction=TextDirection.RTL,
            text_scale_factor=1.0,
        )
        self.assertEqual(merged, expected)
        self.assertEqual(root_env.merge(None), root_env)

        candidate = ImageEntry(environment=override_env)
        doc = OpenGoldenDocument(
            scene_type=SceneType.FAILURE,
            environment=root_env,
            failures=[FailureEntry(id="card", candidate=candidate)],
        )
        self.assertEqual(doc.effective_environment_for(candidate), expected)

    def test_returns_override_directly_when_root_environment_is_none(self) -> None:
        entry = ImageEntry(id="a", environment=Environment(host_os="linux"))
        doc = OpenGoldenDocument(scene_type=SceneType.GOLDEN, goldens=[entry])
        self.assertEqual(
            doc.effective_environment_for(entry),
            Environment(host_os="linux"),
        )
        bare_entry = ImageEntry(id="b")
        self.assertIsNone(doc.effective_environment_for(bare_entry))


class DecompressionProtectionTest(unittest.TestCase):
    """Tests for bounded zlib decompression and malformed compressed streams."""

    def test_rejects_compressed_payload_exceeding_limit(self) -> None:
        base = _load_fixture("fixtures/plain/minimal_1x1.png")
        large_doc = OpenGoldenDocument(
            scene_type=SceneType.GOLDEN,
            description="A" * 8192,
        )
        compressed_png = open_golden.write(base, large_doc, compress=True)

        # Default limit succeeds.
        self.assertEqual(open_golden.read(compressed_png), large_doc)

        # Tight limit raises DecompressionError.
        with self.assertRaises(DecompressionError):
            open_golden.read(compressed_png, max_decompressed_bytes=512)

    def test_rejects_invalid_max_decompressed_bytes(self) -> None:
        base = _load_fixture("fixtures/plain/minimal_1x1.png")
        with self.assertRaises(ValueError):
            open_golden.read(base, max_decompressed_bytes=0)
        with self.assertRaises(ValueError):
            open_golden.read(base, max_decompressed_bytes=True)

    def test_rejects_truncated_zlib_stream(self) -> None:
        base = _load_fixture("fixtures/plain/minimal_1x1.png")
        payload_json = b'{"schemaVersion":"0.1.0","sceneType":"golden"}'
        truncated_zlib = zlib.compress(payload_json)[:-4]
        body = b"opengolden\x00\x01\x00\x00\x00" + truncated_zlib
        crc = zlib.crc32(b"iTXt" + body) & 0xFFFFFFFF
        chunk = len(body).to_bytes(4, "big") + b"iTXt" + body + crc.to_bytes(4, "big")
        truncated_png = base[:-12] + chunk + base[-12:]

        with self.assertRaises(DecompressionError):
            open_golden.read(truncated_png)


class ValidationEdgeCasesTest(unittest.TestCase):
    """Tests for standalone and wire validation edge cases."""

    def test_version_validation(self) -> None:
        with self.assertRaises(UnsupportedVersionError) as ctx:
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.GOLDEN,
                    schema_version="0.2.0",
                )
            )
        self.assertEqual(ctx.exception.schema_version, "0.2.0")

        for bad_version in ("0.1", "0.1.0\n", "01.1.0", "v0.1.0"):
            with self.subTest(version=bad_version), self.assertRaises(ValidationError):
                open_golden.validate(
                    OpenGoldenDocument(
                        scene_type=SceneType.GOLDEN,
                        schema_version=bad_version,
                    )
                )

        # Forward-compatible 0.1.x patch version succeeds.
        open_golden.validate(
            OpenGoldenDocument(
                scene_type=SceneType.GOLDEN,
                schema_version="0.1.42",
            )
        )

    def test_rfc3339_created_at_validation(self) -> None:
        valid_timestamps = (
            "2026-01-15T12:00:00Z",
            "2026-01-15t12:00:00.123456789+05:30",
            "2024-02-29 23:59:59z",
            "2026-06-30T23:59:60Z",
        )
        for ts in valid_timestamps:
            with self.subTest(valid=ts):
                open_golden.validate(
                    OpenGoldenDocument(scene_type=SceneType.GOLDEN, created_at=ts)
                )

        invalid_timestamps = (
            "not-a-timestamp",
            "2025-02-29T00:00:00Z",
            "2026-13-01T00:00:00Z",
            "2026-01-15T24:00:00Z",
            "2026-01-15T12:00:00+24:00",
            "2026-01-15T12:00:00Z\n",
        )
        for ts in invalid_timestamps:
            with self.subTest(invalid=ts), self.assertRaises(ValidationError):
                open_golden.validate(
                    OpenGoldenDocument(scene_type=SceneType.GOLDEN, created_at=ts)
                )

    def test_strict_numeric_and_bool_checks(self) -> None:
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.GOLDEN,
                    environment=Environment(device_pixel_ratio=math.nan),
                )
            )
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.GOLDEN,
                    environment=Environment(text_scale_factor=math.inf),
                )
            )
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.GOLDEN,
                    environment=Environment(device_pixel_ratio=0.0),
                )
            )
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.FAILURE,
                    failures=[FailureEntry(id="a", diff_ratio=1.01)],
                )
            )
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.FAILURE,
                    failures=[FailureEntry(id="a", tolerance=-0.01)],
                )
            )

        # Booleans must be rejected where integers or numbers are required.
        bool_payloads: list[dict[str, Any]] = [
            {
                "schemaVersion": "0.1.0",
                "sceneType": "golden",
                "goldens": [
                    {
                        "id": "a",
                        "bounds": {"x": True, "y": 0, "width": 1, "height": 1},
                    }
                ],
            },
            {
                "schemaVersion": "0.1.0",
                "sceneType": "golden",
                "environment": {"devicePixelRatio": True},
            },
            {
                "schemaVersion": "0.1.0",
                "sceneType": "failure",
                "failures": [{"id": "a", "diffPixels": False}],
            },
        ]
        for payload in bool_payloads:
            with self.subTest(payload=payload), self.assertRaises(ValidationError):
                OpenGoldenDocument.from_dict(payload)

    def test_rejects_non_standard_json_nan_and_infinity(self) -> None:
        nan_png = _make_custom_opengolden_png(
            b'{"schemaVersion":"0.1.0","sceneType":"golden",'
            b'"environment":{"devicePixelRatio":NaN}}'
        )
        with self.assertRaises(InvalidJsonError):
            open_golden.read(nan_png)

        inf_png = _make_custom_opengolden_png(
            b'{"schemaVersion":"0.1.0","sceneType":"golden",'
            b'"environment":{"textScaleFactor":Infinity}}'
        )
        with self.assertRaises(InvalidJsonError):
            open_golden.read(inf_png)

    def test_rejects_empty_extension_key_and_invalid_bounds(self) -> None:
        with self.assertRaises(ValidationError):
            open_golden.validate(
                OpenGoldenDocument(
                    scene_type=SceneType.GOLDEN,
                    extensions={"": "empty-key"},
                )
            )

        base = _load_fixture("fixtures/plain/minimal_1x1.png")
        out_of_bounds = OpenGoldenDocument(
            scene_type=SceneType.GOLDEN,
            goldens=[
                ImageEntry(
                    id="too_big",
                    bounds=PixelRect(x=0, y=0, width=2, height=1),
                )
            ],
        )
        with self.assertRaises(ValidationError):
            open_golden.write(base, out_of_bounds)

    def test_has_metadata_errors(self) -> None:
        not_png = _load_fixture("fixtures/invalid/not_a_png.png")
        dup = _load_fixture("fixtures/invalid/duplicate_chunks.png")

        with self.assertRaises(InvalidPngError):
            open_golden.has_metadata(not_png)
        with self.assertRaises(DuplicateMetadataError):
            open_golden.has_metadata(dup)

    def test_models_helpers_and_buffer_types(self) -> None:
        rect = PixelRect(x=10, y=20, width=30, height=40)
        self.assertEqual(rect.right, 40)
        self.assertEqual(rect.bottom, 60)
        self.assertEqual(PixelRect.from_dict(rect.to_dict()), rect)

        size = PixelSize(width=100, height=200)
        self.assertEqual(PixelSize.from_dict(size.to_dict()), size)

        gen = Generator(
            name="pytest-golden",
            version="1.0.0",
            framework="web",
            framework_version="3.0",
        )
        self.assertEqual(Generator.from_dict(gen.to_dict()), gen)

        tc = TestCase(file="tests/ui.py", suite="Buttons", name="primary")
        self.assertEqual(TestCase.from_dict(tc.to_dict()), tc)

        failure = FailureEntry(
            id="btn",
            reason=FailureReason.SIZE_MISMATCH,
            expected_size=size,
            actual_size=PixelSize(width=101, height=200),
            message="width differed by 1px",
        )
        self.assertEqual(FailureEntry.from_dict(failure.to_dict()), failure)

        # List vs tuple sequence inputs normalize equally.
        doc_list = OpenGoldenDocument(
            scene_type=SceneType.GOLDEN,
            goldens=[ImageEntry(id="a")],
        )
        doc_tuple = OpenGoldenDocument(
            scene_type=SceneType.GOLDEN,
            goldens=(ImageEntry(id="a"),),
        )
        self.assertEqual(doc_list, doc_tuple)

        # Works with bytearray and memoryview inputs as well as bytes.
        base = _load_fixture("fixtures/plain/minimal_1x1.png")
        written = open_golden.write(bytearray(base), doc_list)
        self.assertTrue(open_golden.has_metadata(memoryview(written)))
        self.assertEqual(open_golden.read(memoryview(written)), doc_list)
        self.assertEqual(open_golden.strip(bytearray(written)), base)


class FileHelpersTest(unittest.TestCase):
    """Tests for read_file, write_file, strip_file, and has_metadata_file."""

    def test_file_helpers_round_trip(self) -> None:
        original = _load_fixture("fixtures/plain/with_other_chunks.png")
        doc = OpenGoldenDocument(
            scene_type=SceneType.GOLDEN,
            name="File Round-Trip",
            extensions={
                "com.example.nested": {
                    "tags": ["a", "b"],
                    "count": 2,
                }
            },
        )

        with tempfile.TemporaryDirectory(prefix="open_golden_test_") as tmp_dir:
            file_path = Path(tmp_dir) / "sample.png"
            file_path.write_bytes(original)

            self.assertFalse(open_golden.has_metadata_file(file_path))
            self.assertIsNone(open_golden.read_file(file_path))

            open_golden.write_file(file_path, doc, compress=True)
            self.assertTrue(open_golden.has_metadata_file(str(file_path)))
            self.assertEqual(open_golden.read_file(str(file_path)), doc)

            open_golden.strip_file(file_path)
            self.assertFalse(open_golden.has_metadata_file(file_path))
            self.assertEqual(file_path.read_bytes(), original)

            open_golden.write_file(str(file_path), doc, compress=False)
            self.assertEqual(open_golden.read_file(file_path), doc)
            open_golden.strip_file(str(file_path))
            self.assertEqual(file_path.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
