import QtQuick
import Quickshell

// Stable shell-facing compositor contract.
//
// The visual shell still accepts the historical `niri` property name in a
// number of components, but the object passed through that property is this
// facade. Compositor-native command/state vocabulary stays behind backend
// objects so Stage, drawers, and modules remain compositor-agnostic.
Scope {
    id: root

    readonly property string currentDesktop: String(Quickshell.env("XDG_CURRENT_DESKTOP") || "")
    readonly property string sessionDesktop: String(Quickshell.env("XDG_SESSION_DESKTOP") || "")
    readonly property string desktopKey: (root.currentDesktop + ";" + root.sessionDesktop).toLowerCase()
    readonly property bool triadEnvironment: root.desktopKey.indexOf("triad") >= 0
        || (root.desktopKey.indexOf("river") >= 0 && String(Quickshell.env("TRIAD_SESSION_ID") || "").length > 0)
    readonly property bool isTriad: root.triadEnvironment
    readonly property bool isHalley: !root.isTriad && root.desktopKey.indexOf("halley") >= 0
    readonly property bool isScroll: !root.isTriad && root.desktopKey.indexOf("scroll") >= 0
    readonly property bool isHyprland: !root.isTriad && root.desktopKey.indexOf("hypr") >= 0
    readonly property bool isNiri: !root.isTriad && root.desktopKey.indexOf("niri") >= 0

    readonly property var backend: root.isTriad ? triadState
        : root.isHalley ? halleyState
        : root.isScroll ? scrollState
        : root.isHyprland ? hyprlandState
        : root.isNiri ? niriState
        : null

    readonly property bool supported: root.backend !== null
    readonly property string compositorName: root.backend
        ? String(root.backend.compositorName || "Wayland")
        : (root.sessionDesktop || root.currentDesktop || "Wayland")
    readonly property string contextNoun: root.backend ? String(root.backend.contextNoun || "Workspace") : "Workspace"

    readonly property var windows: root.backend ? root.backend.windows : []
    readonly property var workspaces: root.backend ? root.backend.workspaces : []
    readonly property var focusedWindowId: root.backend ? root.backend.focusedWindowId : -1
    readonly property string focusedTitle: root.backend ? String(root.backend.focusedTitle || "") : ""

    readonly property bool supportsCloseWindow: !!root.backend && root.backend.supportsCloseWindow === true
    readonly property bool supportsToggleFullscreen: !!root.backend && root.backend.supportsToggleFullscreen === true
    readonly property bool supportsToggleFloating: !!root.backend && root.backend.supportsToggleFloating === true
    readonly property bool supportsMoveWindowToWorkspace: !!root.backend && root.backend.supportsMoveWindowToWorkspace === true
    readonly property bool supportsToggleWindowState: !!root.backend && root.backend.supportsToggleWindowState === true

    signal workspaceActivatedEvent(var id, string output, int index, bool focused)
    signal windowOpenedEvent(var id, string appId, string title)
    signal windowClosedEvent(var id, string appId, string title)
    signal windowFocusEvent(var id, string appId, string title)

    NiriState {
        id: niriState
        active: root.isNiri
    }

    HalleyState {
        id: halleyState
        active: root.isHalley
    }

    ScrollState {
        id: scrollState
        active: root.isScroll
    }

    HyprlandState {
        id: hyprlandState
        active: root.isHyprland
    }

    TriadState {
        id: triadState
        active: root.isTriad
    }

    function forwardWorkspace(id, output, index, focused) {
        root.workspaceActivatedEvent(id, output, index, focused)
    }

    function forwardOpened(id, appId, title) {
        root.windowOpenedEvent(id, appId, title)
    }

    function forwardClosed(id, appId, title) {
        root.windowClosedEvent(id, appId, title)
    }

    function forwardFocus(id, appId, title) {
        root.windowFocusEvent(id, appId, title)
    }

    Connections {
        target: niriState
        function onWorkspaceActivatedEvent(id, output, index, focused) { root.forwardWorkspace(id, output, index, focused) }
        function onWindowOpenedEvent(id, appId, title) { root.forwardOpened(id, appId, title) }
        function onWindowClosedEvent(id, appId, title) { root.forwardClosed(id, appId, title) }
        function onWindowFocusEvent(id, appId, title) { root.forwardFocus(id, appId, title) }
    }

    Connections {
        target: halleyState
        function onWorkspaceActivatedEvent(id, output, index, focused) { root.forwardWorkspace(id, output, index, focused) }
        function onWindowOpenedEvent(id, appId, title) { root.forwardOpened(id, appId, title) }
        function onWindowClosedEvent(id, appId, title) { root.forwardClosed(id, appId, title) }
        function onWindowFocusEvent(id, appId, title) { root.forwardFocus(id, appId, title) }
    }

    Connections {
        target: scrollState
        function onWorkspaceActivatedEvent(id, output, index, focused) { root.forwardWorkspace(id, output, index, focused) }
        function onWindowOpenedEvent(id, appId, title) { root.forwardOpened(id, appId, title) }
        function onWindowClosedEvent(id, appId, title) { root.forwardClosed(id, appId, title) }
        function onWindowFocusEvent(id, appId, title) { root.forwardFocus(id, appId, title) }
    }

    Connections {
        target: hyprlandState
        function onWorkspaceActivatedEvent(id, output, index, focused) { root.forwardWorkspace(id, output, index, focused) }
        function onWindowOpenedEvent(id, appId, title) { root.forwardOpened(id, appId, title) }
        function onWindowClosedEvent(id, appId, title) { root.forwardClosed(id, appId, title) }
        function onWindowFocusEvent(id, appId, title) { root.forwardFocus(id, appId, title) }
    }

    Connections {
        target: triadState
        function onWorkspaceActivatedEvent(id, output, index, focused) { root.forwardWorkspace(id, output, index, focused) }
        function onWindowOpenedEvent(id, appId, title) { root.forwardOpened(id, appId, title) }
        function onWindowClosedEvent(id, appId, title) { root.forwardClosed(id, appId, title) }
        function onWindowFocusEvent(id, appId, title) { root.forwardFocus(id, appId, title) }
    }

    function workspaceIndex(workspace) {
        return root.backend ? root.backend.workspaceIndex(workspace) : 0
    }

    function workspaceLabel(workspace, settings) {
        return root.backend ? root.backend.workspaceLabel(workspace, settings) : "Workspace"
    }

    function focusedWorkspace(output) {
        return root.backend ? root.backend.focusedWorkspace(output) : null
    }

    function workspacesForOutput(output) {
        return root.backend ? root.backend.workspacesForOutput(output) : []
    }

    function windowsForWorkspace(workspaceId) {
        return root.backend ? root.backend.windowsForWorkspace(workspaceId) : []
    }

    function focusWorkspace(output, idx) {
        return root.backend ? root.backend.focusWorkspace(output, idx) : false
    }

    function cycleWorkspace(delta, output) {
        return root.backend ? root.backend.cycleWorkspace(delta, output) : false
    }

    function focusWindow(id) {
        return root.backend ? root.backend.focusWindow(id) : false
    }

    function closeWindow(id) {
        return root.backend ? root.backend.closeWindow(id) : false
    }

    function toggleWindowState(id) {
        return root.backend ? root.backend.toggleWindowState(id) : false
    }

    function toggleFullscreen(id) {
        return root.backend ? root.backend.toggleFullscreen(id) : false
    }

    function toggleFloating(id) {
        return root.backend ? root.backend.toggleFloating(id) : false
    }

    function moveWindowToWorkspace(id, workspace, followFocus) {
        return root.backend ? root.backend.moveWindowToWorkspace(id, workspace, followFocus) : false
    }
}
