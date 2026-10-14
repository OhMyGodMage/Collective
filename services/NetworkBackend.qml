import QtQuick
import Quickshell.Io
import Quickshell.Networking

// Optional native bridge: loaded by QuickSettingsState, never imported by the bar.
// ObjectModel/property bindings follow NetworkManager D-Bus updates. No scanner.
Item {
    id: root
    property string helper
    readonly property bool available: Networking.backend === NetworkBackendType.NetworkManager
    readonly property var devices: Networking.devices.values
    readonly property bool wifiAvailable: available && devices.some(d => d.type === DeviceType.Wifi)
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiBlocked: !Networking.wifiHardwareEnabled
    readonly property var activeNetwork: {
        let wireless = null
        for (const device of devices) {
            for (const network of device.networks.values) {
                if (!network.connected) continue
                if (device.type === DeviceType.Wired) return network
                if (device.type === DeviceType.Wifi) wireless = network
            }
        }
        return wireless
    }
    readonly property bool connected: !!activeNetwork
    readonly property bool wireless: !!activeNetwork && activeNetwork.device.type === DeviceType.Wifi
    readonly property string connectionName: activeNetwork ? (activeNetwork.name || activeNetwork.device.name) : "No active connection"
    readonly property string interfaceName: activeNetwork ? activeNetwork.device.name : ""
    readonly property string connectionType: !available ? "Unavailable" : !connected ? "Disconnected" : wireless ? "Wi-Fi" : "Ethernet"
    readonly property int signalPercent: activeNetwork && wireless ? Math.round(activeNetwork.signalStrength * 100) : -1
    readonly property string connectivity: !available ? "NetworkManager unavailable"
        : !connected ? "Offline" : Networking.connectivity === NetworkConnectivity.Full ? "Internet available"
        : Networking.connectivity === NetworkConnectivity.Portal ? "Sign-in required"
        : Networking.connectivity === NetworkConnectivity.Limited ? "Limited connectivity"
        : Networking.connectivity === NetworkConnectivity.None ? "No internet access"
        : "Connected · internet unverified"
    property bool busy: false
    property bool requestedEnabled: false
    property var requestOwner: null
    property string errorText: ""
    signal feedback(var owner, string kind, string label, real value)

    function toggle(owner) {
        if (!wifiAvailable || wifiBlocked || busy) return
        errorText = ""
        requestedEnabled = !wifiEnabled
        requestOwner = owner
        busy = true
        deadline.restart()
        radioWriter.exec(["python", helper, "set-wifi", requestedEnabled ? "1" : "0"])
    }
    // Native radio setters optimistically change their cached property before
    // D-Bus replies. A bounded acknowledged write avoids false success on denial.
    function finish(ok) {
        if (!busy) return
        deadline.stop()
        busy = false
        errorText = ok ? "" : "Wi-Fi did not change. Check radio blocking or NetworkManager permissions."
        feedback(requestOwner, ok ? "wifi" : "error", ok ? requestedEnabled ? "Wi-Fi enabled" : "Wi-Fi disabled" : "Wi-Fi change failed", -1)
        requestOwner = null
    }
    Process {
        id: radioWriter
        objectName: "wifiWriter"
        stdout: StdioCollector { id: resultOutput }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            let result = null
            try { result = JSON.parse(resultOutput.text) } catch (e) {}
            root.finish(code === 0 && status === 0 && !!result && result.ok === true)
        }
    }
    Timer {
        id: deadline
        interval: 9500
        repeat: false
        onTriggered: { radioWriter.running = false; root.finish(false) }
    }
}
