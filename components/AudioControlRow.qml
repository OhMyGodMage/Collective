import QtQuick
import QtQuick.Controls

Item {
    id: root
    property var theme
    property string title: ""
    property string detail: ""
    property string iconText: theme.drawer.icons.audio
    property string mutedIcon: theme.drawer.icons.mute
    property real value: 0
    property real maximum: 1.5
    property bool muted: false
    property bool available: true
    property bool devicePresent: available
    property int deviceCount: 0
    property bool pickerOpen: false
    readonly property bool canSelectDevice: deviceCount > 1 || (deviceCount === 1 && !devicePresent)
    readonly property bool canCycleDevice: deviceCount > 1
    signal valueEdited(real value)
    signal muteToggled()
    signal deviceClicked()
    signal cycleRequested()
    implicitHeight: 94

    Text {
        x: 0; y: 6; text: root.title
        color: root.theme.drawer.text
        font.family: root.theme.drawer.labelFont; font.pixelSize: 13; font.weight: Font.DemiBold
        font.underline: titleMouse.containsMouse && root.canCycleDevice
        MouseArea {
            id: titleMouse
            anchors.fill: parent
            enabled: root.canCycleDevice
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cycleRequested()
        }
    }

    Text {
        anchors.right: muteButton.left; anchors.rightMargin: 10; y: 6
        text: !root.available ? (root.devicePresent ? "Connecting…" : "Unavailable")
            : root.muted ? "Muted" : Math.round(root.value * 100) + "%"
        color: root.muted ? root.theme.drawer.muted : root.theme.drawer.accent
        font.family: root.theme.drawer.labelFont; font.pixelSize: 12
    }

    AbstractButton {
        id: muteButton
        objectName: "muteButton"
        anchors.right: parent.right; width: 34; height: 28
        hoverEnabled: true; enabled: root.available
        focusPolicy: Qt.StrongFocus
        Keys.onReturnPressed: event => {
            muteButton.click()
            event.accepted = true
        }
        Keys.onEnterPressed: event => {
            muteButton.click()
            event.accepted = true
        }
        Accessible.name: (root.muted ? "Unmute " : "Mute ") + root.title.toLowerCase()
        background: Rectangle {
            radius: 7
            color: muteButton.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
            border.width: 1
            border.color: root.muted ? root.theme.drawer.accent : root.theme.drawer.outline
        }
        contentItem: Text {
            text: root.muted ? root.mutedIcon : root.iconText
            font.family: root.theme.drawer.iconFont; font.pixelSize: 14
            color: root.theme.drawer.text
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        onClicked: root.muteToggled()
    }

    AbstractButton {
        id: deviceButton
        objectName: root.objectName + "DeviceButton"
        y: 32; width: parent.width; height: 26
        enabled: root.canSelectDevice; hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Keys.onReturnPressed: event => {
            deviceButton.click()
            event.accepted = true
        }
        Keys.onEnterPressed: event => {
            deviceButton.click()
            event.accepted = true
        }
        leftPadding: 6; rightPadding: 6
        Accessible.name: root.detail + (enabled ? ". Choose device" : "")
        background: Rectangle {
            radius: 6
            color: deviceButton.down || root.pickerOpen ? root.theme.drawer.selected
                : deviceButton.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
            border.width: root.pickerOpen ? 1 : 0
            border.color: root.theme.drawer.accent
            Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
        }
        contentItem: Row {
            spacing: 6
            Text {
                width: Math.max(0, parent.width - 92); height: parent.height
                text: root.detail
                elide: Text.ElideRight; textFormat: Text.PlainText
                verticalAlignment: Text.AlignVCenter
                color: deviceButton.hovered || root.pickerOpen ? root.theme.drawer.text : root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont; font.pixelSize: 11
            }
            Text {
                width: 86; height: parent.height
                text: root.canSelectDevice
                    ? (root.devicePresent ? "Choose · " + root.deviceCount : "Select")
                    : root.deviceCount === 1 ? "1 device" : "No devices"
                horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
                color: root.pickerOpen ? root.theme.drawer.accent
                    : root.canSelectDevice ? root.theme.drawer.text : root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont; font.pixelSize: 11
            }
        }
        onClicked: root.deviceClicked()
    }

    Slider {
        id: slider
        objectName: "volumeSlider"
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: 32; from: 0; to: root.maximum; stepSize: 0.01
        value: root.value; enabled: root.available; hoverEnabled: true
        Accessible.name: root.title + " volume"
        onMoved: root.valueEdited(value)
        background: Rectangle {
            x: slider.leftPadding; y: slider.topPadding + (slider.availableHeight - height) / 2
            width: slider.availableWidth; height: 8; radius: 4
            color: root.theme.drawer.track
            Rectangle {
                width: slider.visualPosition * parent.width; height: parent.height; radius: 4
                color: root.muted || !root.available ? root.theme.drawer.muted : root.theme.drawer.accent
            }
            Rectangle {
                x: parent.width / root.maximum; width: 1; height: parent.height
                color: root.theme.drawer.text; opacity: 0.55
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: 14; height: 14; radius: 7
            color: slider.pressed || slider.hovered ? root.theme.drawer.accent : root.theme.drawer.text
        }
        MouseArea {
            anchors.fill: parent; acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                if (wheel.angleDelta.y === 0) return
                root.valueEdited(Math.max(0, Math.min(root.maximum,
                    root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
                wheel.accepted = true
            }
        }
    }
}
