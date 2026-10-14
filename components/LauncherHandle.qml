import QtQuick
import Quickshell
import Quickshell.Wayland

// Bottom-frame launcher entry point.
// It intentionally launches Walker instead of recreating Elephant providers.
PanelWindow {
    id: root

    property var theme
    property var screenTarget

    screen: screenTarget

    anchors {
        left: true
        right: true
        bottom: true
    }

    implicitHeight: 24
    exclusiveZone: 0
    aboveWindows: true
    WlrLayershell.layer: WlrLayer.Overlay
    focusable: false
    color: "transparent"

    mask: Region { item: handle }

    Rectangle {
        id: handle
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom

        width: mouse.containsMouse ? 132 : 92
        height: mouse.containsMouse ? 13 : 8
        topLeftRadius: 9
        topRightRadius: 9
        bottomLeftRadius: 0
        bottomRightRadius: 0

        color: root.theme ? root.theme.background : Qt.rgba(15/255, 15/255, 23/255, 0.94)
        border.width: 1
        border.color: root.theme ? root.theme.borderStrong : "white"
        opacity: 0.96

        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
                easing.type: Easing.OutCubic
            }
        }

        Text {
            anchors.centerIn: parent
            text: mouse.containsMouse ? "⌕" : ""
            color: root.theme ? root.theme.textMuted : "white"
            font.family: root.theme ? root.theme.fontFamily : "sans-serif"
            font.pixelSize: 10
            opacity: mouse.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Quickshell.execDetached(["walker"])
        }
    }
}
