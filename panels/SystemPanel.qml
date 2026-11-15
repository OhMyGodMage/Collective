import QtQuick
import "../components"

DrawerPage {
    id: root
    scrollEnabled: true
    scrollFadeEnabled: true
    scrollIndicatorEnabled: true
    property var stats
    readonly property bool gpuAvailable: !!stats && (stats.vramTotalBytes > 0 || stats.gpuTemp !== "--")
    readonly property string refreshText: root.theme && root.theme.settings
        ? (root.theme.settings.systemPollMs / 1000).toFixed(1) + " s refresh" : "Live telemetry"

    function temperature(value) {
        return value && value !== "--" ? value + "°C" : "Temperature unavailable"
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: theme.drawer.icons.cpu
        title: "System"
        subtitle: "Live machine state"
        onCloseClicked: root.closeRequested()
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        label: "Core telemetry"
        summary: "Select a card for detail"

        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            Row {
                width: parent.width
                spacing: root.theme.drawer.smallGap
                StatCard {
                    objectName: "systemCpuCard"
                    width: (parent.width - parent.spacing) / 2
                    height: implicitHeight
                    theme: root.theme
                    iconText: theme.drawer.icons.cpu
                    title: "CPU"
                    numericMode: !!root.stats
                    numericValue: root.stats ? root.stats.cpuUsage : 0
                    numericSuffix: "%"
                    valueText: "—"
                    detail: root.temperature(root.stats ? root.stats.cpuTemp : "")
                    progress: root.stats ? root.stats.cpuUsage / 100 : -1
                    expandedDetail: root.stats
                        ? "Temperature  " + root.temperature(root.stats.cpuTemp) + "\n" + root.refreshText
                        : ""
                }
                StatCard {
                    objectName: "systemRamCard"
                    width: (parent.width - parent.spacing) / 2
                    height: implicitHeight
                    theme: root.theme
                    iconText: theme.drawer.icons.ram
                    title: "RAM"
                    numericMode: !!root.stats && root.stats.ramTotalBytes > 0
                    numericValue: root.stats ? root.stats.ramPercent : 0
                    numericSuffix: "%"
                    valueText: "—"
                    detail: root.stats && root.stats.ramTotalBytes > 0 ? root.stats.ramUsage : "Waiting for data"
                    progress: root.stats && root.stats.ramTotalBytes > 0 ? root.stats.ramPercent / 100 : -1
                    expandedDetail: root.stats && root.stats.ramTotalBytes > 0
                        ? "Usage  " + root.stats.ramUsage + "\n" + root.refreshText
                        : ""
                }
            }

            Row {
                width: parent.width
                spacing: root.theme.drawer.smallGap
                StatCard {
                    objectName: "systemGpuCard"
                    width: (parent.width - parent.spacing) / 2
                    height: implicitHeight
                    theme: root.theme
                    iconText: theme.drawer.icons.gpu
                    title: "GPU"
                    numericMode: root.gpuAvailable
                    numericValue: root.stats ? root.stats.gpuUsage : 0
                    numericSuffix: "%"
                    valueText: "—"
                    detail: root.gpuAvailable ? root.temperature(root.stats.gpuTemp) : "Telemetry unavailable"
                    progress: root.gpuAvailable ? root.stats.gpuUsage / 100 : -1
                    expandedDetail: root.gpuAvailable
                        ? "Temperature  " + root.temperature(root.stats.gpuTemp) + "\n" + root.refreshText
                        : ""
                }
                StatCard {
                    objectName: "systemVramCard"
                    width: (parent.width - parent.spacing) / 2
                    height: implicitHeight
                    theme: root.theme
                    iconText: theme.drawer.icons.ram
                    title: "VRAM"
                    numericMode: !!root.stats && root.stats.vramTotalBytes > 0
                    numericValue: root.stats ? root.stats.vramPercent : 0
                    numericSuffix: "%"
                    valueText: "—"
                    detail: root.stats ? root.stats.vramUsage : "Unavailable"
                    progress: root.stats && root.stats.vramTotalBytes > 0 ? root.stats.vramPercent / 100 : -1
                    expandedDetail: root.stats && root.stats.vramTotalBytes > 0
                        ? "Usage  " + root.stats.vramUsage + "\n" + root.refreshText
                        : ""
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 1
        width: parent.width
        theme: root.theme
        label: "Context"
        dividerVisible: true

        Flow {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.balanced
                text: root.theme.drawer.profileLabel(root.stats ? root.stats.powerProfile : "")
                active: !!root.stats && root.stats.powerProfile === "performance"
            }
            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.storage
                text: root.stats && root.stats.storageTotalBytes > 0
                    ? "Root  " + root.stats.storageUsed + " / " + root.stats.storageTotal
                    : "Root waiting"
            }
            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.clock
                text: root.refreshText
            }
        }
    }
}
