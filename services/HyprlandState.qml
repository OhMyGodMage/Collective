import QtQuick
import Quickshell
import Quickshell.Io

SnapshotCompositorState {
    id: root

    signal workspaceFocusCommitFinished(bool success)

    compositorName: "Hyprland"
    contextNoun: "Workspace"
    supportsCloseWindow: true
    supportsToggleFullscreen: true
    supportsToggleFloating: true
    supportsMoveWindowToWorkspace: true
    supportsToggleWindowState: false
    supportsScreenshotBridge: true
    bridgeCommand: [Quickshell.shellDir + "/scripts/compositor-state-bridge.py", "hyprland"]

    Process {
        id: workspaceDispatchProcess
        stdout: StdioCollector { id: workspaceDispatchOutput }
        stderr: StdioCollector { id: workspaceDispatchErrors }
        onExited: (exitCode, exitStatus) => {
            const success = exitCode === 0 && exitStatus === 0
            if (success)
                console.info("Collective Hyprland: workspace dispatch completed")
            else
                console.warn("Collective Hyprland: workspace dispatch failed",
                             "exit", exitCode, "status", exitStatus,
                             String(workspaceDispatchErrors.text || "").trim())
        }
    }

    // Separate process so the overview-close commit cannot be confused
    // with the initial workspace selection dispatch.
    Process {
        id: workspaceFocusCommitProcess
        stdout: StdioCollector { id: workspaceFocusCommitOutput }
        stderr: StdioCollector { id: workspaceFocusCommitErrors }
        onExited: (exitCode, exitStatus) => {
            const success = exitCode === 0 && exitStatus === 0
            if (success)
                console.info("Collective Hyprland: workspace focus commit completed")
            else
                console.warn("Collective Hyprland: workspace focus commit failed",
                             "exit", exitCode, "status", exitStatus,
                             String(workspaceFocusCommitErrors.text || "").trim())
            root.workspaceFocusCommitFinished(success)
        }
    }

    Process {
        id: windowDispatchProcess
        stdout: StdioCollector { id: windowDispatchOutput }
        stderr: StdioCollector { id: windowDispatchErrors }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && exitStatus === 0)
                console.info("Collective Hyprland: window activation completed")
            else
                console.warn("Collective Hyprland: window activation failed",
                             "exit", exitCode, "status", exitStatus,
                             String(windowDispatchErrors.text || "").trim())
        }
    }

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

        // Hyprland 0.57+ with a Lua config expects a Lua dispatcher expression;
        // the legacy "dispatch workspace <id>" form exits with code 7.
        const selector = root.workspaceSelector(output, index)
        const expression = "hl.dsp.focus({ workspace = " + JSON.stringify(selector)
            + ", on_current_monitor = true })"
        console.info("Collective Hyprland: dispatching workspace", selector,
                     "on current monitor", output)
        workspaceDispatchProcess.exec(["hyprctl", "dispatch", expression])
        return true
    }

    function commitWorkspaceFocus(output, idx) {
        const index = Number(idx)
        if (!root.active || !Number.isFinite(index) || index <= 0)
            return false
        const selector = root.workspaceSelector(output, index)
        const expression = "hl.dsp.focus({ workspace = " + JSON.stringify(selector)
            + ", on_current_monitor = true })"
        console.info("Collective Hyprland: committing workspace", selector,
                     "on current monitor", output)
        workspaceFocusCommitProcess.exec(["hyprctl", "dispatch", expression])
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

        // Both operations use Lua dispatcher expressions on Hyprland 0.57+.
        // Keep them ordered so focus never races ahead of workspace activation.
        const windowExpression = "hl.dsp.focus({ window = "
            + JSON.stringify("address:" + address) + " })"
        if (selector) {
            const workspaceExpression = "hl.dsp.focus({ workspace = "
                + JSON.stringify(selector) + ", on_current_monitor = true })"
            windowDispatchProcess.exec([
                "sh", "-c",
                "hyprctl dispatch \"$1\" >/dev/null && hyprctl dispatch \"$2\"",
                "collective-window-switcher", workspaceExpression, windowExpression
            ])
        } else {
            windowDispatchProcess.exec(["hyprctl", "dispatch", windowExpression])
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
