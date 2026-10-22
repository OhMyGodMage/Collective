import QtQuick
import "../components"

Item {
    id: root
    objectName: "windowContext"
    property var barTheme
    property var compositor
    property var popoutHost
    readonly property bool popoutActive: popoutHost && popoutHost.windowVisible && popoutHost.activeKind === "window"
    readonly property bool peerReceded: popoutHost && popoutHost.windowVisible && !popoutActive
    implicitWidth: 360
    implicitHeight: barTheme.moduleHeight
    property real focusPulse: 0
    readonly property string title: barTheme.contextTitle || "Desktop"
    readonly property string appLabel: {
        const app = String(barTheme.contextApp || "").replace(/\.desktop$/, "").split(".").pop()
        return app && title.toLowerCase().indexOf(app.toLowerCase()) < 0 ? app : ""
    }
    readonly property string secondary: [appLabel, barTheme.sceneMode !== "normal" ? barTheme.sceneLabel(barTheme.sceneMode) : ""].filter(Boolean).join(" · ")
    Rectangle {
        anchors.fill: parent
        radius: root.barTheme.radius
        color: root.popoutActive
            ? root.barTheme.moduleBgHover
            : windowMouse.containsMouse ? root.barTheme.accentHover : "transparent"
        border.width: root.popoutActive ? 1 : 0
        border.color: root.barTheme.goldLight
        opacity: root.peerReceded ? 0.62 : 1
        Behavior on color { ColorAnimation { duration: root.barTheme.motion.fast } }
        Behavior on opacity { NumberAnimation { duration: root.barTheme.motion.effects } }
    }
    Connections {
        target: root.compositor
        ignoreUnknownSignals: true
        function onFocusedWindowIdChanged() {
            if (!root.visible || root.barTheme.quietMotion) return
            root.focusPulse = 1
            settle.restart()
        }
    }
    NumberAnimation { id: settle; target: root; property: "focusPulse"; to: 0; duration: 420; easing.type: Easing.OutCubic }
    Column {
        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 0
        Text {
            width: parent.width; visible: root.secondary.length > 0
            text: root.secondary; textFormat: Text.PlainText; elide: Text.ElideRight
            color: root.barTheme.textDim; font.family: "sans-serif"; font.pixelSize: 8
        }
        Text {
            width: parent.width; text: root.title; textFormat: Text.PlainText; elide: Text.ElideRight
            color: root.barTheme.textMuted; font.family: root.barTheme.fontFamily
            font.pixelSize: root.secondary ? Math.min(12, root.barTheme.fontSize) : root.barTheme.fontSize
        }
    }
    Rectangle {
        x: 8; anchors.bottom: parent.bottom; width: Math.min(32, parent.width - 16); height: 1
        color: root.barTheme.goldLight; opacity: root.focusPulse * 0.65
    }
    HoldIndicator {
        id: stageHold
        anchors.fill: parent
        z: 120
        theme: root.barTheme
        onTriggered: if (root.barTheme) root.barTheme.openStage("home", "window", ({windowId: root.compositor ? root.compositor.focusedWindowId : -1}))
    }
    MouseArea {
        id: windowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: stageHold.begin()
        onReleased: stageHold.release()
        onCanceled: stageHold.cancel()
        onPositionChanged: event => {
            if (pressed && (event.x < 0 || event.y < 0 || event.x > width || event.y > height))
                stageHold.cancel()
        }
        onClicked: if (!stageHold.consumed && root.popoutHost) root.popoutHost.toggle("window", root)
    }
}
