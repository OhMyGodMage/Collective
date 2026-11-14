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
        "services/HyprlandState.qml": 'Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "hyprland"',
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
    shell = (ROOT / "shell.qml").read_text(encoding="utf-8")
    palette = (ROOT / "services/WallpaperPalette.qml").read_text(encoding="utf-8")
    indexer = (ROOT / "scripts/wallpaper-index.py").read_text(encoding="utf-8")

    assert 'Quickshell.env("COLLECTIVE_SETTINGS_DIR")' in settings
    assert 'path: root.globalSettingsOwner ? "/dev/null" : root.settingsRoot + "/bar.json"' in settings
    assert 'watchChanges: !root.globalSettingsOwner' in settings
    assert 'path: root.monitorSettingsPath.length > 0 ? root.monitorSettingsPath : "/dev/null"' in settings
    assert 'id: globalSettings\n        useMonitorOverride: false' in shell
    assert 'globalSettingsOwner: globalSettings' in shell
    assert 'Quickshell.env("COLLECTIVE_SETTINGS_DIR")' in palette
    assert 'Quickshell.env("COLLECTIVE_CACHE_DIR")' in palette
    assert 'os.environ.get("COLLECTIVE_CACHE_DIR", "")' in indexer


def test_candidate_launcher_uses_local_modules_and_seeded_private_state(tmp_path: Path) -> None:
    bash = shutil.which("bash")
    real_python = shutil.which("python3")
    assert bash is not None, "Bash is required"
    assert real_python is not None, "Python is required"

    home = tmp_path / "home"
    live_settings = home / ".config" / "collective"
    live_settings.mkdir(parents=True)
    original_settings = '{"appearance":{"material":"#18212b"},"custom":{"preserve":true}}\n'
    settings_file = live_settings / "bar.json"
    settings_file.write_text(original_settings, encoding="utf-8")

    state_home = tmp_path / "state"
    cache_home = tmp_path / "cache"
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()

    capture = tmp_path / "launch.json"
    audit_log = tmp_path / "audit.log"
    audit_script = ROOT / "scripts/native-module-audit.py"

    mock_qs = bin_dir / "qs"
    mock_qs.write_text(
        "#!/usr/bin/env python3\n"
        "import json, os, sys\n"
        "from pathlib import Path\n"
        "payload = {\n"
        "  'argv': sys.argv[1:],\n"
        "  'qml_import_path': os.environ.get('QML_IMPORT_PATH'),\n"
        "  'settings_dir': os.environ.get('COLLECTIVE_SETTINGS_DIR'),\n"
        "  'cache_dir': os.environ.get('COLLECTIVE_CACHE_DIR'),\n"
        "}\n"
        "Path(os.environ['COLLECTIVE_TEST_CAPTURE']).write_text(\n"
        "    json.dumps(payload), encoding='utf-8'\n"
        ")\n",
        encoding="utf-8",
    )
    mock_qs.chmod(0o755)

    mock_cmake = bin_dir / "cmake"
    mock_cmake.write_text(
        "#!/usr/bin/env bash\n"
        "set -Eeuo pipefail\n"
        "case \"${1:-}\" in\n"
        "  -S)\n"
        "    build_dir=\"\"\n"
        "    while (($#)); do\n"
        "      if [[ \"$1\" == \"-B\" ]]; then\n"
        "        shift\n"
        "        build_dir=\"${1:?missing build directory}\"\n"
        "        break\n"
        "      fi\n"
        "      shift\n"
        "    done\n"
        "    [[ -n \"$build_dir\" ]]\n"
        "    mkdir -p -- \"$build_dir\"\n"
        "    ;;\n"
        "  --build) exit 0 ;;\n"
        "  --install)\n"
        "    : \"${DESTDIR:?DESTDIR must be set}\"\n"
        "    mkdir -p -- \"$DESTDIR/usr/Collective/Media\" "
        "\"$DESTDIR/usr/Caelestia/Blobs\"\n"
        "    touch -- \"$DESTDIR/usr/.mock-native-build\"\n"
        "    ;;\n"
        "  *) printf 'unexpected mock cmake arguments: %s\\n' \"$*\" >&2; exit 90 ;;\n"
        "esac\n",
        encoding="utf-8",
    )
    mock_cmake.chmod(0o755)

    mock_python = bin_dir / "python3"
    mock_python.write_text(
        "#!/usr/bin/env bash\n"
        "set -Eeuo pipefail\n"
        "if [[ \"${1:-}\" == \"$COLLECTIVE_AUDIT_SCRIPT\" ]]; then\n"
        "  stage_root=\"${2:?missing staged module root}\"\n"
        "  [[ -f \"$stage_root/.mock-native-build\" ]]\n"
        "  [[ -d \"$stage_root/Collective/Media\" ]]\n"
        "  [[ -d \"$stage_root/Caelestia/Blobs\" ]]\n"
        "  printf '%s\\n' \"$stage_root\" >> \"$COLLECTIVE_AUDIT_LOG\"\n"
        "  exit \"${COLLECTIVE_TEST_AUDIT_STATUS:-0}\"\n"
        "fi\n"
        "exec \"$COLLECTIVE_REAL_PYTHON\" \"$@\"\n",
        encoding="utf-8",
    )
    mock_python.chmod(0o755)

    for tool in ("ninja", "c++", "readelf"):
        mock_tool = bin_dir / tool
        mock_tool.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
        mock_tool.chmod(0o755)

    env = os.environ.copy()
    env.update({
        "HOME": str(home),
        "XDG_STATE_HOME": str(state_home),
        "XDG_CACHE_HOME": str(cache_home),
        "COLLECTIVE_TEST_CAPTURE": str(capture),
        "COLLECTIVE_AUDIT_SCRIPT": str(audit_script),
        "COLLECTIVE_AUDIT_LOG": str(audit_log),
        "COLLECTIVE_REAL_PYTHON": real_python,
        "PATH": str(bin_dir) + os.pathsep + env.get("PATH", ""),
        "QML_IMPORT_PATH": "/live/qml/must/not/be/inherited",
        "COLLECTIVE_SETTINGS_DIR": "/live/settings/must/not/be/inherited",
        "COLLECTIVE_CACHE_DIR": "/live/cache/must/not/be/inherited",
    })

    launcher = ROOT / "scripts/launch-candidate.sh"
    expected_settings = state_home / "collective-candidates" / ROOT.name / "config"
    expected_cache = cache_home / "collective-candidates" / ROOT.name

    def launch(argument: str, extra_env: dict[str, str] | None = None):
        launch_env = env.copy()
        if extra_env:
            launch_env.update(extra_env)
        return subprocess.run(
            [bash, str(launcher), argument],
            env=launch_env,
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )

    # Successful launch: build, stage, audit, then execute Quickshell.
    first = launch("--dry-run")
    assert first.returncode == 0, first.stdout + first.stderr
    payload = json.loads(capture.read_text(encoding="utf-8"))

    import_paths = payload["qml_import_path"].split(os.pathsep)
    assert len(import_paths) == 2
    staged_modules = Path(import_paths[0])
    assert staged_modules.is_dir()
    assert staged_modules.parent.name.startswith("native-stage.")
    assert import_paths[1] == str(ROOT / "qml")
    assert (staged_modules / ".mock-native-build").is_file()
    assert (staged_modules / "Collective/Media").is_dir()
    assert (staged_modules / "Caelestia/Blobs").is_dir()

    assert payload["argv"] == ["-p", str(ROOT / "shell.qml"), "--dry-run"]
    assert payload["settings_dir"] == str(expected_settings)
    assert payload["cache_dir"] == str(expected_cache)
    assert (expected_settings / "bar.json").read_text(encoding="utf-8") == original_settings
    assert settings_file.read_text(encoding="utf-8") == original_settings
    assert expected_cache.is_dir()
    assert audit_log.read_text(encoding="utf-8").splitlines() == [str(staged_modules)]

    # A second launch must preserve candidate edits rather than reseed from live.
    candidate_settings = expected_settings / "bar.json"
    candidate_settings.write_text('{"candidate":true}\n', encoding="utf-8")
    settings_file.write_text('{"live":"changed"}\n', encoding="utf-8")

    second = launch("--second-launch")
    assert second.returncode == 0, second.stdout + second.stderr
    second_payload = json.loads(capture.read_text(encoding="utf-8"))
    second_stage = Path(second_payload["qml_import_path"].split(os.pathsep)[0])
    assert second_stage.is_dir()
    assert second_stage != staged_modules
    assert candidate_settings.read_text(encoding="utf-8") == '{"candidate":true}\n'
    assert settings_file.read_text(encoding="utf-8") == '{"live":"changed"}\n'

    # A failed audit must block Quickshell and remove its incomplete stage.
    successful_stages = set(expected_cache.glob("native-stage.*"))
    capture.unlink(missing_ok=True)
    failed = launch("--must-not-launch", {"COLLECTIVE_TEST_AUDIT_STATUS": "9"})

    assert failed.returncode != 0
    assert "native module audit failed" in failed.stderr
    assert not capture.exists(), "Quickshell ran despite a failed audit"
    assert set(expected_cache.glob("native-stage.*")) == successful_stages
    assert staged_modules.is_dir(), "a successful stage was unexpectedly removed"
    assert second_stage.is_dir(), "a successful stage was unexpectedly removed"
