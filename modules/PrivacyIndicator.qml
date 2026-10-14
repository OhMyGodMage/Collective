import QtQuick
import Quickshell.Services.Pipewire
import "../components"

Item {
    id: root

    property var barTheme
    property var popoutHost

    readonly property var captureLinks: Pipewire.linkGroups.values.filter(group =>
        group && group.target && group.target.isStream && group.target.isSink)
    readonly property var activeCaptureLinks: root.captureLinks.filter(group =>
        group && group.state === PwLinkState.Active)
    readonly property bool microphoneActive: root.activeCaptureLinks.length > 0
    readonly property int captureCount: {
        const seen = new Set()
        for (const group of root.activeCaptureLinks)
            if (group && group.target) seen.add(group.target.id)
        return seen.size
    }

    visible: microphoneActive
    implicitWidth: visible ? indicator.implicitWidth : 0
    implicitHeight: root.barTheme.moduleHeight

    PwObjectTracker { objects: root.captureLinks }

    Capsule {
        id: indicator
        anchors.centerIn: parent
        theme: root.barTheme
        drawerHost: root.popoutHost
        drawerKind: "audio"
        text: root.captureCount > 1 ? " " + root.captureCount : ""
        active: true
        activeBackground: root.barTheme.urgentSoft
        activeBorder: root.barTheme.urgent
        activeText: root.barTheme.text
        tooltipText: root.captureCount > 1
            ? root.captureCount + " applications are using the microphone · click for details"
            : "Microphone is in use · click for details"
        onClicked: if (root.popoutHost) root.popoutHost.toggle("audio", root)
    }
}
