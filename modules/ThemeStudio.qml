import "../components"

Capsule {
    id: root

    property var barTheme
    property var popoutHost

    theme: barTheme
    horizontalPadding: 5
    minimumWidth: 24
    drawerHost: root.popoutHost
    drawerKind: "theme"
    text: "󰁨"
    active: root.popoutHost && root.popoutHost.activeKind === "theme"
    motionActive: active
    activeBackground: root.barTheme.moduleBgHover
    activeBorder: root.barTheme.goldLight
    activeText: root.barTheme.text

    onClicked: {
        if (root.popoutHost)
            root.popoutHost.toggle("theme", root)
    }
}
