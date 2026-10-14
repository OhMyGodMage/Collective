import QtQuick

// Collective discovery glyph: an orbital aperture rather than a generic
// magnifying glass. It only animates when interaction state changes; there is
// no idle timer or continuous repaint loop.
Item {
    id: root

    property var theme
    property bool active: false
    property bool hovered: false
    property color baseColor: theme ? theme.text : "white"
    property color accent: theme && theme.goldLight !== undefined ? theme.goldLight : baseColor
    property real energy: active ? 1 : hovered ? 0.62 : 0.18

    implicitWidth: 18
    implicitHeight: 18

    Behavior on energy {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
            easing.type: Easing.OutCubic
        }
    }

    Canvas {
        id: aperture
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const cx = width / 2
            const cy = height / 2
            const scale = Math.min(width, height) / 18
            const outer = 6.1 * scale
            const inner = 3.65 * scale
            const offset = root.energy * 0.22

            ctx.lineCap = "round"
            ctx.strokeStyle = root.energy > 0.55 ? root.accent : root.baseColor
            ctx.fillStyle = root.accent

            // Three broken orbital blades form the aperture. Their angular
            // offset expands slightly on hover/focus so the glyph feels alive
            // without running an idle animation.
            ctx.lineWidth = 1.35 * scale
            for (let i = 0; i < 3; ++i) {
                const start = i * Math.PI * 2 / 3 - 0.52 - offset
                ctx.beginPath()
                ctx.arc(cx, cy, outer, start, start + 0.82 + offset * 0.6)
                ctx.stroke()
            }

            ctx.globalAlpha = 0.58 + root.energy * 0.32
            ctx.lineWidth = 0.9 * scale
            for (let i = 0; i < 3; ++i) {
                const start = i * Math.PI * 2 / 3 + 0.52 + offset
                ctx.beginPath()
                ctx.arc(cx, cy, inner, start, start + 0.58)
                ctx.stroke()
            }

            // Cardinal instrument marks give the icon an astrolabe/reticle read.
            ctx.globalAlpha = 0.42 + root.energy * 0.42
            ctx.lineWidth = 0.9 * scale
            for (let i = 0; i < 4; ++i) {
                const angle = i * Math.PI / 2
                const r1 = 7.15 * scale
                const r2 = (7.85 + root.energy * 0.35) * scale
                ctx.beginPath()
                ctx.moveTo(cx + Math.cos(angle) * r1, cy + Math.sin(angle) * r1)
                ctx.lineTo(cx + Math.cos(angle) * r2, cy + Math.sin(angle) * r2)
                ctx.stroke()
            }

            // Bright central collector point: the visual "Collective" focus.
            ctx.globalAlpha = 0.72 + root.energy * 0.28
            ctx.beginPath()
            ctx.arc(cx, cy, (0.85 + 0.35 * root.energy) * scale, 0, Math.PI * 2)
            ctx.fill()
            ctx.globalAlpha = 1
        }

        Connections {
            target: root
            function onEnergyChanged() { aperture.requestPaint() }
            function onBaseColorChanged() { aperture.requestPaint() }
            function onAccentChanged() { aperture.requestPaint() }
            function onWidthChanged() { aperture.requestPaint() }
            function onHeightChanged() { aperture.requestPaint() }
        }

        Component.onCompleted: requestPaint()
    }
}
