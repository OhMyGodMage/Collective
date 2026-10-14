import QtQuick
import QtQuick.Controls
import Quickshell.Services.Pipewire

Item {
    id: root
    property var theme
    property var node: null
    property string fallbackName: "Application"
    property real maximum: 1.5

    readonly property bool available: !!node && !!node.audio
    readonly property var properties: node && node.properties ? node.properties : ({})
    readonly property string applicationName: {
        if (!node) return fallbackName
        return String(properties["application.name"]
            || properties["application.process.binary"]
            || node.description || node.nickname || node.name || fallbackName)
    }
    readonly property string mediaName: String(properties["media.name"]
        || properties["media.title"] || "")
    readonly property real value: available ? node.audio.volume : 0
    readonly property bool muted: available ? node.audio.muted : false

    implicitHeight: 66

    PwObjectTracker { objects: root.node ? [root.node] : [] }

    Text {
        id: appName
        anchors.left: parent.left
        anchors.right: levelText.left
        anchors.rightMargin: 10
        y: 2
        text: root.applicationName
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.theme.drawer.text
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }

    Text {
        id: levelText
        anchors.right: muteButton.left
        anchors.rightMargin: 10
        y: 2
        text: root.muted ? "Muted" : Math.round(root.value * 100) + "%"
        color: root.muted ? root.theme.drawer.muted : root.theme.drawer.accent
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 11
        horizontalAlignment: Text.AlignRight
    }

    Text {
        anchors.left: parent.left
        anchors.right: muteButton.left
        anchors.rightMargin: 10
        y: 20
        text: root.mediaName.length > 0 ? root.mediaName : "Playback stream"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 10
    }

    AbstractButton {
        id: muteButton
        anchors.right: parent.right
        y: 3
        width: 34
        height: 30
        enabled: root.available
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Keys.onReturnPressed: event => {
            muteButton.click()
            event.accepted = true
        }
        Keys.onEnterPressed: event => {
            muteButton.click()
            event.accepted = true
        }
        Accessible.name: (root.muted ? "Unmute " : "Mute ") + root.applicationName
        background: Rectangle {
            radius: 7
            color: muteButton.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
            border.width: 1
            border.color: root.muted ? root.theme.drawer.accent : root.theme.drawer.outline
        }
        contentItem: Text {
            text: root.muted ? root.theme.drawer.icons.mute : root.theme.drawer.icons.audio
            color: root.theme.drawer.text
            font.family: root.theme.drawer.iconFont
            font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        onClicked: if (root.available) root.node.audio.muted = !root.node.audio.muted
    }

    Slider {
        id: slider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 30
        from: 0
        to: root.maximum
        stepSize: 0.01
        value: root.value
        enabled: root.available
        hoverEnabled: true
        Accessible.name: root.applicationName + " volume"
        onMoved: if (root.available) root.node.audio.volume = value

        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: slider.availableWidth
            height: 7
            radius: 4
            color: root.theme.drawer.track
            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: 4
                color: root.muted ? root.theme.drawer.muted : root.theme.drawer.accent
            }
            Rectangle {
                x: parent.width / root.maximum
                width: 1
                height: parent.height
                color: root.theme.drawer.text
                opacity: 0.48
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: 13
            height: 13
            radius: 7
            color: slider.pressed || slider.hovered
                ? root.theme.drawer.accent : root.theme.drawer.text
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                if (!root.available || wheel.angleDelta.y === 0)
                    return
                root.node.audio.volume = Math.max(0, Math.min(root.maximum,
                    root.node.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                wheel.accepted = true
            }
        }
    }
}
