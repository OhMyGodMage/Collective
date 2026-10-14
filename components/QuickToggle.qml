import QtQuick
import QtQuick.Controls

// Shared compact action row: descriptive text, explicit pending/blocked state.
AbstractButton {
    id: root
    property var theme
    property string iconText: ""
    property string detail: ""
    property bool busy: false
    implicitHeight: 62
    padding: 12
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
    Accessible.role: Accessible.CheckBox
    Accessible.checked: checked
    Accessible.name: text + ". " + detail
    background: Rectangle {
        radius: root.theme.drawer.radius
        color: root.down || root.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
        border.width: 1
        border.color: root.activeFocus ? root.theme.drawer.text : root.theme.drawer.outline
        Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
    }
    contentItem: Item {
        Text {
            x: 1; anchors.verticalCenter: parent.verticalCenter
            text: root.iconText
            color: root.enabled ? root.theme.drawer.text : root.theme.drawer.muted
            font.family: root.theme.drawer.iconFont; font.pixelSize: 22
        }
        Column {
            x: 38; width: Math.max(0, parent.width - 99)
            anchors.verticalCenter: parent.verticalCenter; spacing: 3
            Text { width: parent.width; text: root.text; textFormat: Text.PlainText; elide: Text.ElideRight; color: root.theme.drawer.text; font.pixelSize: 13 }
            Text { width: parent.width; text: root.detail; textFormat: Text.PlainText; elide: Text.ElideRight; color: root.theme.drawer.muted; font.pixelSize: 11 }
        }
        Rectangle {
            width: 45; height: 25; radius: 12.5
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            color: root.checked ? root.theme.drawer.selected : root.theme.drawer.track
            border.width: 1; border.color: root.checked ? root.theme.drawer.accent : root.theme.drawer.outline
            opacity: root.enabled || root.busy ? 1 : 0.45
            Rectangle {
                x: root.checked ? parent.width - width - 4 : 4
                y: (parent.height - height) / 2; width: 15; height: 15; radius: 8
                color: root.busy ? root.theme.drawer.muted : root.checked ? root.theme.drawer.accent : root.theme.drawer.text
                Behavior on x { NumberAnimation { duration: root.theme.drawer.duration; easing.type: Easing.OutCubic } }
            }
        }
    }
}
