import QtQuick
import Quickshell
import "../components"

DrawerPage {
    id: root

    // `theme.compositor` is a shared compositor facade; since v4.8 it points at the
    // compositor facade and may represent Niri, Halley, or a future backend.
    readonly property var compositor: theme ? theme.compositor : null
    readonly property string compositorName: root.compositor ? String(root.compositor.compositorName || "Compositor") : "Compositor"
    readonly property bool halley: root.compositorName === "Halley"
    readonly property var focusedWindow: {
        if (!root.compositor || !Array.isArray(root.compositor.windows))
            return null
        return root.compositor.windows.find(win => win && Number(win.id) === Number(root.compositor.focusedWindowId))
            || root.compositor.windows.find(win => win && win.is_focused) || null
    }
    readonly property var windowId: focusedWindow && focusedWindow.id !== undefined
        ? focusedWindow.id : -1
    readonly property int workspaceId: focusedWindow && focusedWindow.workspace_id !== undefined
        ? Number(focusedWindow.workspace_id) : -1
    readonly property var workspaces: root.compositor && Array.isArray(root.compositor.workspaces) ? root.compositor.workspaces : []

    // Backward-compatible capability lookup. Older/test compositor objects do
    // not expose capability flags; preserve the historical Niri action set in
    // that case. Explicit false from a backend (notably Halley) stays false.
    function capability(name, fallbackValue) {
        if (!root.compositor)
            return !!fallbackValue
        const value = root.compositor[name]
        return value === undefined || value === null ? !!fallbackValue : value === true
    }
    readonly property var currentWorkspace: workspaces.find(ws => ws && Number(ws.id) === workspaceId) || null

    function workspaceIndex(workspace) {
        if (!workspace)
            return 0
        if (workspace.idx !== undefined)
            return Number(workspace.idx)
        if (workspace.index !== undefined)
            return Number(workspace.index)
        return 0
    }

    function workspaceLabel(workspace) {
        if (!workspace)
            return root.halley ? "Field" : "Unknown workspace"
        if (root.halley)
            return String(workspace.name || (workspace.context_kind === "field" ? "Field" : "Cluster " + workspaceIndex(workspace)))
        const name = String(workspace.name || "")
        const key = name.toLowerCase()
        const settings = theme ? theme.settings : null
        const icons = settings && settings.workspaceIcons ? settings.workspaceIcons : {}
        const labels = settings && settings.workspaceLabels ? settings.workspaceLabels : {}
        if (Object.prototype.hasOwnProperty.call(icons, key) && icons[key])
            return String(icons[key]) + (name ? "  " + name : "")
        if (Object.prototype.hasOwnProperty.call(labels, key) && labels[key])
            return String(labels[key]) + (name ? "  " + name : "")
        return name || "Workspace " + workspaceIndex(workspace)
    }

    function stateSummary() {
        if (!root.focusedWindow)
            return ""
        if (root.halley) {
            return [String(root.focusedWindow.state_label || "Node"),
                    root.currentWorkspace ? root.workspaceLabel(root.currentWorkspace) : "Field"]
                .filter(Boolean).join(" · ")
        }
        return [root.focusedWindow.is_floating ? "Floating" : "Tiled",
                root.focusedWindow.is_fullscreen ? "Fullscreen" : "",
                root.currentWorkspace ? root.workspaceLabel(root.currentWorkspace) : ""]
            .filter(Boolean).join(" · ")
    }

    function moveToWorkspace(workspace) {
        if (!root.compositor || root.windowId < 0)
            return
        root.compositor.moveWindowToWorkspace(root.windowId, workspace, false)
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: root.theme.drawer.icons.window
        title: "Window"
        subtitle: focusedWindow
            ? String(focusedWindow.app_id || "Focused application")
            : "No focused window"
        onCloseClicked: root.closeRequested()
    }

    DepthSection {
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Active context"
        summary: currentWorkspace ? root.workspaceLabel(currentWorkspace) : (root.halley ? "Field" : "Desktop")

        Column {
            width: parent.width
            spacing: 5
            Text {
                width: parent.width
                text: focusedWindow ? String(focusedWindow.title || "Untitled window") : "Desktop"
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: !!focusedWindow
                text: root.stateSummary()
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
            }
        }
    }

    DepthSection {
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 1
        visible: !!focusedWindow
        label: "Window controls"
        summary: root.compositorName + " actions"
        dividerVisible: true

        Grid {
            width: parent.width
            columns: 2
            spacing: root.theme.drawer.smallGap

            ActionTile {
                visible: !!root.compositor && root.capability("supportsToggleFullscreen", true)
                width: visible ? (parent.width - root.theme.drawer.smallGap) / 2 : 0
                theme: root.theme
                horizontal: true
                iconText: root.theme.drawer.icons.fullscreen
                text: focusedWindow && focusedWindow.is_fullscreen ? "Exit fullscreen" : "Fullscreen"
                checked: !!focusedWindow && !!focusedWindow.is_fullscreen
                showCheck: true
                onClicked: if (root.compositor) root.compositor.toggleFullscreen(root.windowId)
            }
            ActionTile {
                visible: !!root.compositor && root.capability("supportsToggleFloating", true)
                width: visible ? (parent.width - root.theme.drawer.smallGap) / 2 : 0
                theme: root.theme
                horizontal: true
                iconText: root.theme.drawer.icons.floating
                text: focusedWindow && focusedWindow.is_floating ? "Tile window" : "Float window"
                checked: !!focusedWindow && !!focusedWindow.is_floating
                showCheck: true
                onClicked: if (root.compositor) root.compositor.toggleFloating(root.windowId)
            }
            ActionTile {
                visible: !!root.compositor && root.capability("supportsToggleWindowState", false)
                width: visible ? (parent.width - root.theme.drawer.smallGap) / 2 : 0
                theme: root.theme
                horizontal: true
                iconText: root.theme.drawer.icons.workspace
                text: focusedWindow && String(focusedWindow.state || "").toLowerCase() === "node"
                    ? "Restore node" : "Collapse / restore"
                checked: !!focusedWindow && String(focusedWindow.state || "").toLowerCase() === "node"
                showCheck: true
                onClicked: if (root.compositor) root.compositor.toggleWindowState(root.windowId)
            }
        }

        ActionTile {
            width: parent.width
            height: 38
            visible: !root.compositor || root.capability("supportsCloseWindow", true)
            theme: root.theme
            horizontal: true
            destructive: true
            iconText: root.theme.drawer.icons.close
            text: "Close window"
            onClicked: {
                if (root.compositor && root.compositor.closeWindow(root.windowId))
                    root.closeRequested()
            }
        }
    }

    DepthSection {
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 2
        visible: !!focusedWindow && !!root.compositor && root.capability("supportsMoveWindowToWorkspace", true)
            && root.workspaces.length > 1
        label: "Move to workspace"
        summary: "Keep focus here"
        dividerVisible: true

        Grid {
            width: parent.width
            columns: 2
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: root.workspaces
                delegate: ActionTile {
                    required property var modelData
                    width: (parent.width - root.theme.drawer.smallGap) / 2
                    height: 38
                    theme: root.theme
                    horizontal: true
                    iconText: root.theme.drawer.icons.workspace
                    text: root.workspaceLabel(modelData)
                    checked: Number(modelData.id) === root.workspaceId
                    showCheck: true
                    enabled: !checked
                    onClicked: root.moveToWorkspace(modelData)
                }
            }
        }
    }

    Text {
        width: parent.width
        visible: !root.focusedWindow
        text: "Focus a window to expose window-specific controls."
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }
}
