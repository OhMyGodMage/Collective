import Quickshell
import "../components"

Capsule {
    id: root

    property var barTheme
    property var popoutHost

    theme: barTheme
    horizontalPadding: 5
    minimumWidth: 24
    text: ""

    onClicked: {
        if (root.popoutHost)
            root.popoutHost.closeHost()
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/collective-terminal"])
    }
}
