import QtQuick
import Quickshell
import Quickshell.Io

FocusScope {
    id: root

    property var controller
    property var niri
    property var theme
    property var settings
    property string screenName: ""
    property real transitionProgress: 0
    property real experienceReveal: 1
    property point experienceVector: Qt.point(0, 0)
    property point experienceOrigin: Qt.point(0.5, 0.5)

    readonly property string experience: root.controller ? root.controller.experience : "home"
    readonly property string experienceTitle: root.experience === "diorama"
        ? (root.niri && root.niri.compositorName === "Halley" ? "Field Diorama" : "Workspace Diorama")
        : root.experience === "game" ? "Game Room"
        : root.experience === "music" ? "Visual Music Room"
        : root.experience === "timeline" ? "Interactive Timeline"
        : root.experience === "recorder" ? "Shell Flight Recorder"
        : root.experience === "observatory" ? "Rule Observatory" : "Home"
    readonly property bool quietMotion: !!(root.theme && root.theme.quietMotion)
    readonly property string stageCompositorName: root.niri ? String(root.niri.compositorName || "") : ""
    readonly property bool stageScreenshotSupported: ["Halley", "Hyprland", "Niri", "Scroll", "Triad"].indexOf(root.stageCompositorName) >= 0
    readonly property var experienceOrder: ["home", "diorama", "game", "music", "timeline", "recorder", "observatory"]
    readonly property bool musicTextEntryActive: root.experience === "music"
        && musicLoader.item && musicLoader.item.textEntryActive === true
    readonly property real frameGrip: root.quietMotion ? 0 : root.gripForProgress(root.transitionProgress)
    readonly property real shellHandoffProgress: root.quietMotion ? 1
        : root.smoothstep(root.clamp(root.transitionProgress / 0.36))
    readonly property real settledStageProgress: root.quietMotion ? 1
        : root.smoothstep(root.clamp((root.transitionProgress - 0.88) / 0.12))
    readonly property real convergenceOpacity: root.shellHandoffProgress * (1 - root.settledStageProgress)
    readonly property real stageReveal: root.quietMotion ? 1 : root.smoothstep(root.clamp((root.transitionProgress - 0.56) / 0.34))
    readonly property real contentReveal: root.quietMotion ? 1 : root.smoothstep(root.clamp((root.transitionProgress - 0.76) / 0.20))
    readonly property real baseSide: root.settings && root.settings.frameEnabled ? Math.max(1, root.settings.frameThickness - 2) : 8
    readonly property real baseTop: root.settings ? Math.max(1, root.settings.barHeight - 2) : 28
    readonly property real seedWidth: Math.max(150, Math.min(238, root.width * 0.145))
    readonly property real seedHeight: Math.max(84, Math.min(134, root.height * 0.125))
    readonly property real leftCenterReach: root.lerp(root.baseSide, Math.max(root.baseSide, (root.width - root.seedWidth) / 2), root.frameGrip)
    readonly property real rightCenterReach: root.leftCenterReach
    readonly property real topCenterReach: root.lerp(root.baseTop, Math.max(root.baseTop, (root.height - root.seedHeight) / 2), root.frameGrip)
    readonly property real bottomCenterReach: root.lerp(root.baseSide, Math.max(root.baseSide, (root.height - root.seedHeight) / 2), root.frameGrip)
    readonly property real apertureLeft: root.leftCenterReach
    readonly property real apertureRight: root.width - root.rightCenterReach
    readonly property real apertureTop: root.topCenterReach
    readonly property real apertureBottom: root.height - root.bottomCenterReach
    readonly property real apertureWidth: Math.max(1, root.apertureRight - root.apertureLeft)
    readonly property real apertureHeight: Math.max(1, root.apertureBottom - root.apertureTop)
    readonly property real shellCornerRadius: root.settings
        ? Math.max(6, Math.min(24, root.settings.frameInnerRadius - 5)) : 13
    readonly property real apertureRadius: Math.max(0, Math.min(root.shellCornerRadius,
        root.apertureWidth * 0.22, root.apertureHeight * 0.22))
    readonly property int openDuration: root.quietMotion ? 0 : Math.max(620, Math.round((root.theme && root.theme.motion ? root.theme.motion.spatial : 320) * 2.0))
    readonly property int closeDuration: root.quietMotion ? 0 : Math.max(500, Math.round((root.theme && root.theme.motion ? root.theme.motion.spatial : 320) * 1.62))

    focus: true

    function clamp(value) {
        return Math.max(0, Math.min(1, Number(value)))
    }

    function lerp(a, b, t) {
        return a + (b - a) * root.clamp(t)
    }

    function smoothstep(t) {
        const x = root.clamp(t)
        return x * x * (3 - 2 * x)
    }

    function gripForProgress(progress) {
        const p = root.clamp(progress)
        if (p <= 0.52)
            return root.smoothstep(p / 0.52)
        return root.smoothstep((1 - p) / 0.48)
    }

    function stageMaterialAt(position, alpha) {
        if (!root.theme)
            return Qt.rgba(0.075, 0.027, 0.082, alpha)
        const color = root.theme.wallpaperMaterialAt(position)
        return root.theme.withAlpha(color, alpha)
    }

    function stageFrameAt(position, alpha) {
        if (!root.theme)
            return Qt.rgba(1, 1, 1, alpha)
        const color = root.theme.wallpaperFrameAt(position)
        return root.theme.withAlpha(color, alpha)
    }

    function originForExperience(name) {
        const value = String(name || "home")
        if (value === "diorama") return Qt.point(0.08, 0.50)
        if (value === "game") return Qt.point(0.08, 0.84)
        if (value === "music") return Qt.point(0.92, 0.50)
        if (value === "timeline") return Qt.point(0.50, 0.08)
        if (value === "recorder") return Qt.point(0.50, 0.92)
        if (value === "observatory") return Qt.point(0.92, 0.84)
        return Qt.point(0.50, 0.50)
    }

    function vectorForExperience(name) {
        const origin = root.originForExperience(name)
        return Qt.point((origin.x - 0.5) * 2, (origin.y - 0.5) * 2)
    }

    function beginOpen() {
        closeSequence.stop()
        openSequence.restart()
    }

    function beginClose() {
        openSequence.stop()
        experienceSequence.stop()
        closeSequence.restart()
    }

    // Focus-independent close path. Embedded video and controls may take active
    // focus, so the Stage toggle chord must not depend on FocusScope key bubbling.
    Shortcut {
        id: stageToggleShortcut
        sequence: "Meta+Space"
        context: Qt.ApplicationShortcut
        enabled: !!root.controller && root.controller.visible
        autoRepeat: false
        onActivated: root.controller.close()
    }

    // Tab navigation is a Stage-level command, not widget focus traversal.
    // ApplicationShortcut keeps it reliable when sliders, buttons or libmpv own focus.
    Shortcut {
        id: nextExperienceShortcut
        sequence: "Tab"
        context: Qt.ApplicationShortcut
        enabled: !!root.controller && root.controller.visible
        autoRepeat: false
        onActivated: root.controller.cycleExperience(1)
    }

    Shortcut {
        id: previousExperienceShortcut
        sequence: "Shift+Tab"
        context: Qt.ApplicationShortcut
        enabled: !!root.controller && root.controller.visible
        autoRepeat: false
        onActivated: root.controller.cycleExperience(-1)
    }

    // Stage owns Exclusive layer-shell keyboard focus, so compositor-global
    // Print bindings may be suppressed. Keep Stage modal and forward Print to
    // one Collective dispatcher that selects the current compositor backend.
    Shortcut {
        id: stageScreenshotShortcut
        sequence: "Print"
        context: Qt.ApplicationShortcut
        enabled: !!root.controller && root.controller.visible && root.stageScreenshotSupported
        autoRepeat: false
        onActivated: {
            if (!stageScreenshotProcess.running)
                stageScreenshotProcess.running = true
        }
    }

    Process {
        id: stageScreenshotProcess
        command: [
            "python3",
            Quickshell.shellDir + "/scripts/stage-screenshot.py",
            "--backend", root.stageCompositorName
        ]
        running: false
    }

    // Plain Space is intentionally scoped to Music. Retained media can continue
    // behind the other Stage pages, but Space must not become a Stage-wide media
    // hotkey. Discover text entry also keeps literal spaces.
    Shortcut {
        id: mediaToggleShortcut
        sequence: "Space"
        context: Qt.ApplicationShortcut
        enabled: !!root.controller && root.controller.visible
            && root.experience === "music"
            && root.controller.mediaSessionActive
            && !root.musicTextEntryActive
        autoRepeat: false
        onActivated: root.controller.requestMediaToggle()
    }

    Keys.onEscapePressed: event => {
        event.accepted = true
        if (root.controller)
            root.controller.close()
    }
    Keys.onPressed: event => {
        if (!root.controller)
            return

        const modifiers = event.modifiers
        const stageToggleModifier = (modifiers & Qt.MetaModifier) !== 0
            && (modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier)) === 0
        if (event.key === Qt.Key_Space && stageToggleModifier) {
            // Once Stage owns exclusive keyboard focus, some compositors no
            // longer see the global Super+Space binding. Consume the same
            // chord locally as a close-only action so the key never reopens
            // Stage during its closing transition.
            event.accepted = true
            root.controller.close()
            return
        }

        const shiftOnly = (modifiers & Qt.ShiftModifier) !== 0
            && (modifiers & (Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier)) === 0
        if ((event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab) && shiftOnly) {
            event.accepted = true
            root.controller.cycleExperience(-1)
            return
        }
        if (event.key === Qt.Key_Tab && modifiers === Qt.NoModifier) {
            event.accepted = true
            root.controller.cycleExperience(1)
            return
        }
        if (event.key === Qt.Key_Space && modifiers === Qt.NoModifier
                && root.experience === "music"
                && root.controller.mediaSessionActive && !root.musicTextEntryActive) {
            event.accepted = true
            root.controller.requestMediaToggle()
            return
        }

        if (modifiers !== Qt.NoModifier)
            return
        const keyText = String(event.text || "").toLowerCase()
        if (event.key === Qt.Key_H || keyText === "h") {
            root.controller.showExperience("home")
            event.accepted = true
        } else if (event.key === Qt.Key_D || keyText === "d") {
            root.controller.showExperience("diorama")
            event.accepted = true
        } else if (event.key === Qt.Key_G || keyText === "g") {
            root.controller.showExperience("game")
            event.accepted = true
        } else if (event.key === Qt.Key_M || keyText === "m") {
            root.controller.showExperience("music")
            event.accepted = true
        } else if (event.key === Qt.Key_T || keyText === "t") {
            root.controller.showExperience("timeline")
            event.accepted = true
        } else if (event.key === Qt.Key_R || keyText === "r") {
            root.controller.showExperience("recorder")
            event.accepted = true
        } else if (event.key === Qt.Key_O || keyText === "o") {
            root.controller.showExperience("observatory")
            event.accepted = true
        }
    }

    Component.onCompleted: {
        root.experienceOrigin = root.originForExperience(root.experience)
        root.experienceVector = root.vectorForExperience(root.experience)
        root.beginOpen()
    }

    NumberAnimation {
        id: openSequence
        target: root
        property: "transitionProgress"
        to: 1
        duration: root.openDuration
        easing.type: Easing.InOutCubic
    }

    NumberAnimation {
        id: closeSequence
        target: root
        property: "transitionProgress"
        to: 0
        duration: root.closeDuration
        easing.type: Easing.InOutCubic
    }

    NumberAnimation {
        id: experienceSequence
        target: root
        property: "experienceReveal"
        from: 0
        to: 1
        duration: root.quietMotion ? 0 : (root.theme && root.theme.motion ? root.theme.motion.emphasized : 260)
        easing.type: Easing.OutCubic
    }

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onExperienceChangedByUser(experience) {
            root.experienceOrigin = root.originForExperience(experience)
            root.experienceVector = root.vectorForExperience(experience)
            root.experienceReveal = 0
            experienceSequence.restart()
        }
    }

    onTransitionProgressChanged: convergenceFrame.requestPaint()
    onWidthChanged: convergenceFrame.requestPaint()
    onHeightChanged: convergenceFrame.requestPaint()

    // Stage remains modal for the complete frame transformation so no input can
    // fall through while the desktop is being enclosed or released.
    MouseArea {
        id: stageInputShield
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        preventStealing: true
        onPressed: event => event.accepted = true
        onReleased: event => event.accepted = true
        onClicked: event => event.accepted = true
        onWheel: wheel => wheel.accepted = true
    }

    // The desktop recedes while the rigid enclosure is moving. This keeps the
    // eye on the shell geometry instead of whatever application happens to be
    // visible behind it. The dim is state-driven and disappears as Stage takes
    // ownership of the final plane.
    Rectangle {
        z: 0.5
        anchors.fill: parent
        color: "black"
        visible: !root.quietMotion && root.transitionProgress > 0.001 && root.transitionProgress < 0.999
        opacity: (0.05 + root.frameGrip * 0.28) * (1 - root.stageReveal * 0.72)
    }

    // The Stage plane is already in final desktop coordinates. During entry the
    // perimeter contracts as a rigid enclosure, briefly isolates a compact
    // rounded aperture, then releases while Stage resolves behind it. Closing
    // runs the same structural transformation in reverse.
    Item {
        id: stagePlane
        z: 1
        anchors.fill: parent
        opacity: root.stageReveal
        scale: 0.966 + 0.034 * root.stageReveal
        transformOrigin: Item.Center

        Rectangle {
            anchors.fill: parent
            color: root.stageMaterialAt(0.5, 0.94)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.stageMaterialAt(0.0, 0.96) }
                GradientStop { position: 0.5; color: root.stageMaterialAt(0.5, 0.94) }
                GradientStop { position: 1.0; color: root.stageMaterialAt(1.0, 0.96) }
            }
        }

        Item {
            id: sceneContent
            anchors.fill: parent
            opacity: root.contentReveal
            transform: [
                Translate {
                    x: root.experienceVector.x * Math.min(86, sceneContent.width * 0.07) * (1 - root.experienceReveal)
                    y: (14 * (1 - root.contentReveal))
                        + root.experienceVector.y * Math.min(70, sceneContent.height * 0.08) * (1 - root.experienceReveal)
                },
                Scale {
                    origin.x: sceneContent.width * root.experienceOrigin.x
                    origin.y: sceneContent.height * root.experienceOrigin.y
                    xScale: (0.982 + 0.018 * root.contentReveal) * (0.965 + 0.035 * root.experienceReveal)
                    yScale: (0.982 + 0.018 * root.contentReveal) * (0.965 + 0.035 * root.experienceReveal)
                }
            ]

            Rectangle {
                id: stagePerimeterFrame
                anchors.fill: parent
                anchors.margins: 0
                radius: 0
                color: "transparent"
                border.width: 1
                border.color: root.stageFrameAt(0.5, 0.42)
            }
                Rectangle {
                    id: header
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.topMargin: 12
                    width: Math.max(1, Math.min(parent.width - navigationHeader.width - 36,
                        Math.max(180, Math.min(640,
                            Math.max(stageStatusTitle.implicitWidth, stageStatusSubtitle.implicitWidth) + 60))))
                    height: 48
                    radius: 13
                    color: root.stageMaterialAt(0.5, 0.76)
                    border.width: 1
                    border.color: root.stageFrameAt(0.5, 0.18)

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            id: stageHomeButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 30
                            radius: 9
                            color: root.experience === "home"
                                ? root.stageFrameAt(0.12, 0.16)
                                : stageHomeMouse.containsMouse
                                    ? root.theme.withAlpha(root.theme.text, 0.055)
                                    : "transparent"
                            border.width: root.experience === "home" ? 1 : 0
                            border.color: root.stageFrameAt(0.12, 0.42)
                            Text {
                                anchors.centerIn: parent
                                text: root.theme.drawer.icons.hub
                                color: root.experience === "home"
                                    ? root.theme.wallpaperFrameAt(0.12) : root.theme.drawer.text
                                font.family: root.theme.drawer.iconFont
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: stageHomeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.controller.showExperience("home")
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(1, Math.min(
                                Math.max(stageStatusTitle.implicitWidth, stageStatusSubtitle.implicitWidth),
                                parent.width - stageHomeButton.width - parent.spacing))
                            spacing: 1
                            Text {
                                id: stageStatusTitle
                                width: parent.width
                                text: "COLLECTIVE STAGE  ·  " + root.experienceTitle
                                color: root.theme.drawer.text
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.0
                                elide: Text.ElideRight
                            }
                            Text {
                                id: stageStatusSubtitle
                                width: parent.width
                                text: root.screenName + " · " + root.theme.sceneLabel(root.theme.sceneMode)
                                    + " scene · " + (root.niri && root.niri.compositorName === "Niri"
                                        ? "native Niri Overview remains separate"
                                        : (root.niri ? root.niri.compositorName + " session" : "Wayland session"))
                                color: root.theme.drawer.muted
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Rectangle {
                    id: navigationHeader
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 12
                    anchors.topMargin: 12
                    width: Math.min(parent.width - 32, navRow.implicitWidth + 20)
                    height: 48
                    radius: 13
                    color: root.stageMaterialAt(0.5, 0.76)
                    border.width: 1
                    border.color: root.stageFrameAt(0.5, 0.18)

                    Row {
                                                id: navRow
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Repeater {
                                                    model: [
                                                        {id: "home", icon: root.theme.drawer.icons.hub, label: "Home", position: 0.12},
                                                        {id: "diorama", icon: root.theme.drawer.icons.workspace, label: "Diorama", position: 0.30},
                                                        {id: "game", icon: root.theme.drawer.icons.gaming, label: "Game", position: 0.46},
                                                        {id: "music", icon: root.theme.drawer.icons.media, label: "Music", position: 0.62},
                                                        {id: "timeline", icon: root.theme.drawer.icons.calendar, label: "Timeline", position: 0.74},
                                                        {id: "recorder", icon: root.theme.drawer.icons.activity, label: "Recorder", position: 0.86},
                                                        {id: "observatory", icon: root.theme.drawer.icons.settings, label: "Observe", position: 0.94}
                                                    ]
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: modelData.id === "timeline" || modelData.id === "recorder" || modelData.id === "observatory" ? 88 : 72; height: 31; radius: 9
                                                        color: root.experience === modelData.id
                                                            ? root.stageFrameAt(modelData.position, 0.14)
                                                            : navMouse.containsMouse
                                                                ? root.theme.withAlpha(root.theme.text, 0.055)
                                                                : "transparent"
                                                        border.width: root.experience === modelData.id ? 1 : 0
                                                        border.color: root.stageFrameAt(modelData.position, 0.42)
                                                        Row {
                                                            anchors.centerIn: parent
                                                            spacing: 5
                                                            Text {
                                                                text: modelData.icon
                                                                color: root.experience === modelData.id
                                                                    ? root.theme.wallpaperFrameAt(modelData.position)
                                                                    : root.theme.drawer.text
                                                                font.family: root.theme.drawer.iconFont
                                                                font.pixelSize: 10
                                                            }
                                                            Text {
                                                                text: modelData.label
                                                                color: root.theme.drawer.text
                                                                font.family: root.theme.drawer.labelFont
                                                                font.pixelSize: 9
                                                            }
                                                        }
                                                        MouseArea {
                                                            id: navMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.controller.showExperience(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                }

                Item {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: header.bottom
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 34
                    anchors.rightMargin: 34
                    anchors.topMargin: 18
                    anchors.bottomMargin: 30

                    // Non-Music experiences remain replaceable. Music is loaded by a
                    // separate persistent loader so an embedded libmpv session can keep
                    // playing when Stage closes or the user visits another Stage room.
                    Loader {
                        id: primaryLoader
                        anchors.fill: parent
                        active: root.experience !== "music"
                        visible: active
                        asynchronous: false
                        sourceComponent: root.experience === "diorama" ? dioramaComponent
                            : root.experience === "game" ? gameComponent
                            : root.experience === "timeline" ? timelineComponent
                            : root.experience === "recorder" ? recorderComponent
                            : root.experience === "observatory" ? observatoryComponent : homeComponent
                    }

                    Loader {
                        id: musicLoader
                        anchors.fill: parent
                        active: root.experience === "music"
                            || (!!root.controller && root.controller.mediaSessionActive)
                        visible: root.experience === "music"
                        asynchronous: false
                        sourceComponent: musicComponent
                    }
                }

        }
    }

    // v4.8.0-r8: continuous shell-to-Stage enclosure transformation.
    //
    // The shell surface stays mapped while this proxy takes over its silhouette.
    // The aperture keeps the shell's rounded-corner language for the complete
    // transform, so open/close no longer flickers between rounded and chamfered
    // geometry. Only the aperture position/size changes; the structure stays rigid.
    Canvas {
        id: convergenceFrame
        z: 3
        anchors.fill: parent
        visible: !root.quietMotion && root.transitionProgress > 0.001 && root.transitionProgress < 0.999
        opacity: root.convergenceOpacity
        antialiasing: true

        function aperturePath(ctx, inset) {
            const left = root.apertureLeft + inset
            const right = root.apertureRight - inset
            const top = root.apertureTop + inset
            const bottom = root.apertureBottom - inset
            const radius = Math.max(0, Math.min(root.apertureRadius - inset,
                                                (right - left) * 0.22,
                                                (bottom - top) * 0.22))
            ctx.moveTo(left + radius, top)
            ctx.lineTo(right - radius, top)
            ctx.quadraticCurveTo(right, top, right, top + radius)
            ctx.lineTo(right, bottom - radius)
            ctx.quadraticCurveTo(right, bottom, right - radius, bottom)
            ctx.lineTo(left + radius, bottom)
            ctx.quadraticCurveTo(left, bottom, left, bottom - radius)
            ctx.lineTo(left, top + radius)
            ctx.quadraticCurveTo(left, top, left + radius, top)
            ctx.closePath()
        }

        function fillRailPanels(ctx, fillStyle) {
            const left = root.apertureLeft
            const right = root.apertureRight
            const top = root.apertureTop
            const bottom = root.apertureBottom
            const radius = root.apertureRadius
            ctx.fillStyle = fillStyle

            // Four rigid panels translate inward while the opening retains the
            // same rounded language as Collective's normal desktop enclosure.
            ctx.fillRect(0, 0, width, top)
            ctx.fillRect(0, bottom, width, Math.max(0, height - bottom))
            ctx.fillRect(0, top, left, Math.max(0, bottom - top))
            ctx.fillRect(right, top, Math.max(0, width - right), Math.max(0, bottom - top))

            // Fill only the material outside each rounded aperture corner.
            const corners = [
                [left, top, left + radius, top, left, top + radius],
                [right, top, right - radius, top, right, top + radius],
                [right, bottom, right, bottom - radius, right - radius, bottom],
                [left, bottom, left + radius, bottom, left, bottom - radius]
            ]
            for (let i = 0; i < corners.length; ++i) {
                const c = corners[i]
                ctx.beginPath()
                ctx.moveTo(c[0], c[1])
                ctx.lineTo(c[2], c[3])
                ctx.quadraticCurveTo(c[0], c[1], c[4], c[5])
                ctx.closePath()
                ctx.fill()
            }
        }

        function strokeAperture(ctx, inset, alpha, lineWidth) {
            ctx.strokeStyle = root.stageFrameAt(0.5, alpha)
            ctx.lineWidth = lineWidth
            ctx.beginPath()
            convergenceFrame.aperturePath(ctx, inset)
            ctx.stroke()
        }

        function drawLockTicks(ctx) {
            const lock = root.clamp((root.frameGrip - 0.38) / 0.62)
            if (lock <= 0)
                return

            const left = root.apertureLeft
            const right = root.apertureRight
            const top = root.apertureTop
            const bottom = root.apertureBottom
            const midX = (left + right) / 2
            const midY = (top + bottom) / 2
            const tick = 9 + 10 * lock
            ctx.lineWidth = 1 + 0.8 * lock
            ctx.strokeStyle = root.theme
                ? root.theme.withAlpha(root.theme.goldLight, 0.12 + lock * 0.44)
                : "rgba(196,164,107,0.46)"

            const segments = [
                [midX - tick, top, midX + tick, top],
                [midX - tick, bottom, midX + tick, bottom],
                [left, midY - tick, left, midY + tick],
                [right, midY - tick, right, midY + tick]
            ]
            for (let i = 0; i < segments.length; ++i) {
                const segment = segments[i]
                ctx.beginPath()
                ctx.moveTo(segment[0], segment[1])
                ctx.lineTo(segment[2], segment[3])
                ctx.stroke()
            }
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (width <= 0 || height <= 0)
                return

            const material = ctx.createLinearGradient(0, 0, width, 0)
            material.addColorStop(0.0, root.stageMaterialAt(0.0, 0.99))
            material.addColorStop(0.5, root.stageMaterialAt(0.5, 0.985))
            material.addColorStop(1.0, root.stageMaterialAt(1.0, 0.99))
            convergenceFrame.fillRailPanels(ctx, material)

            convergenceFrame.strokeAperture(ctx, 0,
                0.34 + root.frameGrip * 0.44,
                1.0 + root.frameGrip * 0.8)
            convergenceFrame.strokeAperture(ctx, -6,
                0.06 + root.frameGrip * 0.15,
                0.7)
            convergenceFrame.drawLockTicks(ctx)
        }

        Connections {
            target: root
            function onFrameGripChanged() { convergenceFrame.requestPaint() }
            function onApertureRadiusChanged() { convergenceFrame.requestPaint() }
            function onLeftCenterReachChanged() { convergenceFrame.requestPaint() }
            function onTopCenterReachChanged() { convergenceFrame.requestPaint() }
            function onWidthChanged() { convergenceFrame.requestPaint() }
            function onHeightChanged() { convergenceFrame.requestPaint() }
        }

        Component.onCompleted: requestPaint()
    }

    Component {
        id: homeComponent
        StageHome {
            controller: root.controller
            niri: root.niri
            theme: root.theme
            settings: root.settings
            screenWidth: root.width
            screenHeight: root.height
        }
    }
    Component {
        id: dioramaComponent
        DioramaView {
            controller: root.controller
            niri: root.niri
            theme: root.theme
            settings: root.settings
            screenWidth: root.width
            screenHeight: root.height
        }
    }
    Component {
        id: gameComponent
        GameRoom {
            controller: root.controller
            niri: root.niri
            theme: root.theme
            settings: root.settings
        }
    }
    Component {
        id: musicComponent
        MusicRoom {
            controller: root.controller
            theme: root.theme
            settings: root.settings
        }
    }
    Component {
        id: timelineComponent
        TimelineView {
            controller: root.controller
            theme: root.theme
        }
    }
    Component {
        id: recorderComponent
        FlightRecorderView {
            controller: root.controller
            theme: root.theme
        }
    }
    Component {
        id: observatoryComponent
        RuleObservatory {
            controller: root.controller
            niri: root.niri
            theme: root.theme
            settings: root.settings
        }
    }
}
