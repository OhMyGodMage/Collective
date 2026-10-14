import QtQuick
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: root

    property var theme
    property var windowData: null
    property bool selected: false
    property bool compact: false
    property bool interactive: true
    property bool allowFullscreen: true
    property bool allowFloating: true
    property bool allowClose: true
    property real palettePosition: 0.5

    signal selectedRequested(var windowId)
    signal activateRequested(var windowId)
    signal closeRequested(var windowId)
    signal fullscreenRequested(var windowId)
    signal floatingRequested(var windowId)

    readonly property var windowId: root.windowData && root.windowData.id !== undefined
        ? root.windowData.id : -1
    readonly property string appId: root.windowData ? String(root.windowData.app_id || "") : ""
    readonly property string titleText: root.windowData ? String(root.windowData.title || root.appId || "Window") : "Window"
    readonly property bool floating: !!root.windowData && !!root.windowData.is_floating
    readonly property bool urgent: !!root.windowData && !!root.windowData.is_urgent
    readonly property bool fullscreen: !!root.windowData && !!root.windowData.is_fullscreen
    readonly property bool focusedWindow: !!root.windowData && !!root.windowData.is_focused
    readonly property color stageMaterial: root.theme.wallpaperMaterialAt(root.palettePosition)
    readonly property color stageFrame: root.theme.wallpaperFrameAt(root.palettePosition)

    radius: root.compact ? 8 : 12
    color: root.selected
        ? root.theme.withAlpha(root.stageFrame, 0.13)
        : tileMouse.containsMouse && root.interactive
            ? root.theme.withAlpha(root.theme.wallpaperMixColor(root.stageMaterial, root.stageFrame, 0.12), 0.96)
            : root.theme.withAlpha(root.stageMaterial, root.compact ? 0.76 : 0.91)
    border.width: root.selected || root.urgent ? 2 : 1
    border.color: root.urgent
        ? root.theme.urgent
        : root.selected || root.focusedWindow
            ? root.theme.withAlpha(root.stageFrame, 0.86)
            : root.theme.withAlpha(root.stageFrame, 0.22)
    clip: true

    Behavior on color { ColorAnimation { duration: root.theme.motion.fast } }
    Behavior on border.color { ColorAnimation { duration: root.theme.motion.fast } }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.compact ? 22 : 30
        color: root.theme.withAlpha(root.stageFrame, root.selected ? 0.07 : 0.025)

        Row {
            anchors.fill: parent
            anchors.leftMargin: root.compact ? 6 : 9
            anchors.rightMargin: root.compact ? 6 : 9
            spacing: 6

            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: root.compact ? 12 : 16
                source: Quickshell.iconPath(root.appId || "application-x-executable", true)
            }

            Text {
                width: Math.max(1, parent.width - (root.compact ? 22 : 32))
                anchors.verticalCenter: parent.verticalCenter
                text: root.titleText
                textFormat: Text.PlainText
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: root.compact ? 8 : 10
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.compact ? 27 : 38
        anchors.margins: root.compact ? 6 : 10
        spacing: root.compact ? 2 : 4

        Text {
            width: parent.width
            visible: !root.compact
            text: root.appId || "Application"
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 9
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: root.windowData && root.windowData.state_label
                ? String(root.windowData.state_label)
                : [root.floating ? "Floating" : "Tiled", root.fullscreen ? "Fullscreen" : ""].filter(Boolean).join(" · ")
            color: root.floating ? root.stageFrame : root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: root.compact ? 7 : 9
            elide: Text.ElideRight
        }
    }

    Row {
        id: actions
        visible: root.interactive && !root.compact && root.selected && root.width >= 170 && root.height >= 90
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 7
        spacing: 5
        z: 4

        Repeater {
            model: [
                {icon: root.theme.drawer.icons.fullscreen, kind: "fullscreen", tip: "Fullscreen", enabled: root.allowFullscreen},
                {icon: root.theme.drawer.icons.floating, kind: "floating", tip: "Float / tile", enabled: root.allowFloating},
                {icon: root.theme.drawer.icons.close, kind: "close", tip: "Close", enabled: root.allowClose}
            ]
            delegate: Rectangle {
                required property var modelData
                visible: modelData.enabled
                width: visible ? 26 : 0
                height: visible ? 24 : 0
                radius: 7
                color: actionMouse.containsMouse
                    ? (modelData.kind === "close"
                        ? root.theme.withAlpha(root.theme.urgent, 0.28)
                        : root.theme.withAlpha(root.stageFrame, 0.18))
                    : root.theme.withAlpha(root.theme.text, 0.06)
                border.width: 1
                border.color: root.theme.withAlpha(root.stageFrame, 0.18)
                Text {
                    anchors.centerIn: parent
                    text: modelData.icon
                    color: modelData.kind === "close" ? root.theme.urgent : root.theme.drawer.text
                    font.family: root.theme.drawer.iconFont
                    font.pixelSize: 10
                }
                MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true
                        if (modelData.kind === "close") root.closeRequested(root.windowId)
                        else if (modelData.kind === "fullscreen") root.fullscreenRequested(root.windowId)
                        else root.floatingRequested(root.windowId)
                    }
                }
            }
        }
    }

    MouseArea {
        id: tileMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton
        onPressed: root.selectedRequested(root.windowId)
        onDoubleClicked: root.activateRequested(root.windowId)
        onClicked: {
            if (root.compact)
                root.activateRequested(root.windowId)
        }
    }
}
