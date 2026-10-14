import QtQuick
import Quickshell.Io
import Quickshell.Bluetooth

// BlueZ owns discovery and pairing. Collective only operates on known devices.
Item {
    id: root
    property string helper
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: !!adapter
    readonly property bool powered: !!adapter && adapter.enabled
    readonly property bool blocked: !!adapter && adapter.state === BluetoothAdapterState.Blocked
    readonly property var knownDevices: adapter ? adapter.devices.values.filter(d => d.paired || d.bonded || d.connected) : []
    readonly property int connectedCount: knownDevices.filter(d => d.connected).length
    readonly property string summary: !available ? "No Bluetooth adapter" : blocked ? "Radio blocked"
        : !powered ? "Bluetooth off" : connectedCount > 0 ? connectedCount + " connected" : "No connected devices"
    property bool busy: false
    property bool requestedEnabled: false
    property var requestOwner: null
    property var requestedDevice: null
    property string requestedName: ""
    property bool deviceOperation: false
    property string errorText: ""
    signal feedback(var owner, string kind, string label, real value)

    function toggle(owner) {
        if (!available || blocked || busy) return
        begin(owner, null, !powered)
        radioWriter.exec(["python", helper, "set-bluetooth", requestedEnabled ? "1" : "0", adapter.dbusPath])
    }
    function toggleDevice(device, owner) {
        if (!powered || busy || knownDevices.indexOf(device) < 0 || device.blocked) return
        if (device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting) return
        begin(owner, device, !device.connected)
        device.connected = requestedEnabled
        Qt.callLater(checkResult)
    }
    function begin(owner, device, enabled) {
        errorText = ""
        requestOwner = owner
        requestedDevice = device
        deviceOperation = !!device
        requestedName = device ? device.name : "Bluetooth"
        requestedEnabled = enabled
        busy = true
        deadline.restart()
    }
    function finish(ok) {
        if (!busy) return
        deadline.stop()
        busy = false
        errorText = ok ? "" : "Could not change " + requestedName + ". Check power, range and Bluetooth permissions."
        feedback(requestOwner, ok ? "bluetooth" : "error", !ok ? "Bluetooth change failed"
            : deviceOperation ? requestedName + (requestedEnabled ? " connected" : " disconnected")
            : requestedEnabled ? "Bluetooth enabled" : "Bluetooth disabled", -1)
        requestedDevice = null
        requestOwner = null
    }
    function checkResult() {
        if (busy && deviceOperation && requestedDevice && requestedDevice.connected === requestedEnabled) finish(true)
    }
    Process {
        id: radioWriter
        objectName: "bluetoothWriter"
        stdout: StdioCollector { id: resultOutput }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            let result = null
            try { result = JSON.parse(resultOutput.text) } catch (e) {}
            root.finish(code === 0 && status === 0 && !!result && result.ok === true)
        }
    }
    Connections {
        target: root.requestedDevice
        function onConnectedChanged() { root.checkResult() }
    }
    Timer {
        id: deadline
        interval: 15000
        repeat: false
        onTriggered: { radioWriter.running = false; root.finish(false) }
    }
}
