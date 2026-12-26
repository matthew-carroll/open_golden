#!/usr/bin/env python3
"""Check or bump the lockstep version across all OpenGolden package manifests.

Usage:
    python3 tools/bump_version.py --check
    python3 tools/bump_version.py --check 0.1.0
    python3 tools/bump_version.py 0.1.1
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SEMVER_RE = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")

DART_PUBSPEC = REPO_ROOT / "packages" / "dart" / "pubspec.yaml"
PYTHON_PYPROJECT = REPO_ROOT / "packages" / "python" / "pyproject.toml"
TS_PACKAGE_JSON = REPO_ROOT / "packages" / "typescript" / "package.json"
RUST_CARGO_TOML = REPO_ROOT / "packages" / "rust" / "Cargo.toml"
KOTLIN_GRADLE = REPO_ROOT / "packages" / "kotlin" / "build.gradle.kts"
DOTNET_CSPROJ = (
    REPO_ROOT / "packages" / "dotnet" / "src" / "OpenGolden" / "OpenGolden.csproj"
)


def _read_regex_version(path: Path, pattern: re.Pattern[str]) -> str:
    text = path.read_text(encoding="utf-8")
    match = pattern.search(text)
    if match is None:
        raise ValueError(f"Could not find version field in {path}")
    return match.group(2)


def _write_regex_version(path: Path, pattern: re.Pattern[str], version: str) -> None:
    text = path.read_text(encoding="utf-8")
    updated, count = pattern.subn(rf"\g<1>{version}\g<3>", text, count=1)
    if count != 1:
        raise ValueError(f"Could not update version field in {path}")
    path.write_text(updated, encoding="utf-8")


_YAML_VERSION_RE = re.compile(r"(^version:\s*)([^\s#]+)(\s*(?:#.*)?$)", re.MULTILINE)
_TOML_VERSION_RE = re.compile(r'(^version\s*=\s*")([^"]+)(")', re.MULTILINE)
_GRADLE_VERSION_RE = re.compile(r'(^version\s*=\s*")([^"]+)(")', re.MULTILINE)
_CSPROJ_VERSION_RE = re.compile(r"(<Version>)([^<]+)(</Version>)")


def discover_versions() -> dict[str, str]:
    versions: dict[str, str] = {}

    if DART_PUBSPEC.exists():
        versions["dart"] = _read_regex_version(DART_PUBSPEC, _YAML_VERSION_RE)
    if PYTHON_PYPROJECT.exists():
        versions["python"] = _read_regex_version(PYTHON_PYPROJECT, _TOML_VERSION_RE)
    if TS_PACKAGE_JSON.exists():
        pkg = json.loads(TS_PACKAGE_JSON.read_text(encoding="utf-8"))
        val = pkg.get("version")
        if not isinstance(val, str):
            raise ValueError(f"Invalid version in {TS_PACKAGE_JSON}")
        versions["typescript"] = val
    if RUST_CARGO_TOML.exists():
        versions["rust"] = _read_regex_version(RUST_CARGO_TOML, _TOML_VERSION_RE)
    if KOTLIN_GRADLE.exists():
        versions["kotlin"] = _read_regex_version(KOTLIN_GRADLE, _GRADLE_VERSION_RE)
    if DOTNET_CSPROJ.exists():
        versions["dotnet"] = _read_regex_version(DOTNET_CSPROJ, _CSPROJ_VERSION_RE)

    return versions


def bump_all(version: str) -> list[str]:
    updated: list[str] = []

    if DART_PUBSPEC.exists():
        _write_regex_version(DART_PUBSPEC, _YAML_VERSION_RE, version)
        updated.append("dart")
    if PYTHON_PYPROJECT.exists():
        _write_regex_version(PYTHON_PYPROJECT, _TOML_VERSION_RE, version)
        updated.append("python")
    if TS_PACKAGE_JSON.exists():
        pkg = json.loads(TS_PACKAGE_JSON.read_text(encoding="utf-8"))
        pkg["version"] = version
        TS_PACKAGE_JSON.write_text(
            json.dumps(pkg, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        updated.append("typescript")
    if RUST_CARGO_TOML.exists():
        _write_regex_version(RUST_CARGO_TOML, _TOML_VERSION_RE, version)
        updated.append("rust")
    if KOTLIN_GRADLE.exists():
        _write_regex_version(KOTLIN_GRADLE, _GRADLE_VERSION_RE, version)
        updated.append("kotlin")
    if DOTNET_CSPROJ.exists():
        _write_regex_version(DOTNET_CSPROJ, _CSPROJ_VERSION_RE, version)
        updated.append("dotnet")

    return updated


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Check or bump lockstep OpenGolden package versions."
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify all package manifests share the same version (or match the given version).",
    )
    parser.add_argument(
        "version",
        nargs="?",
        help="Target 3-part SemVer version (e.g. 0.1.0; leading 'v' is stripped).",
    )
    args = parser.parse_args(argv)

    target: str | None = args.version
    if target is not None:
        if target.startswith("v"):
            target = target[1:]
        if not SEMVER_RE.match(target):
            print(
                f"ERROR: Invalid SemVer version '{args.version}'. Expected MAJOR.MINOR.PATCH.",
                file=sys.stderr,
            )
            return 2

    if args.check:
        versions = discover_versions()
        if not versions:
            print("No package manifests found.")
            return 0
        for pkg, ver in sorted(versions.items()):
            print(f"  {pkg:12s} {ver}")
        unique = set(versions.values())
        if target is not None:
            if unique != {target}:
                print(
                    f"ERROR: Version mismatch. Expected all packages to be {target}.",
                    file=sys.stderr,
                )
                return 1
            print(f"All {len(versions)} package manifests match {target}.")
            return 0
        if len(unique) != 1:
            print(
                f"ERROR: Package versions are out of sync: {sorted(unique)}",
                file=sys.stderr,
            )
            return 1
        only = next(iter(unique))
        print(f"All {len(versions)} package manifests are in sync at {only}.")
        return 0

    if target is None:
        parser.error("Provide a target version or pass --check.")

    updated = bump_all(target)
    print(f"Updated {len(updated)} package manifests to {target}: {', '.join(updated)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
