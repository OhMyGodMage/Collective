import QtQuick
import QtQuick.Controls

AbstractButton {
    id: root
    property var theme
    property string iconText: ""
    property string titleText: ""
    property string detailText: ""
    property bool accent: false
    property bool interactive: true

    implicitHeight: detailText.length > 0 ? 48 : 38
    hoverEnabled: interactive
    focusPolicy: interactive ? Qt.StrongFocus : Qt.NoFocus
    Keys.onReturnPressed: event => {
        root.click()
        event.accepted = true
    }
    Keys.onEnterPressed: event => {
        root.click()
        event.accepted = true
    }
    enabled: interactive
    Accessible.name: detailText.length > 0 ? titleText + ", " + detailText : titleText

    background: Rectangle {
        radius: root.theme.drawer.radius
        color: root.down ? root.theme.drawer.selected
            : root.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
        border.width: 1
        border.color: root.accent ? root.theme.drawer.accent
            : root.activeFocus ? root.theme.drawer.text : root.theme.drawer.outline
    }

    contentItem: Item {
        Text {
            id: icon
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.iconText
            color: root.accent ? root.theme.drawer.accent : root.theme.drawer.text
            font.family: root.theme.drawer.iconFont
            font.pixelSize: 14
        }
        Column {
            anchors.left: icon.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text {
                width: parent.width
                text: root.titleText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: root.detailText.length > 0
                text: root.detailText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 9
            }
        }
    }
}
