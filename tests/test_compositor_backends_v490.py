from __future__ import annotations

import importlib.util
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def load(rel: str, name: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


def test_facade_registers_only_hyprland_and_halley():
    source = read("services/CompositorState.qml")
    for marker in [
        'Quickshell.env("XDG_CURRENT_DESKTOP")',
        'Quickshell.env("XDG_SESSION_DESKTOP")',
        "readonly property bool isHalley:",
        "readonly property bool isHyprland:",
        "HalleyState {",
        "HyprlandState {",
        "readonly property bool supportsScreenshotBridge:",
        "readonly property var backend:",
    ]:
        assert marker in source
    assert source.count("Connections {") == 1
    for retired in ["NiriState {", "ScrollState {", "TriadState {", "TRIAD_SESSION_ID"]:
        assert retired not in source


def test_hyprland_bridge_is_event_driven_and_rejects_retired_backends():
    snapshot = read("services/SnapshotCompositorState.qml")
    source = read("scripts/compositor-state-bridge.py")
    bridge = load("scripts/compositor-state-bridge.py", "collective_compositor_bridge")
    assert "Process {" in snapshot and "repeat: true" not in snapshot
    assert "class HyprlandBackend" in source
    assert "HYPRLAND_INSTANCE_SIGNATURE" in source
    assert '".socket2.sock"' in source
    assert "EVENT_DEBOUNCE_SECONDS" in source
    assert bridge.backend_for("hyprland").name == "Hyprland"
    for name in ("niri", "scroll", "triad", "river"):
        with pytest.raises(ValueError):
            bridge.backend_for(name)


def test_hyprland_layout_uses_neutral_grid_positions():
    bridge = load("scripts/compositor-state-bridge.py", "collective_compositor_bridge")
    windows = [
        {"id": 1, "output": "DP-1", "workspace_id": 1, "x": 0, "y": 0, "width": 900, "height": 900, "is_floating": False},
        {"id": 2, "output": "DP-1", "workspace_id": 1, "x": 920, "y": 0, "width": 900, "height": 900, "is_floating": False},
        {"id": 3, "output": "DP-1", "workspace_id": 1, "x": 0, "y": 920, "width": 900, "height": 900, "is_floating": False},
    ]
    bridge.assign_grid_positions(windows)
    assert [w["layout"]["grid_position"] for w in windows] == [[1, 1], [2, 1], [1, 2]]


def test_halley_keeps_native_field_cluster_semantics():
    halley = read("services/HalleyState.qml")
    helper = read("scripts/halley-state.py")
    for marker in [
        'compositorName: "Halley"', "supportsCloseWindow: true",
        "supportsToggleWindowState: true", "supportsToggleFullscreen: false",
        "supportsToggleFloating: false", "supportsMoveWindowToWorkspace: false",
        "supportsScreenshotBridge: true", "function clusterSlot",
        'context_kind === "field"', 'context_kind === "cluster"',
    ]:
        assert marker in halley
    assert '"context_kind": "field"' in helper
    assert '"context_kind": "cluster"' in helper


def test_screenshot_routing_is_capability_driven_and_limited_to_two_backends():
    facade = read("services/CompositorState.qml")
    shell = read("components/ShellSurface.qml")
    stage = read("components/stage/StageCanvas.qml")
    helper = load("scripts/stage-screenshot.py", "collective_stage_screenshot")
    assert "root.compositor.supportsScreenshotBridge === true" in shell
    assert "root.compositor.supportsScreenshotBridge === true" in stage
    assert helper.SUPPORTED == {"halley", "hyprland"}
    assert "readonly property bool supportsScreenshotBridge:" in facade
    assert helper.plan_for("Halley")["engine"] == "halley-native-menu"
    assert helper.plan_for("Hyprland")["engine"] == "grim-slurp-region"
    for name in ("Niri", "Scroll", "Triad", "River"):
        assert helper.plan_for(name)["engine"] == "unsupported"


def test_window_identity_and_actions_keep_explicit_contracts():
    facade = read("services/CompositorState.qml")
    tile = read("components/stage/WindowTile.qml")
    well = read("components/stage/WorkspaceWell.qml")
    panel = read("panels/WindowPanel.qml")
    assert "readonly property var focusedWindowId:" in facade
    assert "readonly property var windowId:" in tile
    assert "property var selectedWindowId: -1" in well
    assert "return !!root.compositor && root.compositor[name] === true" in panel
    assert "allowFullscreen: !!root.compositor && root.compositor.supportsToggleFullscreen === true" in well
    assert "allowFloating: !!root.compositor && root.compositor.supportsToggleFloating === true" in well
    assert "allowClose: !!root.compositor && root.compositor.supportsCloseWindow === true" in well


def test_hyprland_large_window_addresses_remain_exact(monkeypatch):
    bridge = load("scripts/compositor-state-bridge.py", "collective_compositor_bridge")
    address = "0x560fa8892320"
    responses = {
        ("hyprctl", "-j", "monitors", "all"): [{"id": 0, "name": "DP-1", "focused": True, "activeWorkspace": {"id": 1, "name": "1"}}],
        ("hyprctl", "-j", "workspaces"): [{"id": 1, "name": "1", "monitor": "DP-1", "windows": 1, "lastwindow": address, "tiledLayout": "hy3"}],
        ("hyprctl", "-j", "clients"): [{
            "address": address, "mapped": True, "hidden": False, "visible": True,
            "at": [964, 34], "size": [952, 1042], "workspace": {"id": 1, "name": "1"},
            "floating": False, "monitor": 0, "class": "footclient", "title": "Foot",
            "fullscreen": 0, "fullscreenClient": 0,
        }],
        ("hyprctl", "-j", "activewindow"): {"address": address},
    }
    monkeypatch.setattr(bridge, "run_json", lambda argv, timeout=2.5: responses[tuple(argv)])
    snapshot = bridge.HyprlandBackend().snapshot()
    expected = int(address, 16)
    assert 2**31 < expected < 2**53
    assert snapshot["focusedWindowId"] == expected
    assert snapshot["windows"][0]["id"] == expected
    assert snapshot["windows"][0]["address"] == address


def test_visual_components_do_not_call_native_compositor_commands():
    forbidden = ["hyprctl", "halleyctl"]
    for base in (ROOT / "modules", ROOT / "panels", ROOT / "components"):
        for path in base.rglob("*.qml"):
            source = path.read_text(encoding="utf-8")
            for command in forbidden:
                assert command not in source, (path.relative_to(ROOT), command)
