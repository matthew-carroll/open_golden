"""Schema, semantic, and PNG canvas-bounds validation for OpenGolden v0.1."""

from __future__ import annotations

import math
import re
from collections.abc import Callable, Mapping, Sequence
from datetime import datetime
from typing import Any, TypeVar

from .errors import UnsupportedVersionError, ValidationError
from .models import (
    Environment,
    FailureEntry,
    FailureReason,
    Generator,
    ImageEntry,
    OpenGoldenDocument,
    PixelRect,
    PixelSize,
    SceneType,
    TestCase,
    TextDirection,
)

_T = TypeVar("_T")

_SEMVER_RE = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
_V01_RE = re.compile(r"0\.1\.(0|[1-9][0-9]*)")
_RFC3339_RE = re.compile(
    r"(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})"
    r"(?:\.\d+)?(?:[Zz]|([+-])(\d{2}):(\d{2}))"
)


def _is_str(value: object) -> bool:
    return isinstance(value, str)


def _is_non_empty_str(value: object) -> bool:
    return isinstance(value, str) and len(value) > 0


def _is_mapping(value: object) -> bool:
    return isinstance(value, Mapping)


def _is_strict_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_finite_number(value: object) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(value)
    )


def _require_enum_instance(value: object, enum_cls: type[Any], label: str) -> None:
    if not isinstance(value, enum_cls):
        raise ValidationError(f"{label} must be an instance of {enum_cls.__name__}.")


def validate_schema_version(schema_version: str) -> None:
    """Validate schema_version against 3-part SemVer and the 0.1.x support line."""
    if not _is_str(schema_version):
        raise ValidationError("schemaVersion must be a string.")
    if _SEMVER_RE.fullmatch(schema_version) is None:
        raise ValidationError(
            f'Invalid schemaVersion "{schema_version}": '
            'expected 3-part SemVer (e.g. "0.1.0").'
        )
    if _V01_RE.fullmatch(schema_version) is None:
        raise UnsupportedVersionError(
            schema_version,
            f'Unsupported schemaVersion "{schema_version}": '
            "this reader supports 0.1.x.",
        )


def parse_and_validate_document(
    data: Mapping[str, object],
    *,
    canvas_size: PixelSize | None = None,
) -> OpenGoldenDocument:
    """Parse and validate a raw JSON object into an OpenGoldenDocument.

    Unrecognized properties are tolerated per OpenGolden forward-compatibility rules.
    """
    if not _is_mapping(data):
        raise ValidationError("OpenGolden document must be a JSON object.")

    raw_version = data.get("schemaVersion")
    if not isinstance(raw_version, str):
        raise ValidationError(
            'Missing or non-string required property "schemaVersion".'
        )
    validate_schema_version(raw_version)

    raw_scene_type = data.get("sceneType")
    if not isinstance(raw_scene_type, str):
        raise ValidationError('Missing or non-string required property "sceneType".')
    scene_type = SceneType.from_value(raw_scene_type)

    schema = _optional_non_empty_string(data, "$schema", "$schema")
    name = _optional_non_empty_string(data, "name", "name")
    description = _optional_string(data, "description", "description")
    created_at = _optional_rfc3339(data, "createdAt", "createdAt")

    generator = _optional_object(data, "generator", "generator", parse_generator)
    test_case = _optional_object(data, "testCase", "testCase", parse_test_case)
    environment = _optional_object(
        data,
        "environment",
        "environment",
        parse_environment,
    )
    extensions = _optional_extensions(data, "extensions", "extensions")

    goldens = _optional_image_entry_list(data, "goldens", "goldens")
    candidates = _optional_image_entry_list(data, "candidates", "candidates")
    passes = _optional_image_entry_list(data, "passes", "passes")
    failures = _optional_failure_entry_list(data, "failures", "failures")

    document = OpenGoldenDocument(
        scene_type=scene_type,
        schema_version=raw_version,
        schema=schema,
        name=name,
        description=description,
        created_at=created_at,
        generator=generator,
        test_case=test_case,
        environment=environment,
        goldens=goldens,
        candidates=candidates,
        passes=passes,
        failures=failures,
        extensions=extensions,
    )
    validate_document(document, canvas_size=canvas_size)
    return document


