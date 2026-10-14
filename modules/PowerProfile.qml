import QtQuick
import Quickshell.Io
import "../components"

Capsule {
    id: root

    property var barTheme
    property var stats
    property var popoutHost
    property string pendingProfile: ""
    property string errorText: ""
    property bool contextVisible: false
    property bool profileObserved: false

    function profileLabel(profile) {
        return profile === "performance" ? "Performance"
            : profile === "power-saver" ? "Power saver" : "Balanced"
    }

    function moduleCenterX() {
        const point = root.mapToItem(root.barTheme, root.width / 2, root.height / 2)
        return point.x
    }
    readonly property bool changing: switcher.running || refreshDelay.running

    function profileIcon(profile) {
        if (profile === "performance")
            return "󰖙"
        if (profile === "power-saver")
            return "󰖚"
        return "󰖛"
    }

    function nextProfile(profile) {
        if (profile === "power-saver")
            return "balanced"
        if (profile === "balanced")
            return "performance"
        return "power-saver"
    }

    function previousProfile(profile) {
        if (profile === "performance")
            return "balanced"
        if (profile === "balanced")
            return "power-saver"
        return "performance"
    }

    function setProfile(profile) {
        if (root.changing || ["power-saver", "balanced", "performance"].indexOf(profile) < 0)
            return

        root.errorText = ""
        root.pendingProfile = profile
        switcher.exec([
            "busctl",
            "--system",
            "set-property",
            "org.freedesktop.UPower.PowerProfiles",
            "/org/freedesktop/UPower/PowerProfiles",
            "org.freedesktop.UPower.PowerProfiles",
            "ActiveProfile",
            "s",
            profile
        ])
    }

    theme: barTheme
    horizontalPadding: 5
    minimumWidth: 24
    drawerHost: root.popoutHost
    drawerKind: "profile"
    maximumWidth: 154
    text: profileIcon(stats.powerProfile) + (root.contextVisible
        ? "  " + (stats.powerProfile === "power-saver" ? "Power saver"
            : stats.powerProfile === "performance" ? "Performance" : "Balanced")
        : "")
    tooltipText: "Power profile: " + stats.powerProfile + "\nClick to choose · scroll to cycle"

    // Gold distinguishes the selected power profile from the white module glyphs.
    active: true
    activeBackground: barTheme.moduleBg
    activeBorder: barTheme.borderStrong
    activeText: barTheme.goldLight

    onClicked: {
        if (root.popoutHost)
            root.popoutHost.toggle("profile", root)
    }
    onWheelUp: setProfile(nextProfile(stats.powerProfile))
    onWheelDown: setProfile(previousProfile(stats.powerProfile))

    Process {
        id: switcher
        objectName: "profileSwitcher"

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                root.errorText = "Could not apply profile. Check the power profiles service."
                if (root.barTheme) root.barTheme.showOsd("error", root.barTheme.drawer.icons.warning,
                    "Power profile change failed", -1, root.mapToItem(root.barTheme, root.width / 2, 0).x)
                console.warn("Failed to set power profile:", root.pendingProfile,
                             "exit code:", exitCode)
            }

            refreshDelay.restart()
        }
    }

    Timer {
        id: refreshDelay
        interval: 250
        repeat: false
        onTriggered: root.stats.runProfileProbe()
    }
    Timer {
        id: profileContextTimer
        interval: 1900
        repeat: false
        onTriggered: root.contextVisible = false
    }

    Connections {
        target: root.stats
        ignoreUnknownSignals: true
        function onPowerProfileChanged() {
            root.contextVisible = true
            profileContextTimer.restart()
            if (root.profileObserved || root.pendingProfile.length > 0)
                root.barTheme.showOsd("profile", root.profileIcon(root.stats.powerProfile),
                                      root.profileLabel(root.stats.powerProfile), -1, root.moduleCenterX())
            root.profileObserved = true
            root.pendingProfile = ""
        }
    }

}
