import QtQuick
import QtQuick.Controls

// Richer MPRIS source selector used only inside Media. This keeps alternate
// players visually subordinate to the Now Playing scene while still exposing
// their state at a glance.
AbstractButton {
    id: root
    property var theme
    property string title: "Media player"
    property string subtitle: "Available"
    property string iconText: theme ? theme.drawer.icons.media : ""
    property bool selected: false
    property bool playing: false

    implicitHeight: 48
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

    background: Rectangle {
        radius: root.theme.drawer.radius
        color: root.down ? root.theme.drawer.selected
            : root.selected ? root.theme.drawer.selected
            : root.hovered ? root.theme.drawer.hover
            : root.theme.drawer.surface
        border.width: root.selected || root.hovered || root.activeFocus ? 1 : 0
        border.color: root.selected ? root.theme.drawer.accent
            : root.activeFocus ? root.theme.drawer.text
            : root.theme.drawer.outline

        Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
        Behavior on border.color { ColorAnimation { duration: root.theme.drawer.duration } }
    }

    contentItem: Item {
        Row {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 10
            spacing: 9

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: root.selected || root.playing ? root.theme.drawer.accent : root.theme.drawer.muted
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 14
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - 62)
                spacing: 1

                Text {
                    width: parent.width
                    text: root.title
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 11
                    font.weight: root.selected ? Font.DemiBold : Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.subtitle
                    color: root.playing ? root.theme.drawer.accent : root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.playing ? root.theme.drawer.accent : root.theme.drawer.outline
                opacity: root.selected || root.playing ? 1 : 0.55
            }
        }
    }
}