def validate_document(
    document: OpenGoldenDocument,
    *,
    canvas_size: PixelSize | None = None,
) -> None:
    """Validate a typed OpenGoldenDocument against v0.1 rules and optional canvas."""
    validate_schema_version(document.schema_version)
    _require_enum_instance(document.scene_type, SceneType, "sceneType")

    if document.schema is not None and not _is_non_empty_str(document.schema):
        raise ValidationError("$schema must be a non-empty URI string.")
    if document.name is not None and not _is_non_empty_str(document.name):
        raise ValidationError("name must be a non-empty string.")
    if document.description is not None and not _is_str(document.description):
        raise ValidationError("description must be a string.")
    if document.created_at is not None:
        _validate_rfc3339(document.created_at, "createdAt")
    if document.generator is not None:
        _validate_generator(document.generator, "generator")
    if document.test_case is not None:
        _validate_test_case(document.test_case, "testCase")
    if document.environment is not None:
        _validate_environment(document.environment, "environment")
    if document.extensions is not None:
        _validate_extensions(document.extensions, "extensions")

    if canvas_size is not None:
        _validate_pixel_size(canvas_size, "canvasSize")

    if document.scene_type is SceneType.GOLDEN:
        if (
            document.candidates is not None
            or document.passes is not None
            or document.failures is not None
        ):
            raise ValidationError(
                'sceneType "golden" must not contain candidates, passes, or failures.'
            )
        _validate_scene_image_list(
            document.goldens,
            label="goldens",
            canvas_size=canvas_size,
        )
    elif document.scene_type is SceneType.CANDIDATE:
        if (
            document.goldens is not None
            or document.passes is not None
            or document.failures is not None
        ):
            raise ValidationError(
                'sceneType "candidate" must not contain goldens, passes, or failures.'
            )
        _validate_scene_image_list(
            document.candidates,
            label="candidates",
            canvas_size=canvas_size,
        )
    else:
        if document.goldens is not None or document.candidates is not None:
            raise ValidationError(
                'sceneType "failure" must not contain goldens or candidates.'
            )
        seen_ids: set[str] = set()
        if document.passes is not None:
            for index, entry in enumerate(document.passes):
                label = f"passes[{index}]"
                _validate_image_entry(
                    entry,
                    label=label,
                    require_id=True,
                    require_bounds=False,
                    canvas_size=canvas_size,
                )
                assert entry.id is not None
                if entry.id in seen_ids:
                    raise ValidationError(
                        f'Duplicate entry id "{entry.id}" in passes/failures.'
                    )
                seen_ids.add(entry.id)
        if document.failures is not None:
            for index, failure in enumerate(document.failures):
                label = f"failures[{index}]"
                _validate_failure_entry(
                    failure,
                    label=label,
                    canvas_size=canvas_size,
                )
                if failure.id in seen_ids:
                    raise ValidationError(
                        f'Duplicate entry id "{failure.id}" across passes and failures.'
                    )
                seen_ids.add(failure.id)


def _validate_scene_image_list(
    entries: Sequence[ImageEntry] | None,
    *,
    label: str,
    canvas_size: PixelSize | None,
) -> None:
    if entries is None:
        return
    seen_ids: set[str] = set()
    require_bounds = len(entries) >= 2
    for index, entry in enumerate(entries):
        _validate_image_entry(
            entry,
            label=f"{label}[{index}]",
            require_id=True,
            require_bounds=require_bounds,
            canvas_size=canvas_size,
        )
        assert entry.id is not None
        if entry.id in seen_ids:
            raise ValidationError(f'Duplicate entry id "{entry.id}" in {label}.')
        seen_ids.add(entry.id)


def _validate_image_entry(
    entry: ImageEntry,
    *,
    label: str,
    require_id: bool,
    require_bounds: bool,
    canvas_size: PixelSize | None,
) -> None:
    if require_id:
        if entry.id is None or not _is_non_empty_str(entry.id):
            raise ValidationError(f"{label}.id is required and must be non-empty.")
    elif entry.id is not None and not _is_non_empty_str(entry.id):
        raise ValidationError(f"{label}.id must be a non-empty string.")
    if entry.name is not None and not _is_non_empty_str(entry.name):
        raise ValidationError(f"{label}.name must be a non-empty string.")
    if entry.description is not None and not _is_str(entry.description):
        raise ValidationError(f"{label}.description must be a string.")
    if require_bounds and entry.bounds is None:
        raise ValidationError(
            f"{label}.bounds is required when 2 or more entries are present."
        )
    if entry.bounds is not None:
        _validate_pixel_rect(
            entry.bounds,
            f"{label}.bounds",
            canvas_size=canvas_size,
        )
    if entry.environment is not None:
        _validate_environment(entry.environment, f"{label}.environment")
    if entry.extensions is not None:
        _validate_extensions(entry.extensions, f"{label}.extensions")


