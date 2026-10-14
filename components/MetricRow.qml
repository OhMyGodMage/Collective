import QtQuick

Item {
    id: root

    property var theme
    property string title: ""
    property string detail: ""
    property real value: 0
    property color fillColor: theme ? theme.accentLight : "white"

    implicitHeight: 42

    Text {
        id: titleLabel
        anchors.left: parent.left
        anchors.top: parent.top
        text: root.title
        color: root.theme.text
        font.family: root.theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }

    Text {
        anchors.right: parent.right
        anchors.top: parent.top
        text: root.detail
        color: root.theme.textMuted
        font.family: root.theme.fontFamily
        font.pixelSize: 12
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 6
        radius: 3
        color: Qt.rgba(255/255, 255/255, 255/255, 0.08)
        border.width: 1
        border.color: root.theme.border

        Rectangle {
            height: parent.height
            radius: parent.radius
            width: Math.max(0, Math.min(parent.width, parent.width * root.value))
            color: root.fillColor

            Behavior on width {
                NumberAnimation {
                    duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
                    easing.type: root.theme && root.theme.motion ? root.theme.motion.easeStandard : Easing.OutCubic
                }
            }
        }
    }
}
