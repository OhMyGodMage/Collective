import QtQuick
import QtQuick.Controls
import "../components"

// v4.16.33 Collective Progressive-Taper Crown Button.
// Preserves the accepted compact silhouette, faceted active core, balanced
// highlight hierarchy, and optical module tuck while finishing the deepest
// lower-left return as a true progressive taper: bold near the crest, then
// successively thinner/lighter as it eases through and beyond the left edge.
AbstractButton {
    id: root

    property var barTheme
    property var popoutHost

    readonly property string sceneMode: root.barTheme ? root.barTheme.sceneMode : "normal"
    readonly property bool sceneActive: root.sceneMode !== "normal"
    readonly property bool drawerOpen: !!root.popoutHost && root.popoutHost.windowVisible
    readonly property bool originSelected: root.drawerOpen && root.popoutHost.activeKind === "hub"
    readonly property bool peerReceded: root.drawerOpen && !root.originSelected
    readonly property real originMorph: root.originSelected ? root.popoutHost.morph : 0
    readonly property bool shellAlert: !!root.barTheme && root.barTheme.profileError && root.barTheme.profileError.length > 0

    readonly property color reactorVoid: "#09070d"
    readonly property color reactorBodyTone: root.shellAlert
        ? root.barTheme.urgent
        : (root.barTheme ? root.barTheme.wallpaperHubMaterial : "#241f2b")
    // Closed state follows the shell's neutral-white highlight language. When
    // the Hub drawer owns focus, the whole selected language—including the core—
    // turns gold together. The core no longer carries a separate seed accent.
    readonly property color reactorHighlightTone: root.shellAlert
        ? (root.barTheme ? root.barTheme.urgent : "#b84d68")
        : root.originSelected
            ? (root.barTheme ? root.barTheme.goldLight : "#c1a36a")
            : (root.barTheme ? root.barTheme.text : "#ffffff")
    readonly property color plasmaColor: root.reactorHighlightTone
    readonly property color plasmaHot: root.reactorHighlightTone
    readonly property color coreAccentTone: root.shellAlert
        ? (root.barTheme ? root.barTheme.urgent : "#b84d68")
        : root.originSelected
            ? (root.barTheme ? root.barTheme.goldLight : "#c1a36a")
            : (root.barTheme ? root.barTheme.text : "#ffffff")


    implicitWidth: root.barTheme ? root.barTheme.cornerHubButtonSize : 30
    implicitHeight: implicitWidth
    hoverEnabled: true
    Accessible.name: "Collective Hub"
    checked: root.originSelected

    opacity: root.peerReceded ? 0.70 : 1
    scale: root.down ? 0.95
        : root.originSelected ? 0.985 + 0.018 * root.originMorph
        : root.hovered ? 1.022
        : 1

    Behavior on opacity {
        NumberAnimation { duration: root.barTheme ? root.barTheme.motion.effects : 140; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: root.barTheme ? root.barTheme.motion.fast : 110; easing.type: Easing.OutCubic }
    }

    background: Item {}

    contentItem: Item {
        Canvas {
            id: collectiveAdaptiveReactorCrown
            width: 40
            height: 41
            x: -1
            y: -2
            antialiasing: true

            // One final micro-inset gives the native shell frame a clean air gap
            // while preserving the Hub hit target and frozen bar geometry.
            // TopLeft anchoring preserves the intended physical edge relationship.
            readonly property real visualScale: 0.83
            scale: visualScale
            transformOrigin: Item.TopLeft

            // Composition remains flush to the screen edge but no longer needs to
            // protrude below the native shell frame or crowd Terminal.
            readonly property real visualRightEdge: 35.9 * visualScale
            readonly property real visualRadius: 7
            readonly property real coreX: 17.3
            readonly property real coreY: 18.2

            function backplatePath(ctx, ox, oy) {
                const x = ox || 0
                const y = oy || 0
                ctx.beginPath()
                ctx.moveTo(0.6 + x, 4.0 + y)
                ctx.lineTo(7.4 + x, 2.2 + y)
                ctx.lineTo(20.3 + x, 2.4 + y)
                ctx.lineTo(27.0 + x, 3.8 + y)
                ctx.lineTo(31.6 + x, 4.8 + y)
                ctx.quadraticCurveTo(34.4 + x, 5.4 + y, 35.3 + x, 6.8 + y)
                ctx.quadraticCurveTo(34.0 + x, 8.8 + y, 30.6 + x, 10.2 + y)
                ctx.quadraticCurveTo(28.6 + x, 13.4 + y, 29.0 + x, 17.8 + y)
                ctx.quadraticCurveTo(29.4 + x, 20.5 + y, 32.4 + x, 22.5 + y)
                ctx.lineTo(32.8 + x, 23.4 + y)
                ctx.quadraticCurveTo(30.1 + x, 25.0 + y, 25.3 + x, 24.1 + y)
                ctx.quadraticCurveTo(21.0 + x, 25.6 + y, 16.3 + x, 25.5 + y)
                ctx.quadraticCurveTo(11.6 + x, 25.4 + y, 8.0 + x, 23.6 + y)
                ctx.lineTo(5.6 + x, 22.7 + y)
                ctx.lineTo(3.2 + x, 24.2 + y)
                ctx.lineTo(0.8 + x, 25.0 + y)
                ctx.lineTo(0.3 + x, 22.4 + y)
                ctx.lineTo(2.6 + x, 17.0 + y)
                ctx.lineTo(0.4 + x, 14.0 + y)
                ctx.lineTo(0.2 + x, 7.2 + y)
                ctx.closePath()
            }

            function corePath(ctx, radius) {
                ctx.beginPath()
                ctx.arc(coreX, coreY, radius, 0, Math.PI * 2, false)
                ctx.closePath()
            }

            function skewCorePath(ctx, radius) {
                // Deliberately irregular six-facet chamber: the inner core is
                // engineered rather than radially perfect.
                const cx = coreX + 0.36
                const cy = coreY - 0.18
                const pts = [
                    [0.02, -1.00], [0.92, -0.42], [0.70, 0.66],
                    [-0.12, 1.00], [-0.90, 0.40], [-0.70, -0.58]
                ]
                ctx.beginPath()
                for (let i = 0; i < pts.length; ++i) {
                    const x = cx + pts[i][0] * radius
                    const y = cy + pts[i][1] * radius
                    if (i === 0) ctx.moveTo(x, y)
                    else ctx.lineTo(x, y)
                }
                ctx.closePath()
            }

            function drawArc(ctx, startDeg, endDeg, radius, width, color) {
                ctx.beginPath()
                ctx.arc(coreX, coreY, radius,
                    startDeg * Math.PI / 180,
                    endDeg * Math.PI / 180,
                    false)
                ctx.lineWidth = width
                ctx.strokeStyle = color
                ctx.stroke()
            }

            function vaneCap(ctx, points, fill) {
                ctx.beginPath()
                ctx.moveTo(points[0][0], points[0][1])
                for (let i = 1; i < points.length; ++i)
                    ctx.lineTo(points[i][0], points[i][1])
                ctx.closePath()
                ctx.fillStyle = fill
                ctx.fill()
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.lineJoin = "round"
                ctx.lineCap = "round"

                const active = root.originSelected || root.sceneActive
                const plasma = root.plasmaColor
                const hot = root.plasmaHot
                const body = root.barTheme.withAlpha(root.reactorBodyTone,
                    root.shellAlert ? 0.26 : 0.92)
                const bodyHi = root.barTheme.withAlpha(root.reactorBodyTone,
                    root.shellAlert ? 0.34 : 0.82)
                const rim = root.barTheme.withAlpha(root.reactorHighlightTone,
                    root.shellAlert ? 0.76 : active ? 0.74 : 0.54)
                const rimHot = root.barTheme.withAlpha(root.reactorHighlightTone,
                    root.shellAlert ? 0.92 : active ? 0.92 : 0.72)

                backplatePath(ctx, 0.28, 0.30)
                ctx.fillStyle = `rgba(0, 0, 0, ${active ? 0.48 : 0.40})`
                ctx.fill()

                backplatePath(ctx, 0, 0)
                ctx.fillStyle = body
                ctx.fill()

                // Continuous top crown manifold. This is now a true full-width top
                // closure: it runs from the physical left corner all the way to
                // the far-right Terminal side with no remaining hanging ledge.
                // Canvas y=-2 means its 0.8px top edge is clipped against the
                // real screen edge, fully masking the underlying shell-frame corner instead of hovering below it.
                ctx.beginPath()
                ctx.moveTo(0.0, 0.8)
                ctx.lineTo(35.2, 0.8)
                ctx.lineTo(35.2, 7.0)
                ctx.lineTo(33.8, 8.1)
                ctx.lineTo(29.5, 8.6)
                ctx.lineTo(25.1, 8.0)
                ctx.lineTo(20.5, 6.1)
                ctx.lineTo(8.1, 4.0)
                ctx.lineTo(3.4, 5.2)
                ctx.lineTo(0.0, 6.4)
                ctx.closePath()
                ctx.fillStyle = bodyHi
                ctx.fill()
                // Corner-origin crown highlight: keep physical contact with the
                // top-left edge, but lower the visible run by roughly two pixels
                // so the line reads clearly instead of disappearing into clipping.
                ctx.beginPath()
                ctx.moveTo(9.52, 7.84)
                ctx.quadraticCurveTo(7.92, 6.92, 6.18, 5.24)
                ctx.quadraticCurveTo(3.92, 3.56, 0.92, 2.72)
                ctx.quadraticCurveTo(8.84, 3.12, 17.30, 3.28)
                ctx.quadraticCurveTo(26.82, 3.48, 32.34, 4.24)
                ctx.quadraticCurveTo(35.04, 4.72, 35.92, 5.90)
                ctx.quadraticCurveTo(36.16, 6.34, 35.62, 7.08)
                ctx.lineWidth = active ? 2.00 : root.hovered ? 1.78 : 1.58
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.86 : 0.63)
                ctx.stroke()

                // Screen-edge anchor / collar root.
                ctx.beginPath()
                ctx.moveTo(0.4, 8.2)
                ctx.lineTo(5.3, 6.2)
                ctx.lineTo(6.9, 10.1)
                ctx.lineTo(5.8, 18.8)
                ctx.lineTo(3.0, 23.0)
                ctx.lineTo(0.8, 24.8)
                ctx.lineTo(0.3, 22.4)
                ctx.closePath()
                ctx.fillStyle = bodyHi
                ctx.fill()

                // The far-right crown service cap now reaches the top edge too,
                // eliminating the last hanging segment under Terminal.
                ctx.beginPath()
                ctx.moveTo(24.0, 0.8)
                ctx.lineTo(35.1, 0.8)
                ctx.lineTo(35.1, 6.9)
                ctx.lineTo(33.6, 8.0)
                ctx.lineTo(29.0, 8.7)
                ctx.lineTo(25.2, 8.3)
                ctx.lineTo(23.6, 6.8)
                ctx.lineTo(23.8, 3.5)
                ctx.closePath()
                ctx.fillStyle = bodyHi
                ctx.fill()

                // Terminal-side lower service fill is kept entirely inside the
                // lower highlight edge so no dark chassis protrudes past it.
                ctx.beginPath()
                ctx.moveTo(24.6, 20.8)
                ctx.lineTo(29.7, 21.3)
                ctx.lineTo(32.2, 22.4)
                ctx.lineTo(32.3, 23.2)
                ctx.lineTo(29.8, 24.3)
                ctx.lineTo(25.7, 24.4)
                ctx.lineTo(24.1, 23.1)
                ctx.closePath()
                ctx.fillStyle = bodyHi
                ctx.fill()

                // Split outer collar. Weight is intentionally asymmetric: the
                // lower-left and upper crown anchors carry more visual mass while
                // the Terminal-side companion remains finer.
                drawArc(ctx, 188, 298, 11.4, 2.96, rimHot)
                drawArc(ctx, 316, 421, 11.4, 2.28, rim)
                drawArc(ctx, 70, 174, 11.4, 2.66, rimHot)

                // Three containment vanes, still asymmetric but more integrated.
                drawArc(ctx, 198, 291, 8.62,
                    active ? 5.95 : root.hovered ? 5.64 : 5.28, bodyHi)
                drawArc(ctx, 321, 412, 8.58,
                    active ? 5.82 : root.hovered ? 5.52 : 5.16, bodyHi)
                drawArc(ctx, 80, 165, 8.35,
                    active ? 5.42 : root.hovered ? 5.14 : 4.86, bodyHi)

                // Sculpted vane heads.
                vaneCap(ctx, [[7.0, 20.5], [4.8, 22.6], [6.8, 25.0], [10.0, 24.3], [10.2, 21.8]], bodyHi)
                vaneCap(ctx, [[18.2, 7.1], [20.6, 4.8], [23.8, 6.3], [22.6, 9.8], [19.4, 10.3]], bodyHi)
                vaneCap(ctx, [[24.2, 19.8], [28.0, 20.8], [28.8, 23.8], [25.5, 25.2], [23.7, 22.9]], bodyHi)

                // Purposeful manufactured cuts.
                ctx.beginPath()
                ctx.moveTo(6.1, 23.7)
                ctx.lineTo(8.1, 24.4)
                ctx.moveTo(20.5, 6.2)
                ctx.lineTo(21.5, 8.2)
                ctx.moveTo(26.6, 21.7)
                ctx.lineTo(25.9, 23.8)
                ctx.lineWidth = 0.74
                ctx.strokeStyle = root.barTheme.withAlpha(root.reactorVoid, 0.96)
                ctx.stroke()

                // Top power bus now sits directly under the curved crown seam so
                // the top-right portion reads as a purposeful continuation.
                ctx.beginPath()
                ctx.moveTo(35.6, 4.9)
                ctx.lineTo(32.0, 4.7)
                ctx.lineTo(28.1, 6.1)
                ctx.lineWidth = active ? 2.18 : root.hovered ? 1.94 : 1.72
                ctx.strokeStyle = root.barTheme.withAlpha(plasma, active ? 0.98 : 0.86)
                ctx.stroke()

                // Twin lower-left return: a bolder primary sweep drops from the
                // lower ring into the physical left edge, while a lighter counter-
                // curve bends upward into the same edge. Together they create a
                // deliberate forked attachment instead of a single incidental tail.
                ctx.beginPath()
                ctx.moveTo(8.42, 23.42)
                ctx.quadraticCurveTo(5.28, 24.96, 2.70, 24.56)
                ctx.quadraticCurveTo(0.92, 24.28, 0.08, 22.82)
                ctx.lineTo(0.08, 21.88)
                ctx.lineWidth = active ? 2.04 : root.hovered ? 1.82 : 1.60
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.84 : 0.66)
                ctx.stroke()

                // Counter-return mirrors the gesture in the opposite direction,
                // intentionally lighter so the primary lower sweep keeps hierarchy.
                ctx.beginPath()
                ctx.moveTo(7.66, 22.44)
                ctx.quadraticCurveTo(5.18, 20.96, 2.74, 21.04)
                ctx.quadraticCurveTo(1.24, 21.10, 0.08, 20.02)
                ctx.lineTo(0.08, 19.42)
                ctx.lineWidth = active ? 0.98 : root.hovered ? 0.86 : 0.76
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.66 : 0.44)
                ctx.stroke()

                // Progressive tapered edge-flow: the same accepted deep gesture
                // now carries more weight near the crest, then hands off through
                // successively thinner/lighter overlapping segments. The curve
                // crosses x=0 gradually so clipping reads as a dissolve, not a stop.
                ctx.beginPath()
                ctx.moveTo(6.92, 24.02)
                ctx.bezierCurveTo(5.70, 24.76, 4.72, 26.60, 3.22, 28.10)
                ctx.bezierCurveTo(2.48, 28.84, 1.92, 29.42, 1.44, 29.98)
                ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.82 : 0.64)
                ctx.stroke()

                // Mid taper: overlap the primary segment while reducing both
                // thickness and opacity so the weight recedes toward the edge.
                ctx.beginPath()
                ctx.moveTo(3.40, 27.92)
                ctx.bezierCurveTo(2.54, 28.72, 1.62, 29.72, 0.72, 30.80)
                ctx.bezierCurveTo(0.34, 31.26, 0.06, 31.68, -0.18, 32.06)
                ctx.lineWidth = active ? 1.10 : root.hovered ? 0.96 : 0.82
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.68 : 0.48)
                ctx.stroke()

                // Terminal feather: a final very fine continuation keeps the same
                // tangent through the screen edge and fades almost entirely off-screen.
                ctx.beginPath()
                ctx.moveTo(0.82, 30.68)
                ctx.bezierCurveTo(0.34, 31.28, -0.14, 31.94, -0.48, 32.58)
                ctx.bezierCurveTo(-0.62, 32.84, -0.74, 33.10, -0.84, 33.36)
                ctx.lineWidth = active ? 0.62 : root.hovered ? 0.54 : 0.44
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.48 : 0.28)
                ctx.stroke()

                // The separate lower coolant bridge remains retired; the white
                // bottom-edge highlight below is the actual lower-right edge.

                // Magnetic channels echo the outer weight hierarchy instead of
                // using three equal hairlines. The lower-left channel is the bold
                // anchor, the right channel is restrained, and the upper channel
                // sits between them.
                drawArc(ctx, 203, 286, 6.35, 1.74,
                    root.barTheme.withAlpha(plasma, active ? 0.98 : 0.78))
                drawArc(ctx, 326, 407, 6.30, 1.22,
                    root.barTheme.withAlpha(plasma, active ? 0.92 : 0.66))
                drawArc(ctx, 86, 160, 6.15, 1.52,
                    root.barTheme.withAlpha(plasma, active ? 0.96 : 0.72))

                // Sculpted active core: the halo is thinner and quieter so the
                // center reads as a shaped object instead of a large luminous dot.
                ctx.save()
                ctx.globalAlpha = active ? 0.34 : root.hovered ? 0.29 : 0.24
                ctx.shadowColor = plasma
                ctx.shadowBlur = active ? 10 : 7
                corePath(ctx, 4.74)
                ctx.fillStyle = plasma
                ctx.fill()
                ctx.restore()

                corePath(ctx, 4.74)
                ctx.fillStyle = root.barTheme.withAlpha(plasma, active ? 0.90 : 0.74)
                ctx.fill()

                corePath(ctx, 4.12)
                ctx.fillStyle = root.reactorVoid
                ctx.fill()

                // Two unequal sectors preserve motion around the core while leaving
                // a broad dark moat between ring and center glyph.
                drawArc(ctx, -72, 14, 3.42, active ? 1.18 : 1.06, rimHot)
                drawArc(ctx, 150, 232, 3.52, active ? 1.22 : 1.10, rimHot)

                // Two shortened injectors point toward the center without touching it.
                const injectors = [
                    [-98, 4.02, 3.10],
                    [142, 4.08, 3.02]
                ]
                ctx.beginPath()
                for (const spec of injectors) {
                    const a = spec[0] * Math.PI / 180
                    ctx.moveTo(coreX + Math.cos(a) * spec[1], coreY + Math.sin(a) * spec[1])
                    ctx.lineTo(coreX + Math.cos(a) * spec[2], coreY + Math.sin(a) * spec[2])
                }
                ctx.lineWidth = active ? 0.82 : 0.72
                ctx.strokeStyle = root.barTheme.withAlpha(hot, active ? 0.76 : 0.54)
                ctx.stroke()

                // Compact angular core glyph: white while closed, gold with the
                // rest of the crest while Hub-selected. A dark diagonal incision
                // gives the facet an identifiable shape at true bar scale.
                skewCorePath(ctx, 2.02)
                ctx.fillStyle = root.barTheme.withAlpha(root.coreAccentTone, active ? 1.0 : 0.98)
                ctx.fill()

                ctx.beginPath()
                ctx.moveTo(coreX - 0.82, coreY + 0.54)
                ctx.quadraticCurveTo(coreX - 0.06, coreY + 0.10, coreX + 0.90, coreY - 0.54)
                ctx.lineWidth = 0.56
                ctx.strokeStyle = root.barTheme.withAlpha(root.reactorVoid, 0.96)
                ctx.stroke()

                // Character detail: small service-status cuts in the upper manifold.
                ctx.beginPath()
                ctx.moveTo(31.1, 5.9)
                ctx.lineTo(32.5, 5.5)
                ctx.moveTo(29.9, 7.9)
                ctx.lineTo(31.2, 7.6)
                ctx.lineWidth = 0.94
                ctx.strokeStyle = root.barTheme.withAlpha(hot, active ? 0.84 : 0.60)
                ctx.stroke()
                // The previous detached shoulder-return accent is retired so
                // no highlight now runs back into empty space on the right.

                // White lower-right edge highlight. After the 0.83 visual inset
                // this highlight remains entirely inside the native shell frame,
                // so it no longer doubles as or competes with frame geometry.
                ctx.beginPath()
                ctx.moveTo(32.8, 23.35)
                ctx.quadraticCurveTo(30.4, 24.95, 27.2, 24.90)
                ctx.quadraticCurveTo(26.1, 24.72, 25.3, 24.10)
                ctx.lineWidth = active ? 1.86 : root.hovered ? 1.64 : 1.46
                ctx.strokeStyle = root.barTheme.withAlpha(rimHot, active ? 0.78 : 0.58)
                ctx.stroke()

                // No bespoke frame continuation: the visual crest now fits inside
                // the existing shell footprint, so the native frame owns enclosure.
            }

            Connections {
                target: root
                function onHoveredChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onCheckedChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onShellAlertChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onSceneModeChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onOriginMorphChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
            }

            Connections {
                target: root.barTheme
                ignoreUnknownSignals: true
                function onWallpaperHubMaterialChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onGoldLightChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onUrgentChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
                function onTextChanged() { collectiveAdaptiveReactorCrown.requestPaint() }
            }
        }
    }

    HoldIndicator {
        id: stageHold
        anchors.fill: parent
        z: 120
        theme: root.barTheme
        visualRadius: 7
        onTriggered: if (root.barTheme) root.barTheme.openStage("home", "hub", ({}))
    }

    onPressed: stageHold.begin()
    onReleased: stageHold.release()
    onCanceled: stageHold.cancel()
    onClicked: {
        if (stageHold.consumed) return
        if (popoutHost) popoutHost.toggle("hub", root)
    }
}
