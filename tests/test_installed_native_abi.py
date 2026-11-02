from __future__ import annotations

import importlib.util
import json
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "check-installed-native-abi.py"
SPEC = importlib.util.spec_from_file_location("check_installed_native_abi", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
checker = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(checker)


def test_missing_installed_root_is_operational_error(tmp_path, capsys):
    result = checker.main(["--root", str(tmp_path / "missing")])
    captured = capsys.readouterr()
    assert result == 2
    assert "does not exist" in captured.err


def test_missing_readelf_is_operational_error(tmp_path, capsys):
    with patch.object(checker.shutil, "which", return_value=None):
        result = checker.main(["--root", str(tmp_path)])
    captured = capsys.readouterr()
    assert result == 2
    assert "readelf is required" in captured.err


def test_compatible_tree_is_silent(tmp_path, capsys):
    with patch.object(checker, "audit_installed_tree", return_value=([], {"modules": {}})):
        result = checker.main(["--root", str(tmp_path)])
    captured = capsys.readouterr()
    assert result == 0
    assert captured.out == ""
    assert captured.err == ""


def test_missing_soname_names_module_and_dependency(tmp_path, capsys):
    errors = ["Collective/lib/libcollective_media.so: dependency libMpvQt.so.3 cannot be resolved"]
    with patch.object(checker, "audit_installed_tree", return_value=(errors, {"modules": {}})):
        result = checker.main(["--root", str(tmp_path)])
    captured = capsys.readouterr()
    assert result == 1
    assert "[Collective.Media]" in captured.err
    assert "libMpvQt.so.3" in captured.err
    assert "No files were changed" in captured.err


def test_json_report_records_status(tmp_path):
    report_path = tmp_path / "abi-report.json"
    with patch.object(checker, "audit_installed_tree", return_value=([], {"modules": {"Collective.Media": {}}})):
        result = checker.main(["--root", str(tmp_path), "--json", str(report_path)])
    report = json.loads(report_path.read_text(encoding="utf-8"))
    assert result == 0
    assert report["status"] == "passed"
    assert report["checkType"] == "installed-native-module-compatibility"


def test_checker_failure_to_run_returns_operational_error(tmp_path, capsys):
    with patch.object(checker, "audit_installed_tree", side_effect=RuntimeError("readelf unavailable")):
        result = checker.main(["--root", str(tmp_path)])
    captured = capsys.readouterr()
    assert result == 2
    assert "could not run" in captured.err
