import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Item {
    id: root

    property var barTheme
    property var popoutHost
    property var compositor

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    readonly property int sinkPercent: sink && sink.audio ? Math.round(sink.audio.volume * 100) : 0
    readonly property int sourcePercent: source && source.audio ? Math.round(source.audio.volume * 100) : 0
    readonly property bool sinkMuted: sink && sink.audio ? sink.audio.muted : false
    readonly property bool sourceMuted: source && source.audio ? source.audio.muted : false
    property bool osdReady: false

    function moduleCenterX() {
        const point = root.mapToItem(root.barTheme, root.width / 2, root.height / 2)
        return point.x
    }

    function publishVolumeOsd() {
        if (!root.osdReady || !root.barTheme)
            return
        const label = root.sinkMuted ? "Output muted" : "Output " + root.sinkPercent + "%"
        root.barTheme.showOsd("audio", root.sinkMuted ? "" : "", label,
                              root.sinkMuted ? 0 : Math.min(1, root.sinkPercent / 100),
                              root.moduleCenterX())
    }

    function publishInputOsd() {
        if (!root.osdReady || !root.barTheme)
            return
        const label = root.sourceMuted ? "Input muted" : "Input " + root.sourcePercent + "%"
        root.barTheme.showOsd("microphone", root.sourceMuted ? "" : "", label,
                              root.sourceMuted ? 0 : Math.min(1, root.sourcePercent / 100),
                              root.moduleCenterX())
    }

    readonly property bool fullMixerOpen: root.compositor
        ? root.compositor.windows.some(win => win && win.app_id === "audio-dropdown")
        : false

    implicitWidth: label.implicitWidth + 16
    implicitHeight: root.barTheme.moduleHeight

    readonly property bool popoutActive: root.popoutHost && root.popoutHost.windowVisible
        && root.popoutHost.activeKind === "audio"
    readonly property bool peerReceded: root.popoutHost && root.popoutHost.windowVisible && !root.popoutActive
    readonly property real originMorph: root.popoutActive ? root.popoutHost.morph : 0
    scale: mouse.pressed ? 0.965
        : root.popoutActive ? 0.965 + 0.075 * root.originMorph
        : root.peerReceded ? 0.985
        : mouse.containsMouse ? 1.01 : 1
    opacity: root.peerReceded ? 0.72 : 1

    Behavior on scale {
        NumberAnimation { duration: root.barTheme.motion.fast; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: root.barTheme.motion.effects; easing.type: Easing.OutCubic }
    }

    function fullMixerWindow() {
        if (!root.compositor)
            return null
        return root.compositor.windows.find(win => win && win.app_id === "audio-dropdown") || null
    }

    function toggleFullMixer() {
        if (root.popoutHost)
            root.popoutHost.closeHost()

        const win = root.fullMixerWindow()
        if (win && root.compositor) {
            root.compositor.closeWindow(win.id)
        } else {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/collective-volume"])
        }
    }

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    Rectangle {
        anchors.fill: parent
        radius: root.barTheme.radius
        color: root.popoutActive
            ? root.barTheme.moduleBgHover
            : mouse.containsMouse
                ? root.barTheme.accentHover
                : "transparent"

        Behavior on color {
            ColorAnimation { duration: root.barTheme.motion.fast }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: (root.sinkMuted ? "0% " : root.sinkPercent + "% ")
            + "  |  "
            + (root.sourceMuted ? "0% " : root.sourcePercent + "% ")
        color: root.barTheme.text
        font.family: root.barTheme.fontFamily
        font.pixelSize: root.barTheme.fontSize
    }


    onSinkPercentChanged: root.publishVolumeOsd()
    onSinkMutedChanged: root.publishVolumeOsd()
    onSourcePercentChanged: root.publishInputOsd()
    onSourceMutedChanged: root.publishInputOsd()

    Timer {
        id: osdArmTimer
        interval: 1200
        repeat: false
        running: true
        onTriggered: root.osdReady = true
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: event => {
            if (event.button === Qt.MiddleButton && root.sink && root.sink.audio) {
                root.sink.audio.muted = !root.sink.audio.muted
                return
            }

            if (event.button === Qt.RightButton) {
                root.toggleFullMixer()
                return
            }

            if (root.fullMixerOpen) {
                root.toggleFullMixer()
                return
            }

            if (root.popoutHost)
                root.popoutHost.toggle("audio", root)
        }

        onWheel: wheel => {
            if (!root.sink || !root.sink.audio)
                return

            const change = wheel.angleDelta.y > 0 ? 0.05 : -0.05
            root.sink.audio.volume = Math.max(0, Math.min(1.5, root.sink.audio.volume + change))
        }
    }
}
