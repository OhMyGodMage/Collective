import QtQuick
import Quickshell
import Quickshell.Wayland

// Non-interactive curtain retained while the keyboard-owning overview surface
// is unmapped and Hyprland restores focus to the selected workspace.
PanelWindow {
    id: root

    property var screenTarget
    property string screenName: ""
    property var controller: null

    screen: root.screenTarget
    anchors { top: true; left: true; right: true; bottom: true }
    visible: !!root.controller && root.controller.handoffCurtainVisible
        && root.controller.targetScreenName === root.screenName
    exclusiveZone: 0
    aboveWindows: true
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        x: 0
        y: 0
        width: root.visible ? root.width : 0
        height: root.visible ? root.height : 0
    }

    Rectangle {
        anchors.fill: parent
        color: "#ff090910"
    }
}
