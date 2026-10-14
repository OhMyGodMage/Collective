import QtQuick
import "../components"

Capsule {
    id: root
    property var barTheme
    property var popoutHost
    readonly property var service: barTheme && barTheme.quickSettings ? barTheme.quickSettings : null
    theme: barTheme
    horizontalPadding: 5
    minimumWidth: 24
    drawerHost: popoutHost
    drawerKind: "connectivity"
    maximumWidth: barTheme && barTheme.gamingMode ? 148 : 72
    text: (service ? service.networkIcon : "󰖪")
        + (barTheme && barTheme.gamingMode && service ? " " + service.connectionType : "")
        + (service && service.bluetooth && service.bluetooth.connectedCount > 0 ? "  " : "")
    tooltipText: service ? service.connectionName + "\n" + service.connectivity + "\n" + service.bluetoothSummary + "\nClick for Quick Settings" : "Connectivity unavailable"
    normalText: barTheme.text
    onClicked: if (popoutHost) popoutHost.toggle("connectivity", root)
}
