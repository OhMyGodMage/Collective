import QtQuick
import QtQuick.Controls
import "../components"

DrawerPage {
    id: root
    readonly property var service: theme && theme.quickSettings ? theme.quickSettings : null
    readonly property var network: state ? state.network : null
    readonly property var bluetooth: state ? state.bluetooth : null
    // Inherited DrawerPage owns its visibility choreography; use Connections so
    // the refresh cannot replace that handler.
    Connections { target: root; function onVisibleChanged() { if (root.visible && root.service) root.service.refresh() } }

    DrawerHeader {
        width: parent.width; theme: root.theme
        iconText: root.service ? root.service.networkIcon : theme.drawer.icons.network
        title: "Connectivity"
        subtitle: "Your connection, radios & display"
        onCloseClicked: root.closeRequested()
    }
    DepthSection {
        width: parent.width; theme: root.theme; sceneProgress: root.sceneProgress; depthIndex: 0
        label: "Connection"; summary: root.service ? root.service.connectionType : "Unavailable"
        Rectangle {
            width: parent.width; implicitHeight: identity.implicitHeight + 30
            radius: root.theme.drawer.radius
            color: root.theme.drawer.surface
            border.width: 1; border.color: root.theme.drawer.outline
            Rectangle {
                x: 0; y: 16; width: 3; height: parent.height - 32; radius: 1.5
                color: root.service && root.service.connected ? root.theme.drawer.accent : root.theme.drawer.track
            }
            Column {
                id: identity
                x: 16; y: 15; width: parent.width - 32; spacing: 8
                Text {
                    width: parent.width; text: root.service ? root.service.connectionName : "Network service unavailable"
                    textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                    font.pixelSize: 21; font.weight: Font.DemiBold; color: root.theme.drawer.text
                }
                Text {
                    width: parent.width; text: root.service ? root.service.connectivity : "NetworkManager integration unavailable"
                    textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: 12; color: root.theme.drawer.muted
                }
                Row {
                    width: parent.width; spacing: 9
                    Row {
                        visible: !!root.network && root.network.wireless
                        height: 24; spacing: 4
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                width: 7; height: 6 + index * 4; y: 24 - height; radius: 2
                                color: root.network && root.network.signalPercent >= (index * 20 + 1) ? root.theme.drawer.accent : root.theme.drawer.track
                                Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.network && root.network.connected ? root.network.interfaceName
                            + (root.network.wireless ? "  ·  " + root.network.signalPercent + "% signal" : "  ·  Wired link") : "No active wired or wireless link"
                        textFormat: Text.PlainText; font.pixelSize: 11; color: root.theme.drawer.muted
                    }
                }
            }
        }
        QuickToggle {
            width: parent.width; theme: root.theme; text: "Wi-Fi"; iconText: theme.drawer.icons.wifi
            checked: !!root.service && root.service.wifiEnabled
            busy: !!root.service && root.service.wifiBusy
            enabled: !!root.service && root.service.wifiAvailable && !root.service.wifiBlocked && !busy
            detail: !root.service || !root.service.wifiAvailable ? "No managed Wi-Fi adapter" : root.service.wifiBlocked ? "Hardware radio blocked"
                : busy ? "Applying radio change…" : checked ? "Enabled · click to turn off" : "Off · click to enable"
            onClicked: root.service.toggleWifi(root.theme)
        }
        Text {
            width: parent.width; visible: text.length > 0
            text: root.network ? root.network.errorText : ""; wrapMode: Text.Wrap
            font.pixelSize: 11; color: root.theme.drawer.danger
        }
        Row {
            width: parent.width; spacing: 8
            StatusPill {
                theme: root.theme; iconText: theme.drawer.icons.vpn
                text: !root.service || root.service.vpnBusy ? "VPN · checking" : !root.service.vpnKnown ? "VPN · unknown"
                    : root.service.vpnNames.length > 0 ? "VPN active" : "No NM VPN"
                active: !!root.service && root.service.vpnKnown && root.service.vpnNames.length > 0
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Checked on open"; color: root.theme.drawer.muted; font.pixelSize: 10 }
        }
        Text {
            width: parent.width; visible: text.length > 0
            text: root.service ? root.service.vpnNames.join(" · ") : ""; textFormat: Text.PlainText
            wrapMode: Text.Wrap; color: root.theme.drawer.muted; font.pixelSize: 11
        }
    }
    DepthSection {
        width: parent.width; theme: root.theme; sceneProgress: root.sceneProgress; depthIndex: 1
        label: "Bluetooth"; summary: root.service ? root.service.bluetoothSummary : "Unavailable"; dividerVisible: true
        QuickToggle {
            width: parent.width; theme: root.theme; text: "Bluetooth"; iconText: theme.drawer.icons.bluetooth
            checked: !!root.service && root.service.bluetoothPowered
            busy: !!root.service && root.service.bluetoothBusy
            enabled: !!root.service && root.service.bluetoothAvailable && !!root.bluetooth && !root.bluetooth.blocked && !busy
            detail: busy ? "Waiting for Bluetooth…" : root.service ? root.service.bluetoothSummary : "Service unavailable"
            onClicked: root.service.toggleBluetooth(root.theme)
        }
        Repeater {
            model: root.bluetooth ? root.bluetooth.knownDevices : []
            delegate: QuickToggle {
                required property var modelData
                width: parent.width; theme: root.theme; text: modelData.name; iconText: theme.drawer.icons.device
                checked: modelData.connected
                busy: !!root.bluetooth && root.bluetooth.busy && root.bluetooth.requestedDevice === modelData
                enabled: !!root.service && root.service.bluetoothPowered && !root.service.bluetoothBusy && !modelData.blocked
                detail: busy ? "Applying connection…" : modelData.blocked ? "Blocked" : modelData.connected
                    ? "Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "% battery" : "") + " · disconnect"
                    : "Known device · connect"
                onClicked: root.service.toggleDevice(modelData, root.theme)
            }
        }
        Text {
            width: parent.width; visible: text.length > 0
            text: root.bluetooth && root.bluetooth.errorText ? root.bluetooth.errorText
                : root.bluetooth && root.bluetooth.powered && root.bluetooth.knownDevices.length === 0 ? "Pair devices in your Bluetooth manager; they will appear here." : ""
            wrapMode: Text.Wrap; font.pixelSize: 11
            color: root.bluetooth && root.bluetooth.errorText ? root.theme.drawer.danger : root.theme.drawer.muted
        }
    }
    DepthSection {
        width: parent.width; theme: root.theme; sceneProgress: root.sceneProgress; depthIndex: 2
        label: "Display"; summary: "System backlight"; dividerVisible: true
        Row {
            width: parent.width; spacing: 8
            Text { text: root.theme.drawer.icons.brightness; font.family: root.theme.drawer.iconFont; font.pixelSize: 20; color: root.theme.drawer.text }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Brightness"; color: root.theme.drawer.text; font.pixelSize: 13 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.service && root.service.brightness.available ? Math.round(brightnessSlider.value) + "%" : "Unavailable"
                color: root.service && root.service.brightness.available ? root.theme.drawer.accent : root.theme.drawer.muted; font.pixelSize: 13
            }
        }
        Slider {
            id: brightnessSlider
            objectName: "brightnessSlider"
            width: parent.width; height: 36; from: 1; to: 100; stepSize: 1
            visible: !!root.service && root.service.brightness.available && root.service.brightness.controllable
            enabled: visible && !root.service.brightnessBusy
            Accessible.name: "Display brightness"
            value: root.service && root.service.brightness.available ? root.service.brightness.percent : 1
            property bool dirty: false
            onMoved: { dirty = true; if (!pressed) commitDelay.restart() }
            onPressedChanged: if (!pressed && dirty) commitDelay.restart()
            Timer {
                id: commitDelay; interval: 160; repeat: false
                onTriggered: {
                    if (!brightnessSlider.dirty || brightnessSlider.pressed || !root.service) return
                    brightnessSlider.dirty = false
                    root.service.setBrightness(brightnessSlider.value, root.theme)
                }
            }
            Connections {
                target: root.service
                function onBrightnessChanged() {
                    if (!brightnessSlider.pressed && root.service.brightness.available) {
                        brightnessSlider.value = root.service.brightness.percent
                        brightnessSlider.dirty = false
                    }
                }
            }
            background: Rectangle {
                x: brightnessSlider.leftPadding; y: (brightnessSlider.height - height) / 2
                width: brightnessSlider.availableWidth; height: 5; radius: 3; color: root.theme.drawer.track
                Rectangle { width: parent.width * brightnessSlider.visualPosition; height: parent.height; radius: 3; color: root.theme.drawer.accent }
            }
            handle: Rectangle {
                x: brightnessSlider.leftPadding + brightnessSlider.visualPosition * (brightnessSlider.availableWidth - width)
                y: (brightnessSlider.height - height) / 2; width: 18; height: 18; radius: 9
                color: brightnessSlider.pressed ? root.theme.drawer.accent : root.theme.drawer.text
                border.width: 3; border.color: root.theme.drawer.hover
            }
        }
        Text {
            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11
            text: root.service && root.service.brightnessError ? root.service.brightnessError
                : root.service && root.service.brightness.message ? root.service.brightness.message
                : "Changes apply when you release the slider."
            color: root.service && root.service.brightnessError ? root.theme.drawer.danger : root.theme.drawer.muted
        }
        ActionTile {
            width: parent.width; theme: root.theme; horizontal: true
            text: "Refresh display & VPN status"; iconText: theme.drawer.icons.reboot
            enabled: !!root.service && !root.service.brightnessBusy && !root.service.vpnBusy
            onClicked: root.service.refresh()
        }
    }
}
