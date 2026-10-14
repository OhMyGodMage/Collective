import QtQuick

Item {
    id: root
    property var host
    readonly property var bar: host ? host.theme : null
    property real pulse: 0
    readonly property bool quietMotion: !bar || bar.quietMotion
    readonly property var event: bar ? bar.attentionEvent : ({})
    readonly property color tint: !bar ? "white" : event.severity === "urgent" ? bar.urgent
        : event.severity === "actionable" ? bar.goldLight : bar.textMuted
    visible: pulse > 0
    Connections {
        target: root.bar
        function onAttentionSerialChanged() { decay.stop(); root.pulse = 1; hold.restart() }
    }
    Timer { id: hold; interval: root.quietMotion ? 900 : 180; repeat: false; onTriggered: { if (root.quietMotion) root.pulse = 0; else decay.restart() } }
    NumberAnimation { id: decay; target: root; property: "pulse"; to: 0; duration: 800; easing.type: Easing.OutCubic }
    // Short marks inside the enclosure; no full-height flash or idle glow.
    Rectangle {
        x: 2; y: (root.host ? root.host.barHeight : 34) + 36
        width: 2; height: root.event.source === "assistant" ? 44 : 28; radius: 1
        color: root.tint; opacity: root.pulse * 0.8
    }
    Rectangle {
        visible: root.event.source === "assistant"
        x: 2; y: (root.host ? root.host.barHeight : 34) + 84
        width: 2; height: 6; radius: 1; color: root.tint; opacity: root.pulse * 0.65
    }
}
