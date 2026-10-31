import QtQuick
import Quickshell

SnapshotCompositorState {
    id: root

    compositorName: "Scroll"
    contextNoun: "Workspace"
    supportsCloseWindow: true
    supportsToggleFullscreen: true
    supportsToggleFloating: true
    supportsMoveWindowToWorkspace: true
    supportsToggleWindowState: false
    supportsScreenshotBridge: true
    bridgeCommand: [Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "scroll"]

    function workspaceForIndex(output, idx) {
        const index = Number(idx)
        return root.workspacesForOutput(output).find(ws => root.workspaceIndex(ws) === index) || null
    }

    function focusWorkspace(output, idx) {
        const index = Number(idx)
        if (!root.active || index <= 0)
            return false
        const workspace = root.workspaceForIndex(output, index)
        const target = workspace ? String(workspace.name || index) : String(index)
        if (output) {
            Quickshell.execDetached([
                "sh", "-c",
                "scrollmsg focus output \"$1\" >/dev/null && scrollmsg workspace \"$2\" >/dev/null",
                "sh", String(output), target
            ])
        } else {
            Quickshell.execDetached(["scrollmsg", "workspace", target])
        }
        return true
    }

    function focusWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["scrollmsg", "[con_id=" + String(id) + "]", "focus"])
        return true
    }

    function closeWindow(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["scrollmsg", "[con_id=" + String(id) + "]", "kill"])
        return true
    }

    function toggleFullscreen(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["scrollmsg", "[con_id=" + String(id) + "]", "fullscreen", "toggle"])
        return true
    }

    function toggleFloating(id) {
        if (!root.active || Number(id) < 0)
            return false
        Quickshell.execDetached(["scrollmsg", "[con_id=" + String(id) + "]", "floating", "toggle"])
        return true
    }

    function moveWindowToWorkspace(id, workspace, followFocus) {
        const index = root.workspaceIndex(workspace)
        if (!root.active || Number(id) < 0 || index <= 0)
            return false
        const target = String(workspace.name || index)
        Quickshell.execDetached([
            "scrollmsg", "[con_id=" + String(id) + "]", "move", "container", "to",
            "workspace", target
        ])
        if (followFocus)
            root.focusWorkspace(String(workspace.output || ""), index)
        return true
    }
}
