import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var settings

    property real cpuUsage: 0
    property string cpuTemp: "--"
    property real gpuUsage: 0
    property string gpuTemp: "--"

    property double ramUsedBytes: 0
    property double ramTotalBytes: 0
    property real ramPercent: 0

    property double vramUsedBytes: 0
    property double vramTotalBytes: 0
    property real vramPercent: 0

    property double storageUsedBytes: 0
    property double storageTotalBytes: 0
    property double storageFreeBytes: 0
    property real storagePercent: 0

    property string powerProfile: "unknown"

    readonly property string ramUsage: formatBytes(ramUsedBytes) + " / " + formatBytes(ramTotalBytes)
    readonly property string vramUsage: vramTotalBytes > 0
        ? formatBytes(vramUsedBytes) + " / " + formatBytes(vramTotalBytes)
        : "Unavailable"
    readonly property string storageUsed: formatBytes(storageUsedBytes)
    readonly property string storageTotal: formatBytes(storageTotalBytes)
    readonly property string storageFree: formatBytes(storageFreeBytes)

    function formatBytes(bytes) {
        const value = Number(bytes)
        if (!isFinite(value) || value <= 0)
            return "0 B"

        const units = ["B", "KiB", "MiB", "GiB", "TiB"]
        let n = value
        let unit = 0
        while (n >= 1024 && unit < units.length - 1) {
            n /= 1024
            unit++
        }
        return (unit >= 3 ? n.toFixed(1) : n.toFixed(0)) + " " + units[unit]
    }

    function runSystemProbe() {
        if (!systemProbe.running)
            systemProbe.running = true
    }

    function runProfileProbe() {
        if (!profileProbe.running)
            profileProbe.running = true
    }

    Process {
        id: systemProbe
        command: [Quickshell.env("HOME") + "/.config/quickshell/collective/scripts/system-stats"]

        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split("|")
                if (parts.length < 14)
                    return

                root.cpuUsage = Number(parts[0]) || 0
                root.cpuTemp = parts[1] || "--"
                root.gpuUsage = Number(parts[2]) || 0
                root.gpuTemp = parts[3] || "--"

                root.ramUsedBytes = Number(parts[4]) || 0
                root.ramTotalBytes = Number(parts[5]) || 0
                root.ramPercent = Number(parts[6]) || 0

                root.vramUsedBytes = Number(parts[7]) || 0
                root.vramTotalBytes = Number(parts[8]) || 0
                root.vramPercent = Number(parts[9]) || 0

                root.storageUsedBytes = Number(parts[10]) || 0
                root.storageTotalBytes = Number(parts[11]) || 0
                root.storageFreeBytes = Number(parts[12]) || 0
                root.storagePercent = Number(parts[13]) || 0
            }
        }
    }

    Process {
        id: profileProbe
        command: [
            "busctl",
            "--system",
            "get-property",
            "org.freedesktop.UPower.PowerProfiles",
            "/org/freedesktop/UPower/PowerProfiles",
            "org.freedesktop.UPower.PowerProfiles",
            "ActiveProfile"
        ]

        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                const parts = line.split("\"")
                root.powerProfile = parts.length >= 2 && parts[1].length > 0 ? parts[1] : "unknown"
            }
        }
    }

    Timer {
        interval: root.settings ? root.settings.systemPollMs : 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.runSystemProbe()
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.runProfileProbe()
    }
}
