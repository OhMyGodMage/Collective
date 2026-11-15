import QtQuick
import Quickshell
import "../panels"

// Collective v2.6 top-drawer controller/content host.
//
// This is an Item inside the one full-screen ShellSurface, not another window.
// ShellSurface paints the native blob and owns the matching dynamic input mask;
// this component owns only geometry, sequencing and controls.
Item {
    id: root

    property var theme
    property var stats
    property var barWindow
    property var deformationMatrix

    property string activeKind: ""
    property string pendingKind: ""
    property bool windowVisible: false
    property bool busy: false

    // 0 = retracted into the bar, 1 = fully expanded.
    property real morph: 0
    property real contentOpacity: 0

    property real originCenter: 0
    property real originWidth: 28
    property real originHeight: 26
    property real pendingCenter: 0
    property real pendingWidth: 28
    property real pendingHeight: 26

    function compactDimension(value, scale, minimum) {
        return Math.max(minimum, Math.round(value * scale))
    }

    function widthFor(kind) {
        const value = kind === "hub" ? 380
            : kind === "lab" ? 460
            : kind === "profile" ? 376
            : kind === "connectivity" ? 390
            : kind === "audio" ? 390
            : kind === "media" ? 420
            : kind === "window" ? 440
            : kind === "calendar" ? 340
            : kind === "system" ? 376
            : kind === "storage" ? 344
            : kind === "theme" ? 400
            : 320
        return kind === "window" ? value : root.compactDimension(value, 0.82, 260)
    }

    function heightFor(kind) {
        const value = kind === "hub" ? 780
            : kind === "lab" ? 730
            : kind === "profile" ? 250
            : kind === "connectivity" ? 640
            : kind === "audio" ? 640
            : kind === "media" ? 620
            : kind === "window" ? 340
            : kind === "calendar" ? 390
            : kind === "system" ? 420
            : kind === "storage" ? 292
            : kind === "theme" ? 640
            : 220
        return kind === "window" ? value : root.compactDimension(value, 0.78, 190)
    }

    readonly property real panelTop: theme ? theme.barHeight : 34
    readonly property real attachmentDepth: theme && theme.settings
        ? theme.settings.drawerAttachmentDepth : 16
    readonly property real sideMargin: theme && theme.settings
        ? theme.settings.drawerSideMargin : 18
    readonly property int contentDelayMs: theme && theme.settings
        ? theme.settings.drawerContentDelayMs : 95
    readonly property int contentRevealDelayMs: root.theme && root.theme.motion
        && root.theme.motion.enabled
            ? Math.max(0, Math.min(root.contentDelayMs, Math.round(root.theme.motion.spatial * 0.30)))
            : 0
    // The center shelf is drawn four pixels beyond the centerModules row.
    // Use that same outer material boundary for the continuous window shape.
    readonly property real windowShelfX: root.theme ? root.theme.centerZoneX - 4 : root.originCenter - (root.originWidth + 8) / 2
    readonly property real windowShelfWidth: root.theme ? root.theme.centerZoneWidth + 8 : root.originWidth + 8
    readonly property real desiredWidth: root.activeKind === "window"
        ? root.windowShelfWidth
        : Math.max(1, Math.min(root.widthFor(activeKind),
            Math.max(1, root.width - root.sideMargin * 2)))
    readonly property int desiredHeight: Math.max(1, Math.min(
        root.activeKind === "window" && windowPanel.implicitHeight > 0
            ? Math.ceil(windowPanel.implicitHeight + contentHost.padding * 2)
            : root.heightFor(root.activeKind),
        Math.max(1, root.height - root.panelTop - root.sideMargin)))

    // Edge attachment uses the exact inner boundary of ShellSurface's
    // material frame plus its outline stroke. The material drawer and expanded
    // outline drawer therefore meet their respective frame contours with the
    // same one-pixel overlap instead of two different SDF merge gaps.
    readonly property real rawFinalPanelX: root.activeKind === "window"
        ? root.windowShelfX : root.originCenter - root.desiredWidth / 2
    readonly property bool leftRailClamped: root.rawFinalPanelX <= root.sideMargin
    readonly property bool rightRailClamped: root.activeKind === "media"
        ? root.originCenter >= root.width / 2
        : root.rawFinalPanelX >= root.width - root.desiredWidth - root.sideMargin
    readonly property real finalPanelX: root.activeKind === "window"
        ? root.windowShelfX
        : root.activeKind === "hub" || root.leftRailClamped
            ? root.edgeSafetyMargin
            : root.rightRailClamped
                ? root.width - root.desiredWidth - root.edgeSafetyMargin
                : root.rawFinalPanelX

    // v3.8.24 restores the edge-safe shared-blob choreography first proven in
    // v3.8.18. The Hub lives close to the physical left edge, so its collapsed
    // seed must never begin outside the visible inner-frame budget.
    readonly property real edgeSafetyMargin: theme && theme.settings
        ? (theme.settings.frameEnabled
            ? Math.max(0, theme.settings.frameThickness - 6)
                + Math.max(0, theme.settings.frameOutlineWidth)
            : 0)
        : 3
    // The center shelf is eight pixels wider than the module row. Seed the
    // window drawer from that same outer width so its sides do not pinch inward
    // between the shelf and the expanded panel.
    readonly property real collapsedWidth: root.activeKind === "window"
        ? root.windowShelfWidth : root.originWidth
    readonly property real rawCollapsedX: root.activeKind === "window"
        ? root.windowShelfX : root.originCenter - root.collapsedWidth / 2
    readonly property real collapsedX: root.activeKind === "window"
        ? root.windowShelfX
        : Math.max(root.edgeSafetyMargin,
            Math.min(root.width - root.collapsedWidth - root.edgeSafetyMargin, root.rawCollapsedX))
    readonly property real bodyX: root.activeKind === "window"
        ? root.windowShelfX
        : root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph
    readonly property real bodyY: root.panelTop
    readonly property real bodyWidth: root.activeKind === "window"
        ? root.windowShelfWidth
        : root.collapsedWidth + (root.desiredWidth - root.collapsedWidth) * root.morph
    readonly property real bodyHeight: Math.max(0, root.desiredHeight * root.morph)
    readonly property real bodyRadius: (theme ? theme.radius : 6) + (12 - (theme ? theme.radius : 6)) * root.morph

    // Keep the top drawer in the SAME material BlobGroup, but budget its elastic
    // horizontal allowance against both inner-frame edges. This retains native
    // deformation without allowing surfaceX to go negative at mid-morph.
    readonly property real deformPhase: Math.sin(Math.PI * Math.max(0, Math.min(1, root.morph)))
    readonly property real requestedDeformHalf: root.desiredWidth * 0.10 * root.deformPhase
    readonly property real leftDeformRoom: Math.max(0, root.bodyX - root.edgeSafetyMargin)
    readonly property real rightDeformRoom: Math.max(0,
        root.width - root.edgeSafetyMargin - (root.bodyX + root.bodyWidth))
    // A drawer attached to either shell rail must not grow a horizontal wing.
    // The shared SDF already supplies the organic join; extra width here creates a
    // second moving silhouette at the Hub edge. Interior drawers keep the allowance.
    readonly property bool edgeAttached: root.finalPanelX <= root.sideMargin + root.edgeSafetyMargin
        || root.finalPanelX + root.desiredWidth >= root.width - root.sideMargin - root.edgeSafetyMargin
    // The centered window drawer should grow from the complete module row without elastic side wings; those wings distort its upper frame join.
    readonly property real safeDeformHalf: root.edgeAttached || root.activeKind === "window" ? 0 : Math.max(0, Math.min(
        root.requestedDeformHalf, root.leftDeformRoom, root.rightDeformRoom))
    readonly property real surfaceX: root.bodyX - root.safeDeformHalf
    readonly property real surfaceWidth: root.bodyWidth + root.safeDeformHalf * 2
    readonly property real surfaceY: root.bodyY - root.attachmentDepth * root.morph
    readonly property real surfaceHeight: root.bodyHeight + root.attachmentDepth * root.morph

    signal requestFullMixer()

    anchors.fill: parent

    function geometryFor(item) {
        if (!item || !root.barWindow) {
            return {
                center: root.width / 2,
                width: 28,
                height: root.theme ? root.theme.moduleHeight : 26
            }
        }

        const point = root.barWindow.itemPosition(item)
        return {
            center: point.x + item.width / 2,
            width: item.width,
            height: item.height
        }
    }

    function setOrigin(item) {
        const g = root.geometryFor(item)
        root.originCenter = g.center
        root.originWidth = g.width
        root.originHeight = g.height
    }

    function stagePending(kind, item) {
        const g = root.geometryFor(item)
        root.pendingKind = kind
        root.pendingCenter = g.center
        root.pendingWidth = g.width
        root.pendingHeight = g.height
    }

    function commitPending() {
        root.activeKind = root.pendingKind
        root.originCenter = root.pendingCenter
        root.originWidth = root.pendingWidth
        root.originHeight = root.pendingHeight
        root.pendingKind = ""
    }

    function openInitial(kind, item) {
        root.setOrigin(item)
        root.activeKind = kind
        root.pendingKind = ""
        root.windowVisible = true
        root.busy = true
        root.morph = 0
        root.contentOpacity = 0
        Qt.callLater(() => root.focusActivePanel())
        openSequence.restart()
    }

    function switchTo(kind, item) {
        if (!root.windowVisible) {
            root.openInitial(kind, item)
            return
        }

        if (root.activeKind === kind && !root.busy) {
            root.closeHost()
            return
        }

        root.stagePending(kind, item)
        if (root.busy)
            return

        root.busy = true
        switchSequence.restart()
    }

    function toggle(kind, item) { root.switchTo(kind, item) }

    function open(kind, item) {
        if (root.windowVisible && root.activeKind === kind)
            return
        root.switchTo(kind, item)
    }

    function switchFromCurrent(kind) {
        root.stagePending(kind, null)
        root.pendingCenter = root.originCenter
        root.pendingWidth = root.originWidth
        root.pendingHeight = root.originHeight
        if (!root.busy) {
            root.busy = true
            switchSequence.restart()
        }
    }

    function focusActivePanel() {
        // DrawerPage requests focus when its visible flag changes, but that can
        // happen before the compositor has applied the layer-shell keyboard
        // mode. Re-request it from the active panel after the host is mapped.
        for (const child of contentHost.children) {
            if (child && child.visible && child.enabled && child.forceActiveFocus) {
                child.forceActiveFocus()
                return
            }
        }
    }

    function closeHost() {
        if (!root.windowVisible)
            return

        root.pendingKind = ""
        openSequence.stop()
        switchSequence.stop()
        closeSequence.stop()
        root.busy = true
        closeSequence.restart()
    }

    SequentialAnimation {
        id: openSequence

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "morph"
                to: 1
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                PauseAnimation { duration: root.contentRevealDelayMs }
                NumberAnimation {
                    target: root
                    property: "contentOpacity"
                    to: 1
                    duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                root.busy = false
                Qt.callLater(() => root.focusActivePanel())
                if (root.pendingKind.length > 0 && root.pendingKind !== root.activeKind) {
                    root.busy = true
                    switchSequence.restart()
                }
            }
        }
    }

    // Switching keeps the Caelestia-like principle that geometry and content
    // are separate: content disappears first, the surface retracts to the bar,
    // source changes while fully collapsed, then the new surface grows out.
    SequentialAnimation {
        id: switchSequence

        NumberAnimation {
            target: root
            property: "contentOpacity"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.InCubic
        }

        NumberAnimation {
            target: root
            property: "morph"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
            easing.type: Easing.InCubic
        }

        ScriptAction {
            script: {
                if (root.pendingKind.length > 0)
                    root.commitPending()
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "morph"
                to: 1
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                PauseAnimation { duration: root.contentRevealDelayMs }
                NumberAnimation {
                    target: root
                    property: "contentOpacity"
                    to: 1
                    duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                root.busy = false
                Qt.callLater(() => root.focusActivePanel())
                if (root.pendingKind.length > 0 && root.pendingKind !== root.activeKind) {
                    root.busy = true
                    switchSequence.restart()
                }
            }
        }
    }

    SequentialAnimation {
        id: closeSequence

        NumberAnimation {
            target: root
            property: "contentOpacity"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.InCubic
        }

        NumberAnimation {
            target: root
            property: "morph"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
            easing.type: Easing.InCubic
        }

        ScriptAction {
            script: {
                root.contentOpacity = 0
                if (root.pendingKind.length > 0) {
                    // A click during retraction is the next requested drawer.
                    root.commitPending()
                    root.busy = true
                    openSequence.restart()
                } else {
                    root.windowVisible = false
                    root.activeKind = ""
                    root.busy = false
                }
            }
        }
    }

    // Content stays at its natural final geometry. Only its clipping viewport
    // changes while the shell surface grows around it.
    // Match the transformed item's local bounds to BlobRect exactly. This is
    // how Caelestia keeps content and native material on the same deformation
    // matrix without applying a matrix around the wrong centre.
    Item {
        id: deformationHost
        x: root.surfaceX
        y: root.surfaceY
        width: root.surfaceWidth
        height: root.surfaceHeight
        visible: root.windowVisible
        transform: Matrix4x4 {
            matrix: root.deformationMatrix
        }

        Item {
            id: bodyClip
            x: root.bodyX - deformationHost.x
            y: root.bodyY - deformationHost.y
            width: root.bodyWidth
            height: root.bodyHeight
            clip: true

            Item {
                id: contentHost
                readonly property int padding: root.theme ? root.theme.drawer.padding : 16
                x: root.finalPanelX - root.bodyX + padding
                width: Math.max(0, root.desiredWidth - padding * 2)
                height: Math.max(0, root.desiredHeight - padding * 2)
                opacity: root.contentOpacity
                y: padding + (1 - root.contentOpacity) * 8

                Behavior on y {
                    NumberAnimation {
                        duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
                        easing.type: Easing.OutCubic
                    }
                }

                HubPanel {
                    anchors.fill: parent
                    theme: root.theme
                    stats: root.stats
                    visible: root.activeKind === "hub"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                    onProfileRequested: root.switchFromCurrent("profile")
                    onMediaRequested: root.switchFromCurrent("media")
                    onPanelRequested: kind => root.switchFromCurrent(kind)
                }

                ConfigurationLab {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "lab"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                PowerProfilePanel {
                    anchors.fill: parent
                    theme: root.theme
                    stats: root.stats
                    visible: root.activeKind === "profile"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                SystemPanel {
                    anchors.fill: parent
                    theme: root.theme
                    stats: root.stats
                    visible: root.activeKind === "system"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                ThemeStudioPanel {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "theme"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                StoragePanel {
                    anchors.fill: parent
                    theme: root.theme
                    stats: root.stats
                    visible: root.activeKind === "storage"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                CalendarPanel {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "calendar"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                MediaPanel {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "media"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                ConnectivityPanel {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "connectivity"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                WindowPanel {
                    id: windowPanel
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "window"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()
                }

                AudioPanel {
                    anchors.fill: parent
                    theme: root.theme
                    visible: root.activeKind === "audio"
                    enabled: visible && root.contentOpacity > 0.5
                    onCloseRequested: root.closeHost()

                    onRequestFullMixer: {
                        root.closeHost()
                        root.requestFullMixer()
                    }
                }
            }
        }
    }
}