def _validate_failure_entry(
    failure: FailureEntry,
    *,
    label: str,
    canvas_size: PixelSize | None,
) -> None:
    if not _is_non_empty_str(failure.id):
        raise ValidationError(f"{label}.id must be a non-empty string.")
    if failure.name is not None and not _is_non_empty_str(failure.name):
        raise ValidationError(f"{label}.name must be a non-empty string.")
    if failure.description is not None and not _is_str(failure.description):
        raise ValidationError(f"{label}.description must be a string.")
    if failure.reason is not None:
        _require_enum_instance(failure.reason, FailureReason, f"{label}.reason")
    if failure.diff_pixels is not None and (
        not _is_strict_int(failure.diff_pixels) or failure.diff_pixels < 0
    ):
        raise ValidationError(f"{label}.diffPixels must be an integer >= 0.")
    if failure.total_pixels is not None and (
        not _is_strict_int(failure.total_pixels) or failure.total_pixels < 1
    ):
        raise ValidationError(f"{label}.totalPixels must be an integer >= 1.")
    if (
        failure.diff_pixels is not None
        and failure.total_pixels is not None
        and failure.diff_pixels > failure.total_pixels
    ):
        raise ValidationError(
            f"{label}.diffPixels ({failure.diff_pixels}) must be <= "
            f"totalPixels ({failure.total_pixels})."
        )
    if failure.diff_ratio is not None:
        _validate_unit_interval(failure.diff_ratio, f"{label}.diffRatio")
    if failure.tolerance is not None:
        _validate_unit_interval(failure.tolerance, f"{label}.tolerance")
    if failure.expected_size is not None:
        _validate_pixel_size(failure.expected_size, f"{label}.expectedSize")
    if failure.actual_size is not None:
        _validate_pixel_size(failure.actual_size, f"{label}.actualSize")
    if failure.message is not None and not _is_str(failure.message):
        raise ValidationError(f"{label}.message must be a string.")
    if failure.golden is not None:
        _validate_image_entry(
            failure.golden,
            label=f"{label}.golden",
            require_id=False,
            require_bounds=False,
            canvas_size=canvas_size,
        )
    if failure.candidate is not None:
        _validate_image_entry(
            failure.candidate,
            label=f"{label}.candidate",
            require_id=False,
            require_bounds=False,
            canvas_size=canvas_size,
        )
    if failure.diff_absolute is not None:
        _validate_image_entry(
            failure.diff_absolute,
            label=f"{label}.diffAbsolute",
            require_id=False,
            require_bounds=False,
            canvas_size=canvas_size,
        )
    if failure.diff_relative is not None:
        _validate_image_entry(
            failure.diff_relative,
            label=f"{label}.diffRelative",
            require_id=False,
            require_bounds=False,
            canvas_size=canvas_size,
        )
    if failure.extensions is not None:
        _validate_extensions(failure.extensions, f"{label}.extensions")


def _validate_pixel_rect(
    rect: PixelRect,
    label: str,
    *,
    canvas_size: PixelSize | None,
) -> None:
    if (
        not _is_strict_int(rect.x)
        or not _is_strict_int(rect.y)
        or not _is_strict_int(rect.width)
        or not _is_strict_int(rect.height)
    ):
        raise ValidationError(f"{label} coordinates and dimensions must be integers.")
    if rect.x < 0 or rect.y < 0 or rect.width < 1 or rect.height < 1:
        raise ValidationError(
            f"{label} has invalid dimensions: {rect} "
            "(require x >= 0, y >= 0, width >= 1, height >= 1)."
        )
    if canvas_size is not None and (
        rect.x + rect.width > canvas_size.width
        or rect.y + rect.height > canvas_size.height
    ):
        raise ValidationError(
            f"{label} ({rect}) exceeds PNG canvas "
            f"({canvas_size.width}x{canvas_size.height})."
        )


def _validate_pixel_size(size: PixelSize, label: str) -> None:
    if not _is_strict_int(size.width) or not _is_strict_int(size.height):
        raise ValidationError(f"{label} dimensions must be integers.")
    if size.width < 1 or size.height < 1:
        raise ValidationError(
            f"{label} has invalid dimensions: {size} "
            "(require width >= 1, height >= 1)."
        )


def _validate_generator(generator: Generator, label: str) -> None:
    _validate_optional_non_empty(generator.name, f"{label}.name")
    _validate_optional_non_empty(generator.version, f"{label}.version")
    _validate_optional_non_empty(generator.framework, f"{label}.framework")
    _validate_optional_non_empty(
        generator.framework_version,
        f"{label}.frameworkVersion",
    )


