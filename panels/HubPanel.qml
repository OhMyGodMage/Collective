import QtQuick
import Quickshell
import Quickshell.Io
import "../components"
import "../services/AttentionBus.js" as AttentionBus

DrawerPage {
    id: root
    scrollEnabled: true
    scrollFadeEnabled: true
    scrollIndicatorEnabled: true
    property var stats
    readonly property var sceneController: root.theme ? root.theme.sceneController : null
    readonly property bool dndEnabled: sceneController ? sceneController.dndEnabled : false
    readonly property bool dndKnown: sceneController ? sceneController.dndKnown : false
    readonly property string sceneMode: root.theme && root.theme.settings
        ? root.theme.settings.sceneMode : "normal"
    readonly property int activityRevision: root.theme ? root.theme.activitySerial : 0
    readonly property var recentActivity: {
        const revision = root.activityRevision
        const history = AttentionBus.history()
        return history.filter(event => event && event.source !== "audio"
            && event.source !== "microphone").slice(0, 5)
    }

    signal profileRequested()
    signal mediaRequested()
    signal panelRequested(string kind)

    function invoke(command, closeAfter) {
        if (closeAfter === undefined || closeAfter)
            root.closeRequested()
        Quickshell.execDetached(command)
    }

    function refreshDnd() {
        if (root.sceneController)
            root.sceneController.refreshDnd()
    }

    function toggleDnd() {
        if (root.sceneController)
            root.sceneController.toggleDnd()
    }

    function sceneLabel(mode) {
        return root.sceneController ? root.sceneController.sceneLabel(mode)
            : mode === "focus" ? "Focus"
            : mode === "gaming" ? "Gaming"
            : mode === "media" ? "Media" : "Normal"
    }

    function sceneIcon(mode) {
        return root.sceneController ? root.sceneController.sceneIcon(mode)
            : mode === "focus" ? root.theme.drawer.icons.focus
            : mode === "gaming" ? root.theme.drawer.icons.gaming
            : mode === "media" ? root.theme.drawer.icons.media : root.theme.drawer.icons.normal
    }

    function setScene(mode) {
        if (root.sceneController)
            root.sceneController.setScene(mode)
    }

    function activityIcon(event) {
        if (!event) return root.theme.drawer.icons.activity
        if (event.source === "network") return root.theme.drawer.icons.network
        if (event.source === "bluetooth") return root.theme.drawer.icons.bluetooth
        if (event.source === "scene") return root.sceneIcon(root.sceneMode)
        if (event.source === "assistant") return "󰚩"
        if (event.category === "policy" || event.source === "lab") return root.theme.drawer.icons.settings
        return event.icon || root.theme.drawer.icons.activity
    }

    function activityDestination(event) {
        if (!event) return ""
        if (event.source === "network" || event.source === "bluetooth") return "connectivity"
        if (event.source === "audio" || event.source === "microphone") return "audio"
        if (event.source === "media") return "media"
        if (event.source === "scene" || event.source === "lab" || event.category === "policy") return "lab"
        return ""
    }

    function openActivity(event) {
        const kind = root.activityDestination(event)
        if (kind.length > 0)
            root.panelRequested(kind)
    }

    onVisibleChanged: if (visible) refreshDnd()

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: theme.drawer.icons.hub
        title: "Collective"
        subtitle: "Session, shell & quick controls"
        onCloseClicked: root.closeRequested()
    }

    ActionTile {
        width: parent.width
        height: 48
        theme: root.theme
        text: "Enter Collective Stage"
        iconText: root.theme.drawer.icons.workspace
        horizontal: true
        enabled: !!root.theme.stageController && (!root.theme.settings || root.theme.settings.stageEnabled)
        onClicked: root.theme.openStage("home")
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        label: "At a glance"
        summary: "Current shell state"

        Flow {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            StatusPill {
                theme: root.theme
                iconText: root.theme.quickSettings ? root.theme.quickSettings.networkIcon : theme.drawer.icons.network
                text: root.theme.quickSettings ? root.theme.quickSettings.connectionType : "Network unavailable"
            }
            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.balanced
                text: root.theme.drawer.profileLabel(root.stats ? root.stats.powerProfile : "")
                active: !!root.stats && root.stats.powerProfile === "performance"
            }
            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.dnd
                text: root.dndKnown ? (root.dndEnabled ? "DND on" : "DND off") : "DND unknown"
                active: root.dndKnown && root.dndEnabled
            }
            StatusPill {
                theme: root.theme
                iconText: root.theme.drawer.icons.animations
                text: root.theme.settings && root.theme.settings.animationsEnabled ? "Motion on" : "Motion off"
                active: !!root.theme.settings && root.theme.settings.animationsEnabled
            }
            StatusPill {
                theme: root.theme
                iconText: root.sceneIcon(root.sceneMode)
                text: root.sceneLabel(root.sceneMode) + " scene"
                active: root.sceneMode !== "normal"
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 1
        width: parent.width
        theme: root.theme
        label: "Quick controls"
        summary: "Immediate actions"

        Grid {
            width: parent.width
            columns: 2
            spacing: root.theme.drawer.smallGap

            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                theme: root.theme
                text: "Power profile"
                iconText: theme.drawer.icons.balanced
                checked: !!root.stats && root.stats.powerProfile === "performance"
                onClicked: root.profileRequested()
            }
            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                theme: root.theme
                text: "Notifications"
                iconText: theme.drawer.icons.bell
                onClicked: root.invoke(["swaync-client", "-t", "-sw"], true)
            }
            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                theme: root.theme
                text: root.dndKnown ? (root.dndEnabled ? "DND on" : "DND off") : "DND"
                iconText: theme.drawer.icons.dnd
                checked: root.dndKnown && root.dndEnabled
                onClicked: root.toggleDnd()
            }
            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                objectName: "hub-search"
                theme: root.theme
                text: "Walker launcher"
                iconText: theme.drawer.icons.search
                onClicked: root.invoke(["walker"], true)
            }
            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                theme: root.theme
                text: "Media"
                iconText: theme.drawer.icons.media
                onClicked: root.mediaRequested()
            }
            ActionTile {
                width: (parent.width - root.theme.drawer.smallGap) / 2
                theme: root.theme
                text: "Connectivity"
                iconText: root.theme.quickSettings ? root.theme.quickSettings.networkIcon : theme.drawer.icons.network
                onClicked: root.theme.openConnectivity()
            }
        }
    }

    Row {
        width: parent.width
        spacing: root.theme.drawer.smallGap
        ActionTile {
            width: (parent.width - root.theme.drawer.smallGap) / 2
            theme: root.theme; horizontal: true
            text: root.theme.quickSettings && root.theme.quickSettings.wifiBusy ? "Wi-Fi…" : "Wi-Fi"
            iconText: theme.drawer.icons.wifi
            checked: !!root.theme.quickSettings && root.theme.quickSettings.wifiEnabled
            enabled: !!root.theme.quickSettings && root.theme.quickSettings.wifiAvailable && !root.theme.quickSettings.wifiBlocked && !root.theme.quickSettings.wifiBusy
            onClicked: root.theme.quickSettings.toggleWifi(root.theme)
        }
        ActionTile {
            width: (parent.width - root.theme.drawer.smallGap) / 2
            theme: root.theme; horizontal: true
            text: root.theme.quickSettings && root.theme.quickSettings.bluetoothBusy ? "Bluetooth…" : "Bluetooth"
            iconText: theme.drawer.icons.bluetooth
            checked: !!root.theme.quickSettings && root.theme.quickSettings.bluetoothPowered
            enabled: !!root.theme.quickSettings && root.theme.quickSettings.bluetoothAvailable && !!root.theme.quickSettings.bluetooth && !root.theme.quickSettings.bluetooth.blocked && !root.theme.quickSettings.bluetoothBusy
            onClicked: root.theme.quickSettings.toggleBluetooth(root.theme)
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 2
        width: parent.width
        theme: root.theme
        label: "Session"
        summary: "System actions"
        dividerVisible: true

        Grid {
            width: parent.width
            columns: 3
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: [
                    {label: "Lock", icon: root.theme.drawer.icons.lock, command: ["loginctl", "lock-session"]},
                    {label: "Suspend", icon: root.theme.drawer.icons.suspend, command: ["systemctl", "suspend"]},
                    {label: "Logout", icon: root.theme.drawer.icons.logout, command: [Quickshell.env("HOME") + "/.local/bin/collective-logout"]},
                    {label: "Reboot", icon: root.theme.drawer.icons.reboot, command: ["systemctl", "reboot"], danger: true},
                    {label: "Shutdown", icon: root.theme.drawer.icons.shutdown, command: ["systemctl", "poweroff"], danger: true}
                ]
                delegate: ActionTile {
                    required property var modelData
                    objectName: "hub-" + modelData.label.toLowerCase()
                    width: (parent.width - 2 * root.theme.drawer.smallGap) / 3
                    theme: root.theme
                    text: modelData.label
                    iconText: modelData.icon
                    destructive: !!modelData.danger
                    onClicked: root.invoke(modelData.command, true)
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 3
        width: parent.width
        theme: root.theme
        label: "Scenes"
        summary: "Coordinated shell presentation"
        dividerVisible: true

        Grid {
            width: parent.width
            columns: 2
            spacing: root.theme.drawer.smallGap

            Repeater {
                model: [
                    {mode: "normal", label: "Normal", icon: root.theme.drawer.icons.normal},
                    {mode: "focus", label: "Focus", icon: root.theme.drawer.icons.focus},
                    {mode: "gaming", label: "Gaming", icon: root.theme.drawer.icons.gaming},
                    {mode: "media", label: "Media", icon: root.theme.drawer.icons.media}
                ]
                delegate: ActionTile {
                    required property var modelData
                    width: (parent.width - root.theme.drawer.smallGap) / 2
                    height: 48
                    theme: root.theme
                    horizontal: true
                    iconText: modelData.icon
                    text: modelData.label
                    checked: root.sceneMode === modelData.mode
                    showCheck: true
                    onClicked: root.setScene(modelData.mode)
                }
            }
        }
        Text {
            width: parent.width
            text: root.sceneController
                ? root.sceneController.sceneExplanation(root.sceneMode)
                : "Scene defaults coordinate shell presentation and attention."
            wrapMode: Text.WordWrap
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 10
        }

        ActionTile {
            objectName: "hub-lab"
            width: parent.width
            height: 38
            theme: root.theme
            horizontal: true
            iconText: theme.drawer.icons.settings
            text: "Collective Lab · scene policies"
            onClicked: root.theme.openLab()
        }
    }


    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 4
        width: parent.width
        theme: root.theme
        visible: root.recentActivity.length > 0
        label: "Recent shell activity"
        summary: "Session only · newest first"
        dividerVisible: true

        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            Repeater {
                model: root.recentActivity
                delegate: ActivityRow {
                    required property var modelData
                    width: parent.width
                    theme: root.theme
                    iconText: root.activityIcon(modelData)
                    titleText: String(modelData.title || "Collective")
                    detailText: String(modelData.detail || root.sceneLabel(root.sceneMode))
                    accent: modelData.severity === "actionable" || modelData.severity === "urgent"
                    interactive: root.activityDestination(modelData).length > 0
                    onClicked: root.openActivity(modelData)
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 5
        width: parent.width
        theme: root.theme
        label: "Interface"
        summary: "Persistent shell preferences"
        dividerVisible: true

        ActionTile {
            width: parent.width
            height: 38
            theme: root.theme
            horizontal: true
            iconText: theme.drawer.icons.animations
            text: "Animations"
            checked: !!root.theme.settings && root.theme.settings.animationsEnabled
            showCheck: true
            onClicked: {
                if (root.theme.settings)
                    root.theme.settings.writeGlobalSetting("animations", "enabled", !root.theme.settings.animationsEnabled)
            }
        }
        ActionTile {
            width: parent.width
            height: 38
            theme: root.theme
            horizontal: true
            iconText: theme.drawer.icons.blobs
            text: "Organic blob motion"
            checked: !!root.theme.settings && root.theme.settings.blobEffectsEnabled
            showCheck: true
            onClicked: {
                if (root.theme.settings)
                    root.theme.settings.writeGlobalSetting("blobs", "enabled", !root.theme.settings.blobEffectsEnabled)
            }
        }
        ActionTile {
            width: parent.width
            height: 38
            theme: root.theme
            horizontal: true
            iconText: theme.drawer.icons.frame
            text: "Launcher handle"
            checked: !!root.theme.settings && root.theme.settings.launcherHandleEnabled
            showCheck: true
            onClicked: {
                if (root.theme.settings)
                    root.theme.settings.writeGlobalSetting("frame", "launcherHandle", !root.theme.settings.launcherHandleEnabled)
            }
        }
    }

    Text {
        width: parent.width
        visible: !!root.theme.settings && root.theme.settings.settingsWriteError.length > 0
        text: root.theme.settings ? root.theme.settings.settingsWriteError : ""
        color: root.theme.drawer.danger
        wrapMode: Text.WordWrap
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 10
    }
}
