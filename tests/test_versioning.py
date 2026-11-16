from __future__ import annotations

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("collective_versioning", ROOT / "scripts/versioning.py")
assert SPEC and SPEC.loader
versioning = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(versioning)


def test_accepts_semver_core_prerelease_and_build_metadata():
    for value in ("0.1.0", "1.0.0", "2.10.3", "0.2.0-alpha.1", "1.0.0+build.7", "4.17.36"):
        assert versioning.is_valid_version(value), value


def test_rejects_non_semver_and_leading_zero_numeric_identifiers():
    for value in ("", "1", "1.0", "01.0.0", "1.01.0", "1.0.01", "1.0.0-01", "v1.0.0"):
        assert not versioning.is_valid_version(value), value


def test_semver_precedence_and_build_metadata():
    compare = versioning.compare_versions
    assert compare("0.1.0", "0.2.0") < 0
    assert compare("1.0.0", "1.0.1") < 0
    assert compare("1.0.0-alpha", "1.0.0") < 0
    assert compare("1.0.0-alpha.2", "1.0.0-alpha.10") < 0
    assert compare("1.0.0+one", "1.0.0+two") == 0
