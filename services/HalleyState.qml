import QtQuick
import Quickshell
import Quickshell.Io

// Halley compatibility backend for Collective.
//
// The shell consumes the same compact window/context contract as Niri while the
// backend preserves Halley's own concepts: ordinary windows are Nodes and the
// context rail is the Field plus real numbered Cluster slots. The Python helper
// is deliberately bounded compatibility glue around halleyctl; it can later be
// replaced by a native persistent halley-api subscriber without changing QML UI.
Scope {
    id: root

    property bool active: false
    property var workspaces: []
    property var windows: []
    property var focusedWindowId: -1

    readonly property string compositorName: "Halley"
    readonly property string contextNoun: "Context"
    readonly property bool supportsCloseWindow: true
    readonly property bool supportsToggleFullscreen: false
    readonly property bool supportsToggleFloating: false
    readonly property bool supportsMoveWindowToWorkspace: false
    readonly property bool supportsToggleWindowState: true
    readonly property bool supportsScreenshotBridge: true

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
            return "Context"
        if (String(workspace.context_kind || "") === "field")
            return "Field"
        return String(workspace.name || ("Cluster " + root.workspaceIndex(workspace)))
    }

    function focusedWorkspace(output) {
        const source = root.workspacesForOutput(output)
        return source.find(ws => ws && ws.is_focused)
            || source.find(ws => ws && ws.is_active) || source[0] || null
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

    function clusterSlot(output, slot) {
        if (Number(slot) <= 0)
            return false
        const args = ["halleyctl", "cluster", "slot", String(slot)]
        if (output)
            args.push("-o", String(output))
        Quickshell.execDetached(args)
        return true
    }

    function focusWorkspace(output, idx) {
        const index = Number(idx)
        if (index > 0)
            return root.clusterSlot(output, index)

        // The Field is not a synthetic workspace: pressing the active cluster
        // slot again returns to the unchanged Field, which is Halley's native
        // toggle semantics.
        const activeContext = root.workspacesForOutput(output)
            .find(ws => ws && ws.context_kind === "cluster" && ws.is_active)
        if (!activeContext)
            return true
        return root.clusterSlot(output, root.workspaceIndex(activeContext))
    }

    function cycleWorkspace(delta, output) {
        const contexts = root.workspacesForOutput(output)
        if (contexts.length <= 1)
            return false
        const current = root.focusedWorkspace(output)
        let index = contexts.findIndex(ws => current && Number(ws.id) === Number(current.id))
        if (index < 0)
            index = 0
        const next = contexts[(index + (Number(delta) < 0 ? -1 : 1) + contexts.length) % contexts.length]
        return next ? root.focusWorkspace(String(next.output || output || ""), root.workspaceIndex(next)) : false
    }

    function focusWindow(id) {
        if (Number(id) < 0)
            return false
        Quickshell.execDetached(["halleyctl", "node", "focus", "id:" + String(id)])
        return true
    }

    function closeWindow(id) {
        if (Number(id) < 0)
            return false
        Quickshell.execDetached(["halleyctl", "node", "close", "id:" + String(id)])
        return true
    }

    function toggleWindowState(id) {
        if (Number(id) < 0)
            return false
        Quickshell.execDetached(["halleyctl", "node", "toggle", "id:" + String(id)])
        return true
    }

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
        const nextFocus = Number(data.focusedWindowId === undefined ? -1 : data.focusedWindowId)

        for (const win of nextWindows) {
            if (!win)
                continue
            if (!previousWindows.some(old => old && Number(old.id) === Number(win.id)))
                root.windowOpenedEvent(Number(win.id), String(win.app_id || ""), String(win.title || ""))
        }
        for (const win of previousWindows) {
            if (!win)
                continue
            if (!nextWindows.some(next => next && Number(next.id) === Number(win.id)))
                root.windowClosedEvent(Number(win.id), String(win.app_id || ""), String(win.title || ""))
        }

        root.windows = nextWindows
        root.workspaces = nextWorkspaces
        root.focusedWindowId = nextFocus

        if (nextFocus !== previousFocus) {
            const focused = nextWindows.find(win => win && Number(win.id) === nextFocus)
            root.windowFocusEvent(nextFocus, focused ? String(focused.app_id || "") : "",
                                  focused ? String(focused.title || "") : "")
        }

        for (const context of nextWorkspaces) {
            if (!context || !context.is_focused)
                continue
            const old = previousWorkspaces.find(item => item && String(item.output || "") === String(context.output || "") && item.is_focused)
            if (!old || Number(old.id) !== Number(context.id))
                root.workspaceActivatedEvent(Number(context.id), String(context.output || ""),
                                             root.workspaceIndex(context), true)
        }
    }

    function handleLine(line) {
        if (!line || !line.trim())
            return
        try {
            root.applySnapshot(JSON.parse(line))
        } catch (error) {
            console.warn("collective: could not parse Halley state:", line)
        }
    }

    Process {
        id: halleyBridge
        running: root.active
        command: [Quickshell.shellDir + "/scripts/halley-state.py"]
        stdout: SplitParser { onRead: data => root.handleLine(data) }
        onRunningChanged: {
            if (!running && root.active)
                restartTimer.restart()
        }
    }

    Timer {
        id: restartTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.active && !halleyBridge.running)
                halleyBridge.running = true
        }
    }
}
