import QtQuick
import Quickshell
import Quickshell.Io
import "AttentionBus.js" as AttentionBus

// One instance per shell, shared across screens. Optional imports are isolated:
// a Quickshell build without Networking/Bluetooth leaves a useful, loadable UI.
Item {
    id: root
    property var network: null
    property var bluetooth: null
    property var bridgeComponents: []
    property var brightness: ({available: false, controllable: false, message: "Checking backlight…"})
    property string brightnessError: ""
    property var brightnessOwner: null
    property bool writingBrightness: false
    readonly property bool brightnessBusy: brightnessProbe.running
    property var vpnNames: []
    property bool vpnKnown: false
    readonly property bool vpnBusy: vpnProbe.running
    readonly property string helper: Quickshell.env("HOME") + "/.config/quickshell/collective/scripts/quick-settings.py"
    readonly property bool connected: !!network && network.connected
    readonly property string connectionType: network ? network.connectionType : "Unavailable"
    readonly property string connectionName: network ? network.connectionName : "Network service unavailable"
    readonly property string connectivity: network ? network.connectivity : "This Quickshell build has no Networking backend"
    readonly property bool wifiAvailable: !!network && network.wifiAvailable
    readonly property bool wifiEnabled: !!network && network.wifiEnabled
    readonly property bool wifiBlocked: !!network && network.wifiBlocked
    readonly property bool wifiBusy: !!network && network.busy
    readonly property bool bluetoothAvailable: !!bluetooth && bluetooth.available
    readonly property bool bluetoothPowered: !!bluetooth && bluetooth.powered
    readonly property bool bluetoothBusy: !!bluetooth && bluetooth.busy
    readonly property string bluetoothSummary: bluetooth ? bluetooth.summary : "Bluetooth service unavailable"
    readonly property string networkIcon: !connected ? "󰖪" : network.wireless
        ? network.signalPercent >= 75 ? "󰤨" : network.signalPercent >= 50 ? "󰤥" : network.signalPercent >= 25 ? "󰤢" : "󰤟" : "󰈀"

    property bool attentionReady: false
    property string previousNetwork: ""
    property string previousBluetooth: ""
    function collectAttention() {
        const networkState = JSON.stringify([connected, connectionName, wifiEnabled])
        const bluetoothState = JSON.stringify([bluetoothPowered, bluetoothSummary])
        if (attentionReady && networkState !== previousNetwork)
            AttentionBus.publish({source: "network", category: "state", severity: "awareness",
                title: connected ? "Network connected" : "Network disconnected", detail: connectionName, icon: networkIcon})
        if (attentionReady && bluetoothState !== previousBluetooth)
            AttentionBus.publish({source: "bluetooth", category: "state", severity: "awareness",
                title: bluetoothPowered ? "Bluetooth on" : "Bluetooth off", detail: bluetoothSummary, icon: "󰂯"})
        previousNetwork = networkState
        previousBluetooth = bluetoothState
        attentionReady = true
    }
    onConnectedChanged: attentionSettle.restart()
    onConnectionNameChanged: attentionSettle.restart()
    onWifiEnabledChanged: attentionSettle.restart()
    onBluetoothPoweredChanged: attentionSettle.restart()
    onBluetoothSummaryChanged: attentionSettle.restart()
    // One-shot coalescing, only started by actual service property changes.
    Timer { id: attentionSettle; interval: 300; repeat: false; onTriggered: root.collectAttention() }

    function loadBridge(file) {
        const component = Qt.createComponent(Qt.resolvedUrl(file))
        bridgeComponents = bridgeComponents.concat([component])
        if (component.status !== Component.Ready) return null
        const object = component.createObject(root, {helper: root.helper})
        if (object) object.feedback.connect(root.publish)
        return object
    }
    function publish(owner, kind, label, value) {
        if (owner && typeof owner.showQuickOsd === "function") owner.showQuickOsd(kind, label, value)
    }
    function toggleWifi(owner) { if (network) network.toggle(owner) }
    function toggleBluetooth(owner) { if (bluetooth) bluetooth.toggle(owner) }
    function toggleDevice(device, owner) { if (bluetooth) bluetooth.toggleDevice(device, owner) }
    function refresh() {
        refreshBrightness()
        if (!vpnProbe.running) {
            vpnKnown = false
            vpnNames = []
            vpnProbe.exec(["python", helper, "vpn"])
            vpnDeadline.restart()
        }
    }
    function refreshBrightness() {
        if (brightnessProbe.running) return
        writingBrightness = false
        brightnessProbe.exec(["python", helper, "brightness"])
        brightnessDeadline.restart()
    }
    function setBrightness(percent, owner) {
        if (brightnessProbe.running || !brightness.available || !brightness.controllable) return
        const value = Math.max(1, Math.min(100, Math.round(percent)))
        if (!isFinite(value)) return
        brightnessError = ""
        brightnessOwner = owner
        writingBrightness = true
        brightnessProbe.exec(["python", helper, "set-brightness", String(value), brightness.device])
        brightnessDeadline.restart()
    }
    Component.onCompleted: {
        network = loadBridge("NetworkBackend.qml")
        bluetooth = loadBridge("BluetoothBackend.qml")
        refreshBrightness()
        collectAttention()
    }
    Process {
        id: brightnessProbe
        objectName: "brightnessProbe"
        stdout: StdioCollector { id: brightnessOutput }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            brightnessDeadline.stop()
            let result = null
            try { result = JSON.parse(brightnessOutput.text) } catch (e) {}
            if (exitCode !== 0 || exitStatus !== 0 || !result || result.error) {
                if (root.writingBrightness) {
                    root.brightness = Object.assign({}, root.brightness)
                    root.brightnessError = "Brightness could not be changed. Check backlight permissions."
                    root.publish(root.brightnessOwner, "error", "Brightness change failed", -1)
                } else {
                    root.brightness = {available: false, controllable: false, message: "No supported system backlight"}
                }
            } else {
                root.brightness = result
                root.brightnessError = ""
                if (root.writingBrightness && result.available)
                    root.publish(root.brightnessOwner, "brightness", "Brightness " + result.percent + "%", result.percent / 100)
            }
            root.brightnessOwner = null
            root.writingBrightness = false
        }
    }
    Process {
        id: vpnProbe
        objectName: "vpnProbe"
        stdout: StdioCollector { id: vpnOutput }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            vpnDeadline.stop()
            let result = null
            try { result = JSON.parse(vpnOutput.text) } catch (e) {}
            root.vpnKnown = exitCode === 0 && exitStatus === 0 && !!result && result.known === true
            root.vpnNames = root.vpnKnown ? result.names : []
        }
    }
    Timer { id: brightnessDeadline; interval: 5000; repeat: false; onTriggered: brightnessProbe.running = false }
    Timer { id: vpnDeadline; interval: 5000; repeat: false; onTriggered: vpnProbe.running = false }
}
