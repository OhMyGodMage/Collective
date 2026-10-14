import QtQuick

// Reusable, non-interactive long-press progress layer.
// The semantic hold threshold is fixed even when visual motion is reduced.
Item {
    id: root

    property var theme
    property int holdDuration: 420
    property real progress: 0
    property bool armed: false
    property bool consumed: false
    property bool quiet: !!(theme && theme.quietMotion)
    property real visualRadius: Math.min(height / 2, theme && theme.radius !== undefined ? theme.radius + 3 : 10)

    signal triggered()

    function begin() {
        retract.stop()
        fill.stop()
        resetTimer.stop()
        root.consumed = false
        root.armed = true
        root.progress = root.quiet ? 0.28 : 0
        holdTimer.restart()
        if (!root.quiet)
            fill.restart()
    }

    function release() {
        root.armed = false
        holdTimer.stop()
        fill.stop()
        if (root.progress > 0)
            retract.restart()
        // AbstractButton/MouseArea clicked is emitted after release. Keep the
        // consumed bit alive through that emission, then clear it next turn.
        resetTimer.restart()
    }

    function cancel() {
        root.armed = false
        holdTimer.stop()
        fill.stop()
        root.consumed = false
        retract.restart()
    }

    Timer {
        id: holdTimer
        interval: root.holdDuration
        repeat: false
        onTriggered: {
            if (!root.armed)
                return
            root.armed = false
            root.consumed = true
            root.progress = 1
            root.triggered()
        }
    }

    Timer {
        id: resetTimer
        interval: 0
        repeat: false
        onTriggered: root.consumed = false
    }

    NumberAnimation {
        id: fill
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.holdDuration
        easing.type: Easing.Linear
    }

    NumberAnimation {
        id: retract
        target: root
        property: "progress"
        to: 0
        duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
        easing.type: Easing.OutCubic
    }

    // Hold charge is communicated as a progressive semantic-gold aura around
    // the module rather than a tiny progress rail. These are simple rectangles
    // (no blur/shader), and exist only while a hold is in progress.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: Math.max(0, root.visualRadius + 3)
        color: "transparent"
        border.width: 2
        border.color: root.theme ? root.theme.goldLight : "white"
        opacity: root.quiet
            ? (root.progress > 0 ? 0.20 : 0)
            : 0.04 + 0.28 * root.progress
        visible: root.progress > 0
    }

    Rectangle {
        anchors.fill: parent
        radius: root.visualRadius
        color: root.theme ? root.theme.goldLight : "white"
        opacity: root.progress > 0
            ? (root.quiet ? 0.055 : 0.025 + 0.105 * root.progress)
            : 0
        border.width: root.progress > 0 ? 1 : 0
        border.color: root.theme ? root.theme.goldLight : "white"
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        radius: Math.max(0, root.visualRadius + 1)
        color: "transparent"
        border.width: 1
        border.color: root.theme ? root.theme.goldLight : "white"
        opacity: root.progress > 0
            ? (root.quiet ? 0.36 : 0.12 + 0.76 * root.progress)
            : 0
    }
}