def _validate_test_case(test_case: TestCase, label: str) -> None:
    _validate_optional_non_empty(test_case.file, f"{label}.file")
    _validate_optional_non_empty(test_case.suite, f"{label}.suite")
    _validate_optional_non_empty(test_case.name, f"{label}.name")


def _validate_environment(environment: Environment, label: str) -> None:
    _validate_optional_non_empty(environment.host_os, f"{label}.hostOs")
    _validate_optional_non_empty(
        environment.simulated_platform,
        f"{label}.simulatedPlatform",
    )
    _validate_optional_non_empty(environment.device, f"{label}.device")
    _validate_optional_non_empty(environment.color_scheme, f"{label}.colorScheme")
    _validate_optional_non_empty(environment.locale, f"{label}.locale")
    if environment.text_direction is not None:
        _require_enum_instance(
            environment.text_direction,
            TextDirection,
            f"{label}.textDirection",
        )
    if environment.device_pixel_ratio is not None:
        _validate_positive_finite(
            environment.device_pixel_ratio,
            f"{label}.devicePixelRatio",
        )
    if environment.text_scale_factor is not None:
        _validate_positive_finite(
            environment.text_scale_factor,
            f"{label}.textScaleFactor",
        )


def _validate_extensions(extensions: Mapping[str, Any], label: str) -> None:
    if not _is_mapping(extensions):
        raise ValidationError(f"{label} must be a JSON object.")
    for key in extensions:
        if not _is_non_empty_str(key):
            raise ValidationError(f"{label} keys must be non-empty strings.")


def _validate_optional_non_empty(value: object, label: str) -> None:
    if value is not None and not _is_non_empty_str(value):
        raise ValidationError(f"{label} must be a non-empty string.")


def _validate_positive_finite(value: object, label: str) -> None:
    if not _is_finite_number(value):
        raise ValidationError(f"{label} must be a finite number > 0.")
    assert isinstance(value, (int, float))
    if value <= 0:
        raise ValidationError(f"{label} must be a finite number > 0.")


def _validate_unit_interval(value: object, label: str) -> None:
    if not _is_finite_number(value):
        raise ValidationError(f"{label} must be a finite number in [0.0, 1.0].")
    assert isinstance(value, (int, float))
    if value < 0.0 or value > 1.0:
        raise ValidationError(f"{label} must be a finite number in [0.0, 1.0].")


def _validate_rfc3339(value: object, label: str) -> None:
    if not isinstance(value, str):
        raise ValidationError(
            f"{label} must be a valid RFC 3339 / ISO 8601 date-time string."
        )
    match = _RFC3339_RE.fullmatch(value)
    if match is None:
        raise ValidationError(
            f"{label} must be a valid RFC 3339 / ISO 8601 date-time string."
        )
    year = int(match.group(1))
    month = int(match.group(2))
    day = int(match.group(3))
    hour = int(match.group(4))
    minute = int(match.group(5))
    second = int(match.group(6))
    try:
        datetime(year, month, day)
    except ValueError as exc:
        raise ValidationError(
            f"{label} must be a valid RFC 3339 / ISO 8601 date-time string."
        ) from exc
    if not (0 <= hour <= 23 and 0 <= minute <= 59 and 0 <= second <= 60):
        raise ValidationError(
            f"{label} must be a valid RFC 3339 / ISO 8601 date-time string."
        )
    tz_hour_str = match.group(8)
    tz_min_str = match.group(9)
    if tz_hour_str is not None and tz_min_str is not None:
        tz_hour = int(tz_hour_str)
        tz_min = int(tz_min_str)
        if not (0 <= tz_hour <= 23 and 0 <= tz_min <= 59):
            raise ValidationError(
                f"{label} must be a valid RFC 3339 / ISO 8601 date-time string."
            )


# ---------------------------------------------------------------------------
# Strict JSON parsers (preserve int vs bool/float checks; tolerate unknown keys)
# ---------------------------------------------------------------------------


def parse_pixel_rect(data: Mapping[str, object], label: str) -> PixelRect:
    """Parse and validate a PixelRect from a JSON mapping."""
    x = _required_strict_int(data, "x", f"{label}.x")
    y = _required_strict_int(data, "y", f"{label}.y")
    width = _required_strict_int(data, "width", f"{label}.width")
    height = _required_strict_int(data, "height", f"{label}.height")
    rect = PixelRect(x=x, y=y, width=width, height=height)
    _validate_pixel_rect(rect, label, canvas_size=None)
    return rect


