from __future__ import annotations

import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def load_bridge():
    path = ROOT / "scripts/compositor-state-bridge.py"
    spec = importlib.util.spec_from_file_location("collective_compositor_bridge", path)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


def test_facade_registers_only_hyprland():
    source = read("services/CompositorState.qml")
    for fragment in [
        'Quickshell.env("XDG_CURRENT_DESKTOP")',
        'Quickshell.env("XDG_SESSION_DESKTOP")',
        "readonly property bool isHyprland:",
        "HyprlandState {",
        "readonly property var backend:",
    ]:
        assert fragment in source
    for retired in ["isHalley", "HalleyState {", "halleyctl", "TRIAD_SESSION_ID", "isTriad", "isScroll", "isNiri",
                    "ScrollState {", "TriadState {", "NiriState {"]:
        assert retired not in source


def test_bridge_contains_only_the_hyprland_backend():
    bridge = read("scripts/compositor-state-bridge.py")
    assert "class HyprlandBackend" in bridge
    assert "EVENT_DEBOUNCE_SECONDS" in bridge
    assert "assign_grid_positions" in bridge
    for retired in ["class ScrollBackend", "class TriadBackend", "scrollmsg",
                    '"triad", "msg"', "river-triad"]:
        assert retired not in bridge


def test_window_identity_is_not_limited_to_signed_qml_int():
    facade = read("services/CompositorState.qml")
    tile = read("components/stage/WindowTile.qml")
    well = read("components/stage/WorkspaceWell.qml")
    home = read("components/stage/StageHome.qml")
    panel = read("panels/WindowPanel.qml")
    assert "readonly property var focusedWindowId:" in facade
    assert "readonly property var windowId:" in tile
    assert "signal activateRequested(var windowId)" in tile
    assert "property var selectedWindowId: -1" in well
    assert "property var selectedWindowId: -1" in home
    assert "readonly property var windowId:" in panel


def test_hyprland_large_addresses_remain_exact(monkeypatch):
    bridge = load_bridge()
    address = "0x560fa8892320"
    responses = {
        ("hyprctl", "-j", "monitors", "all"): [{
            "id": 0, "name": "DP-1", "focused": True,
            "activeWorkspace": {"id": 1, "name": "1"},
        }],
        ("hyprctl", "-j", "workspaces"): [{
            "id": 1, "name": "1", "monitor": "DP-1", "windows": 1,
            "lastwindow": address, "tiledLayout": "hy3",
        }],
        ("hyprctl", "-j", "clients"): [{
            "address": address, "mapped": True, "hidden": False, "visible": True,
            "at": [964, 34], "size": [952, 1042], "workspace": {"id": 1, "name": "1"},
            "floating": False, "monitor": 0, "class": "footclient", "title": "Foot",
            "fullscreen": 0, "fullscreenClient": 0,
        }],
        ("hyprctl", "-j", "activewindow"): {"address": address},
    }
    monkeypatch.setattr(bridge, "run_json", lambda argv, timeout=2.5: responses[tuple(argv)])
    snap = bridge.HyprlandBackend().snapshot()
    expected = int(address, 16)
    assert expected > 2**31
    assert expected < 2**53
    assert snap["focusedWindowId"] == expected
    assert snap["windows"][0]["id"] == expected
    assert snap["windows"][0]["address"] == address


def test_backend_action_vocabulary_stays_out_of_visual_shell():
    visual_roots = [ROOT / "modules", ROOT / "panels", ROOT / "components"]
    forbidden = ["hyprctl", "scrollmsg", "triad msg"]
    for base in visual_roots:
        for path in base.rglob("*.qml"):
            text = path.read_text(encoding="utf-8")
            for token in forbidden:
                assert token not in text, (path.relative_to(ROOT), token)


def test_screenshot_capability_is_exposed_by_supported_backends():
    facade = read("services/CompositorState.qml")
    snapshot = read("services/SnapshotCompositorState.qml")
    hyprland = read("services/HyprlandState.qml")
    assert "readonly property bool supportsScreenshotBridge:" in facade
    assert "property bool supportsScreenshotBridge: false" in snapshot
    assert "supportsScreenshotBridge: true" in hyprland
    assert not (ROOT / "services/HalleyState.qml").exists()
    assert not (ROOT / "scripts/halley-state.py").exists()
    deploy = json.loads(read("collective-deploy.json"))
    assert "scripts/halley-state.py" not in deploy["scripts"]


def test_facade_forwards_events_only_from_selected_backend():
    facade = read("services/CompositorState.qml")
    assert facade.count("    Connections {") == 1
    assert "target: root.backend" in facade
