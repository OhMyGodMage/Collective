import QtQuick
import Quickshell

// Event-driven window-switcher state. The compositor snapshot remains the
// authority for window/workspace data; this controller owns navigation.
QtObject {
    id: root

    property var compositor: null
    property var stageController: null
    property var wallpaperPicker: null
    property bool open: false
    property bool closing: false
    property string targetScreenName: ""
    property var selectedWindowId: -1
    property var focusHistory: []
    property var pendingWorkspaceFocus: null

    readonly property bool handoffCurtainVisible: root.closing && !root.open

    property Timer workspaceFocusCommitTimer: Timer {
        interval: 220
        repeat: false
        onTriggered: {
            if (!root.closing)
                return
            if (!root.pendingWorkspaceFocus || !root.compositor) {
                root.pendingWorkspaceFocus = null
                root.closing = false
                return
            }
            // First unmap the keyboard-interactive layer surface. A separate
            // non-interactive curtain masks the compositor's focus restoration.
            root.open = false
            // Start the recovery deadline before hiding the interactive
            // surface, so even a QML dispatch error cannot strand the curtain.
            workspaceFocusWatchdogTimer.restart()
            workspaceFocusDispatchTimer.restart()
        }
    }

    property Timer workspaceFocusWatchdogTimer: Timer {
        interval: 3000
        repeat: false
        onTriggered: {
            if (!root.closing || !root.pendingWorkspaceFocus)
                return
            console.warn("Collective window overview: workspace focus handoff timed out")
            root.pendingWorkspaceFocus = null
            root.open = true
            root.closing = false
        }
    }

    property Timer workspaceFocusDispatchTimer: Timer {
        // Let Hyprland finish restoring the previously focused toplevel after
        // the exclusive layer surface is unmapped before reasserting the target.
        interval: 180
        repeat: false
        onTriggered: {
            const target = root.pendingWorkspaceFocus
            if (!target || !root.closing || !root.compositor) {
                workspaceFocusWatchdogTimer.stop()
                root.pendingWorkspaceFocus = null
                root.open = true
                root.closing = false
                return
            }

            // Reuse the active-workspace check from the earlier working
            // handoff: only issue a second dispatch if Hyprland restored the
            // original workspace when the exclusive layer surface disappeared.
            const rows = root.compositor.workspacesForOutput
                ? root.compositor.workspacesForOutput(target.output) : []
            const active = rows.find(workspace =>
                workspace && (workspace.is_focused || workspace.is_active))
            const activeIndex = active ? Number(active.idx !== undefined
                ? active.idx : (active.index !== undefined ? active.index : active.id)) : -1
            if (activeIndex === Number(target.index)) {
                workspaceFocusWatchdogTimer.stop()
                root.pendingWorkspaceFocus = null
                root.closing = false
                return
            }

            // Dispatch only after the interactive layer has been unmapped.
            let accepted = false
            try {
                accepted = root.compositor.commitWorkspaceFocus(target.output, target.index)
            } catch (error) {
                console.warn("Collective window overview: workspace focus commit raised an error",
                             String(error))
            }
            if (!accepted) {
                workspaceFocusWatchdogTimer.stop()
                root.pendingWorkspaceFocus = null
                root.open = true
                root.closing = false
                console.warn("Collective window overview: workspace focus commit was rejected")
            }
        }
    }
    // Focus order is deliberately independent from the spatial presentation.
    readonly property var orderedWindows: {
        const rows = root.compositor && Array.isArray(root.compositor.windows)
            ? root.compositor.windows.slice() : []
        const history = root.focusHistory
        const output = root.targetScreenName
        return rows.filter(win => win && (!output || !win.output || String(win.output) === output))
            .sort((a, b) => {
                const ai = history.indexOf(String(a.id))
                const bi = history.indexOf(String(b.id))
                const ar = ai < 0 ? 100000 : ai
                const br = bi < 0 ? 100000 : bi
                return ar - br || Number(b.id || 0) - Number(a.id || 0)
            })
    }

    // Preserve compositor geometry so cards follow the desktop's spatial
    // arrangement within each workspace rather than a recency carousel.
    readonly property var spatialWindows: {
        const rows = root.orderedWindows.slice()
        const workspaces = root.workspaces
        return rows.sort((a, b) => {
            const aw = workspaces.find(ws => Number(ws.id) === Number(a.workspace_id))
            const bw = workspaces.find(ws => Number(ws.id) === Number(b.workspace_id))
            const ai = aw ? Number(aw.idx !== undefined ? aw.idx : aw.index) : 0
            const bi = bw ? Number(bw.idx !== undefined ? bw.idx : bw.index) : 0
            return ai - bi
                || Number(a.y || 0) - Number(b.y || 0)
                || Number(a.x || 0) - Number(b.x || 0)
                || Number(a.id || 0) - Number(b.id || 0)
        })
    }

    readonly property var workspaces: root.compositor && root.compositor.workspacesForOutput
        ? root.compositor.workspacesForOutput(root.targetScreenName) : []

    function windowsForWorkspace(workspaceId) {
        return root.spatialWindows.filter(win => Number(win.workspace_id) === Number(workspaceId))
    }

    function workspaceWindowCount(workspaceId) {
        return root.windowsForWorkspace(workspaceId).length
    }

    function addressKey(value) {
        return String(value || "").toLowerCase().replace(/^0x/, "")
    }

    function rememberWindow(id) {
        const key = String(id === undefined || id === null ? "" : id)
        if (!key || key === "-1" || root.focusHistory.indexOf(key) >= 0)
            return
        root.focusHistory = root.focusHistory.concat([key]).slice(0, 64)
    }

    function recordFocus(id) {
        const key = String(id === undefined || id === null ? "" : id)
        if (!key || key === "-1")
            return
        root.focusHistory = [key].concat(root.focusHistory.filter(item => item !== key)).slice(0, 64)
    }

    function seedHistory() {
        const rows = root.compositor && Array.isArray(root.compositor.windows)
            ? root.compositor.windows : []
        const live = rows.filter(win => win && win.id !== undefined).map(win => String(win.id))
        let next = root.focusHistory.filter(key => live.indexOf(key) >= 0)
        for (const win of rows) {
            if (win && win.id !== undefined) {
                const key = String(win.id)
                if (next.indexOf(key) < 0)
                    next.push(key)
            }
        }
        root.focusHistory = next.slice(0, 64)
        if (root.compositor)
            root.recordFocus(root.compositor.focusedWindowId)
    }

    function pruneHistory() {
        const rows = root.compositor && Array.isArray(root.compositor.windows)
            ? root.compositor.windows : []
        const live = rows.map(win => String(win.id))
        root.focusHistory = root.focusHistory.filter(key => live.indexOf(key) >= 0).slice(0, 64)
        if (!root.orderedWindows.some(win => Number(win.id) === Number(root.selectedWindowId)))
            root.selectedWindowId = root.orderedWindows.length > 0 ? root.orderedWindows[0].id : -1
    }

    function openOverview() {
        if (root.open)
            return
        const output = root.stageController && root.stageController.focusedOutput
            ? String(root.stageController.focusedOutput() || "") : ""
        const screens = Quickshell.screens
        root.targetScreenName = output || (screens && screens.length > 0 && screens[0]
            ? String(screens[0].name || "") : "")
        root.seedHistory()
        const focused = root.compositor ? Number(root.compositor.focusedWindowId) : -1
        const focusedWindow = root.orderedWindows.find(win => Number(win.id) === focused) || null
        root.selectedWindowId = focusedWindow ? focusedWindow.id
            : (root.orderedWindows.length > 0 ? root.orderedWindows[0].id : -1)
        if (root.stageController && root.stageController.visible)
            root.stageController.close()
        if (root.wallpaperPicker && root.wallpaperPicker.close)
            root.wallpaperPicker.close()
        root.open = root.targetScreenName.length > 0
    }

    function close() {
        if (root.closing)
            return
        if (root.pendingWorkspaceFocus) {
            // Release exclusive keyboard focus, then keep the overlay mapped
            // until the final workspace dispatch reports completion.
            root.closing = true
            workspaceFocusCommitTimer.restart()
            return
        }
        root.open = false
        root.closing = false
    }

    function toggle() {
        if (root.open)
            root.close()
        else
            root.openOverview()
    }

    function selectWindow(id) {
        if (root.orderedWindows.some(win => Number(win.id) === Number(id)))
            root.selectedWindowId = id
    }

    function cycle(delta) {
        // Tab navigation follows the visible spatial grid, so forward and
        // backward movement matches the card order on screen.
        const rows = root.spatialWindows
        if (rows.length < 1)
            return
        let index = rows.findIndex(win => Number(win.id) === Number(root.selectedWindowId))
        if (index < 0)
            index = 0
        const step = Number(delta) < 0 ? -1 : 1
        root.selectedWindowId = rows[(index + step + rows.length) % rows.length].id
    }

    // Directional navigation follows actual window positions. If no window is
    // in the requested direction, retain a predictable spatial-order fallback.
    function moveSelection(direction) {
        const current = root.orderedWindows.find(
            win => Number(win.id) === Number(root.selectedWindowId))
        if (!current) {
            root.cycle(1)
            return
        }
        const candidates = root.spatialWindows.filter(win =>
            Number(win.id) !== Number(current.id)
            && Number(win.workspace_id) === Number(current.workspace_id))
        const cx = Number(current.x || 0) + Number(current.width || 0) / 2
        const cy = Number(current.y || 0) + Number(current.height || 0) / 2
        let best = null
        let bestScore = Number.POSITIVE_INFINITY
        for (const candidate of candidates) {
            const dx = Number(candidate.x || 0) + Number(candidate.width || 0) / 2 - cx
            const dy = Number(candidate.y || 0) + Number(candidate.height || 0) / 2 - cy
            const primary = direction === "left" ? -dx
                : direction === "right" ? dx
                : direction === "up" ? -dy : dy
            if (primary <= 0)
                continue
            const secondary = direction === "left" || direction === "right"
                ? Math.abs(dy) : Math.abs(dx)
            const score = primary + secondary * 1.65
            if (score < bestScore) {
                best = candidate
                bestScore = score
            }
        }
        if (best)
            root.selectedWindowId = best.id
        else
            root.cycle(direction === "left" || direction === "up" ? -1 : 1)
    }

    function activateWindow(id) {
        if (root.closing || !root.compositor
            || !root.orderedWindows.some(win => Number(win.id) === Number(id)))
            return false
        const accepted = root.compositor.focusWindow(id)
        if (accepted) {
            root.pendingWorkspaceFocus = null
            root.close()
        }
        return accepted
    }

    function activateSelected() {
        return root.activateWindow(root.selectedWindowId)
    }

    function activateWorkspace(workspace) {
        if (root.closing || !workspace || !root.compositor)
            return false
        const output = String(workspace.output || root.targetScreenName)
        const index = Number(workspace.idx !== undefined
            ? workspace.idx : (workspace.index !== undefined ? workspace.index : workspace.id))
        if (!Number.isFinite(index) || index <= 0) {
            console.warn("Collective window overview: invalid workspace target",
                         JSON.stringify(workspace))
            return false
        }
        console.info("Collective window overview: selecting workspace",
                    String(workspace.name || index), "index", index, "output", output)
        const wasAlreadyFocused = !!(workspace.is_focused || workspace.is_active)
        if (!wasAlreadyFocused) {
            root.pendingWorkspaceFocus = { output: output, index: index }
            const accepted = root.compositor.focusWorkspace(output, index)
            if (!accepted)
                root.pendingWorkspaceFocus = null
            return accepted
        }
        root.pendingWorkspaceFocus = null
        return true
    }

    // QtObject has no default child property; keep Connections explicitly owned.
    property var compositorConnections: Connections {
        target: root.compositor
        ignoreUnknownSignals: true

        function onWindowOpenedEvent(id, appId, title) {
            root.rememberWindow(id)
        }

        function onWindowClosedEvent(id, appId, title) {
            root.pruneHistory()
            Qt.callLater(() => root.pruneHistory())
        }

        function onWindowFocusEvent(id, appId, title) {
            root.recordFocus(id)
        }

        function onWorkspaceActivatedEvent(id, output, index, focused) {
            if (!root.open || !focused || String(output || "") !== root.targetScreenName)
                return
            const rows = root.windowsForWorkspace(id)
            const next = rows.find(win => win.is_focused) || rows[0] || null
            root.selectedWindowId = next ? next.id : -1
        }

        function onWorkspaceFocusCommitFinished(success) {
            if (!root.closing || !root.pendingWorkspaceFocus)
                return
            workspaceFocusWatchdogTimer.stop()
            if (success) {
                root.pendingWorkspaceFocus = null
                root.closing = false
            } else {
                // Reopen the interactive overview if Hyprland rejects the commit.
                root.pendingWorkspaceFocus = null
                root.open = true
                root.closing = false
            }
        }
    }
}
