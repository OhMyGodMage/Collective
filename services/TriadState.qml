import QtQuick
import Quickshell

SnapshotCompositorState {
    id: root

    compositorName: "Triad"
    contextNoun: "Workspace"
    supportsCloseWindow: true
    supportsToggleFullscreen: true
    supportsToggleFloating: true
    supportsMoveWindowToWorkspace: true
    supportsToggleWindowState: false
    supportsScreenshotBridge: true
    bridgeCommand: [Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "triad"]

    function focusWorkspace(output, idx) {
        const index = Number(idx)
        if (!root.active || index <= 0)
            return false
        if (output) {
            Quickshell.execDetached([
                "sh", "-c",
                "triad msg focus-output \"$1\" >/dev/null && triad msg focus-workspace \"$2\" >/dev/null",
                "sh", String(output), String(index)
            ])
        } else {
            Quickshell.execDetached(["triad", "msg", "focus-workspace", String(index)])
        }
        return true
    }

    function focusWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["triad", "msg", "focus-window", String(Math.trunc(Number(id)))])
        return true
    }

    function closeWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["triad", "msg", "close-window", String(Math.trunc(Number(id)))])
        return true
    }

    function toggleFullscreen(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["triad", "msg", "fullscreen-window", String(Math.trunc(Number(id)))])
        return true
    }

    function toggleFloating(id) {
        if (!root.active || Number(id) < 0)
            return false
        const win = root.windows.find(item => item && Number(item.id) === Number(id))
        if (!win)
            return false
        Quickshell.execDetached([
            "triad", "msg", "set-window-floating", String(Math.trunc(Number(id))),
            win.is_floating ? "false" : "true"
        ])
        return true
    }

    function moveWindowToWorkspace(id, workspace, followFocus) {
        const index = root.workspaceIndex(workspace)
        if (!root.active || Number(id) < 0 || index <= 0)
            return false
        Quickshell.execDetached([
            "triad", "msg", "move-window-to-workspace", String(Math.trunc(Number(id))),
            String(index), followFocus ? "true" : "false"
        ])
        return true
    }
}
