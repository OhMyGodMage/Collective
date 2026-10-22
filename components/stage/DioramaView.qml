import QtQuick

Item {
    id: root

    property var controller
    property var compositor
    property var theme
    property var settings
    property real screenWidth: width
    property real screenHeight: height

    readonly property var workspaces: root.compositor ? root.compositor.workspacesForOutput(root.controller ? root.controller.outputName : "") : []
    readonly property int columns: root.width > 1250 ? 3 : 2
    readonly property int rows: Math.max(1, Math.ceil(root.workspaces.length / root.columns))
    readonly property real gap: 16
    readonly property real cardWidth: Math.max(220, (root.width - (root.columns - 1) * root.gap) / root.columns)
    readonly property real cardHeight: Math.max(150, (root.height - (root.rows - 1) * root.gap) / root.rows)
    readonly property int requestedWorkspaceId: root.controller && root.controller.originContext
        ? Number(root.controller.originContext.workspaceId || -1) : -1

    function focusWorkspace(workspace) {
        if (!workspace || !root.compositor)
            return
        root.compositor.focusWorkspace(String(workspace.output || root.controller.outputName), root.compositor.workspaceIndex(workspace))
    }

    function focusWindow(id) {
        if (!root.compositor)
            return
        root.compositor.focusWindow(id)
        if (root.controller)
            root.controller.close()
    }

    Text {
        anchors.centerIn: parent
        visible: root.workspaces.length === 0
        text: root.compositor && root.compositor.compositorName === "Halley"
            ? "No Halley contexts are available on this output."
            : "No workspaces are available on this output."
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 13
    }

    Repeater {
        model: root.workspaces
        delegate: Item {
            required property var modelData
            required property int index
            x: (index % root.columns) * (root.cardWidth + root.gap)
            y: Math.floor(index / root.columns) * (root.cardHeight + root.gap)
            width: root.cardWidth
            height: root.cardHeight

            Rectangle {
                anchors.fill: parent
                radius: 15
                color: "transparent"
                border.width: Number(modelData.id) === root.requestedWorkspaceId ? 2 : 0
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.5), 0.72)
                z: 3
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.focusWorkspace(modelData)
            }

            WorkspaceWell {
                anchors.fill: parent
                anchors.margins: 1
                theme: root.theme
                compositor: root.compositor
                settings: root.settings
                workspace: modelData
                screenWidth: root.screenWidth
                screenHeight: root.screenHeight
                compact: true
                interactive: true
                palettePosition: root.columns <= 1 ? 0.5 : (index % root.columns) / Math.max(1, root.columns - 1)
                selectedWindowId: modelData && modelData.active_window_id !== null ? modelData.active_window_id : -1
                onActivateWindowRequested: id => root.focusWindow(id)
                onSelectedWindowChangedByUser: id => {}
                onCloseWindowRequested: id => root.compositor.closeWindow(id)
                onFullscreenWindowRequested: id => root.compositor.toggleFullscreen(id)
                onFloatingWindowRequested: id => root.compositor.toggleFloating(id)
            }

            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 9
                width: openText.width + 16
                height: 24
                radius: 8
                color: modelData && modelData.is_focused
                    ? root.theme.withAlpha(root.theme.wallpaperFrameAt(root.columns <= 1 ? 0.5 : (index % root.columns) / Math.max(1, root.columns - 1)), 0.20)
                    : root.theme.withAlpha(root.theme.wallpaperMaterialAt(root.columns <= 1 ? 0.5 : (index % root.columns) / Math.max(1, root.columns - 1)), 0.86)
                border.width: 1
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(root.columns <= 1 ? 0.5 : (index % root.columns) / Math.max(1, root.columns - 1)), 0.18)
                Text {
                    id: openText
                    anchors.centerIn: parent
                    text: modelData && modelData.is_focused ? "Current" : "Open workspace"
                    color: modelData && modelData.is_focused
                        ? root.theme.wallpaperFrameAt(root.columns <= 1 ? 0.5 : (index % root.columns) / Math.max(1, root.columns - 1))
                        : root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    font.weight: Font.DemiBold
                }
            }
        }
    }
}