def parse_pixel_size(data: Mapping[str, object], label: str) -> PixelSize:
    """Parse and validate a PixelSize from a JSON mapping."""
    width = _required_strict_int(data, "width", f"{label}.width")
    height = _required_strict_int(data, "height", f"{label}.height")
    size = PixelSize(width=width, height=height)
    _validate_pixel_size(size, label)
    return size


def parse_generator(data: Mapping[str, object], label: str) -> Generator:
    """Parse and validate a Generator from a JSON mapping."""
    generator = Generator(
        name=_optional_non_empty_string(data, "name", f"{label}.name"),
        version=_optional_non_empty_string(data, "version", f"{label}.version"),
        framework=_optional_non_empty_string(data, "framework", f"{label}.framework"),
        framework_version=_optional_non_empty_string(
            data,
            "frameworkVersion",
            f"{label}.frameworkVersion",
        ),
    )
    _validate_generator(generator, label)
    return generator


def parse_test_case(data: Mapping[str, object], label: str) -> TestCase:
    """Parse and validate a TestCase from a JSON mapping."""
    test_case = TestCase(
        file=_optional_non_empty_string(data, "file", f"{label}.file"),
        suite=_optional_non_empty_string(data, "suite", f"{label}.suite"),
        name=_optional_non_empty_string(data, "name", f"{label}.name"),
    )
    _validate_test_case(test_case, label)
    return test_case


def parse_environment(data: Mapping[str, object], label: str) -> Environment:
    """Parse and validate an Environment from a JSON mapping."""
    raw_text_dir = _optional_non_empty_string(
        data,
        "textDirection",
        f"{label}.textDirection",
    )
    env = Environment(
        host_os=_optional_non_empty_string(data, "hostOs", f"{label}.hostOs"),
        simulated_platform=_optional_non_empty_string(
            data,
            "simulatedPlatform",
            f"{label}.simulatedPlatform",
        ),
        device=_optional_non_empty_string(data, "device", f"{label}.device"),
        device_pixel_ratio=_optional_finite_float(
            data,
            "devicePixelRatio",
            f"{label}.devicePixelRatio",
        ),
        color_scheme=_optional_non_empty_string(
            data,
            "colorScheme",
            f"{label}.colorScheme",
        ),
        locale=_optional_non_empty_string(data, "locale", f"{label}.locale"),
        text_direction=(
            TextDirection.from_value(raw_text_dir) if raw_text_dir is not None else None
        ),
        text_scale_factor=_optional_finite_float(
            data,
            "textScaleFactor",
            f"{label}.textScaleFactor",
        ),
    )
    _validate_environment(env, label)
    return env


def parse_image_entry(
    data: Mapping[str, object],
    label: str,
    *,
    require_id: bool,
) -> ImageEntry:
    """Parse and validate an ImageEntry from a JSON mapping."""
    entry_id = (
        _required_non_empty_string(data, "id", f"{label}.id")
        if require_id
        else _optional_non_empty_string(data, "id", f"{label}.id")
    )
    return ImageEntry(
        id=entry_id,
        name=_optional_non_empty_string(data, "name", f"{label}.name"),
        description=_optional_string(data, "description", f"{label}.description"),
        bounds=_optional_object(data, "bounds", f"{label}.bounds", parse_pixel_rect),
        environment=_optional_object(
            data,
            "environment",
            f"{label}.environment",
            parse_environment,
        ),
        extensions=_optional_extensions(data, "extensions", f"{label}.extensions"),
    )


def _parse_subimage(data: Mapping[str, object], label: str) -> ImageEntry:
    return parse_image_entry(data, label, require_id=False)


