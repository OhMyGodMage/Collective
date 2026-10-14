import QtQuick
import Quickshell

PopupWindow {
    id: root

    property Item target
    property var theme
    property string text: ""
    property bool hovered: false

    visible: false
    color: "transparent"
    grabFocus: false

    anchor.item: root.target
    anchor.rect.x: 0
    anchor.rect.y: root.target ? root.target.height : 1
    anchor.rect.width: 1
    anchor.rect.height: 1
    anchor.adjustment: PopupAdjustment.SlideX | PopupAdjustment.FlipY

    implicitWidth: Math.max(64, label.implicitWidth + 16)
    implicitHeight: label.implicitHeight + 12

    onHoveredChanged: {
        if (!root.hovered) {
            showDelay.stop()
            root.visible = false
        } else if (root.text.length > 0) {
            showDelay.restart()
        }
    }

    onTextChanged: {
        if (root.text.length === 0)
            root.visible = false
    }

    Timer {
        id: showDelay
        interval: 350
        repeat: false
        onTriggered: {
            if (root.hovered && root.text.length > 0)
                root.visible = true
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme ? root.theme.popupBg : Qt.rgba(30/255, 30/255, 46/255, 0.90)
        border.width: 1
        border.color: root.theme ? root.theme.popupBorder : Qt.rgba(17/255, 17/255, 17/255, 0.50)
        radius: 6

        Text {
            id: label
            anchors.centerIn: parent
            text: root.text
            color: "#ffffff"
            font.family: "sans-serif"
            font.pixelSize: 14
            verticalAlignment: Text.AlignVCenter
        }
    }
}
