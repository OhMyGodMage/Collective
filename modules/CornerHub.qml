import QtQuick
import QtQuick.Controls
import "../components"

// A dimensional portal seal integrated into the Living Frame corner.
// The layered aperture replaces the previous reactor without changing the
// Hub's hit target, drawer origin, click action, or long-hold Stage action.
AbstractButton {
    id: root

    property var barTheme
    property var popoutHost

    readonly property bool drawerOpen: !!root.popoutHost && root.popoutHost.windowVisible
    readonly property bool originSelected: root.drawerOpen && root.popoutHost.activeKind === "hub"
    readonly property real originMorph: root.originSelected ? root.popoutHost.morph : 0
    readonly property bool shellAlert: !!root.barTheme && root.barTheme.profileError
        && root.barTheme.profileError.length > 0
    readonly property bool quietMotion: !!(root.barTheme && root.barTheme.quietMotion)
    readonly property bool motionEnabled: !root.quietMotion
        && (!root.barTheme || !root.barTheme.settings
            || root.barTheme.settings.animationsEnabled !== false)
    readonly property string customAnimationPath: root.barTheme && root.barTheme.settings
        ? String(root.barTheme.settings.hubAnimationPath || "") : ""

    readonly property color chassisTone: root.shellAlert
        ? (root.barTheme ? root.barTheme.urgent : "#a74455")
        : (root.barTheme ? root.barTheme.wallpaperHubMaterial : "#211b20")
    readonly property color plasmaTone: root.shellAlert
        ? (root.barTheme ? root.barTheme.urgent : "#e16a70")
        : root.originSelected
            ? (root.barTheme ? root.barTheme.goldLight : "#f0c47a")
            : "#f2b777"
    readonly property color metalTone: root.shellAlert
        ? (root.barTheme ? root.barTheme.urgent : "#a74455")
        : "#c17b4d"

    property real portalPhase: 0
    property real breathPhase: 0
    property real shimmerPhase: 0

    implicitWidth: root.barTheme ? root.barTheme.cornerHubButtonSize : 30
    implicitHeight: implicitWidth
    hoverEnabled: true
    Accessible.name: "Collective Hub"
    checked: root.originSelected

    opacity: root.drawerOpen && !root.originSelected ? 0.70 : 1
    scale: root.down ? 0.96
        : root.originSelected ? 0.99 + 0.012 * root.originMorph
        : root.hovered ? 1.018 : 1

    Behavior on opacity {
        NumberAnimation { duration: root.barTheme ? root.barTheme.motion.effects : 140; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: root.barTheme ? root.barTheme.motion.fast : 110; easing.type: Easing.OutCubic }
    }

    background: Item {}

    function alpha(color, amount) {
        return root.barTheme
            ? root.barTheme.withAlpha(color, amount)
            : Qt.rgba(color.r, color.g, color.b, amount)
    }

    contentItem: Item {
        AnimatedImage {
            id: customHubAnimation
            x: 0
            y: 0
            width: 20
            height: 20
            source: root.customAnimationPath
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectFit
            smooth: true
            cache: false
            asynchronous: true
            visible: root.customAnimationPath.length > 0 && status === Image.Ready
            playing: visible && root.motionEnabled
        }

        Canvas {
            id: portal
            visible: !customHubAnimation.visible
            anchors.fill: parent
            antialiasing: true

            // The corner button retains its 30px slot. The seal is deliberately
            // biased into the frame interior, leaving the upper-left junction clear.
            readonly property real cx: 10
            readonly property real cy: 10
            readonly property real opened: Math.max(0, Math.min(1, root.originMorph))
            readonly property real charge: stageHold.progress
            readonly property real hoverLift: root.hovered ? 0.34 : 0
            readonly property real breath: Math.sin(root.breathPhase)
            readonly property color hotTone: "#fff0d7"
            readonly property color voidTone: "#05070b"

            function contourPath(ctx, x, y, radius, rotation, skew) {
                const points = []
                for (let i = 0; i < 8; ++i) {
                    const angle = (i * 45 + rotation) * Math.PI / 180
                    const shape = 1
                        + 0.075 * Math.sin(angle * 2 + 0.62)
                        + 0.032 * Math.cos(angle * 3 - 0.38)
                    points.push({
                        x: x + Math.cos(angle) * radius * shape
                            + Math.sin(angle) * skew,
                        y: y + Math.sin(angle) * radius * shape
                    })
                }

                function midpoint(a, b) {
                    return { x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5 }
                }

                ctx.beginPath()
                const first = midpoint(points[7], points[0])
                ctx.moveTo(first.x, first.y)
                for (let i = 0; i < 8; ++i) {
                    const next = midpoint(points[i], points[(i + 1) % 8])
                    ctx.quadraticCurveTo(points[i].x, points[i].y, next.x, next.y)
                }
                ctx.closePath()
            }

            function contour(ctx, x, y, radius, rotation, skew, fill, stroke, width) {
                contourPath(ctx, x, y, radius, rotation, skew)
                if (fill) {
                    ctx.fillStyle = fill
                    ctx.fill()
                }
                if (stroke) {
                    ctx.lineWidth = width || 0.65
                    ctx.strokeStyle = stroke
                    ctx.stroke()
                }
            }

            function facet(ctx, x1, y1, x2, y2, color, width) {
                ctx.beginPath()
                ctx.moveTo(x1, y1)
                ctx.lineTo(x2, y2)
                ctx.lineWidth = width || 0.55
                ctx.strokeStyle = color
                ctx.stroke()
            }

            // A true gimbal hoop: sample a circular ring in 3D, tilt its
            // plane, then precess that plane around the aperture. The depth
            // coordinate separates the far and near halves for real over/under
            // crossings instead of drawing a flat ellipse on top of the seal.
            function orbitalHoop(ctx, phase, radius, tilt, color, amount, width, front) {
                const points = []
                const spin = phase
                const precession = phase
                const cp = Math.cos(precession)
                const sp = Math.sin(precession)
                const cs = Math.cos(spin)
                const ss = Math.sin(spin)
                const ct = Math.cos(tilt)
                const st = Math.sin(tilt)

                for (let i = 0; i <= 120; ++i) {
                    const angle = i / 120 * Math.PI * 2
                    const x0 = Math.cos(angle) * radius
                    const y0 = Math.sin(angle) * radius
                    const y1 = y0 * ct
                    const z1 = y0 * st
                    const x2 = x0 * cp + z1 * sp
                    const z2 = -x0 * sp + z1 * cp
                    const x3 = x2 * cs - y1 * ss
                    const y3 = x2 * ss + y1 * cs
                    const perspective = 1 / (1 + z2 * 0.018)
                    points.push({
                        x: cx + x3 * perspective,
                        y: cy + y3 * perspective,
                        front: z2 >= 0
                    })
                }

                ctx.save()
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.shadowColor = color
                ctx.shadowBlur = front ? 2.8 : 1.6
                ctx.strokeStyle = root.alpha(color, amount * (front ? 1 : 0.52))
                ctx.lineWidth = width + 0.9
                let drawing = false
                ctx.beginPath()
                for (let i = 0; i < points.length; ++i) {
                    const p = points[i]
                    if (p.front !== front) {
                        drawing = false
                        continue
                    }
                    if (!drawing) {
                        ctx.moveTo(p.x, p.y)
                        drawing = true
                    } else {
                        ctx.lineTo(p.x, p.y)
                    }
                }
                ctx.stroke()

                // A narrow metallic highlight gives each hoop a machined,
                // rounded cross-section rather than the appearance of a hairline.
                ctx.shadowBlur = front ? 1.8 : 0.8
                ctx.strokeStyle = root.alpha(front ? hotTone : color,
                    amount * (front ? 0.72 : 0.30))
                ctx.lineWidth = Math.max(0.42, width * 0.34)
                drawing = false
                ctx.beginPath()
                for (let i = 0; i < points.length; ++i) {
                    const p = points[i]
                    if (p.front !== front) {
                        drawing = false
                        continue
                    }
                    if (!drawing) {
                        ctx.moveTo(p.x, p.y)
                        drawing = true
                    } else {
                        ctx.lineTo(p.x, p.y)
                    }
                }
                ctx.stroke()
                ctx.restore()
            }

            function orbitalSpark(ctx, rotation, radiusX, radiusY, angle,
                                  color, amount, radius, blur) {
                const localX = Math.cos(angle) * radiusX
                const localY = Math.sin(angle) * radiusY
                const x = cx + localX * Math.cos(rotation) - localY * Math.sin(rotation)
                const y = cy + localX * Math.sin(rotation) + localY * Math.cos(rotation)
                ctx.save()
                ctx.beginPath()
                ctx.arc(x, y, radius, 0, Math.PI * 2)
                ctx.fillStyle = root.alpha(color, amount)
                ctx.shadowColor = color
                ctx.shadowBlur = blur
                ctx.fill()
                ctx.restore()
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.lineJoin = "round"
                ctx.lineCap = "round"

                // Keep the enlarged artwork fully inside its 30px top-left slot.
                ctx.translate(14.4, 14.4)
                ctx.scale(1.5, 1.5)
                ctx.translate(-10, -10)

                const open = opened
                const chargeLevel = Math.max(0, Math.min(1, charge))
                const drift = Math.sin(root.portalPhase) * 1.8
                const shimmer = 0.5 + 0.5 * Math.sin(root.shimmerPhase)
                const hover = hoverLift
                const glow = 0.22 + shimmer * 0.12 + hover * 0.30 + chargeLevel * 0.56
                const plasma = root.plasmaTone
                const copper = root.metalTone
                const chassis = root.chassisTone
                const innerAlpha = 1 - open * 0.34
                const cavityScale = 1 + open * 0.25

                // Rear shadow: the aperture appears to sit behind the surface,
                // not on top of it as a separate badge.
                ctx.save()
                ctx.shadowColor = root.alpha(plasma, 0.24 + glow * 0.42)
                ctx.shadowBlur = 2.8 + glow * 5.0
                // Fixed outer machined chassis. The two orbitalHoop assemblies
                // below are the only rotating exterior rings.
                contour(ctx, cx, cy, 8.9, -7, 0.45,
                    root.alpha(chassis, 0.98),
                    root.alpha(copper, 0.92), 0.92)
                ctx.restore()

                // Outer bevel: a broad, dark folded lip with a warm machined edge.
                contour(ctx, cx, cy, 8.25,
                    -7, 0.45,
                    root.alpha(copper, 0.15),
                    root.alpha(hotTone, 0.32 + glow * 0.18), 0.48)

                // Three offset contours create a perspective stack. Their slight
                // rotation and translation make the opening feel folded through space.
                contour(ctx, cx + 0.38, cy - 0.32, 7.25 + open * 0.32,
                    13 + drift * 0.34, 0.8,
                    root.alpha(chassis, 0.94),
                    root.alpha(copper, 0.82 * innerAlpha), 0.78)

                contour(ctx, cx - 0.28, cy + 0.42, 6.05 + open * 0.74,
                    -19 - drift * 0.42, -0.55,
                    root.alpha(voidTone, 0.92),
                    root.alpha(plasma, (0.38 + glow * 0.30) * innerAlpha), 0.72)

                // Four folded returns connect the offset layers. They are broad
                // structural facets, not perimeter traces or decorative dots.
                const facetAlpha = (0.40 + glow * 0.20) * innerAlpha
                facet(ctx, 5.1, 4.4, 6.5, 5.3, root.alpha(hotTone, facetAlpha), 0.58)
                facet(ctx, 15.0, 5.1, 14.2, 6.6, root.alpha(copper, facetAlpha), 0.68)
                facet(ctx, 14.8, 15.1, 13.2, 14.1, root.alpha(hotTone, facetAlpha), 0.58)
                facet(ctx, 4.8, 14.8, 5.9, 13.2, root.alpha(copper, facetAlpha), 0.68)

                // Two substantial gimbal hoops rotate in distinct 3D planes.
                // Their rear arcs sit behind the portal housing; the front arcs
                // return over it, restoring the original armillary-sphere motion.
                const orbitA = root.portalPhase
                const orbitB = -root.portalPhase + 1.35
                // Counter-rotating plasma and copper hoops form the outer armature.
                orbitalHoop(ctx, orbitA, 9.25, 0.98, plasma,
                    0.72 + shimmer * 0.12, 1.05, false)
                orbitalHoop(ctx, orbitB, 8.75, 0.78, copper,
                    0.66 + shimmer * 0.12, 0.96, false)

                // The aperture itself expands as the Hub drawer grows, giving the
                // impression that the panel is opening from a deeper space.
                ctx.save()
                ctx.translate(cx - 0.15, cy + 0.12)
                ctx.rotate((-21 + breath * 2.2 + Math.sin(root.portalPhase) * 1.2) * Math.PI / 180)
                ctx.scale(cavityScale, cavityScale)

                ctx.beginPath()
                ctx.ellipse(0, 0, 2.65, 4.15, 0, 0, Math.PI * 2)
                ctx.fillStyle = root.alpha(voidTone, 0.99)
                ctx.fill()
                // Intentionally leave the aperture unoutlined; the inner sparks
                // provide its depth cue without adding a static oval.

                // Keep the aperture uncluttered: the moving sparks provide
                // the depth cue without a curved horizon stroke.
                ctx.save()
                ctx.shadowColor = plasma
                ctx.shadowBlur = 2.0 + glow * 3.8

                const flareX = 0.18 + Math.sin(root.shimmerPhase) * 0.34
                const flareY = Math.sin(root.shimmerPhase) * 2.05
                ctx.beginPath()
                ctx.arc(flareX, flareY, 0.38 + shimmer * 0.20, 0, Math.PI * 2)
                ctx.fillStyle = root.alpha(hotTone, 0.58 + shimmer * 0.38)
                ctx.shadowColor = plasma
                ctx.shadowBlur = 2.0 + shimmer * 3.0
                ctx.fill()
                ctx.restore()

                ctx.restore()

                // Near arcs cross over the structural rim, completing the
                // armillary-sphere illusion with two counter-rotating bands.
                orbitalHoop(ctx, orbitA, 9.25, 0.98, plasma,
                    0.86 + shimmer * 0.10, 1.05, true)
                orbitalHoop(ctx, orbitB, 8.75, 0.78, copper,
                    0.78 + shimmer * 0.10, 0.96, true)

                // Keep the two roaming sparks on their own faster inner paths;
                // they remain visible inside the portal while the outer bands orbit.
                const sparkA = root.portalPhase * 3 + 0.35
                const sparkB = -root.portalPhase * 3 + 2.1
                orbitalSpark(ctx, orbitA, 2.15, 3.15, sparkA - 0.34,
                    plasma, 0.30, 0.22, 1.6)
                orbitalSpark(ctx, orbitA, 2.15, 3.15, sparkA,
                    hotTone, 0.96, 0.48 + shimmer * 0.12, 3.6 + shimmer * 2.2)
                orbitalSpark(ctx, orbitB, 1.85, 2.85, sparkB - 0.28,
                    copper, 0.34, 0.20, 1.4)
                orbitalSpark(ctx, orbitB, 1.85, 2.85, sparkB,
                    hotTone, 0.86, 0.38 + shimmer * 0.10, 3.0 + shimmer * 1.8)

                // A thin outer energy arc responds to hover and long-hold.
                // It stays inside the seal and never runs along the Living Frame.
                if (hover > 0 || chargeLevel > 0 || open > 0.02) {
                    ctx.save()
                    ctx.beginPath()
                    ctx.arc(cx, cy, 9.15, -2.35,
                        -2.35 + Math.PI * (0.28 + 1.72 * chargeLevel + 0.22 * hover),
                        false)
                    ctx.lineWidth = 0.78 + chargeLevel * 0.85
                    ctx.strokeStyle = root.alpha(hotTone,
                        0.34 + hover * 0.42 + chargeLevel * 0.48)
                    ctx.shadowColor = plasma
                    ctx.shadowBlur = 2.0 + glow * 4.0
                    ctx.stroke()
                    ctx.restore()
                }

                // Long-hold progress is a continuous sweep around the portal lip.
                if (chargeLevel > 0) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, 8.72, -Math.PI / 2,
                        -Math.PI / 2 + Math.PI * 2 * chargeLevel, false)
                    ctx.lineWidth = 1.12 + chargeLevel * 0.48
                    ctx.strokeStyle = root.alpha(hotTone, 0.94)
                    ctx.shadowColor = plasma
                    ctx.shadowBlur = 3.0 + chargeLevel * 5.5
                    ctx.stroke()
                    ctx.shadowBlur = 0
                }

                // The central void brightens and deepens slightly as the drawer opens.
                if (open > 0.01) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, 1.15 + open * 0.55, 0, Math.PI * 2)
                    ctx.fillStyle = root.alpha(plasma, 0.16 + open * 0.18)
                    ctx.fill()
                }
            }

            Connections {
                target: root
                function onHoveredChanged() { portal.requestPaint() }
                function onCheckedChanged() { portal.requestPaint() }
                function onOriginMorphChanged() { portal.requestPaint() }
                function onShellAlertChanged() { portal.requestPaint() }
                function onPlasmaToneChanged() { portal.requestPaint() }
                function onPortalPhaseChanged() { portal.requestPaint() }
                function onBreathPhaseChanged() { portal.requestPaint() }
                function onShimmerPhaseChanged() { portal.requestPaint() }
            }

            Connections {
                target: stageHold
                function onProgressChanged() { portal.requestPaint() }
            }

            Connections {
                target: root.barTheme
                ignoreUnknownSignals: true
                function onWallpaperHubMaterialChanged() { portal.requestPaint() }
                function onGoldLightChanged() { portal.requestPaint() }
                function onUrgentChanged() { portal.requestPaint() }
            }
        }
    }

    NumberAnimation {
        id: portalDrift
        target: root
        property: "portalPhase"
        from: 0
        to: 6.28318530718
        duration: 18000
        loops: Animation.Infinite
        running: root.visible && root.motionEnabled && !customHubAnimation.visible
    }

    NumberAnimation {
        id: portalShimmer
        target: root
        property: "shimmerPhase"
        from: 0
        to: 6.28318530718
        duration: 3200
        loops: Animation.Infinite
        running: root.visible && root.motionEnabled && !customHubAnimation.visible
    }

    NumberAnimation {
        id: portalBreath
        target: root
        property: "breathPhase"
        from: 0
        to: 6.28318530718
        duration: 4400
        loops: Animation.Infinite
        running: root.visible && root.motionEnabled && !customHubAnimation.visible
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
