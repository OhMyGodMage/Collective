import QtQuick
import Quickshell
import "../components"

Item {
    id: root

    property var barTheme
    property var popoutHost
    property bool showDate: false

    implicitWidth: label.implicitWidth + 16
    implicitHeight: root.barTheme.moduleHeight

    readonly property bool popoutActive: root.popoutHost && root.popoutHost.windowVisible
        && root.popoutHost.activeKind === "calendar"
    readonly property bool peerReceded: root.popoutHost && root.popoutHost.windowVisible && !root.popoutActive
    readonly property real originMorph: root.popoutActive ? root.popoutHost.morph : 0
    scale: mouse.pressed ? 0.965
        : root.popoutActive ? 0.965 + 0.075 * root.originMorph
        : root.peerReceded ? 0.985
        : mouse.containsMouse ? 1.01 : 1
    opacity: root.peerReceded ? 0.72 : 1

    Behavior on scale {
        NumberAnimation { duration: root.barTheme.motion.fast; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: root.barTheme.motion.effects; easing.type: Easing.OutCubic }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Rectangle {
        anchors.fill: parent
        radius: root.barTheme.radius
        color: root.popoutActive
            ? root.barTheme.moduleBgHover
            : mouse.containsMouse
                ? root.barTheme.accentHover
                : "transparent"

        Behavior on color {
            ColorAnimation { duration: root.barTheme.motion.fast }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.showDate
            ? Qt.formatDateTime(clock.date, "yyyy-MM-dd")
            : Qt.formatDateTime(clock.date, "hh:mm AP")
        color: root.barTheme.text
        font.family: root.barTheme.fontFamily
        font.pixelSize: root.barTheme.fontSize
    }

    HoldIndicator {
        id: stageHold
        anchors.fill: parent
        z: 120
        theme: root.barTheme
        onTriggered: if (root.barTheme) root.barTheme.openStage("timeline", "clock", ({}))
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onPressed: event => { if (event.button === Qt.LeftButton) stageHold.begin() }
        onReleased: event => { if (event.button === Qt.LeftButton) stageHold.release() }
        onCanceled: stageHold.cancel()
        onPositionChanged: event => {
            if (pressed && (event.x < 0 || event.y < 0 || event.x > width || event.y > height))
                stageHold.cancel()
        }
        onClicked: event => {
            if (event.button === Qt.MiddleButton) {
                root.showDate = !root.showDate
            } else if (!stageHold.consumed && root.popoutHost) {
                root.popoutHost.toggle("calendar", root)
            }
        }
    }
}
