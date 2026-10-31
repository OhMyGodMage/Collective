import QtQuick
import Quickshell
import Quickshell.Io

// Shared event-driven snapshot adapter for compositor backends whose native
// event stream is normalized by compositor-state-bridge.py.
Scope {
    id: root

    property bool active: false
    property string compositorName: "Compositor"
    property string contextNoun: "Workspace"
    property bool supportsCloseWindow: false
    property bool supportsToggleFullscreen: false
    property bool supportsToggleFloating: false
    property bool supportsMoveWindowToWorkspace: false
    property bool supportsToggleWindowState: false
    property bool supportsScreenshotBridge: false
    property var bridgeCommand: []

    property var workspaces: []
    property var windows: []
    property var focusedWindowId: -1
    property bool initialized: false
    property bool lifecycleReady: false

    signal workspaceActivatedEvent(var id, string output, int index, bool focused)
    signal windowOpenedEvent(var id, string appId, string title)
    signal windowClosedEvent(var id, string appId, string title)
    signal windowFocusEvent(var id, string appId, string title)

    readonly property string focusedTitle: {
        const win = root.windows.find(item => item && Number(item.id) === Number(root.focusedWindowId))
        return win ? String(win.title || "") : ""
    }

    function workspaceIndex(workspace) {
        if (!workspace)
            return 0
        if (workspace.idx !== undefined)
            return Number(workspace.idx)
        if (workspace.index !== undefined)
            return Number(workspace.index)
        return 0
    }

    function workspaceLabel(workspace, settings) {
        if (!workspace)
            return root.contextNoun
        const name = String(workspace.name || "")
        const key = name.toLowerCase()
        const icons = settings && settings.workspaceIcons ? settings.workspaceIcons : {}
        const labels = settings && settings.workspaceLabels ? settings.workspaceLabels : {}
        if (Object.prototype.hasOwnProperty.call(icons, key) && icons[key])
            return String(icons[key])
        if (Object.prototype.hasOwnProperty.call(labels, key) && labels[key])
            return String(labels[key])
        return name || String(root.workspaceIndex(workspace))
    }

    function focusedWorkspace(output) {
        if (!Array.isArray(root.workspaces))
            return null
        if (output) {
            const focused = root.workspaces.find(ws => ws && String(ws.output || "") === String(output) && ws.is_focused)
            if (focused)
                return focused
            const active = root.workspaces.find(ws => ws && String(ws.output || "") === String(output) && ws.is_active)
            if (active)
                return active
        }
        return root.workspaces.find(ws => ws && ws.is_focused)
            || root.workspaces.find(ws => ws && ws.is_active) || null
    }

    function workspacesForOutput(output) {
        if (!Array.isArray(root.workspaces))
            return []
        return root.workspaces.filter(ws => ws && (!output || String(ws.output || "") === String(output)))
            .slice().sort((a, b) => root.workspaceIndex(a) - root.workspaceIndex(b))
    }

    function windowsForWorkspace(workspaceId) {
        if (!Array.isArray(root.windows))
            return []
        return root.windows.filter(win => win && Number(win.workspace_id) === Number(workspaceId))
    }

    function cycleWorkspace(delta, output) {
        const spaces = root.workspacesForOutput(output)
        if (spaces.length < 2)
            return false
        const current = root.focusedWorkspace(output)
        let position = spaces.findIndex(ws => current && Number(ws.id) === Number(current.id))
        if (position < 0)
            position = 0
        const next = spaces[(position + (Number(delta) < 0 ? -1 : 1) + spaces.length) % spaces.length]
        return next ? root.focusWorkspace(String(next.output || output || ""), root.workspaceIndex(next)) : false
    }

    // Backends override these bounded actions.
    function focusWorkspace(output, idx) { return false }
    function focusWindow(id) { return false }
    function closeWindow(id) { return false }
    function toggleWindowState(id) { return false }
    function toggleFullscreen(id) { return false }
    function toggleFloating(id) { return false }
    function moveWindowToWorkspace(id, workspace, followFocus) { return false }

    function applySnapshot(data) {
        if (!data || !Array.isArray(data.windows) || !Array.isArray(data.workspaces))
            return

        const previousWindows = root.windows
        const previousWorkspaces = root.workspaces
        const previousFocus = root.focusedWindowId
        const nextWindows = data.windows
        const nextWorkspaces = data.workspaces
        const nextFocus = data.focusedWindowId === undefined || data.focusedWindowId === null
            ? -1 : data.focusedWindowId

        if (root.initialized) {
            for (const win of nextWindows) {
                if (!win)
                    continue
                if (!previousWindows.some(old => old && Number(old.id) === Number(win.id)))
                    root.windowOpenedEvent(win.id, String(win.app_id || ""), String(win.title || ""))
            }
            for (const win of previousWindows) {
                if (!win)
                    continue
                if (!nextWindows.some(next => next && Number(next.id) === Number(win.id)))
                    root.windowClosedEvent(win.id, String(win.app_id || ""), String(win.title || ""))
            }
        }

        root.windows = nextWindows
        root.workspaces = nextWorkspaces
        root.focusedWindowId = nextFocus

        if (root.initialized && Number(nextFocus) !== Number(previousFocus)) {
            const focused = nextWindows.find(win => win && Number(win.id) === Number(nextFocus))
            root.windowFocusEvent(nextFocus,
                                  focused ? String(focused.app_id || "") : "",
                                  focused ? String(focused.title || "") : "")
        }

        if (root.initialized) {
            for (const workspace of nextWorkspaces) {
                if (!workspace || !workspace.is_focused)
                    continue
                const old = previousWorkspaces.find(item => item
                    && String(item.output || "") === String(workspace.output || "")
                    && item.is_focused)
                if (!old || Number(old.id) !== Number(workspace.id))
                    root.workspaceActivatedEvent(workspace.id, String(workspace.output || ""),
                                                 root.workspaceIndex(workspace), true)
            }
        }

        root.initialized = true
    }

    function handleLine(line) {
        if (!line || !line.trim())
            return
        try {
            root.applySnapshot(JSON.parse(line))
        } catch (error) {
            console.warn("collective: could not parse " + root.compositorName + " state:", line)
        }
    }

    function resetState() {
        root.workspaces = []
        root.windows = []
        root.focusedWindowId = -1
        root.initialized = false
    }

    function syncBridge() {
        if (!root.lifecycleReady)
            return
        restartTimer.stop()
        const shouldRun = root.active && Array.isArray(root.bridgeCommand) && root.bridgeCommand.length > 0
        if (!shouldRun) {
            stateBridge.running = false
            root.resetState()
            return
        }
        if (!stateBridge.running)
            stateBridge.running = true
    }

    onActiveChanged: root.syncBridge()
    Component.onCompleted: {
        root.lifecycleReady = true
        root.syncBridge()
    }

    Process {
        id: stateBridge
        running: false
        command: root.bridgeCommand

        stdout: SplitParser {
            onRead: data => root.handleLine(data)
        }

        onRunningChanged: {
            if (!running && root.active && Array.isArray(root.bridgeCommand) && root.bridgeCommand.length > 0)
                restartTimer.restart()
        }
    }

    Timer {
        id: restartTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.active && Array.isArray(root.bridgeCommand) && root.bridgeCommand.length > 0 && !stateBridge.running)
                stateBridge.running = true
        }
    }
}
