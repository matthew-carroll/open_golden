"""OpenGolden binary conformance suite runner (unittest + pytest compatible)."""

from __future__ import annotations

import json
import unittest
from pathlib import Path
from typing import Any

import open_golden
from open_golden import (
    CHUNK_KEYWORD,
    DecompressionError,
    DuplicateMetadataError,
    InvalidCrcError,
    InvalidJsonError,
    InvalidPngError,
    MalformedChunkError,
    OpenGoldenDocument,
    OpenGoldenError,
    UnsupportedVersionError,
    ValidationError,
)

_ERROR_CLASSES: dict[str, type[OpenGoldenError]] = {
    "invalid_png": InvalidPngError,
    "invalid_crc": InvalidCrcError,
    "malformed_chunk": MalformedChunkError,
    "decompression_error": DecompressionError,
    "duplicate_metadata": DuplicateMetadataError,
    "invalid_json": InvalidJsonError,
    "unsupported_version": UnsupportedVersionError,
    "validation_error": ValidationError,
}


def _resolve_conformance_dir() -> Path:
    candidates = [
        Path(__file__).resolve().parents[3] / "conformance",
        Path("../../conformance"),
        Path("conformance"),
    ]
    for candidate in candidates:
        if (candidate / "tests.json").is_file():
            return candidate
    raise RuntimeError("Could not locate conformance/tests.json.")


def _read_raw_chunks(data: bytes) -> list[tuple[bytes, int, bytes]]:
    result: list[tuple[bytes, int, bytes]] = []
    offset = 8
    while offset < len(data):
        length = int.from_bytes(data[offset : offset + 4], "big")
        chunk_type = data[offset + 4 : offset + 8]
        chunk_data = data[offset + 8 : offset + 8 + length]
        result.append((chunk_type, offset, chunk_data))
        offset += 12 + length
        if chunk_type == b"IEND":
            break
    return result


def _is_open_golden_chunk(chunk: tuple[bytes, int, bytes]) -> bool:
    chunk_type, _offset, chunk_data = chunk
    if chunk_type != b"iTXt":
        return False
    nul = chunk_data.find(0)
    if nul == -1:
        return False
    return chunk_data[:nul] == CHUNK_KEYWORD.encode("ascii")


def _is_subset(expected: Any, actual: Any) -> bool:
    if isinstance(expected, dict) and isinstance(actual, dict):
        for key, value in expected.items():
            if key not in actual:
                return False
            if not _is_subset(value, actual[key]):
                return False
        return True
    if isinstance(expected, list) and isinstance(actual, list):
        if len(expected) != len(actual):
            return False
        return all(_is_subset(e, a) for e, a in zip(expected, actual))
    return bool(expected == actual)


