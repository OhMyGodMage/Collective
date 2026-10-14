import QtQuick
import QtQuick.Controls

AbstractButton {
    id: root
    property var theme
    property string iconText: ""
    property bool primary: false
    property bool selected: false
    property string tooltipText: ""

    implicitWidth: primary ? 52 : 38
    implicitHeight: primary ? 52 : 38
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
    opacity: enabled ? 1 : 0.36

    background: Rectangle {
        radius: width / 2
        color: root.down ? root.theme.drawer.selected
            : root.selected ? root.theme.drawer.selected
            : root.hovered ? root.theme.drawer.hover
            : root.primary ? root.theme.withAlpha(root.theme.text, 0.10)
            : root.theme.drawer.surface
        border.width: root.selected || root.primary || root.hovered || root.activeFocus ? 1 : 0
        border.color: root.selected ? root.theme.drawer.accent
            : root.activeFocus ? root.theme.drawer.text
            : root.hovered ? root.theme.drawer.muted : root.theme.drawer.outline
        Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
        Behavior on border.color { ColorAnimation { duration: root.theme.drawer.duration } }
    }

    contentItem: Text {
        text: root.iconText
        color: root.selected ? root.theme.drawer.accent : root.theme.drawer.text
        font.family: root.theme.drawer.iconFont
        font.pixelSize: root.primary ? 21 : 14
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
    }

    ToolTip.visible: root.hovered && root.tooltipText.length > 0
    ToolTip.text: root.tooltipText
}
