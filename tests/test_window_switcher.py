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
        "root.compositor.focusWorkspace(output, index)",
        "wasAlreadyFocused",
        "pendingWorkspaceFocus",
        "workspaceFocusCommitTimer",
        "workspaceFocusDispatchTimer",
        "workspaceFocusWatchdogTimer",
        "handoffCurtainVisible",
        "interval: 3000",
        "property bool closing: false",
        "interval: 220",
        "interval: 180",
        "onWindowOpenedEvent",
        "onWindowClosedEvent",
        "onWindowFocusEvent",
        "onWorkspaceActivatedEvent",
        "property var compositorConnections: Connections",
        ".slice(0, 64)",
    ):
        assert marker in controller, marker
    assert "import Quickshell" in controller
    workspace_activation = controller.split("function activateWorkspace(workspace)", 1)[1].split(
        "property var compositorConnections", 1)[0]
    assert "if (!wasAlreadyFocused)" in workspace_activation
    assert "root.pendingWorkspaceFocus = { output: output, index: index }" in workspace_activation
    assert "const accepted = root.compositor.focusWorkspace(output, index)" in workspace_activation
    assert "return accepted" in workspace_activation
    assert "root.close()" not in workspace_activation
    close_block = controller.split("function close()", 1)[1].split("function toggle()", 1)[0]
    assert "root.pendingWorkspaceFocus" in close_block
    assert "workspaceFocusCommitTimer.restart()" in close_block
    timer_block = controller.split("Timer {", 1)[1].split("readonly property var orderedWindows", 1)[0]
    assert "if (!root.pendingWorkspaceFocus || !root.compositor)" in timer_block
    assert "if (!root.closing)" in timer_block
    assert "root.open = false" in timer_block
    assert "workspaceFocusDispatchTimer.restart()" in timer_block
    assert "workspaceFocusCommitFinished" in controller
    dispatch_timer_block = controller.split("property Timer workspaceFocusDispatchTimer:", 1)[1].split(
        "// Focus order", 1)[0]
    assert "root.compositor.commitWorkspaceFocus(target.output, target.index)" in dispatch_timer_block
    assert "workspaceFocusWatchdogTimer.restart()" in dispatch_timer_block
    assert "activeIndex === Number(target.index)" in dispatch_timer_block
    assert "workspaceFocusWatchdogTimer.stop()" in controller
    assert "workspace focus handoff timed out" in controller
    assert "root.open = false" not in dispatch_timer_block
    assert "onWorkspaceFocusCommitFinished(success)" in controller
    assert "root.closing = false" in controller.split(
        "function onWorkspaceFocusCommitFinished(success)", 1)[1]
    assert "root.pendingWorkspaceFocus = null" in controller.split(
        "function onWorkspaceFocusCommitFinished(success)", 1)[1]
    assert "root.closing = true" in close_block
    assert "root.open = false" in close_block
    window_activation = controller.split("function activateWindow(id)", 1)[1].split("function activateSelected()", 1)[0]
    assert "root.pendingWorkspaceFocus = null" in window_activation
    assert "setInterval(" not in controller


def test_compositor_state_forwards_workspace_focus_commit_contract():
    state = read("services/CompositorState.qml")
    assert "signal workspaceFocusCommitFinished(bool success)" in state
    assert "function onWorkspaceFocusCommitFinished(success)" in state
    assert "root.workspaceFocusCommitFinished(success)" in state
    assert "function commitWorkspaceFocus(output, idx)" in state
    assert "root.backend.commitWorkspaceFocus(output, idx)" in state


def test_window_switcher_handoff_curtain_is_noninteractive():
    curtain = read("components/WindowSwitcherHandoffOverlay.qml")
    assert "PanelWindow {" in curtain
    assert "controller.handoffCurtainVisible" in curtain
    assert "WlrLayer.Overlay" in curtain
    assert "WlrKeyboardFocus.None" in curtain
    assert 'color: "#ff090910"' in curtain


def test_window_switcher_overlay_uses_hyprland_previews_and_workspace_carousel():
    overlay = read("components/WindowSwitcherOverlay.qml")
    for marker in (
        "PanelWindow {",
        "WlrLayer.Overlay",
        "WlrKeyboardFocus.Exclusive",
        "root.controller.closing",
        "WlrKeyboardFocus.None",
        'root.controller.closing ? "#ff090910" : "#ee090910"',
        'root.controller.closing ? "#ff0d0b16" : "#f00d0b16"',
        'root.controller.closing ? "#ff06050b" : "#f507060c"',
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
        "border.width: card.selected ? 1.25 : 0.75",
        "id: workspaceCarousel",
        "height: 370",
        "Math.min(620, Math.max(340, width * 0.36))",
        "Math.min(width * 0.53, 980)",
        "readonly property real ringRadiusX:",
        "readonly property real ringRadiusY:",
        "readonly property real visualScale:",
        "distance === 0 ? 1.08",
        "property int previewOffset: 0",
        "property int hoverDirection: 0",
        "interval: 520",
        "HoverHandler {",
        "const edge = workspaceCarousel.width * 0.35",
        "return Math.max(0, Math.min(count - 1, base + previewOffset))",
        "const minimumOffset = -base",
        "const maximumOffset = count - 1 - base",
        "if (nextOffset === workspaceCarousel.previewOffset)",
        "workspaceCard.index - base : 0",
        "workspaceCarousel.previewOffset",
        "anchors.fill: parent",
        "color: \"transparent\"",
        "border.width: modelData.is_focused ? 1.0 : 0.75",
        "Qt.rgba(1, 1, 1, 0.78)",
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
    assert "root.controller.relativeSlot" not in overlay
    assert "Behavior on x" in overlay
    assert "COLLECTIVE  /  WINDOW CONTROL" not in overlay
    assert "Your workspace" not in overlay
    assert "id: footer" not in overlay
    assert "SHIFT + TAB" not in overlay
    assert "anchors.margins: -5" not in overlay
    assert "scale: selected" not in overlay
    assert "root.mix(root.surfaceColor, root.accentColor, 0.14)" not in overlay
    assert 'color: workspaceCard.distance === 0 ? root.accentColor' not in overlay
    assert "border.color: modelData.is_focused\n                                    ? root.accentColor" not in overlay
    assert "height: 1.5\n                        color: root.accentColor" not in overlay
    workspace_carousel = overlay.split("id: workspaceCarousel", 1)[1]
    assert 'color: root.mix(root.surfaceColor, "#08070d", 0.18)' not in workspace_carousel


def test_hyprland_window_activation_switches_workspace_first():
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
    assert "signal workspaceFocusCommitFinished(bool success)" in state
    assert "root.workspaceFocusCommitFinished(success)" in state
    assert "function commitWorkspaceFocus(output, idx)" in state
    assert 'workspaceFocusCommitProcess.exec(["hyprctl", "dispatch", expression])' in state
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
        "WindowSwitcherHandoffOverlay {",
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
