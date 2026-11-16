import QtQuick
import Quickshell
import "modules"
import "components"
import "services"

Item {
    id: root


    // v3.9.3: passive wallpaper palette bridge for ordinary module styling.
    // Empty screenName intentionally follows the first/only output; the property is
    // exposed so a future multi-output Bar host can wire its explicit output name.
    property string wallpaperPaletteScreenName: ""

    WallpaperPalette {
        id: moduleWallpaperPalette
        screenName: root.wallpaperPaletteScreenName
        passive: true
    }
    readonly property var wallpaperPalette: moduleWallpaperPalette
    property var compositor
    property var quickSettings
    property var stats
    property var settings
    property var stageController: null
    property var barWindow
    property var popoutHost
    property string screenName: ""

    Motion {
        id: motionTokens
        settings: root.settings
    }

    readonly property var motion: motionTokens
    DrawerTokens { id: drawerTokens; theme: root }
    readonly property var drawer: drawerTokens

    SceneController {
        id: sceneControllerObject
        theme: root
    }
    readonly property var sceneController: sceneControllerObject
    readonly property bool profileBusy: powerProfileModule.changing
    readonly property string profileError: powerProfileModule.errorText
    readonly property string sceneMode: root.settings ? root.settings.sceneMode : "normal"
    readonly property bool focusMode: root.sceneMode === "focus"
    readonly property bool gamingMode: root.sceneMode === "gaming"
    readonly property bool mediaMode: root.sceneMode === "media"

    // Independent Living Frame zones. The pointer observer stays on the Bar
    // root so hidden/disabled module rows can still be revealed safely.
    property bool leftZoneRevealed: false
    property bool centerZoneRevealed: false
    property bool rightZoneRevealed: false
    property bool leftZonePointerInside: false
    property bool centerZonePointerInside: false
    property bool rightZonePointerInside: false
    // A dismissed zone stays closed while the pointer remains over it. This
    // prevents a window launch/focus action from immediately re-triggering hover.
    property string dismissedZone: ""

    readonly property string activeDrawerKind: root.popoutHost && root.popoutHost.windowVisible
        ? String(root.popoutHost.activeKind || "") : ""
    readonly property bool leftZonePinned: ["theme", "storage", "system", "connectivity", "profile"].indexOf(root.activeDrawerKind) >= 0
    readonly property bool centerZonePinned: ["calendar", "window"].indexOf(root.activeDrawerKind) >= 0
    readonly property bool rightZonePinned: ["media", "audio"].indexOf(root.activeDrawerKind) >= 0

    // Public geometry/state consumed by ShellSurface's shared SDF material.
    readonly property bool leftZoneActive: root.leftZoneRevealed || root.leftZonePinned
    readonly property bool centerZoneActive: root.centerZoneRevealed || root.centerZonePinned
    readonly property bool rightZoneActive: root.rightZoneRevealed || root.rightZonePinned
    readonly property real leftZoneX: leftModules.x
    readonly property real leftZoneWidth: leftModules.width
    // Derive shelf height from the actual module rows rather than assuming the
    // configured token covers every module's current implicit geometry.
    readonly property real zoneModuleHeight: Math.max(
        leftModules.implicitHeight, centerModules.implicitHeight, rightModules.implicitHeight)
    readonly property real centerZoneX: centerModules.x
    readonly property real centerZoneWidth: centerModules.width
    readonly property real rightZoneX: rightModules.x
    readonly property real rightZoneWidth: rightModules.width

    function updateZoneHover(x, y) {
        const inBar = y >= 0 && y <= root.barHeight
        const inLeft = inBar && x >= leftModules.x && x <= leftModules.x + leftModules.width
        const inCenter = inBar && x >= centerModules.x && x <= centerModules.x + centerModules.width
        const inRight = inBar && x >= rightModules.x && x <= rightModules.x + rightModules.width
        let selected = ""
        let nearestDistance = Number.POSITIVE_INFINITY

        if (inLeft) {
            selected = "left"
            nearestDistance = Math.abs(x - (leftModules.x + leftModules.width / 2))
        }
        if (inCenter) {
            const distance = Math.abs(x - (centerModules.x + centerModules.width / 2))
            if (distance < nearestDistance) {
                selected = "center"
                nearestDistance = distance
            }
        }
        if (inRight) {
            const distance = Math.abs(x - (rightModules.x + rightModules.width / 2))
            if (distance < nearestDistance)
                selected = "right"
        }

        if (root.dismissedZone.length > 0) {
            if (selected === root.dismissedZone) {
                setZonePointer("left", false)
                setZonePointer("center", false)
                setZonePointer("right", false)
                return
            }
            root.dismissedZone = ""
        }

        // Compact outputs can place zone bounds close together. Reveal only the
        // nearest zone when bounds overlap, rather than exposing two clusters.
        setZonePointer("left", selected === "left")
        setZonePointer("center", selected === "center")
        setZonePointer("right", selected === "right")
    }

    function setZonePointer(zone, inside) {
        if (zone === "left") {
            leftZonePointerInside = inside
            if (inside) {
                leftZoneClose.stop()
                if (!leftZoneRevealed && !leftZoneReveal.running) leftZoneReveal.start()
            } else {
                leftZoneReveal.stop()
                if (leftZoneRevealed && !leftZonePinned && !leftZoneClose.running) leftZoneClose.start()
            }
        } else if (zone === "center") {
            centerZonePointerInside = inside
            if (inside) {
                centerZoneClose.stop()
                if (!centerZoneRevealed && !centerZoneReveal.running) centerZoneReveal.start()
            } else {
                centerZoneReveal.stop()
                if (centerZoneRevealed && !centerZonePinned && !centerZoneClose.running) centerZoneClose.start()
            }
        } else {
            rightZonePointerInside = inside
            if (inside) {
                rightZoneClose.stop()
                if (!rightZoneRevealed && !rightZoneReveal.running) rightZoneReveal.start()
            } else {
                rightZoneReveal.stop()
                if (rightZoneRevealed && !rightZonePinned && !rightZoneClose.running) rightZoneClose.start()
            }
        }
    }


    function dismissModuleZone(zone) {
        root.dismissedZone = zone
        if (zone === "left") {
            leftZonePointerInside = false
            leftZoneReveal.stop()
            leftZoneClose.stop()
            leftZoneRevealed = false
        } else if (zone === "center") {
            centerZonePointerInside = false
            centerZoneReveal.stop()
            centerZoneClose.stop()
            centerZoneRevealed = false
        } else if (zone === "right") {
            rightZonePointerInside = false
            rightZoneReveal.stop()
            rightZoneClose.stop()
            rightZoneRevealed = false
        }
    }

    function dismissHoveredModuleZone() {
        if (leftZonePointerInside || leftZoneRevealed) {
            if (!root.leftZonePinned) root.dismissModuleZone("left")
        } else if (centerZonePointerInside || centerZoneRevealed) {
            if (!root.centerZonePinned) root.dismissModuleZone("center")
        } else if (rightZonePointerInside || rightZoneRevealed) {
            if (!root.rightZonePinned) root.dismissModuleZone("right")
        }
    }

    Connections {
        target: root.compositor
        function onWindowOpenedEvent(id, appId, title) { root.dismissHoveredModuleZone() }
        function onWindowFocusEvent(id, appId, title) { root.dismissHoveredModuleZone() }
    }

    HoverHandler {
        id: zonePointer
        onPointChanged: root.updateZoneHover(point.position.x, point.position.y)
        onHoveredChanged: if (!hovered) root.updateZoneHover(-1, -1)
    }

    Timer {
        id: leftZoneReveal
        interval: 65
        repeat: false
        onTriggered: if (root.leftZonePointerInside) root.leftZoneRevealed = true
    }
    Timer {
        id: centerZoneReveal
        interval: 65
        repeat: false
        onTriggered: if (root.centerZonePointerInside) root.centerZoneRevealed = true
    }
    Timer {
        id: rightZoneReveal
        interval: 65
        repeat: false
        onTriggered: if (root.rightZonePointerInside) root.rightZoneRevealed = true
    }
    Timer {
        id: leftZoneClose
        interval: 180
        repeat: false
        onTriggered: if (!root.leftZonePointerInside && !root.leftZonePinned) root.leftZoneRevealed = false
    }
    Timer {
        id: centerZoneClose
        interval: 180
        repeat: false
        onTriggered: if (!root.centerZonePointerInside && !root.centerZonePinned) root.centerZoneRevealed = false
    }
    Timer {
        id: rightZoneClose
        interval: 180
        repeat: false
        onTriggered: if (!root.rightZonePointerInside && !root.rightZonePinned) root.rightZoneRevealed = false
    }

    onActiveDrawerKindChanged: {
        // Wait for derived pinned properties to reflect the new drawer state.
        Qt.callLater(() => {
            if (leftZonePinned) { leftZoneClose.stop(); leftZoneRevealed = true }
            else if (!leftZonePointerInside && leftZoneRevealed) leftZoneClose.restart()

            if (centerZonePinned) { centerZoneClose.stop(); centerZoneRevealed = true }
            else if (!centerZonePointerInside && centerZoneRevealed) centerZoneClose.restart()

            if (rightZonePinned) { rightZoneClose.stop(); rightZoneRevealed = true }
            else if (!rightZonePointerInside && rightZoneRevealed) rightZoneClose.restart()
        })
    }

    // Context OSD state is owned by the bar so modules can publish transient
    // feedback without creating independent windows or polling services.
    property string osdKind: ""
    property string osdIcon: ""
    property string osdLabel: ""
    property real osdValue: -1
    property real osdOriginX: -1
    property int osdSerial: 0
    property int osdDuration: 1350
    property string osdSeverity: "informational"
    property string osdDetail: ""
    property int osdPriority: 0
    property double osdPriorityUntil: 0
    property var attentionEvent: ({})
    property int attentionSerial: 0
    property int activitySerial: 0
    readonly property bool quietMotion: root.gamingMode || !root.motion.enabled
        || !!(root.settings && root.settings.effectiveAttentionPolicy && root.settings.effectiveAttentionPolicy.reduceMotion)
    readonly property string contextApp: collectiveRuntime.activeApp
    readonly property string contextTitle: collectiveRuntime.activeTitle

    function sceneLabel(mode) {
        return mode === "focus" ? "Focus"
            : mode === "gaming" ? "Gaming"
            : mode === "media" ? "Media" : "Normal"
    }

    function sceneIcon(mode) {
        return mode === "focus" ? root.drawer.icons.focus
            : mode === "gaming" ? root.drawer.icons.gaming
            : mode === "media" ? root.drawer.icons.media : root.drawer.icons.normal
    }

    function showQuickOsd(kind, label, value) {
        const icon = kind === "brightness" ? drawer.icons.brightness : kind === "bluetooth" ? drawer.icons.bluetooth
            : kind === "error" ? drawer.icons.warning : drawer.icons.wifi
        const point = connectivityModule.mapToItem(root, connectivityModule.width / 2, 0)
        showOsd(kind, icon, label, value, point.x)
    }
    function openConnectivity() { if (popoutHost) popoutHost.open("connectivity", connectivityModule) }
    function openAudio() { if (popoutHost) popoutHost.open("audio", audioModule) }
    function openMedia() { if (popoutHost) popoutHost.open("media", mediaModule) }
    function openWindow() { if (popoutHost) popoutHost.toggle("window", centerModules) }
    function openHub() { if (popoutHost) popoutHost.open("hub", cornerHub) }
    function openStage(experience, origin, context) {
        if (!stageController) return
        stageController.setOrigin(origin || "shell", context || ({}))
        if (stageController.open(screenName) && experience) stageController.showExperience(experience)
    }
    function openMusicSearch(query) {
        if (!stageController) return
        stageController.setOrigin("media", ({}))
        if (!stageController.open(screenName)) return
        if (String(query || "").trim().length > 0) stageController.setMediaQuery(query)
        stageController.showExperience("music")
    }
    function requestScene(mode) { return root.sceneController ? root.sceneController.setScene(mode) : false }
    function toggleOutputMute() {
        if (audioModule && audioModule.sink && audioModule.sink.audio)
            audioModule.sink.audio.muted = !audioModule.sink.audio.muted
    }
    function toggleInputMute() {
        if (audioModule && audioModule.source && audioModule.source.audio)
            audioModule.source.audio.muted = !audioModule.source.audio.muted
    }

    function showOsd(kind, icon, label, value, originX) {
        return collectiveRuntime.publishOsd(kind, icon, label, value, originX)
    }
    function openLab() { if (popoutHost) popoutHost.open("lab", cornerHub) }
    function commitOsd(kind, icon, label, value, originX) {
        root.osdKind = kind || "status"
        root.osdIcon = icon || ""
        root.osdLabel = label || ""
        root.osdValue = value === undefined ? -1 : Number(value)
        root.osdOriginX = originX === undefined || Number(originX) < 0 ? root.width / 2 : Number(originX)
        root.osdSerial += 1
    }
    function setPowerProfile(profile) { powerProfileModule.setProfile(profile) }

    function withAlpha(value, alpha) {
        return Qt.rgba(value.r, value.g, value.b, alpha)
    }

    // v2.6 exposes the visual tokens through bar.json instead of requiring
    // source edits. Defaults preserve the v2.5.1 opaque plum/white language.
    readonly property color background: root.settings ? root.settings.materialColor : "#130714"

    function wallpaperMixColor(a, b, amount) {
        const t = Math.max(0, Math.min(1, amount))
        return Qt.rgba(a.r + (b.r - a.r) * t,
                       a.g + (b.g - a.g) * t,
                       a.b + (b.b - a.b) * t, 1)
    }

    readonly property bool wallpaperAwareModules: moduleWallpaperPalette.enabled
        && moduleWallpaperPalette.gradientMode !== 0
    readonly property color wallpaperHubMaterial: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.background, moduleWallpaperPalette.materialHubColor,
                                 moduleWallpaperPalette.materialStrength)
        : root.background
    readonly property color wallpaperCenterMaterial: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.background, moduleWallpaperPalette.materialCenterColor,
                                 moduleWallpaperPalette.materialStrength)
        : root.background
    readonly property color wallpaperStatusMaterial: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.background, moduleWallpaperPalette.materialStatusColor,
                                 moduleWallpaperPalette.materialStrength)
        : root.background
    readonly property color wallpaperHubFrame: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.border, moduleWallpaperPalette.hubColor,
                                 moduleWallpaperPalette.frameStrength)
        : root.border
    readonly property color wallpaperCenterFrame: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.border, moduleWallpaperPalette.centerColor,
                                 moduleWallpaperPalette.frameStrength)
        : root.border
    readonly property color wallpaperStatusFrame: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.border, moduleWallpaperPalette.statusColor,
                                 moduleWallpaperPalette.frameStrength)
        : root.border

    function wallpaperMaterialAt(t) {
        const x = Math.max(0, Math.min(1, t))
        if (x <= 0.5)
            return root.wallpaperMixColor(root.wallpaperHubMaterial, root.wallpaperCenterMaterial, x * 2)
        return root.wallpaperMixColor(root.wallpaperCenterMaterial, root.wallpaperStatusMaterial, (x - 0.5) * 2)
    }

    // Stage and other full-width surfaces use the exact same spatial palette as
    // the enclosure. Neutral wallpapers therefore remain genuinely neutral; no
    // historical plum/gold base is reintroduced merely because a surface is large.
    function wallpaperFrameAt(t) {
        const x = Math.max(0, Math.min(1, t))
        if (x <= 0.5)
            return root.wallpaperMixColor(root.wallpaperHubFrame, root.wallpaperCenterFrame, x * 2)
        return root.wallpaperMixColor(root.wallpaperCenterFrame, root.wallpaperStatusFrame, (x - 0.5) * 2)
    }

    // Ordinary capsules now inhabit the same wallpaper-derived dark material
    // family as the shell instead of retaining the historical fixed plum fill.
    readonly property color moduleBg: root.wallpaperCenterMaterial
    readonly property color moduleBgHover: root.wallpaperAwareModules
        ? root.wallpaperMixColor(root.wallpaperCenterMaterial, root.wallpaperCenterFrame, 0.14)
        : (root.settings ? root.settings.materialHoverColor : "#28102b")

    readonly property color text: root.settings ? root.settings.textColor : "#ffffff"
    readonly property color textMuted: root.withAlpha(root.text, 0.72)
    readonly property color textDim: root.withAlpha(root.text, 0.42)

    readonly property color border: root.settings ? root.settings.borderColor : "#ffffff"
    readonly property color borderStrong: root.border

    readonly property color accent: root.wallpaperAwareModules
        ? moduleWallpaperPalette.wallpaperPrimary : root.goldLight
    readonly property color accentLight: root.withAlpha(root.accent, 0.82)
    readonly property color accentSoft: root.withAlpha(root.accent, 0.13)
    readonly property color accentHover: root.withAlpha(root.accent, 0.09)

    readonly property color gold: root.settings ? root.settings.accentStrongColor : "#a88a55"
    readonly property color goldLight: root.settings ? root.settings.accentColor : "#c1a36a"
    readonly property color goldSoft: root.withAlpha(root.gold, 0.18)

    readonly property color urgent: root.settings ? root.settings.urgentColor : "#b84d68"
    readonly property color urgentSoft: root.withAlpha(root.urgent, 0.35)

    readonly property color popupBg: root.background
    readonly property color popupBorder: root.borderStrong

    readonly property string fontFamily: root.settings ? root.settings.fontFamily : "HeavyData Nerd Font"
    readonly property int fontSize: root.settings ? root.settings.fontSize : 14
    readonly property int barHeight: root.settings ? root.settings.barHeight : 30
    readonly property int moduleHeight: root.settings ? root.settings.moduleHeight : 26
    readonly property int radius: root.settings ? root.settings.moduleRadius : 6
    readonly property int moduleGap: root.settings ? root.settings.moduleGap : 4
    readonly property int sideMargin: root.settings ? root.settings.sideMargin : 8

    // The Hub is integrated into the 30px bar footprint; it must not project
    // into the screen below the bar. Its corner mount keys into the 4px frame.
    readonly property int cornerHubSlotWidth: 30
    readonly property int cornerHubButtonSize: 30
    readonly property int cornerHubX: 0
    readonly property int cornerHubY: 0
    // Keep the global 3px module gap intact while giving the first module cluster
    // a final 1px optical tuck toward the compact Hub. The reserved Hub slot still
    // leaves several pixels between the button hit target and Terminal.
    readonly property int cornerHubModuleGap: -1
    readonly property int cornerHubProtrusion: Math.max(
        0, root.cornerHubY + root.cornerHubButtonSize - root.barHeight)

    readonly property real edgeReserve: Math.max(leftModules.x + leftModules.width,
                                                  rightModules.width + root.sideMargin)

    function fullMixerWindow() {
        if (!root.compositor)
            return null
        return root.compositor.windows.find(win => win && win.app_id === "audio-dropdown") || null
    }

    function toggleFullMixer() {
        root.dismissModuleZone("right")
        if (root.popoutHost)
            root.popoutHost.closeHost()
        const win = root.fullMixerWindow()
        if (win && root.compositor)
            root.compositor.closeWindow(win.id)
        else
            Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/collective-volume"])
    }

    CornerHub {
        id: cornerHub
        x: root.cornerHubX
        y: root.cornerHubY
        width: root.cornerHubButtonSize
        height: root.cornerHubButtonSize
        barTheme: root
        popoutHost: root.popoutHost
    }

    Row {
        id: leftModules
        enabled: root.leftZoneRevealed || root.leftZonePinned
        anchors.left: parent.left
        anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap
        y: (root.leftZoneRevealed || root.leftZonePinned) ? 0 : -4
        Behavior on y {
            NumberAnimation { duration: root.motion.standard; easing.type: Easing.OutCubic }
        }
        spacing: root.moduleGap
        opacity: (root.leftZoneRevealed || root.leftZonePinned)
            ? (root.focusMode ? 0.54 : root.gamingMode ? 0.72 : root.mediaMode ? 0.62 : 1)
            : 0

        Behavior on opacity {
            NumberAnimation { duration: root.motion.effects; easing.type: Easing.OutCubic }
        }

        ThemeStudio { barTheme: root; popoutHost: root.popoutHost }
        Storage { barTheme: root; stats: root.stats; popoutHost: root.popoutHost }
        SystemMonitor { barTheme: root; stats: root.stats; popoutHost: root.popoutHost }
        Connectivity {
            id: connectivityModule
            barTheme: root
            popoutHost: root.popoutHost
            anchors.verticalCenter: parent.verticalCenter
        }
        PowerProfile { id: powerProfileModule; barTheme: root; stats: root.stats; popoutHost: root.popoutHost }
        Tray { barTheme: root; barWindow: root.barWindow }
    }

    Row {
        id: centerModules
        enabled: root.centerZoneRevealed || root.centerZonePinned
        opacity: (root.centerZoneRevealed || root.centerZonePinned) ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.motion.effects; easing.type: Easing.OutCubic }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.centerZoneRevealed || root.centerZonePinned) ? 0 : -4
        Behavior on y {
            NumberAnimation { duration: root.motion.standard; easing.type: Easing.OutCubic }
        }
        spacing: root.moduleGap
        width: implicitWidth
        height: implicitHeight

        Clock { id: centerClock; barTheme: root; popoutHost: root.popoutHost }
        WindowTitle {
            id: windowTitle
            barTheme: root
            compositor: root.compositor
            popoutHost: root.popoutHost
            opacity: root.focusMode ? 0.46
                : root.gamingMode ? 0.42
                : root.mediaMode ? 0.34 : 1
            Behavior on opacity { NumberAnimation { duration: root.motion.effects } }
            // Avoid a fixed center cluster colliding with the edge clusters on
            // compact outputs. The clock remains centered when space is tight.
            implicitWidth: Math.min(360, Math.max(0, root.width - root.edgeReserve * 2 - centerClock.implicitWidth - root.moduleGap - 16))
            visible: implicitWidth >= 120
        }
    }

    Row {
        id: rightModules
        enabled: root.rightZoneRevealed || root.rightZonePinned
        opacity: (root.rightZoneRevealed || root.rightZonePinned) ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.motion.effects; easing.type: Easing.OutCubic }
        }
        anchors.right: parent.right
        anchors.rightMargin: root.sideMargin
        y: (root.rightZoneRevealed || root.rightZonePinned) ? 0 : -4
        Behavior on y {
            NumberAnimation { duration: root.motion.standard; easing.type: Easing.OutCubic }
        }
        spacing: root.moduleGap

        PrivacyIndicator { barTheme: root; popoutHost: root.popoutHost }

        Media { id: mediaModule; barTheme: root; popoutHost: root.popoutHost }
        Audio { id: audioModule; barTheme: root; popoutHost: root.popoutHost; compositor: root.compositor }
        Workspaces { barTheme: root; compositor: root.compositor; screenName: root.screenName }
    }


    CollectiveRuntime {
        id: collectiveRuntime
        anchors.fill: parent
        host: root
        settingsRef: root.settings
        compositorRef: root.compositor
    }

    function publishCollectiveAttention(source, severity, title, detail, category, icon) {
        return collectiveRuntime.publish(source, severity, title, detail, category, icon);
    }

    function publishCollectiveAssistant(stage, title, detail, severity) {
        return collectiveRuntime.publishAssistant(stage, title, detail, severity);
    }
}
