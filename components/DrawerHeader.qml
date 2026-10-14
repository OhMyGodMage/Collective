import QtQuick
import QtQuick.Controls

Item {
    id: root
    property var theme
    property string iconText: ""
    property string title: ""
    property string subtitle: ""
    property bool closeVisible: false
    signal closeClicked()

    implicitHeight: 44

    Text {
        width: 32
        height: parent.height
        text: root.iconText
        color: root.theme.drawer.text
        font.family: root.theme.drawer.iconFont
        font.pixelSize: 24
        verticalAlignment: Text.AlignVCenter
    }

    Column {
        x: 44
        width: Math.max(0, parent.width - x - (root.closeVisible ? 36 : 0))
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Text {
            width: parent.width
            text: root.title
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: root.theme.drawer.text
            font.family: root.theme.drawer.labelFont
            font.pixelSize: root.theme.drawer.headingSize
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            text: root.subtitle
            elide: Text.ElideRight
            textFormat: Text.PlainText
            visible: text.length > 0
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: root.theme.drawer.captionSize
        }
    }

    AbstractButton {
        id: closeButton
        visible: root.closeVisible
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Keys.onReturnPressed: event => {
            closeButton.click()
            event.accepted = true
        }
        Keys.onEnterPressed: event => {
            closeButton.click()
            event.accepted = true
        }
        Accessible.name: "Close drawer"
        background: Rectangle {
            radius: 7
            color: closeButton.down ? root.theme.drawer.selected
                : closeButton.hovered ? root.theme.drawer.hover : "transparent"
            border.width: closeButton.hovered || closeButton.activeFocus ? 1 : 0
            border.color: closeButton.activeFocus ? root.theme.drawer.accent : root.theme.drawer.outline
        }
        contentItem: Text {
            text: root.theme.drawer.icons.close
            color: closeButton.hovered ? root.theme.drawer.accent : root.theme.drawer.muted
            font.family: root.theme.drawer.iconFont
            font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        onClicked: root.closeClicked()
    }
}
