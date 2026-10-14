import "../components"

Capsule {
    id: root

    property var barTheme
    property var stats
    property var popoutHost

    theme: barTheme
    horizontalPadding: 5
    minimumWidth: 24
    drawerHost: root.popoutHost
    drawerKind: "storage"
    text: ""
    active: root.popoutHost && root.popoutHost.activeKind === "storage"
    motionActive: active
    activeBackground: root.barTheme.moduleBgHover
    activeBorder: root.barTheme.borderStrong
    activeText: root.barTheme.text

    onClicked: {
        if (root.popoutHost)
            root.popoutHost.toggle("storage", root)
    }
}
