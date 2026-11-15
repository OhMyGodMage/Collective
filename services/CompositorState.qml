import QtQuick
import Quickshell

// Stable shell-facing compositor contract. Hyprland is the only supported backend.
Scope {
    id: root

    readonly property string currentDesktop: String(Quickshell.env("XDG_CURRENT_DESKTOP") || "")
    readonly property string sessionDesktop: String(Quickshell.env("XDG_SESSION_DESKTOP") || "")
    readonly property string desktopKey: (root.currentDesktop + ";" + root.sessionDesktop).toLowerCase()
    readonly property bool isHyprland: root.desktopKey.indexOf("hypr") >= 0

    readonly property var backend: root.isHyprland ? hyprlandState : null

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
    readonly property bool supportsScreenshotBridge: !!root.backend && root.backend.supportsScreenshotBridge === true

    signal workspaceActivatedEvent(var id, string output, int index, bool focused)
    signal windowOpenedEvent(var id, string appId, string title)
    signal windowClosedEvent(var id, string appId, string title)
    signal windowFocusEvent(var id, string appId, string title)
    signal workspaceFocusCommitFinished(bool success)

    HyprlandState {
        id: hyprlandState
        active: root.isHyprland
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
        target: root.backend
        function onWorkspaceActivatedEvent(id, output, index, focused) {
            root.forwardWorkspace(id, output, index, focused)
        }
        function onWindowOpenedEvent(id, appId, title) {
            root.forwardOpened(id, appId, title)
        }
        function onWindowClosedEvent(id, appId, title) {
            root.forwardClosed(id, appId, title)
        }
        function onWindowFocusEvent(id, appId, title) {
            root.forwardFocus(id, appId, title)
        }

        // The window switcher talks to CompositorState, not the backend
        // instance. Forward completion so its handoff can safely finish.
        function onWorkspaceFocusCommitFinished(success) {
            root.workspaceFocusCommitFinished(success)
        }
    }

    function workspaceIndex(workspace) { return root.backend ? root.backend.workspaceIndex(workspace) : 0 }
    function workspaceLabel(workspace, settings) { return root.backend ? root.backend.workspaceLabel(workspace, settings) : "Workspace" }
    function focusedWorkspace(output) { return root.backend ? root.backend.focusedWorkspace(output) : null }
    function workspacesForOutput(output) { return root.backend ? root.backend.workspacesForOutput(output) : [] }
    function windowsForWorkspace(workspaceId) { return root.backend ? root.backend.windowsForWorkspace(workspaceId) : [] }
    function focusWorkspace(output, idx) { return root.backend ? root.backend.focusWorkspace(output, idx) : false }
    function commitWorkspaceFocus(output, idx) {
        return root.backend ? root.backend.commitWorkspaceFocus(output, idx) : false
    }
    function cycleWorkspace(delta, output) { return root.backend ? root.backend.cycleWorkspace(delta, output) : false }
    function focusWindow(id) { return root.backend ? root.backend.focusWindow(id) : false }
    function closeWindow(id) { return root.backend ? root.backend.closeWindow(id) : false }
    function toggleWindowState(id) { return root.backend ? root.backend.toggleWindowState(id) : false }
    function toggleFullscreen(id) { return root.backend ? root.backend.toggleFullscreen(id) : false }
    function toggleFloating(id) { return root.backend ? root.backend.toggleFloating(id) : false }
    function moveWindowToWorkspace(id, workspace, followFocus) {
        return root.backend ? root.backend.moveWindowToWorkspace(id, workspace, followFocus) : false
    }
}
