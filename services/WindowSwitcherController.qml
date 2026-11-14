import QtQuick
import Quickshell

// Event-driven window-switcher state. The compositor snapshot remains the
// authority for window/workspace data; this controller owns only navigation.
QtObject {
    id: root

    property var compositor: null
    property var stageController: null
    property var wallpaperPicker: null
    property bool open: false
    property string targetScreenName: ""
    property var selectedWindowId: -1
    property var focusHistory: []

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

    readonly property var workspaces: root.compositor && root.compositor.workspacesForOutput
        ? root.compositor.workspacesForOutput(root.targetScreenName) : []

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
        root.open = false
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

    function relativeSlot(id) {
        const rows = root.orderedWindows
        const count = rows.length
        if (count < 2)
            return 0
        const index = rows.findIndex(win => Number(win.id) === Number(id))
        const selected = rows.findIndex(win => Number(win.id) === Number(root.selectedWindowId))
        if (index < 0 || selected < 0)
            return 0
        let delta = index - selected
        if (delta > count / 2)
            delta -= count
        else if (delta < -count / 2)
            delta += count
        return delta
    }

    function cycle(delta) {
        const rows = root.orderedWindows
        if (rows.length < 1)
            return
        let index = rows.findIndex(win => Number(win.id) === Number(root.selectedWindowId))
        if (index < 0)
            index = 0
        const step = Number(delta) < 0 ? -1 : 1
        root.selectedWindowId = rows[(index + step + rows.length) % rows.length].id
    }

    function activateWindow(id) {
        if (!root.compositor || !root.orderedWindows.some(win => Number(win.id) === Number(id)))
            return false
        const accepted = root.compositor.focusWindow(id)
        if (accepted)
            root.close()
        return accepted
    }

    function activateSelected() {
        return root.activateWindow(root.selectedWindowId)
    }

    function activateWorkspace(workspace) {
        if (!workspace || !root.compositor)
            return false
        return root.compositor.focusWorkspace(
            String(workspace.output || root.targetScreenName),
            Number(workspace.idx !== undefined ? workspace.idx : workspace.index)
        )
    }

    Connections {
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
            if (!root.open || String(output || "") !== root.targetScreenName)
                return
            const rows = root.orderedWindows.filter(win => Number(win.workspace_id) === Number(id))
            const next = rows.find(win => win.is_focused) || rows[0] || null
            root.selectedWindowId = next ? next.id : -1
        }
    }
}
