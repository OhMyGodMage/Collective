import QtQuick

Rectangle {
    id: root
    property var theme
    property string iconText: ""
    property string text: ""
    property bool active: false
    property bool important: false
    property color accentColor: theme ? theme.drawer.accent : "#c1a36a"

    implicitHeight: 26
    implicitWidth: contentRow.implicitWidth + 18
    radius: height / 2
    color: root.active || root.important ? root.theme.drawer.selected : root.theme.drawer.surface
    border.width: root.active || root.important ? 1 : 0
    border.color: root.accentColor

    Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
    Behavior on border.color { ColorAnimation { duration: root.theme.drawer.duration } }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.iconText.length > 0
            text: root.iconText
            color: root.active || root.important ? root.accentColor : root.theme.drawer.muted
            font.family: root.theme.drawer.iconFont
            font.pixelSize: 10
        }
        Text {
            text: root.text
            color: root.active || root.important ? root.theme.drawer.text : root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 10
            font.weight: root.active || root.important ? Font.DemiBold : Font.Normal
        }
    }
}
