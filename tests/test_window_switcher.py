from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def test_window_switcher_controller_uses_bounded_event_driven_focus_history():
    controller = read("services/WindowSwitcherController.qml")
    for marker in (
        "readonly property var orderedWindows:",
        "function rememberWindow(id)",
        "function recordFocus(id)",
        "function seedHistory()",
        "root.focusHistory.filter(key => live.indexOf(key) >= 0)",
        "function pruneHistory()",
        "function relativeSlot(id)",
        "function cycle(delta)",
        "function activateWindow(id)",
        "function activateWorkspace(workspace)",
        "onWindowOpenedEvent",
        "onWindowClosedEvent",
        "onWindowFocusEvent",
        "onWorkspaceActivatedEvent",
        ".slice(0, 64)",
    ):
        assert marker in controller, marker
    assert "import Quickshell" in controller
    assert "Timer {" not in controller
    assert "setInterval(" not in controller


def test_window_switcher_overlay_is_exclusive_and_supports_requested_controls():
    overlay = read("components/WindowSwitcherOverlay.qml")
    for marker in (
        "PanelWindow {",
        "WlrLayer.Overlay",
        "WlrKeyboardFocus.Exclusive",
        "Qt.Key_Tab",
        "Qt.ShiftModifier",
        "Qt.Key_Escape",
        "Qt.Key_Return",
        "Qt.Key_Enter",
        "root.controller.cycle(",
        "root.controller.activateSelected()",
        "root.controller.selectWindow(card.modelData.id)",
        "root.controller.activateWindow(card.modelData.id)",
        "root.controller.activateWorkspace(modelData)",
        "Behavior on x",
        "Behavior on y",
        "Behavior on scale",
        "readonly property bool reducedMotion:",
        "NumberAnimation {",
        "root.revealProgress",
        "FOCUS TARGET",
        "RECENT WINDOW",
        "No open windows",
    ):
        assert marker in overlay, marker


def test_shell_routes_window_switcher_ipc_and_keeps_it_per_output():
    shell = read("shell.qml")
    for marker in (
        'target: "window-switcher"',
        "windowSwitcherController.toggle()",
        "windowSwitcherController.openOverview()",
        "windowSwitcherController.close()",
        "windowSwitcherController.targetScreenName ===",
        "WindowSwitcherOverlay {",
        "controller: windowSwitcherController",
    ):
        assert marker in shell, marker


def test_window_switcher_yields_existing_shell_surfaces_and_dock():
    surface = read("components/ShellSurface.qml")
    assert "property bool windowSwitcherActive: false" in surface
    assert "&& !root.windowSwitcherActive" in surface
    assert "root.windowSwitcherActive || searchDrawer.windowVisible" in surface
    assert "if (root.windowSwitcherActive) {" in surface
    assert "topDrawer.closeHost()" in surface
    assert "searchDrawer.closeDrawer()" in surface



def test_release_manifest_registers_the_switcher_capabilities():
    import json

    manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
    features = manifest["features"]
    for key in (
        "windowSwitcherOverview",
        "windowSwitcherFocusHistory",
        "windowSwitcherSpatialCards",
        "windowSwitcherWorkspaceRail",
        "windowSwitcherExclusiveKeyboard",
    ):
        assert features.get(key) == 1, key
