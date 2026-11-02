from __future__ import annotations

import importlib.util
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


def test_facade_detects_all_supported_compositors_and_prioritizes_triad():
    source = read("services/CompositorState.qml")
    for fragment in [
        'Quickshell.env("XDG_CURRENT_DESKTOP")',
        'Quickshell.env("XDG_SESSION_DESKTOP")',
        'Quickshell.env("TRIAD_SESSION_ID")',
        "readonly property bool isTriad:",
        "readonly property bool isHalley:",
        "readonly property bool isScroll:",
        "readonly property bool isHyprland:",
        "readonly property bool isNiri:",
        "ScrollState {",
        "HyprlandState {",
        "TriadState {",
        "readonly property var backend:",
    ]:
        assert fragment in source
    assert source.index("root.isTriad ? triadState") < source.index(": root.isHalley ? halleyState")


def test_new_backends_are_native_event_driven_and_capability_bounded():
    snapshot = read("services/SnapshotCompositorState.qml")
    bridge = read("scripts/compositor-state-bridge.py")
    assert "Process {" in snapshot
    assert "repeat: true" not in snapshot
    assert "event stream" in bridge.lower()
    assert '["workspace","window","output"]' in bridge
    assert '".socket2.sock"' in bridge
    assert '["triad", "msg", "event-stream"]' in bridge
    assert "while True" in bridge  # reconnect loop, not an idle state poll
    assert "EVENT_DEBOUNCE_SECONDS" in bridge

    for rel in ["services/ScrollState.qml", "services/HyprlandState.qml", "services/TriadState.qml"]:
        source = read(rel)
        for capability in [
            "supportsCloseWindow: true",
            "supportsToggleFullscreen: true",
            "supportsToggleFloating: true",
            "supportsMoveWindowToWorkspace: true",
        ]:
            assert capability in source, (rel, capability)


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


def test_scroll_normalization_uses_real_tree_geometry(monkeypatch):
    bridge = load_bridge()
    workspaces = [{
        "id": 4, "num": 1, "name": "1", "output": "DP-1",
        "focused": True, "visible": True, "urgent": False, "layout": "horizontal",
    }]
    tree = {
        "id": 1, "type": "root", "nodes": [{
            "id": 3, "type": "output", "name": "DP-1", "nodes": [{
                "id": 4, "type": "workspace", "name": "1", "num": 1,
                "focused": True, "visible": True, "nodes": [
                    {"id": 8, "type": "con", "name": "Zen", "app_id": "zen", "pid": 100,
                     "focused": False, "floating": "auto_off", "fullscreen_mode": 0,
                     "rect": {"x": 12, "y": 34, "width": 944, "height": 1034}, "nodes": [], "floating_nodes": []},
                    {"id": 10, "type": "con", "name": "Foot", "app_id": "footclient", "pid": 101,
                     "focused": True, "floating": "auto_off", "fullscreen_mode": 0,
                     "rect": {"x": 964, "y": 34, "width": 944, "height": 1034}, "nodes": [], "floating_nodes": []},
                ], "floating_nodes": []
            }], "floating_nodes": []
        }], "floating_nodes": []
    }

    def fake(argv, timeout=2.5):
        return workspaces if argv[-1] == "get_workspaces" else tree

    monkeypatch.setattr(bridge, "run_json", fake)
    snap = bridge.ScrollBackend().snapshot()
    assert snap["compositor"] == "Scroll"
    assert snap["focusedWindowId"] == 10
    assert [w["app_id"] for w in snap["windows"]] == ["zen", "footclient"]
    assert snap["windows"][0]["layout"]["pos_in_scrolling_layout"] == [1, 1]
    assert snap["windows"][1]["layout"]["pos_in_scrolling_layout"] == [2, 1]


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


def test_triad_normalization_maps_native_columns_and_large_ids(monkeypatch):
    bridge = load_bridge()
    window_id = 4278190149
    state_payload = {
        "ok": True, "triad": {"state": {
            "layout": {
                "active_workspace_idx": 1,
                "workspaces": [{
                "tag_id": 1, "workspace_idx": 1, "name": None, "output": "DP-1",
                "layout": "scroller", "layout_kind": "builtin", "is_active": True,
                "is_output_visible": True, "is_urgent": False, "focused_window_id": window_id,
                    "columns": [{"idx": 1, "windows": [window_id]}],
                }],
            },
            "windows": [{
                "id": window_id, "title": "Foot", "app_id": "footclient", "workspace_idx": 1,
                "tag_id": 1, "output": "DP-1", "is_focused": True, "is_floating": False,
                "is_fullscreen": False, "is_minimized": False,
                "actual_size": {"width": 954, "height": 1042},
                "floating_geometry": {"x": 0, "y": 0, "width": 0, "height": 0},
            }],
        }}
    }
    monkeypatch.setattr(bridge, "run_json", lambda argv, timeout=2.5: state_payload)
    snap = bridge.TriadBackend().snapshot()
    assert window_id > 2**31
    assert snap["focusedWindowId"] == window_id
    assert snap["workspaces"][0]["id"] == 1
    assert snap["windows"][0]["layout"]["pos_in_scrolling_layout"] == [1, 1]


def test_backend_action_vocabulary_stays_out_of_visual_shell():
    visual_roots = [ROOT / "modules", ROOT / "panels", ROOT / "components"]
    forbidden = ["scrollmsg", "hyprctl", "triad msg"]
    for base in visual_roots:
        for path in base.rglob("*.qml"):
            text = path.read_text(encoding="utf-8")
            for token in forbidden:
                assert token not in text, (path.relative_to(ROOT), token)


def test_screenshot_capability_is_exposed_by_supported_backends():
    facade = read("services/CompositorState.qml")
    snapshot = read("services/SnapshotCompositorState.qml")
    hyprland = read("services/HyprlandState.qml")
    halley = read("services/HalleyState.qml")
    assert "readonly property bool supportsScreenshotBridge:" in facade
    assert "property bool supportsScreenshotBridge: false" in snapshot
    assert "supportsScreenshotBridge: true" in hyprland
    assert "supportsScreenshotBridge: true" in halley


def test_facade_forwards_events_only_from_selected_backend():
    facade = read("services/CompositorState.qml")
    assert facade.count("    Connections {") == 1
    assert "target: root.backend" in facade
