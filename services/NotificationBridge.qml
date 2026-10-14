import QtQuick
import Quickshell.Io

// Event-driven bridge to the existing SwayNC daemon. Collective deliberately
// does not become a second org.freedesktop.Notifications server: SwayNC remains
// the notification authority while `--subscribe-waybar` exposes queue/DND state
// whenever it changes. No polling or persistent history is introduced here.
QtObject {
    id: root

    property var controller: null
    property var settings: null

    property bool available: false
    property int count: 0
    property string state: "unknown"
    property string tooltip: ""
    property bool dnd: false
    property bool inhibited: false
    property int serial: 0
    property double lastUpdate: 0

    readonly property string summary: !root.available
        ? "SwayNC unavailable"
        : String(root.count) + " queued · " + root.state
            + (root.dnd ? " · DND" : "")
            + (root.inhibited ? " · inhibited" : "")

    function parseCount(value) {
        const parsed = Number(String(value === undefined || value === null ? "0" : value).replace(/[^0-9.-]/g, ""))
        return Number.isFinite(parsed) ? Math.max(0, Math.floor(parsed)) : 0
    }

    function applyLine(data) {
        const text = String(data || "").trim()
        if (!text)
            return
        let payload
        try {
            payload = JSON.parse(text)
        } catch (error) {
            console.warn("collective-notifications: ignored malformed swaync state:", error)
            return
        }

        const previousCount = root.count
        const previousState = root.state
        const previousDnd = root.dnd
        const previousInhibited = root.inhibited
        const alt = String(payload.alt || "none").toLowerCase()
        const nextCount = root.parseCount(payload.text)
        const nextDnd = alt.indexOf("dnd") >= 0
        const nextInhibited = alt.indexOf("inhibited") >= 0

        root.available = true
        root.count = nextCount
        root.state = alt || "none"
        root.tooltip = String(payload.tooltip || "")
        root.dnd = nextDnd
        root.inhibited = nextInhibited
        root.lastUpdate = Date.now()
        root.serial += 1

        if (!root.controller)
            return

        if (nextCount > previousCount) {
            root.controller.recordEvent("notification", "Notification received",
                root.summary, "notification-arrival", 180)
        } else if (nextCount < previousCount) {
            root.controller.recordEvent("notification", "Notification queue changed",
                root.summary, "notification-queue", 220)
        }
        if (nextDnd !== previousDnd || nextInhibited !== previousInhibited || alt !== previousState) {
            root.controller.recordEvent("notification", "Attention state changed",
                root.summary, "notification-state", 220)
        }
    }

    // QtObject has no default child property, so owned helper objects must be
    // declared as object-valued properties rather than bare children.
    property Process swayncSubscription: Process {
        running: true
        command: ["swaync-client", "-swb"]
        stdout: SplitParser {
            onRead: data => root.applyLine(data)
        }
        onRunningChanged: {
            if (!running) {
                root.available = false
                restartSubscription.restart()
            }
        }
    }

    // Recovery timer runs only if the event subscription process exits. It is
    // not a notification/state polling loop.
    property Timer restartSubscription: Timer {
        interval: 2500
        repeat: false
        onTriggered: {
            if (!swayncSubscription.running)
                swayncSubscription.running = true
        }
    }
}
