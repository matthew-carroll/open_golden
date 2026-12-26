"""Immutable data models for OpenGolden v0.1 metadata documents."""

from __future__ import annotations

from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from enum import Enum
from typing import Any, Final, TypeVar

from .errors import ValidationError

SCHEMA_VERSION: Final[str] = "0.1.0"
SCHEMA_URI: Final[str] = "https://opengolden.org/schemas/v0.1/opengolden.schema.json"
CHUNK_KEYWORD: Final[str] = "opengolden"

_T = TypeVar("_T")


def _coalesce(override: _T | None, base: _T | None) -> _T | None:
    return override if override is not None else base


def _normalize_entries(entries: object) -> object:
    if isinstance(entries, tuple):
        return entries
    if isinstance(entries, Sequence) and not isinstance(
        entries, (str, bytes, bytearray)
    ):
        return tuple(entries)
    return entries


def _normalize_extensions(extensions: object) -> object:
    if isinstance(extensions, dict):
        return extensions
    if isinstance(extensions, Mapping):
        return dict(extensions)
    return extensions


class SceneType(str, Enum):
    """Role of a PNG scene in the OpenGolden protocol."""

    GOLDEN = "golden"
    CANDIDATE = "candidate"
    FAILURE = "failure"

    def __str__(self) -> str:
        return self.value

    @classmethod
    def from_value(cls, value: str) -> SceneType:
        """Parse a wire string into a SceneType or raise ValidationError."""
        for member in cls:
            if member.value == value:
                return member
        raise ValidationError(
            f'Invalid sceneType "{value}". '
            "Expected one of: golden, candidate, failure."
        )


class TextDirection(str, Enum):
    """Reading and layout direction for an Environment."""

    LTR = "ltr"
    RTL = "rtl"

    def __str__(self) -> str:
        return self.value

    @classmethod
    def from_value(cls, value: str) -> TextDirection:
        """Parse a wire string into a TextDirection or raise ValidationError."""
        for member in cls:
            if member.value == value:
                return member
        raise ValidationError(
            f'Invalid textDirection "{value}". Expected "ltr" or "rtl".'
        )


class FailureReason(str, Enum):
    """Categorized cause of a golden test failure."""

    PIXEL_MISMATCH = "pixel_mismatch"
    SIZE_MISMATCH = "size_mismatch"
    MISSING_GOLDEN = "missing_golden"
    MISSING_CANDIDATE = "missing_candidate"
    EXTRA_CANDIDATE = "extra_candidate"
    OTHER = "other"

    def __str__(self) -> str:
        return self.value

    @classmethod
    def from_value(cls, value: str) -> FailureReason:
        """Parse a wire string into a FailureReason or raise ValidationError."""
        for member in cls:
            if member.value == value:
                return member
        raise ValidationError(f'Invalid failure reason "{value}".')


