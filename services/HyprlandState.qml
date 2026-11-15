import QtQuick
import Quickshell

SnapshotCompositorState {
    id: root

    compositorName: "Hyprland"
    contextNoun: "Workspace"
    supportsCloseWindow: true
    supportsToggleFullscreen: true
    supportsToggleFloating: true
    supportsMoveWindowToWorkspace: true
    supportsToggleWindowState: false
    supportsScreenshotBridge: true
    bridgeCommand: [Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "hyprland"]

    function windowForId(id) {
        return root.windows.find(win => win && Number(win.id) === Number(id)) || null
    }

    function addressForId(id) {
        const win = root.windowForId(id)
        if (win && win.address)
            return String(win.address)
        const numeric = Number(id)
        if (!Number.isFinite(numeric) || numeric < 0)
            return ""
        return "0x" + Math.trunc(numeric).toString(16)
    }

    function workspaceForIndex(output, idx) {
        const index = Number(idx)
        return root.workspacesForOutput(output).find(ws => root.workspaceIndex(ws) === index) || null
    }

    function workspaceSelector(output, idx) {
        const workspace = root.workspaceForIndex(output, idx)
        if (!workspace)
            return String(Number(idx))
        const name = String(workspace.name || "")
        return name.length > 0 && name !== String(Number(idx)) ? "name:" + name : String(Number(idx))
    }

    function focusWorkspace(output, idx) {
        const index = Number(idx)
        if (!root.active || !Number.isFinite(index) || index <= 0)
            return false

        // The overview is opened on the focused output, so the active monitor
        // is already correct. Dispatch the workspace directly instead of
        // chaining focusmonitor, which can abort the switch on a monitor-name
        // mismatch.
        const selector = root.workspaceSelector(output, index)
        console.info("Collective Hyprland: focusing monitor", output,
                     "then workspace", selector)
        Quickshell.execDetached([
            "sh", "-c",
            "hyprctl dispatch focusmonitor \"$1\" >/dev/null && hyprctl dispatch focusworkspaceoncurrentmonitor \"$2\"",
            "collective-window-switcher", output, selector
        ])
        return true
    }

    function focusWindow(id) {
        const win = root.windowForId(id)
        const address = root.addressForId(id)
        if (!root.active || !address)
            return false

        const workspace = win
            ? root.workspaces.find(ws => Number(ws.id) === Number(win.workspace_id)) || null
            : null
        const output = String((win && win.output) || (workspace && workspace.output) || "")
        const selector = workspace
            ? root.workspaceSelector(output, root.workspaceIndex(workspace)) : ""

        // Switch to the window's workspace before addressing it. The
        // overview only lists windows on its target output, so the active
        // monitor is already the correct one.
        if (selector) {
            Quickshell.execDetached([
                "sh", "-c",
                "hyprctl dispatch focusmonitor \"$1\" >/dev/null && hyprctl dispatch focusworkspaceoncurrentmonitor \"$2\" >/dev/null && hyprctl dispatch focuswindow \"$3\"",
                "collective-window-switcher", output || root.targetScreenName, selector, "address:" + address
            ])
        } else {
            Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + address])
        }
        return true
    }

    function closeWindow(id) {
        const address = root.addressForId(id)
        if (!root.active || !address)
            return false
        const selector = "address:" + address
        const expression = "hl.dsp.window.close({ window = \"" + selector + "\" })"
        Quickshell.execDetached(["hyprctl", "dispatch", expression])
        return true
    }

    function toggleFullscreen(id) {
        const address = root.addressForId(id)
        if (!root.active || !address)
            return false
        const selector = "address:" + address
        const expression = "hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"toggle\", window = \"" + selector + "\" })"
        Quickshell.execDetached(["hyprctl", "dispatch", expression])
        return true
    }

    function toggleFloating(id) {
        const address = root.addressForId(id)
        if (!root.active || !address)
            return false
        const selector = "address:" + address
        const expression = "hl.dsp.window.float({ action = \"toggle\", window = \"" + selector + "\" })"
        Quickshell.execDetached(["hyprctl", "dispatch", expression])
        return true
    }

    function moveWindowToWorkspace(id, workspace, followFocus) {
        const index = root.workspaceIndex(workspace)
        const address = root.addressForId(id)
        if (!root.active || !address || index <= 0)
            return false
        const dispatcher = followFocus ? "movetoworkspace" : "movetoworkspacesilent"
        const selector = root.workspaceSelector(String(workspace.output || ""), index)
        Quickshell.execDetached(["hyprctl", "dispatch", dispatcher, selector + ",address:" + address])
        return true
    }
}
