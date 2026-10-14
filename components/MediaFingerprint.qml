import QtQuick

// A deterministic, low-cost visual signature for the current track. The bar
// shape is derived from metadata, so it changes with the track without needing
// an FFT/audio capture loop. Progress simply colours the already-static bars.
Item {
    id: root
    property var theme
    property string seed: ""
    property real progress: 0
    property int barCount: 34
    property real barGap: 2

    readonly property real normalizedProgress: Math.max(0, Math.min(1, root.progress))
    readonly property real barWidth: Math.max(2,
        (width - Math.max(0, root.barCount - 1) * root.barGap) / Math.max(1, root.barCount))

    function factor(index) {
        const text = root.seed.length > 0 ? root.seed : "Collective"
        const a = text.charCodeAt(index % text.length)
        const b = text.charCodeAt((index * 7 + 3) % text.length)
        const c = text.charCodeAt((index * 13 + 5) % text.length)
        const mixed = (a * 17 + b * 11 + c * 5 + index * 29) % 101
        return 0.24 + (mixed / 100) * 0.76
    }

    Row {
        anchors.fill: parent
        spacing: root.barGap

        Repeater {
            model: root.barCount

            delegate: Item {
                required property int index
                width: root.barWidth
                height: root.height

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Math.max(3, parent.height * root.factor(index))
                    radius: Math.min(width, 2)
                    color: ((index + 0.5) / root.barCount) <= root.normalizedProgress
                        ? root.theme.drawer.accent
                        : root.theme.drawer.track
                    opacity: ((index + 0.5) / root.barCount) <= root.normalizedProgress ? 0.90 : 0.70

                    Behavior on height {
                        NumberAnimation {
                            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on color {
                        ColorAnimation { duration: root.theme ? root.theme.drawer.duration : 110 }
                    }
                }
            }
        }
    }
}
