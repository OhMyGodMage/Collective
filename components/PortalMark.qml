import QtQuick

// Collective Search glyph: two opposing portal brackets around a small focus
// seed. Interaction only changes a bounded transition value; there is no idle
// timer or continuous repaint loop.
Item {
    id: root

    property var theme
    property bool active: false
    property bool hovered: false
    property color baseColor: theme ? theme.text : "white"
    property color accent: theme && theme.goldLight !== undefined ? theme.goldLight : baseColor
    property real energy: active ? 1 : hovered ? 0.64 : 0.20

    implicitWidth: 18
    implicitHeight: 18

    Behavior on energy {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
            easing.type: Easing.OutCubic
        }
    }

    Canvas {
        id: portal
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const cx = width / 2
            const cy = height / 2
            const s = Math.min(width, height) / 18
            const spread = (0.35 + 0.95 * root.energy) * s
            const radius = (5.15 + 0.25 * root.energy) * s

            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.strokeStyle = root.energy > 0.55 ? root.accent : root.baseColor
            ctx.fillStyle = root.accent

            // Opposing curved brackets read as a portal rather than a lens.
            ctx.lineWidth = 1.45 * s
            ctx.beginPath()
            ctx.arc(cx - spread, cy, radius, Math.PI * 0.62, Math.PI * 1.38)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(cx + spread, cy, radius, -Math.PI * 0.38, Math.PI * 0.38)
            ctx.stroke()

            // Small tangent ticks keep the mark crisp at the bottom-frame size.
            ctx.globalAlpha = 0.38 + 0.42 * root.energy
            ctx.lineWidth = 0.85 * s
            const tick = (1.1 + 0.35 * root.energy) * s
            ctx.beginPath()
            ctx.moveTo(cx - 5.8 * s, cy)
            ctx.lineTo(cx - (5.8 + tick) * s, cy)
            ctx.moveTo(cx + 5.8 * s, cy)
            ctx.lineTo(cx + (5.8 + tick) * s, cy)
            ctx.stroke()

            // Central seed brightens as Search gains focus, visually opening the
            // space between the two brackets without any perpetual motion.
            ctx.globalAlpha = 0.64 + 0.36 * root.energy
            ctx.beginPath()
            ctx.arc(cx, cy, (0.82 + 0.40 * root.energy) * s, 0, Math.PI * 2)
            ctx.fill()

            // Active Search gets a short vertical axis so the tiny mark remains
            // legible against bright wallpapers and at fractional scaling.
            if (root.energy > 0.52) {
                ctx.globalAlpha = (root.energy - 0.52) / 0.48 * 0.62
                ctx.lineWidth = 0.8 * s
                ctx.beginPath()
                ctx.moveTo(cx, cy - 3.15 * s)
                ctx.lineTo(cx, cy - 4.25 * s)
                ctx.moveTo(cx, cy + 3.15 * s)
                ctx.lineTo(cx, cy + 4.25 * s)
                ctx.stroke()
            }
            ctx.globalAlpha = 1
        }

        Connections {
            target: root
            function onEnergyChanged() { portal.requestPaint() }
            function onBaseColorChanged() { portal.requestPaint() }
            function onAccentChanged() { portal.requestPaint() }
            function onWidthChanged() { portal.requestPaint() }
            function onHeightChanged() { portal.requestPaint() }
        }

        Component.onCompleted: requestPaint()
    }
}