class ConformanceTest(unittest.TestCase):
    """Verifies every case in conformance/tests.json."""

    conformance_dir: Path
    manifest: dict[str, Any]

    @classmethod
    def setUpClass(cls) -> None:
        cls.conformance_dir = _resolve_conformance_dir()
        manifest_text = (cls.conformance_dir / "tests.json").read_text(encoding="utf-8")
        cls.manifest = json.loads(manifest_text)

    def test_plain_pngs(self) -> None:
        cases: list[dict[str, Any]] = self.manifest["plain"]
        self.assertGreater(len(cases), 0)
        for case in cases:
            case_id: str = case["id"]
            with self.subTest(case=case_id):
                raw = (self.conformance_dir / case["file"]).read_bytes()
                self.assertFalse(open_golden.has_metadata(raw))
                self.assertIsNone(open_golden.read(raw))
                open_golden.validate_png(raw)
                stripped = open_golden.strip(raw)
                self.assertEqual(stripped, raw)

    def test_valid_open_golden_pngs(self) -> None:
        cases: list[dict[str, Any]] = self.manifest["valid"]
        self.assertGreater(len(cases), 0)
        for case in cases:
            case_id: str = case["id"]
            expected_json: dict[str, Any] = case["expected"]
            has_unknown = bool(case.get("hasUnknownFields", False))
            with self.subTest(case=case_id):
                raw = (self.conformance_dir / case["file"]).read_bytes()
                self.assertTrue(open_golden.has_metadata(raw))
                open_golden.validate_png(raw)

                doc = open_golden.read(raw)
                self.assertIsNotNone(doc)
                assert doc is not None

                if has_unknown:
                    self.assertTrue(_is_subset(expected_json, doc.to_dict()))
                else:
                    expected_doc = OpenGoldenDocument.from_dict(expected_json)
                    self.assertEqual(doc, expected_doc)
                    self.assertEqual(doc.to_dict(), expected_json)

                stripped = open_golden.strip(raw)
                self.assertFalse(open_golden.has_metadata(stripped))
                self.assertIsNone(open_golden.read(stripped))

    def test_invalid_pngs_and_metadata(self) -> None:
        cases: list[dict[str, Any]] = self.manifest["invalid"]
        self.assertGreater(len(cases), 0)
        for case in cases:
            case_id: str = case["id"]
            expected_error: str = case["expectedError"]
            expected_cls = _ERROR_CLASSES[expected_error]
            with self.subTest(case=case_id, expected_error=expected_error):
                raw = (self.conformance_dir / case["file"]).read_bytes()
                with self.assertRaises(OpenGoldenError) as ctx:
                    open_golden.read(raw)
                self.assertEqual(ctx.exception.code.wire_name, expected_error)
                self.assertIsInstance(ctx.exception, expected_cls)

    def test_round_trip_write_replace_and_strip(self) -> None:
        cases: list[dict[str, Any]] = self.manifest["roundTrip"]
        self.assertGreater(len(cases), 0)
        for case in cases:
            case_id: str = case["id"]
            compress: bool = case["compress"]
            expect_strip_equals_base: bool = case["expectStripEqualsBase"]
            with self.subTest(case=case_id):
                base_bytes = (self.conformance_dir / case["baseFile"]).read_bytes()
                document = OpenGoldenDocument.from_dict(case["document"])

                # 1. Write metadata and read back.
                written = open_golden.write(base_bytes, document, compress=compress)
                self.assertTrue(open_golden.has_metadata(written))
                self.assertEqual(open_golden.read(written), document)

                # Verify chunk placement (immediately before IEND) and compression flag.
                chunks = _read_raw_chunks(written)
                og_indices = [
                    i for i, chunk in enumerate(chunks) if _is_open_golden_chunk(chunk)
                ]
                self.assertEqual(len(og_indices), 1)
                self.assertEqual(chunks[-1][0], b"IEND")
                self.assertEqual(og_indices[0], len(chunks) - 2)

                og_data = chunks[og_indices[0]][2]
                nul = og_data.find(0)
                self.assertEqual(og_data[nul + 1], 1 if compress else 0)
                self.assertEqual(og_data[nul + 2], 0)

                # 2. Writing a second time replaces rather than duplicating.
                rewritten = open_golden.write(
                    written,
                    document,
                    compress=not compress,
                )
                self.assertEqual(open_golden.read(rewritten), document)
                rewritten_chunks = _read_raw_chunks(rewritten)
                rewritten_og = [c for c in rewritten_chunks if _is_open_golden_chunk(c)]
                self.assertEqual(len(rewritten_og), 1)
                rewritten_nul = rewritten_og[0][2].find(0)
                self.assertEqual(
                    rewritten_og[0][2][rewritten_nul + 1],
                    0 if compress else 1,
                )

                # 3. Stripping removes metadata and preserves other chunks verbatim.
                stripped = open_golden.strip(written)
                self.assertFalse(open_golden.has_metadata(stripped))
                self.assertIsNone(open_golden.read(stripped))
                if expect_strip_equals_base:
                    self.assertEqual(stripped, base_bytes)


if __name__ == "__main__":
    unittest.main()
