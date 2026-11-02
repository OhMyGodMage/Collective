"""Regression tests for candidate-root and candidate-state isolation."""

from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess

import pytest


ROOT = Path(__file__).resolve().parents[1]


def test_qml_import_path_is_overridable_by_candidate_launcher() -> None:
    shell = (ROOT / "shell.qml").read_text(encoding="utf-8")
    assert "//@ pragma DefaultEnv QML_IMPORT_PATH =" in shell
    assert "//@ pragma Env QML_IMPORT_PATH =" not in shell


def test_repo_owned_runtime_helpers_resolve_from_active_shell_root() -> None:
    expected = {
        "services/QuickSettingsState.qml": 'Quickshell.shellDir + "/scripts/quick-settings.py"',
        "services/SystemStats.qml": 'Quickshell.shellDir + "/scripts/system-stats"',
        "services/HalleyState.qml": 'Quickshell.shellDir + "/scripts/halley-state.py"',
        "services/AnimationController.qml": 'Quickshell.shellDir + "/scripts/niri-animations.py"',
        "services/HyprlandState.qml": 'Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "hyprland"',
        "services/ScrollState.qml": 'Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "scroll"',
        "services/TriadState.qml": 'Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "triad"',
        "components/WallpaperPickerOverlay.qml": 'Quickshell.shellDir + "/scripts/wallpaper-index.py"',
        "components/ShellSurface.qml": 'Quickshell.shellDir + "/scripts/stage-screenshot.py"',
    }
    for relative_path, marker in expected.items():
        source = (ROOT / relative_path).read_text(encoding="utf-8")
        assert marker in source, f"{relative_path} is missing candidate-local helper path: {marker}"

    stale_path = "/.config/quickshell/collective/scripts/"
    for qml_file in ROOT.rglob("*.qml"):
        source = qml_file.read_text(encoding="utf-8")
        assert stale_path not in source, (
            f"{qml_file.relative_to(ROOT)} still points to the live installation's scripts"
        )


def test_candidate_settings_and_wallpaper_cache_support_overrides() -> None:
    settings = (ROOT / "services/Settings.qml").read_text(encoding="utf-8")
    palette = (ROOT / "services/WallpaperPalette.qml").read_text(encoding="utf-8")
    indexer = (ROOT / "scripts/wallpaper-index.py").read_text(encoding="utf-8")

    assert 'Quickshell.env("COLLECTIVE_SETTINGS_DIR")' in settings
    assert 'path: root.settingsRoot + "/bar.json"' in settings
    assert 'Quickshell.env("COLLECTIVE_SETTINGS_DIR")' in palette
    assert 'Quickshell.env("COLLECTIVE_CACHE_DIR")' in palette
    assert 'os.environ.get("COLLECTIVE_CACHE_DIR", "")' in indexer


def test_candidate_launcher_uses_local_modules_and_seeded_private_state(tmp_path: Path) -> None:
    bash = shutil.which("bash")
    assert bash is not None, "Bash is required to exercise the candidate launcher"

    home = tmp_path / "home"
    live_settings = home / ".config" / "collective"
    live_settings.mkdir(parents=True)
    original_settings = '{"appearance":{"material":"#18212b"},"custom":{"preserve":true}}\\n'
    settings_file = live_settings / "bar.json"
    settings_file.write_text(original_settings, encoding="utf-8")

    state_home = tmp_path / "state"
    cache_home = tmp_path / "cache"
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    capture = tmp_path / "launch.json"
    mock_qs = bin_dir / "qs"
    mock_qs.write_text(
        "#!/usr/bin/env python3\\n"
        "import json, os, sys\\n"
        "from pathlib import Path\\n"
        "payload = {\\n"
        "  'argv': sys.argv[1:],\\n"
        "  'qml_import_path': os.environ.get('QML_IMPORT_PATH'),\\n"
        "  'settings_dir': os.environ.get('COLLECTIVE_SETTINGS_DIR'),\\n"
        "  'cache_dir': os.environ.get('COLLECTIVE_CACHE_DIR'),\\n"
        "}\\n"
        "Path(os.environ['COLLECTIVE_TEST_CAPTURE']).write_text(json.dumps(payload), encoding='utf-8')\\n",
        encoding="utf-8",
    )
    mock_qs.chmod(0o755)

    env = os.environ.copy()
    env.update(
        {
            "HOME": str(home),
            "XDG_STATE_HOME": str(state_home),
            "XDG_CACHE_HOME": str(cache_home),
            "COLLECTIVE_TEST_CAPTURE": str(capture),
            "PATH": str(bin_dir) + os.pathsep + env.get("PATH", ""),
            "QML_IMPORT_PATH": "/live/qml/must/not/be/inherited",
            "COLLECTIVE_SETTINGS_DIR": "/live/settings/must/not/be/inherited",
            "COLLECTIVE_CACHE_DIR": "/live/cache/must/not/be/inherited",
        }
    )

    launcher = ROOT / "scripts/launch-candidate.sh"
    result = subprocess.run(
        [bash, str(launcher), "--dry-run"],
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    assert result.returncode == 0, result.stdout + result.stderr
    payload = json.loads(capture.read_text(encoding="utf-8"))

    expected_settings = state_home / "collective-candidates" / ROOT.name / "config"
    expected_cache = cache_home / "collective-candidates" / ROOT.name
    assert payload["argv"] == ["-p", str(ROOT / "shell.qml"), "--dry-run"]
    assert payload["qml_import_path"] == str(ROOT / "qml")
    assert payload["settings_dir"] == str(expected_settings)
    assert payload["cache_dir"] == str(expected_cache)
    assert (expected_settings / "bar.json").read_text(encoding="utf-8") == original_settings
    assert settings_file.read_text(encoding="utf-8") == original_settings
    assert expected_cache.is_dir()

    # A second launch must retain candidate edits rather than reseeding from live.
    candidate_settings = expected_settings / "bar.json"
    candidate_settings.write_text('{"candidate":true}\\n', encoding="utf-8")
    settings_file.write_text('{"live":"changed"}\\n', encoding="utf-8")
    second = subprocess.run(
        [bash, str(launcher), "--second-launch"],
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    assert second.returncode == 0, second.stdout + second.stderr
    assert candidate_settings.read_text(encoding="utf-8") == '{"candidate":true}\\n'
    assert settings_file.read_text(encoding="utf-8") == '{"live":"changed"}\\n'
