import QtQuick

Column {
    id: root
    property var theme
    property var devices: []
    property var currentDevice: null
    property string emptyText: "No devices found"
    signal deviceChosen(var device)

    spacing: root.theme.drawer.smallGap

    Text {
        width: parent.width
        visible: root.devices.length === 0
        text: root.emptyText
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 11
    }

    Repeater {
        model: root.devices
        delegate: ActionTile {
            required property var modelData
            width: root.width
            height: 38
            theme: root.theme
            horizontal: true
            checked: modelData === root.currentDevice
            showCheck: true
            iconText: root.theme.drawer.icons.device
            text: modelData ? (modelData.description || modelData.nickname || modelData.name || "Audio device") : "Audio device"
            Accessible.name: text + (checked ? ", selected" : "")
            onClicked: root.deviceChosen(modelData)
        }
    }
}