@dataclass(frozen=True)
class PixelRect:
    """Axis-aligned rectangle in physical PNG canvas pixels with origin (0, 0)."""

    x: int
    y: int
    width: int
    height: int

    @property
    def right(self) -> int:
        """Right edge (x + width) in physical pixels."""
        return self.x + self.width

    @property
    def bottom(self) -> int:
        """Bottom edge (y + height) in physical pixels."""
        return self.y + self.height

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary."""
        return {
            "x": self.x,
            "y": self.y,
            "width": self.width,
            "height": self.height,
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> PixelRect:
        """Parse and validate a PixelRect from a JSON mapping."""
        from .validator import parse_pixel_rect

        return parse_pixel_rect(data, "bounds")


@dataclass(frozen=True)
class PixelSize:
    """Dimensions in physical PNG pixels."""

    width: int
    height: int

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary."""
        return {
            "width": self.width,
            "height": self.height,
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> PixelSize:
        """Parse and validate a PixelSize from a JSON mapping."""
        from .validator import parse_pixel_size

        return parse_pixel_size(data, "size")


@dataclass(frozen=True)
class Generator:
    """Information about the software tool and UI framework that generated a scene."""

    name: str | None = None
    version: str | None = None
    framework: str | None = None
    framework_version: str | None = None

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary, omitting None fields."""
        result: dict[str, Any] = {}
        if self.name is not None:
            result["name"] = self.name
        if self.version is not None:
            result["version"] = self.version
        if self.framework is not None:
            result["framework"] = self.framework
        if self.framework_version is not None:
            result["frameworkVersion"] = self.framework_version
        return result

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> Generator:
        """Parse and validate a Generator from a JSON mapping."""
        from .validator import parse_generator

        return parse_generator(data, "generator")


@dataclass(frozen=True)
class TestCase:
    """Originating test case identity (file, suite, name)."""

    file: str | None = None
    suite: str | None = None
    name: str | None = None

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary, omitting None fields."""
        result: dict[str, Any] = {}
        if self.file is not None:
            result["file"] = self.file
        if self.suite is not None:
            result["suite"] = self.suite
        if self.name is not None:
            result["name"] = self.name
        return result

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> TestCase:
        """Parse and validate a TestCase from a JSON mapping."""
        from .validator import parse_test_case

        return parse_test_case(data, "testCase")


@dataclass(frozen=True)
class Environment:
    """Host and simulated rendering conditions under which an image was captured."""

    host_os: str | None = None
    simulated_platform: str | None = None
    device: str | None = None
    device_pixel_ratio: float | None = None
    color_scheme: str | None = None
    locale: str | None = None
    text_direction: TextDirection | None = None
    text_scale_factor: float | None = None

    def merge(self, override: Environment | None) -> Environment:
        """Shallow-merge override on top of this Environment.

        Non-None fields in override take precedence; None fields inherit from self.
        """
        if override is None:
            return self
        o = override
        s = self
        return Environment(
            host_os=_coalesce(o.host_os, s.host_os),
            simulated_platform=_coalesce(o.simulated_platform, s.simulated_platform),
            device=_coalesce(o.device, s.device),
            device_pixel_ratio=_coalesce(o.device_pixel_ratio, s.device_pixel_ratio),
            color_scheme=_coalesce(o.color_scheme, s.color_scheme),
            locale=_coalesce(o.locale, s.locale),
            text_direction=_coalesce(o.text_direction, s.text_direction),
            text_scale_factor=_coalesce(o.text_scale_factor, s.text_scale_factor),
        )

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary, omitting None fields."""
        result: dict[str, Any] = {}
        if self.host_os is not None:
            result["hostOs"] = self.host_os
        if self.simulated_platform is not None:
            result["simulatedPlatform"] = self.simulated_platform
        if self.device is not None:
            result["device"] = self.device
        if self.device_pixel_ratio is not None:
            result["devicePixelRatio"] = self.device_pixel_ratio
        if self.color_scheme is not None:
            result["colorScheme"] = self.color_scheme
        if self.locale is not None:
            result["locale"] = self.locale
        if self.text_direction is not None:
            result["textDirection"] = self.text_direction.value
        if self.text_scale_factor is not None:
            result["textScaleFactor"] = self.text_scale_factor
        return result

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> Environment:
        """Parse and validate an Environment from a JSON mapping."""
        from .validator import parse_environment

        return parse_environment(data, "environment")


@dataclass(frozen=True)
class ImageEntry:
    """Universal descriptor for an individual image anywhere in an OpenGolden scene."""

    id: str | None = None
    name: str | None = None
    description: str | None = None
    bounds: PixelRect | None = None
    environment: Environment | None = None
    extensions: Mapping[str, Any] | None = None

    def __post_init__(self) -> None:
        if self.extensions is not None and not isinstance(self.extensions, dict):
            normalized = _normalize_extensions(self.extensions)
            object.__setattr__(self, "extensions", normalized)

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary, omitting None fields."""
        result: dict[str, Any] = {}
        if self.id is not None:
            result["id"] = self.id
        if self.name is not None:
            result["name"] = self.name
        if self.description is not None:
            result["description"] = self.description
        if self.bounds is not None:
            result["bounds"] = self.bounds.to_dict()
        if self.environment is not None:
            result["environment"] = self.environment.to_dict()
        if self.extensions is not None:
            result["extensions"] = dict(self.extensions)
        return result

    @classmethod
    def from_dict(
        cls,
        data: Mapping[str, Any],
        *,
        require_id: bool = False,
    ) -> ImageEntry:
        """Parse and validate an ImageEntry from a JSON mapping."""
        from .validator import parse_image_entry

        return parse_image_entry(data, "image", require_id=require_id)


@dataclass(frozen=True)
class FailureEntry:
    """A single failed golden comparison within a failure scene."""

    id: str
    name: str | None = None
    description: str | None = None
    reason: FailureReason | None = None
    diff_pixels: int | None = None
    total_pixels: int | None = None
    diff_ratio: float | None = None
    tolerance: float | None = None
    expected_size: PixelSize | None = None
    actual_size: PixelSize | None = None
    message: str | None = None
    golden: ImageEntry | None = None
    candidate: ImageEntry | None = None
    diff_absolute: ImageEntry | None = None
    diff_relative: ImageEntry | None = None
    extensions: Mapping[str, Any] | None = None

    def __post_init__(self) -> None:
        if self.extensions is not None and not isinstance(self.extensions, dict):
            normalized = _normalize_extensions(self.extensions)
            object.__setattr__(self, "extensions", normalized)

    def to_dict(self) -> dict[str, Any]:
        """Serialize to a JSON-compatible dictionary, omitting None fields."""
        result: dict[str, Any] = {"id": self.id}
        if self.name is not None:
            result["name"] = self.name
        if self.description is not None:
            result["description"] = self.description
        if self.reason is not None:
            result["reason"] = self.reason.value
        if self.diff_pixels is not None:
            result["diffPixels"] = self.diff_pixels
        if self.total_pixels is not None:
            result["totalPixels"] = self.total_pixels
        if self.diff_ratio is not None:
            result["diffRatio"] = self.diff_ratio
        if self.tolerance is not None:
            result["tolerance"] = self.tolerance
        if self.expected_size is not None:
            result["expectedSize"] = self.expected_size.to_dict()
        if self.actual_size is not None:
            result["actualSize"] = self.actual_size.to_dict()
        if self.message is not None:
            result["message"] = self.message
        if self.golden is not None:
            result["golden"] = self.golden.to_dict()
        if self.candidate is not None:
            result["candidate"] = self.candidate.to_dict()
        if self.diff_absolute is not None:
            result["diffAbsolute"] = self.diff_absolute.to_dict()
        if self.diff_relative is not None:
            result["diffRelative"] = self.diff_relative.to_dict()
        if self.extensions is not None:
            result["extensions"] = dict(self.extensions)
        return result

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> FailureEntry:
        """Parse and validate a FailureEntry from a JSON mapping."""
        from .validator import parse_failure_entry

        return parse_failure_entry(data, "failure")


@dataclass(frozen=True)
class OpenGoldenDocument:
    """Root OpenGolden metadata document embedded in a PNG iTXt chunk."""

    scene_type: SceneType
    schema_version: str = SCHEMA_VERSION
    schema: str | None = None
    name: str | None = None
    description: str | None = None
    created_at: str | None = None
    generator: Generator | None = None
    test_case: TestCase | None = None
    environment: Environment | None = None
    goldens: Sequence[ImageEntry] | None = None
    candidates: Sequence[ImageEntry] | None = None
    passes: Sequence[ImageEntry] | None = None
    failures: Sequence[FailureEntry] | None = None
    extensions: Mapping[str, Any] | None = None

    def __post_init__(self) -> None:
        if self.goldens is not None and not isinstance(self.goldens, tuple):
            object.__setattr__(self, "goldens", _normalize_entries(self.goldens))
        if self.candidates is not None and not isinstance(self.candidates, tuple):
            object.__setattr__(self, "candidates", _normalize_entries(self.candidates))
        if self.passes is not None and not isinstance(self.passes, tuple):
            object.__setattr__(self, "passes", _normalize_entries(self.passes))
        if self.failures is not None and not isinstance(self.failures, tuple):
            object.__setattr__(self, "failures", _normalize_entries(self.failures))
        if self.extensions is not None and not isinstance(self.extensions, dict):
            normalized = _normalize_extensions(self.extensions)
            object.__setattr__(self, "extensions", normalized)

    def effective_environment_for(self, entry: ImageEntry) -> Environment | None:
        """Compute the effective Environment for entry by merging onto root."""
        if self.environment is None:
            return entry.environment
        return self.environment.merge(entry.environment)

    def to_dict(self) -> dict[str, Any]:
        """Serialize this document to a JSON-compatible dict, omitting None fields."""
        result: dict[str, Any] = {}
        if self.schema is not None:
            result["$schema"] = self.schema
        result["schemaVersion"] = self.schema_version
        result["sceneType"] = self.scene_type.value
        if self.name is not None:
            result["name"] = self.name
        if self.description is not None:
            result["description"] = self.description
        if self.created_at is not None:
            result["createdAt"] = self.created_at
        if self.generator is not None:
            result["generator"] = self.generator.to_dict()
        if self.test_case is not None:
            result["testCase"] = self.test_case.to_dict()
        if self.environment is not None:
            result["environment"] = self.environment.to_dict()
        if self.goldens is not None:
            result["goldens"] = [entry.to_dict() for entry in self.goldens]
        if self.candidates is not None:
            result["candidates"] = [entry.to_dict() for entry in self.candidates]
        if self.passes is not None:
            result["passes"] = [entry.to_dict() for entry in self.passes]
        if self.failures is not None:
            result["failures"] = [entry.to_dict() for entry in self.failures]
        if self.extensions is not None:
            result["extensions"] = dict(self.extensions)
        return result

    @classmethod
    def from_dict(
        cls,
        data: Mapping[str, Any],
        *,
        canvas_size: PixelSize | None = None,
    ) -> OpenGoldenDocument:
        """Parse and validate an OpenGoldenDocument from a decoded JSON mapping."""
        from .validator import parse_and_validate_document

        return parse_and_validate_document(data, canvas_size=canvas_size)