def parse_failure_entry(data: Mapping[str, object], label: str) -> FailureEntry:
    """Parse and validate a FailureEntry from a JSON mapping."""
    entry_id = _required_non_empty_string(data, "id", f"{label}.id")
    raw_reason = _optional_non_empty_string(data, "reason", f"{label}.reason")
    return FailureEntry(
        id=entry_id,
        name=_optional_non_empty_string(data, "name", f"{label}.name"),
        description=_optional_string(data, "description", f"{label}.description"),
        reason=FailureReason.from_value(raw_reason) if raw_reason is not None else None,
        diff_pixels=_optional_strict_int(data, "diffPixels", f"{label}.diffPixels"),
        total_pixels=_optional_strict_int(data, "totalPixels", f"{label}.totalPixels"),
        diff_ratio=_optional_finite_float(data, "diffRatio", f"{label}.diffRatio"),
        tolerance=_optional_finite_float(data, "tolerance", f"{label}.tolerance"),
        expected_size=_optional_object(
            data,
            "expectedSize",
            f"{label}.expectedSize",
            parse_pixel_size,
        ),
        actual_size=_optional_object(
            data,
            "actualSize",
            f"{label}.actualSize",
            parse_pixel_size,
        ),
        message=_optional_string(data, "message", f"{label}.message"),
        golden=_optional_object(data, "golden", f"{label}.golden", _parse_subimage),
        candidate=_optional_object(
            data,
            "candidate",
            f"{label}.candidate",
            _parse_subimage,
        ),
        diff_absolute=_optional_object(
            data,
            "diffAbsolute",
            f"{label}.diffAbsolute",
            _parse_subimage,
        ),
        diff_relative=_optional_object(
            data,
            "diffRelative",
            f"{label}.diffRelative",
            _parse_subimage,
        ),
        extensions=_optional_extensions(data, "extensions", f"{label}.extensions"),
    )


def _required_non_empty_string(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> str:
    if key not in data:
        raise ValidationError(f'Missing required property "{label}".')
    value = data[key]
    if not isinstance(value, str) or len(value) == 0:
        raise ValidationError(f"{label} must be a non-empty string.")
    return value


def _optional_non_empty_string(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> str | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, str) or len(value) == 0:
        raise ValidationError(f"{label} must be a non-empty string.")
    return value


def _optional_string(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> str | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, str):
        raise ValidationError(f"{label} must be a string.")
    return value


def _optional_rfc3339(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> str | None:
    value = _optional_non_empty_string(data, key, label)
    if value is not None:
        _validate_rfc3339(value, label)
    return value


def _required_strict_int(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> int:
    if key not in data:
        raise ValidationError(f'Missing required integer property "{label}".')
    value = data[key]
    if not isinstance(value, int) or isinstance(value, bool):
        raise ValidationError(f"{label} must be an integer.")
    return value


def _optional_strict_int(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> int | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, int) or isinstance(value, bool):
        raise ValidationError(f"{label} must be an integer.")
    return value


def _optional_finite_float(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> float | None:
    if key not in data:
        return None
    value = data[key]
    if (
        not isinstance(value, (int, float))
        or isinstance(value, bool)
        or not math.isfinite(value)
    ):
        raise ValidationError(f"{label} must be a finite number.")
    return float(value)


def _optional_object(
    data: Mapping[str, object],
    key: str,
    label: str,
    parser: Callable[[Mapping[str, object], str], _T],
) -> _T | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, Mapping):
        raise ValidationError(f"{label} must be a JSON object.")
    return parser(_as_string_keyed_dict(value, label), label)


def _optional_extensions(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> dict[str, Any] | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, Mapping):
        raise ValidationError(f"{label} must be a JSON object.")
    mapped = _as_string_keyed_dict(value, label)
    _validate_extensions(mapped, label)
    return mapped


def _optional_image_entry_list(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> tuple[ImageEntry, ...] | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, list):
        raise ValidationError(f"{label} must be a JSON array.")
    items: list[ImageEntry] = []
    for index, item in enumerate(value):
        item_label = f"{label}[{index}]"
        if not isinstance(item, Mapping):
            raise ValidationError(f"{item_label} must be a JSON object.")
        items.append(
            parse_image_entry(
                _as_string_keyed_dict(item, item_label),
                item_label,
                require_id=True,
            )
        )
    return tuple(items)


def _optional_failure_entry_list(
    data: Mapping[str, object],
    key: str,
    label: str,
) -> tuple[FailureEntry, ...] | None:
    if key not in data:
        return None
    value = data[key]
    if not isinstance(value, list):
        raise ValidationError(f"{label} must be a JSON array.")
    items: list[FailureEntry] = []
    for index, item in enumerate(value):
        item_label = f"{label}[{index}]"
        if not isinstance(item, Mapping):
            raise ValidationError(f"{item_label} must be a JSON object.")
        items.append(
            parse_failure_entry(
                _as_string_keyed_dict(item, item_label),
                item_label,
            )
        )
    return tuple(items)


def _as_string_keyed_dict(
    raw: Mapping[object, object],
    label: str,
) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for k, v in raw.items():
        if not isinstance(k, str):
            raise ValidationError(f"{label} must have string keys.")
        result[k] = v
    return result
