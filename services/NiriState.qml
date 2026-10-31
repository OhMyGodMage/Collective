import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool active: true
    property var workspaces: []
    property var windows: []
    property var focusedWindowId: -1

    readonly property string compositorName: "Niri"
    readonly property string contextNoun: "Workspace"
    readonly property bool supportsCloseWindow: true
    readonly property bool supportsToggleFullscreen: true
    readonly property bool supportsToggleFloating: true
    readonly property bool supportsMoveWindowToWorkspace: true
    readonly property bool supportsToggleWindowState: false
    readonly property bool supportsScreenshotBridge: true

    // Lightweight event taps for Collective Timeline. These mirror events we
    // already receive from Niri; they do not add polling or a second stream.
    signal workspaceActivatedEvent(var id, string output, int index, bool focused)
    signal windowOpenedEvent(var id, string appId, string title)
    signal windowClosedEvent(var id, string appId, string title)
    signal windowFocusEvent(var id, string appId, string title)

    readonly property string focusedTitle: {
        for (let i = 0; i < root.windows.length; ++i) {
            const win = root.windows[i]
            if (win.id === root.focusedWindowId)
                return win.title || ""
        }
        return ""
    }

    function replaceById(list, value) {
        const copy = list.slice()
        const idx = copy.findIndex(entry => entry.id === value.id)
        if (idx >= 0)
            copy[idx] = value
        else
            copy.push(value)
        return copy
    }

    function updateWorkspace(id, mutator) {
        const copy = root.workspaces.slice()
        const idx = copy.findIndex(ws => ws.id === id)
        if (idx < 0)
            return
        const ws = Object.assign({}, copy[idx])
        mutator(ws)
        copy[idx] = ws
        root.workspaces = copy
    }

    function updateWindow(id, mutator) {
        const copy = root.windows.slice()
        const idx = copy.findIndex(win => win.id === id)
        if (idx < 0)
            return
        const win = Object.assign({}, copy[idx])
        mutator(win)
        copy[idx] = win
        root.windows = copy
    }

    function focusWorkspace(output, idx) {
        if (!root.active || Number(idx) <= 0)
            return false
        Quickshell.execDetached([
            "sh", "-c",
            "niri msg action focus-monitor \"$1\" >/dev/null && niri msg action focus-workspace \"$2\" >/dev/null",
            "sh", output, String(idx)
        ])
        return true
    }

    function cycleWorkspace(delta, output) {
        if (!root.active)
            return false
        const action = Number(delta) < 0 ? "focus-workspace-up" : "focus-workspace-down"
        if (output) {
            Quickshell.execDetached([
                "sh", "-c",
                "niri msg action focus-monitor \"$1\" >/dev/null && niri msg action \"$2\" >/dev/null",
                "sh", String(output), action
            ])
        } else {
            Quickshell.execDetached(["niri", "msg", "action", action])
        }
        return true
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
            return "Workspace"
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
            const focusedOnOutput = root.workspaces.find(ws => ws && ws.output === output && ws.is_focused)
            if (focusedOnOutput)
                return focusedOnOutput
            const activeOnOutput = root.workspaces.find(ws => ws && ws.output === output && ws.is_active)
            if (activeOnOutput)
                return activeOnOutput
        }
        return root.workspaces.find(ws => ws && ws.is_focused)
            || root.workspaces.find(ws => ws && ws.is_active) || null
    }

    function workspacesForOutput(output) {
        if (!Array.isArray(root.workspaces))
            return []
        return root.workspaces.filter(ws => ws && (!output || ws.output === output))
            .slice().sort((a, b) => root.workspaceIndex(a) - root.workspaceIndex(b))
    }

    function windowsForWorkspace(workspaceId) {
        if (!Array.isArray(root.windows))
            return []
        return root.windows.filter(win => win && Number(win.workspace_id) === Number(workspaceId))
    }

    function focusWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)])
        return true
    }

    function closeWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(id)])
        return true
    }

    function toggleFullscreen(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["niri", "msg", "action", "fullscreen-window", "--id", String(id)])
        return true
    }

    function toggleFloating(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["niri", "msg", "action", "toggle-window-floating", "--id", String(id)])
        return true
    }

    function moveWindowToWorkspace(id, workspace, followFocus) {
        const idx = root.workspaceIndex(workspace)
        if (!root.active || Number(id) < 0 || idx <= 0)
            return false
        Quickshell.execDetached(["niri", "msg", "action", "move-window-to-workspace",
            "--window-id", String(id), "--focus", followFocus ? "true" : "false", String(idx)])
        return true
    }


    function toggleWindowState(id) {
        return false
    }

    function handleEvent(line) {
        if (!line || !line.trim())
            return

        let event
        try {
            event = JSON.parse(line)
        } catch (e) {
            console.warn("collective: could not parse niri event:", line)
            return
        }

        if (event.WorkspacesChanged) {
            root.workspaces = event.WorkspacesChanged.workspaces || []
            const focused = root.workspaces.find(ws => ws.is_focused)
            if (focused && focused.active_window_id !== null)
                root.focusedWindowId = focused.active_window_id
            return
        }

        if (event.WorkspaceUrgencyChanged) {
            const e = event.WorkspaceUrgencyChanged
            root.updateWorkspace(e.id, ws => ws.is_urgent = e.urgent)
            return
        }

        if (event.WorkspaceActivated) {
            const e = event.WorkspaceActivated
            const target = root.workspaces.find(ws => ws.id === e.id)
            if (!target)
                return

            const output = target.output
            root.workspaces = root.workspaces.map(ws => {
                const copy = Object.assign({}, ws)
                if (copy.output === output)
                    copy.is_active = copy.id === e.id
                if (e.focused)
                    copy.is_focused = copy.id === e.id
                return copy
            })

            if (e.focused && target.active_window_id !== null)
                root.focusedWindowId = target.active_window_id
            root.workspaceActivatedEvent(Number(e.id), String(target.output || ""), root.workspaceIndex(target), !!e.focused)
            return
        }

        if (event.WorkspaceActiveWindowChanged) {
            const e = event.WorkspaceActiveWindowChanged
            const ws = root.workspaces.find(item => item.id === e.workspace_id)
            root.updateWorkspace(e.workspace_id, item => item.active_window_id = e.active_window_id)
            if (ws && ws.is_focused)
                root.focusedWindowId = e.active_window_id === null ? -1 : e.active_window_id
            return
        }

        if (event.WindowsChanged) {
            root.windows = event.WindowsChanged.windows || []
            const focused = root.windows.find(win => win.is_focused)
            if (focused)
                root.focusedWindowId = focused.id
            return
        }

        if (event.WindowOpenedOrChanged) {
            const win = event.WindowOpenedOrChanged.window
            const existed = root.windows.some(item => item && item.id === win.id)
            root.windows = root.replaceById(root.windows, win)
            if (win.is_focused)
                root.focusedWindowId = win.id
            if (!existed)
                root.windowOpenedEvent(Number(win.id), String(win.app_id || ""), String(win.title || ""))
            return
        }

        if (event.WindowClosed) {
            const id = event.WindowClosed.id
            const previous = root.windows.find(win => win && win.id === id) || null
            root.windows = root.windows.filter(win => win.id !== id)
            if (root.focusedWindowId === id)
                root.focusedWindowId = -1
            root.windowClosedEvent(Number(id), previous ? String(previous.app_id || "") : "", previous ? String(previous.title || "") : "")
            return
        }

        if (event.WindowFocusChanged) {
            const id = event.WindowFocusChanged.id
            root.focusedWindowId = id === null ? -1 : id
            const win = id === null ? null : root.windows.find(item => item && item.id === id)
            root.windowFocusEvent(id === null ? -1 : Number(id), win ? String(win.app_id || "") : "", win ? String(win.title || "") : "")
            return
        }

        if (event.WindowUrgencyChanged) {
            const e = event.WindowUrgencyChanged
            root.updateWindow(e.id, win => win.is_urgent = e.urgent)
            return
        }

        // Intentionally ignore unrelated/new event variants. Niri's event stream
        // can grow over time and the bar only consumes state it actually needs.
    }

    Process {
        id: niriEvents
        running: root.active
        command: ["niri", "msg", "--json", "event-stream"]

        stdout: SplitParser {
            onRead: data => root.handleEvent(data)
        }

        onRunningChanged: {
            if (!running && root.active)
                restartTimer.restart()
        }
    }

    Timer {
        id: restartTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.active && !niriEvents.running)
                niriEvents.running = true
        }
    }
}
