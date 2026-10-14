import QtQuick

// Search Slit.
//
// The bottom enclosure keeps a single horizontal illuminated seam as the
// physical Search affordance. There is intentionally no caret, stem, icon, or
// idle animation: the slit itself is the handle, and Search rises from it.
Item {
    id: root

    property var theme
    property bool active: false
    property bool hovered: false
    property real energy: active ? 1 : hovered ? 0.62 : 0.18

    readonly property color frameColor: root.theme
        ? root.theme.wallpaperCenterFrame : "#d7c69a"

    implicitWidth: 72
    implicitHeight: 10

    Behavior on energy {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: glow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: slit.bottom
        width: slit.width + 18
        height: 7
        radius: height / 2
        color: root.frameColor
        opacity: 0.025 + root.energy * 0.09
    }

    Rectangle {
        id: slit
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        width: 46 + root.energy * 18
        height: 1.2 + root.energy * 1.0
        radius: height / 2
        color: root.frameColor
        opacity: 0.50 + root.energy * 0.48

        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
    }
}
