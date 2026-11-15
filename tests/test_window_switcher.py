from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def test_window_switcher_controller_separates_focus_and_spatial_order():
    controller = read("services/WindowSwitcherController.qml")
    for marker in (
        "readonly property var orderedWindows:",
        "readonly property var spatialWindows:",
        "function windowsForWorkspace(workspaceId)",
        "function rememberWindow(id)",
        "function recordFocus(id)",
        "function seedHistory()",
        "root.focusHistory.filter(key => live.indexOf(key) >= 0)",
        "function pruneHistory()",
        "function cycle(delta)",
        "const rows = root.spatialWindows",
        "function moveSelection(direction)",
        "function activateWindow(id)",
        "function activateWorkspace(workspace)",
        "onWindowOpenedEvent",
        "onWindowClosedEvent",
        "onWindowFocusEvent",
        "onWorkspaceActivatedEvent",
        "property var compositorConnections: Connections",
        ".slice(0, 64)",
    ):
        assert marker in controller, marker
    assert "import Quickshell" in controller
    assert "Timer {" not in controller
    assert "setInterval(" not in controller


def test_window_switcher_overlay_uses_hyprland_previews_and_workspace_carousel():
    overlay = read("components/WindowSwitcherOverlay.qml")
    for marker in (
        "PanelWindow {",
        "WlrLayer.Overlay",
        "WlrKeyboardFocus.Exclusive",
        "import Quickshell.Hyprland",
        "model: Hyprland.toplevels",
        "function toplevelForAddress(address)",
        "model.get(index)",
        "ScreencopyView {",
        "captureSource: root.visible",
        "live: false",
        "visible: hasContent",
        "Qt.Key_Tab",
        "Qt.Key_Backtab",
        "Qt.ShiftModifier",
        "Qt.Key_Left",
        "Qt.Key_Right",
        "Qt.Key_Up",
        "Qt.Key_Down",
        "Qt.Key_Escape",
        "Qt.Key_Return",
        "Qt.Key_Enter",
        "root.controller.cycle(",
        "? 1 : -1",
        "root.controller.moveSelection(",
        "root.controller.activateSelected()",
        "root.controller.selectWindow(card.windowData.id)",
        "root.controller.activateWindow(card.windowData.id)",
        "root.controller.activateWorkspace(workspaceCard.modelData)",
        "root.controller.windowsForWorkspace(modelData.id)",
        "anchors.bottom: workspaceCarousel.top",
        "readonly property real aspectRatio:",
        "Flow {",
        "cardHeightBase: 236",
        "border.width: card.selected ? 3 : 1",
        "id: workspaceCarousel",
        "readonly property real ringRadiusX:",
        "readonly property real ringRadiusY:",
        "readonly property real visualScale:",
        "property int previewOffset: 0",
        "property int hoverDirection: 0",
        "interval: 520",
        "workspaceCarousel.hoverDirection",
        "workspaceCarousel.previewOffset",
        "readonly property real sourceAspect:",
        "sourceSize.width / sourceSize.height",
        "readonly property real theta:",
        "workspaceWindowPreview.toplevel.wayland",
        "workspaceCard.distance <= 2",
        "readonly property bool reducedMotion:",
        "NumberAnimation {",
        "root.revealProgress",
        "No open windows",
    ):
        assert marker in overlay, marker
    assert "id: workspaceRail" not in overlay
    assert "onEntered:" in overlay
    assert "root.controller.relativeSlot" not in overlay
    assert "Behavior on x" in overlay
    assert "COLLECTIVE  /  WINDOW CONTROL" not in overlay
    assert "Your workspace" not in overlay
    assert "id: footer" not in overlay
    assert "SHIFT + TAB" not in overlay
    assert "anchors.margins: -5" not in overlay
    assert "scale: selected" not in overlay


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


def test_dock_width_hugs_the_application_menu():
    dock = read("components/Dock.qml")
    assert "60 + root.visibleApps.length * root.basePitch" in dock
    assert "width: root.basePitch" in dock
    assert "root.basePitch + 12 * influence" not in dock
    assert "root.pointerInside ? 12" not in dockdef test_hyprland_window_activation_switches_workspace_first():
    state = read("services/HyprlandState.qml")
    assert "function focusWindow(id)" in state
    assert "root.windowForId(id)" in state
    assert "root.workspaces.find(ws => Number(ws.id) === Number(win.workspace_id))" in state
    assert 'hl.dsp.focus({ workspace = ' in state
    assert 'on_current_monitor = true' in state
    assert 'workspaceDispatchProcess.exec(["hyprctl", "dispatch", expression])' in state
    assert 'windowDispatchProcess.exec([' in state
    assert 'hl.dsp.focus({ window = ' in state
    assert r'hyprctl dispatch \"$1\"' in state
    assert r'hyprctl dispatch \"$2\"' in state
    assert 'Collective Hyprland: workspace dispatch failed' in state
    assert 'Collective Hyprland: window activation failed' in state
    assert "focusmonitor" not in state
    assert '"address:" + address' in state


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


def test_dock_width_hugs_the_application_menu():
    dock = read("components/Dock.qml")
    assert "60 + root.visibleApps.length * root.basePitch" in dock
    assert "width: root.basePitch" in dock
    assert "root.basePitch + 12 * influence" not in dock
    assert "root.pointerInside ? 12" not in dock
