import QtQuick

Rectangle {
    id: root
    property var theme
    property real value: 0
    property color fillColor: theme.drawer.accent
    readonly property real progress: isFinite(value) ? Math.max(0, Math.min(1, value)) : 0
    implicitHeight: 8
    radius: height / 2
    color: theme.drawer.track
    Rectangle {
        width: parent.width * root.progress
        height: parent.height; radius: parent.radius
        color: root.fillColor
        Behavior on width {
            enabled: root.visible
            NumberAnimation { duration: root.theme.drawer.duration; easing.type: Easing.OutCubic }
        }
    }
}
