import QtQuick
import QtQuick.Controls

AbstractButton {
    id: root
    property var theme
    property string iconText: ""
    property bool destructive: false
    property bool horizontal: false
    property color accentColor: theme ? theme.drawer.accent : "#c1a36a"
    property color normalIconColor: theme ? theme.drawer.text : "white"
    property bool showCheck: false

    implicitHeight: horizontal ? 36 : 66
    implicitWidth: 96
    padding: 8
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Keys.onReturnPressed: event => {
        root.click()
        event.accepted = true
    }
    Keys.onEnterPressed: event => {
        root.click()
        event.accepted = true
    }
    Accessible.name: text
    opacity: enabled ? 1 : 0.45

    background: Rectangle {
        radius: root.theme.drawer.radius
        color: root.down ? root.theme.drawer.selected
            : root.checked ? root.theme.drawer.selected
            : root.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
        border.width: 1
        border.color: root.checked ? root.accentColor
            : root.activeFocus ? root.theme.drawer.text
            : root.hovered ? root.theme.drawer.muted : root.theme.drawer.outline
        Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
        Behavior on border.color { ColorAnimation { duration: root.theme.drawer.duration } }
    }

    contentItem: Item {
        Text {
            id: icon
            x: root.horizontal ? 6 : (parent.width - width) / 2
            y: root.horizontal ? (parent.height - height) / 2 : 2
            text: root.showCheck && root.checked ? root.theme.drawer.icons.check : root.iconText
            color: root.destructive && root.hovered ? root.theme.drawer.danger
                : root.checked ? root.accentColor : root.normalIconColor
            font.family: root.theme.drawer.iconFont
            font.pixelSize: root.horizontal ? 14 : 21
        }
        Text {
            x: root.horizontal ? 32 : 0
            y: root.horizontal ? (parent.height - height) / 2 : parent.height - height - 2
            width: Math.max(0, parent.width - x)
            text: root.text
            textFormat: Text.PlainText
            elide: Text.ElideRight
            horizontalAlignment: root.horizontal ? Text.AlignLeft : Text.AlignHCenter
            color: root.theme.drawer.text
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 12
        }
    }
}
