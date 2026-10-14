import QtQuick

Item {
    id: root
    objectName: "workspaceEnhancer"
    property var host: null
    property int currentIndex: -1
    property int direction: 0
    property real trail: 0
    property real urgentPulse: 0
    property string urgentIds: ""
    property bool initialized: false
    readonly property bool quiet: !host || !host.barTheme || host.barTheme.quietMotion || host.barTheme.focusMode
    function updateFromHost() {
        if (!host) return
        const list = host.workspaces || []
        const focused = list.find(workspace => workspace.is_focused) || list.find(workspace => workspace.is_active)
        const nextIndex = focused ? host.workspaceIndex(focused) : -1
        const nextUrgent = list.filter(workspace => workspace.is_urgent).map(workspace => String(workspace.id)).sort().join(",")
        if (initialized && nextIndex > 0 && currentIndex > 0 && nextIndex !== currentIndex) {
            direction = nextIndex > currentIndex ? 1 : -1
            if (!quiet) { trail = 1; trailDecay.restart() }
        }
        if (initialized && nextUrgent && nextUrgent !== urgentIds && !quiet) {
            urgentPulse = 1
            urgentDecay.restart()
        }
        currentIndex = nextIndex
        urgentIds = nextUrgent
        initialized = true
    }
    Component.onCompleted: updateFromHost()
    Connections {
        target: root.host
        function onWorkspacesChanged() { root.updateFromHost() }
    }
    onQuietChanged: { if (quiet) { trailDecay.stop(); urgentDecay.stop(); trail = 0; urgentPulse = 0 } }
    NumberAnimation { id: trailDecay; target: root; property: "trail"; to: 0; duration: 540; easing.type: Easing.OutCubic }
    NumberAnimation { id: urgentDecay; target: root; property: "urgentPulse"; to: 0; duration: 800; easing.type: Easing.OutCubic }
    Rectangle {
        visible: root.trail > 0
        width: Math.min(24, parent.width * 0.3); height: 1; radius: 1
        anchors.bottom: parent.bottom
        x: root.direction < 0 ? (parent.width - width) * root.trail : (parent.width - width) * (1 - root.trail)
        color: root.host && root.host.barTheme ? root.host.barTheme.goldLight : "white"
        opacity: 0.6 * root.trail
    }
    Rectangle {
        visible: root.urgentPulse > 0
        anchors.fill: parent; radius: height / 2; color: "transparent"
        border.width: 1; border.color: root.host && root.host.barTheme ? root.host.barTheme.urgent : "red"
        opacity: 0.6 * root.urgentPulse
    }
}
