import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Blobs
import ".." as Collective
import "../services"
import "stage"

// Collective v2.6.6 unified-surface renderer.
//
// Caelestia's current drawer renderer keeps its frame and panel backgrounds in
// one BlobGroup so SDF geometry forms a continuous material instead of joining
// separately composited surfaces. Collective now follows that topology for the
// enclosure, top drawers and bottom Search. A second geometrically-identical
// BlobGroup sits behind the material as the outline field, so the outline tracks
// the exterior silhouette instead of crossing internal drawer/search joins.
PanelWindow {
    id: root

    property var screenTarget
    property var compositor
    property var quickSettings
    property var stats
    property var settings
    property var stageController: null
    // Stage lives in a sibling full-output overlay, but ShellSurface still needs
    // its modal lifetime so bar/search do not reappear mid-close animation.
    property bool stageOverlayActive: false
    property real stageTransitionProgress: 0
    readonly property bool stageOwnsInput: root.stageOverlayActive
        || (!!stageController && stageController.outputName === screenName && stageController.visible)

    // v4.16.34: drawers/Search deliberately own Exclusive keyboard focus while
    // modal, which suppresses compositor-global Print bindings. Mirror Stage's
    // screenshot bridge at the ordinary shell surface so Print is still usable
    // while any module menu or Search is open on every supported compositor.
    readonly property bool shellScreenshotSupported:
        !!root.compositor && root.compositor.supportsScreenshotBridge === true
    readonly property bool modalShellOwnsKeyboard:
        (topDrawer.windowVisible || searchDrawer.open) && !root.stageOwnsInput
    property bool screenshotBridgeActive: false

    readonly property real shellMorphOpacity: {
        if (!root.stageOwnsInput)
            return 1
        const p = Math.max(0, Math.min(1, Number(root.stageTransitionProgress || 0)))
        const handoff = 0.36
        const x = Math.max(0, Math.min(1, p / handoff))
        const eased = x * x * (3 - 2 * x)
        return 1 - eased
    }
    property string screenName: ""
    readonly property var stageTheme: bar

    screen: screenTarget
    anchors { top: true; left: true; right: true; bottom: true }
    // Keep the ordinary shell surface mapped for the complete Stage lifecycle.
    // Its item-based visual layers fade into the Stage convergence frame on open
    // and reform from that same frame on close. PanelWindow itself has no opacity
    // property in Quickshell, so the layer-shell surface stays continuously mapped.
    visible: true
    exclusiveZone: 0
    aboveWindows: true
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    // Search and top drawers share this layer-shell surface. Keyboard focus must
    // therefore be enabled for either interactive surface; otherwise QML items
    // can call forceActiveFocus() internally while the compositor keeps keys in
    // the previously focused client. Focus is captured only while a modal shell
    // surface is actually open.
    // Top drawers are intentionally modal while open: the full-screen input
    // mask already captures the outside dismissal click, so take compositor
    // keyboard focus at the same time instead of waiting for a pointer click.
    // Search also uses Exclusive while open so the field is focused on the same
    // click/pull that opens it; focus is released immediately when Search closes.
    WlrLayershell.keyboardFocus: root.modalShellOwnsKeyboard && !root.screenshotBridgeActive
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    readonly property int barHeight: settings ? settings.barHeight : 30
    // Living Frame refinement: the visible enclosure material is 2px on every
    // edge. The configured outline stroke remains independently controlled by
    // settings.frameOutlineWidth and is intentionally unchanged.
    readonly property int frameThickness: settings && settings.frameEnabled
        ? Math.max(0, settings.frameThickness - 6) : 0
    readonly property int innerRadius: settings ? settings.frameInnerRadius : 18
    // v3.8.0: derive the visible enclosure from Niri's actual border geometry
    // instead of empirical radius compensation.
    //
    // Niri: geometry-corner-radius 10 is the border INNER radius; border width
    // is 2, so the border OUTER radius is 12. With 4px gaps and 5px side/bottom
    // struts, that border sits 9px from the screen edge. Collective's straight
    // material edge remains at 8px, leaving the accepted 1px breathing room.
    // The top uses a 30px reservation with top strut -5.
    //
    // Straight-edge geometry and curve separation remain independent:
    //   the visible frame material is 2px on every edge
    //   corner offset is 1px (12px Niri radius -> 13px shell inner radius)
    // The outline stroke is separately configured and is not reduced with the
    // frame material. The inverted outline hole remains concentric with the fill.
    readonly property real niriWindowInnerRadius: 10
    readonly property real niriBorderWidth: 2
    readonly property real niriBorderOuterRadius: root.niriWindowInnerRadius + root.niriBorderWidth
    readonly property real visualNiriOffset: 2
    readonly property real visualNiriCornerOffset: 1
    // All four enclosure edges use the requested 2px material thickness. The
    // outline stroke remains a separate unchanged width.
    readonly property real visualFrameThickness: root.frameThickness
    // Preserve the established enclosure/bar geometry contract. Shelves use
    // the tallest live module row plus 8px of lower clearance.
    readonly property real visualBarHeight: Math.max(0, root.barHeight - root.visualNiriOffset)
    readonly property real visualZoneHeight: Math.max(0, bar ? bar.zoneModuleHeight + 8 : (settings ? settings.moduleHeight + 8 : 34))
    readonly property real visualInnerRadius: root.niriBorderOuterRadius + root.visualNiriCornerOffset
    readonly property real outlineInnerRadius: Math.max(0, root.visualInnerRadius - root.outlineWidth)
    readonly property color shellColor: settings ? settings.materialColor : "#130714"
    readonly property color outlineColor: settings ? settings.borderColor : "#ffffff"
    readonly property real outlineWidth: settings ? settings.frameOutlineWidth : 1
    readonly property real outlineOpacity: settings ? settings.frameOutlineOpacity : 0.94
    readonly property bool outlineEnabled: (!settings || settings.frameEnabled)
        && root.outlineWidth > 0
    readonly property bool blobEffectsEnabled: !settings || settings.blobEffectsEnabled


    // v3.8.24: palette is visual state only. It never owns geometry, input, or
    // animation timing; failure simply leaves the native groups on Collective's
    // restrained fallback colours.
    WallpaperPalette {
        id: wallpaperPalette
        screenName: root.screenName
    }

    // The bright top-drawer rim never participates in outlineBlobGroup while the
    // material is moving. It appears only once the shared material morph settles.
    readonly property bool topDrawerOutlineStable: topDrawer.windowVisible
        && !topDrawer.busy && topDrawer.morph >= 0.995

    // Match the existing modal drawer policy: while Search is open, clicks outside
    // its visible shape are delivered to this shell surface rather than the client.
    readonly property bool shellOutsideClickModal: topDrawer.windowVisible || searchDrawer.windowVisible
    // The independent Dock surface yields while any shell-owned modal surface
    // or Stage is active, preventing overlapping pointer/keyboard ownership.
    readonly property bool dockSuppressed: root.stageOwnsInput || searchDrawer.windowVisible || topDrawer.windowVisible

    mask: Region {
        id: interactiveRegions

        // Normally this XOR rectangle is the click-through desktop hole.
        // While a top drawer is open, collapse the hole so the shell can catch
        // one outside click and dismiss the drawer. The dismissal click is
        // intentionally modal and is not replayed to the underlying client.
        x: root.shellOutsideClickModal ? 0 : root.frameThickness
        y: root.shellOutsideClickModal ? 0 : root.barHeight
        width: root.shellOutsideClickModal ? 0 : Math.max(0, root.width - root.frameThickness * 2)
        height: root.shellOutsideClickModal ? 0 : Math.max(0, root.height - root.barHeight - root.frameThickness)
        radius: root.innerRadius
        intersection: Intersection.Xor

        // Only the drawer portion below the bar must be subtracted from the
        // desktop hole. Its attachment overlap lives inside the already-
        // interactive top bar.
        Region {
            x: Math.round(topDrawer.surfaceX)
            y: root.barHeight
            width: topDrawer.windowVisible ? Math.round(topDrawer.surfaceWidth) : 0
            height: topDrawer.windowVisible
                ? Math.max(0, Math.round(topDrawer.surfaceY + topDrawer.surfaceHeight - root.barHeight))
                : 0
            topLeftRadius: 0
            topRightRadius: 0
            bottomLeftRadius: Math.round(topDrawer.bodyRadius)
            bottomRightRadius: Math.round(topDrawer.bodyRadius)
            intersection: Intersection.Subtract
        }

        // Compact faceted Vector Crest input footprint. Only the below-bar portion
        // is additional interaction; the continuous SDF shell shape is unchanged.
        Region {
            x: bar.cornerHubX
            y: bar.cornerHubY
            width: bar.cornerHubButtonSize
            height: bar.cornerHubButtonSize
            radius: 7
            intersection: Intersection.Subtract
        }

        Region {
            x: searchDrawer.windowVisible
                ? Math.round(searchDrawer.surfaceX)
                : Math.round(root.width / 2 - searchDrawer.closedInputWidth / 2)
            y: searchDrawer.windowVisible
                ? Math.round(searchDrawer.surfaceY)
                : Math.round(root.height - searchDrawer.closedInputHeight)
            width: searchDrawer.windowVisible
                ? Math.round(searchDrawer.surfaceWidth)
                : Math.round(searchDrawer.closedInputWidth)
            height: searchDrawer.windowVisible
                ? Math.max(0, Math.round(root.height - root.frameThickness - searchDrawer.surfaceY))
                : Math.max(0, Math.round(searchDrawer.closedInputHeight - root.frameThickness))
            topLeftRadius: 16
            topRightRadius: 16
            intersection: Intersection.Subtract
        }
    }

    Item {
        id: materialLayer
        anchors.fill: parent
        opacity: root.shellMorphOpacity

        // Outline is an SDF silhouette, not a Rectangle border. Because this
        // group contains the same enclosure/drawer/search topology as the
        // material group below, internal joins disappear automatically while a
        // one-pixel exterior outline remains visible.
        BlobGroup {
            id: outlineBlobGroup
            color: Qt.rgba(root.outlineColor.r, root.outlineColor.g,
                           root.outlineColor.b, root.outlineOpacity)
            smoothing: root.settings ? root.settings.blobSmoothing : 20
            cornerFill: true
        
            gradientMode: wallpaperPalette.gradientMode
            gradientStart: wallpaperPalette.hubColor
            gradientMid: wallpaperPalette.centerColor
            gradientEnd: wallpaperPalette.statusColor
            gradientStrength: wallpaperPalette.frameStrength
            gradientOriginX: 0
            gradientOriginY: root.barHeight * 0.5
            gradientExtentX: Math.max(1, root.width)
            gradientExtentY: Math.max(1, root.height)
        }

        BlobInvertedRect {
            id: outlineEnvelope
            anchors.fill: parent
            anchors.margins: -64
            group: root.outlineEnabled ? outlineBlobGroup : null
            radius: root.outlineInnerRadius
            borderLeft: root.visualFrameThickness + root.outlineWidth - anchors.margins
            borderRight: root.visualFrameThickness + root.outlineWidth - anchors.margins
            borderTop: root.visualFrameThickness + root.outlineWidth - anchors.margins
            borderBottom: root.visualFrameThickness + root.outlineWidth - anchors.margins
        }

        // Top-drawer outline is deliberately detached from outlineBlobGroup.


        BlobRect {
            id: outlineSearchBlob
            x: searchDrawer.surfaceX - root.outlineWidth
            y: searchDrawer.surfaceY - root.outlineWidth
            width: searchDrawer.windowVisible ? searchDrawer.surfaceWidth + root.outlineWidth * 2 : 0
            height: searchDrawer.windowVisible ? searchDrawer.surfaceHeight + root.outlineWidth * 2 : 0
            group: root.outlineEnabled && searchDrawer.windowVisible
                ? outlineBlobGroup : null
            radius: 18 + root.outlineWidth
            deformScale: root.blobEffectsEnabled && root.settings
                ? root.settings.searchDeformScale : 0
            stiffness: root.settings ? root.settings.blobStiffness : 200
            damping: root.settings ? root.settings.blobDamping : 16
        }

        // One shared material field: enclosure + drawers + Search. This is the
        // Caelestia-style topology. Drawer attachment is achieved by burying the
        // upper part of the actual panel inside the bar, not by drawing a second
        // connector shape or masking a seam afterward.
        BlobGroup {
            id: blobGroup
            color: root.shellColor
            smoothing: root.settings ? root.settings.blobSmoothing : 20
            cornerFill: true
        
            gradientMode: wallpaperPalette.gradientMode
            gradientStart: wallpaperPalette.materialHubColor
            gradientMid: wallpaperPalette.materialCenterColor
            gradientEnd: wallpaperPalette.materialStatusColor
            gradientStrength: wallpaperPalette.materialStrength
            gradientOriginX: 0
            gradientOriginY: root.barHeight * 0.5
            gradientExtentX: Math.max(1, root.width)
            gradientExtentY: Math.max(1, root.height)
        }

        BlobInvertedRect {
            id: desktopEnvelope
            anchors.fill: parent
            anchors.margins: -64
            group: blobGroup
            radius: root.visualInnerRadius
            borderLeft: root.visualFrameThickness - anchors.margins
            borderRight: root.visualFrameThickness - anchors.margins
            borderTop: root.visualFrameThickness - anchors.margins
            borderBottom: root.visualFrameThickness - anchors.margins
        }

        // Each zone outline is a solid SDF silhouette in its own group. The
        // material shelf is drawn over the inset silhouette, leaving a uniform
        // side/bottom stroke. Square top corners make the shelf join the enclosure
        // without drawing a second horizontal border across the attachment.
        Item {
            anchors.fill: parent
            z: 0

            BlobGroup {
                id: leftZoneOutlineGroup
                color: Qt.rgba(root.outlineColor.r, root.outlineColor.g,
                               root.outlineColor.b, root.outlineOpacity)
                smoothing: root.settings ? root.settings.blobSmoothing : 20
                cornerFill: true
                gradientMode: wallpaperPalette.gradientMode
                gradientStart: wallpaperPalette.hubColor
                gradientMid: wallpaperPalette.centerColor
                gradientEnd: wallpaperPalette.statusColor
                gradientStrength: wallpaperPalette.frameStrength
                gradientOriginX: 0
                gradientOriginY: root.barHeight * 0.5
                gradientExtentX: Math.max(1, root.width)
                gradientExtentY: Math.max(1, root.height)
            }
            BlobRect {
                x: leftZoneMaterial.x - root.outlineWidth
                y: leftZoneMaterial.y
                width: leftZoneMaterial.width + root.outlineWidth * 2
                height: leftZoneMaterial.height > 0 ? leftZoneMaterial.height + root.outlineWidth : 0
                group: root.outlineEnabled && leftZoneMaterial.height > 0 ? leftZoneOutlineGroup : null
                radius: 14 + root.outlineWidth
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14 + root.outlineWidth
                bottomRightRadius: 14 + root.outlineWidth
                deformScale: 0
            }

            BlobGroup {
                id: centerZoneOutlineGroup
                color: Qt.rgba(root.outlineColor.r, root.outlineColor.g,
                               root.outlineColor.b, root.outlineOpacity)
                smoothing: root.settings ? root.settings.blobSmoothing : 20
                cornerFill: true
                gradientMode: wallpaperPalette.gradientMode
                gradientStart: wallpaperPalette.hubColor
                gradientMid: wallpaperPalette.centerColor
                gradientEnd: wallpaperPalette.statusColor
                gradientStrength: wallpaperPalette.frameStrength
                gradientOriginX: 0
                gradientOriginY: root.barHeight * 0.5
                gradientExtentX: Math.max(1, root.width)
                gradientExtentY: Math.max(1, root.height)
            }
            BlobRect {
                x: centerZoneMaterial.x - root.outlineWidth
                y: centerZoneMaterial.y
                width: centerZoneMaterial.width + root.outlineWidth * 2
                height: centerZoneMaterial.height > 0 ? centerZoneMaterial.height + root.outlineWidth : 0
                group: root.outlineEnabled && centerZoneMaterial.height > 0 ? centerZoneOutlineGroup : null
                radius: 14 + root.outlineWidth
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14 + root.outlineWidth
                bottomRightRadius: 14 + root.outlineWidth
                deformScale: 0
            }

            BlobGroup {
                id: rightZoneOutlineGroup
                color: Qt.rgba(root.outlineColor.r, root.outlineColor.g,
                               root.outlineColor.b, root.outlineOpacity)
                smoothing: root.settings ? root.settings.blobSmoothing : 20
                cornerFill: true
                gradientMode: wallpaperPalette.gradientMode
                gradientStart: wallpaperPalette.hubColor
                gradientMid: wallpaperPalette.centerColor
                gradientEnd: wallpaperPalette.statusColor
                gradientStrength: wallpaperPalette.frameStrength
                gradientOriginX: 0
                gradientOriginY: root.barHeight * 0.5
                gradientExtentX: Math.max(1, root.width)
                gradientExtentY: Math.max(1, root.height)
            }
            BlobRect {
                x: rightZoneMaterial.x - root.outlineWidth
                y: rightZoneMaterial.y
                width: rightZoneMaterial.width + root.outlineWidth * 2
                height: rightZoneMaterial.height > 0 ? rightZoneMaterial.height + root.outlineWidth : 0
                group: root.outlineEnabled && rightZoneMaterial.height > 0 ? rightZoneOutlineGroup : null
                radius: 14 + root.outlineWidth
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14 + root.outlineWidth
                bottomRightRadius: 14 + root.outlineWidth
                deformScale: 0
            }
        }

        // Local shelf material overlays the enclosure rail. Each shelf begins
        // flush at y=0; its outline silhouette sits behind the material and supplies
        // only the two side strokes and the lower edge, without a top attachment seam.
        Item {
            anchors.fill: parent
            z: 0

            BlobGroup {
                id: zoneMaterialBlobGroup
                color: root.shellColor
                smoothing: root.settings ? root.settings.blobSmoothing : 20
                cornerFill: true
                gradientMode: wallpaperPalette.gradientMode
                gradientStart: wallpaperPalette.materialHubColor
                gradientMid: wallpaperPalette.materialCenterColor
                gradientEnd: wallpaperPalette.materialStatusColor
                gradientStrength: wallpaperPalette.materialStrength
                gradientOriginX: 0
                gradientOriginY: root.barHeight * 0.5
                gradientExtentX: Math.max(1, root.width)
                gradientExtentY: Math.max(1, root.height)
            }

            BlobRect {
                id: leftZoneMaterial
                x: bar.leftZoneX - 4
                y: 0
                width: bar.leftZoneWidth + 8
                height: bar.leftZoneActive ? root.visualZoneHeight : 0
                group: height > 0 ? zoneMaterialBlobGroup : null
                radius: 14
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14
                bottomRightRadius: 14
                deformScale: 0
                stiffness: root.settings ? root.settings.blobStiffness : 200
                damping: root.settings ? root.settings.blobDamping : 16
                Behavior on height { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on x { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
            }
            BlobRect {
                id: centerZoneMaterial
                x: bar.centerZoneX - 4
                y: 0
                width: bar.centerZoneWidth + 8
                height: bar.centerZoneActive ? root.visualZoneHeight : 0
                group: height > 0 ? zoneMaterialBlobGroup : null
                radius: 14
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14
                bottomRightRadius: 14
                deformScale: 0
                stiffness: root.settings ? root.settings.blobStiffness : 200
                damping: root.settings ? root.settings.blobDamping : 16
                Behavior on height { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on x { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
            }
            BlobRect {
                id: rightZoneMaterial
                x: bar.rightZoneX - 4
                y: 0
                width: bar.rightZoneWidth + 8
                height: bar.rightZoneActive ? root.visualZoneHeight : 0
                group: height > 0 ? zoneMaterialBlobGroup : null
                radius: 14
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: 14
                bottomRightRadius: 14
                deformScale: 0
                stiffness: root.settings ? root.settings.blobStiffness : 200
                damping: root.settings ? root.settings.blobDamping : 16
                Behavior on height { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on x { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: bar.motion.spatial; easing.type: Easing.OutCubic } }
            }
        }

        BlobRect {
            id: topBlob
            x: topDrawer.surfaceX
            y: topDrawer.surfaceY
            width: topDrawer.windowVisible ? topDrawer.surfaceWidth : 0
            height: topDrawer.windowVisible ? topDrawer.surfaceHeight : 0
            group: topDrawer.windowVisible ? blobGroup : null
            radius: topDrawer.bodyRadius
            // v3.8.25-r2: keep shared SDF morphing, but do not apply a second
            // per-shape velocity/shear transform to the edge-attached top drawer.
            // topDrawer.deformationMatrix therefore remains identity while the
            // drawer still grows organically through body/surface geometry.
            deformScale: 0
            stiffness: root.settings ? root.settings.blobStiffness : 200
            damping: root.settings ? root.settings.blobDamping : 16
        }

        // Settled outline only: side walls and bottom arc. The attachment zone has
        // no synthetic top edge, so it cannot double-line the bar or corner-fill
        // against the enclosure. Canvas repaints only on discrete settled geometry
        // or palette changes; it is hidden for the entire drawer morph.
        // Settled side/bottom outline. Its clipping origin is the REAL visual
        // top-frame edge, not barHeight, so both side walls physically meet the
        // enclosure. There is still no synthetic top edge across the attachment.
        // v3.9.0: settled drawer outline uses the exact native drawer boundary.
        // The r2 rim expanded its stroke center by another half outline width, so
        // detached QML outline and SDF material used different coordinates. This
        // version centers the stroke on surfaceX/surfaceWidth and overlaps only at
        // the frame join. No top stroke is drawn across the attachment.
        // v3.9.1: the edge-attached Hub drawer is part of the enclosure's
        // shared material field. Its left material edge is therefore NOT an exterior
        // contour and must not get a second inset border. Continue the enclosure's
        // real left rail instead, while right/bottom strokes sit just outside drawer
        // material like the native outline field. Interior drawers retain a full rim.
        // v3.9.2: settled top-drawer outline is native again, but isolated from
        // outlineEnvelope so it cannot corner-fill into the enclosure and recreate
        // the historical wedge. It renders behind the shared MATERIAL field; that
        // material naturally masks every internal attachment edge. No hand-drawn
        // Canvas join is required, so the visible contour and material share exactly
        // the same SDF geometry.
        BlobGroup {
            id: settledTopDrawerOutlineGroup
            color: Qt.rgba(root.outlineColor.r, root.outlineColor.g,
                           root.outlineColor.b, root.outlineOpacity)
            smoothing: root.settings ? root.settings.blobSmoothing : 20
            cornerFill: false
            gradientMode: wallpaperPalette.gradientMode
            gradientStart: wallpaperPalette.hubColor
            gradientMid: wallpaperPalette.centerColor
            gradientEnd: wallpaperPalette.statusColor
            gradientStrength: wallpaperPalette.frameStrength
            gradientOriginX: 0
            gradientOriginY: root.barHeight * 0.5
            gradientExtentX: Math.max(1, root.width)
            gradientExtentY: Math.max(1, root.height)
        }

        BlobRect {
            id: settledTopDrawerOutline
            z: -1
            x: topDrawer.surfaceX - root.outlineWidth
            y: topDrawer.surfaceY - root.outlineWidth
            width: root.topDrawerOutlineStable
                ? topDrawer.surfaceWidth + root.outlineWidth * 2 : 0
            height: root.topDrawerOutlineStable
                ? topDrawer.surfaceHeight + root.outlineWidth * 2 : 0
            group: root.outlineEnabled && root.topDrawerOutlineStable
                ? settledTopDrawerOutlineGroup : null
            radius: topDrawer.bodyRadius + root.outlineWidth
            deformScale: 0
            stiffness: root.settings ? root.settings.blobStiffness : 200
            damping: root.settings ? root.settings.blobDamping : 16
        }


        BlobRect {
            id: searchBlob
            x: searchDrawer.surfaceX
            y: searchDrawer.surfaceY
            width: searchDrawer.windowVisible ? searchDrawer.surfaceWidth : 0
            height: searchDrawer.windowVisible ? searchDrawer.surfaceHeight : 0
            group: searchDrawer.windowVisible ? blobGroup : null
            radius: 18
            deformScale: root.blobEffectsEnabled && root.settings
                ? root.settings.searchDeformScale : 0
            stiffness: root.settings ? root.settings.blobStiffness : 200
            damping: root.settings ? root.settings.blobDamping : 16
        }
    }

    // Living Frame sits above the SDF material but below interactive bar/drawer
    // content. It turns the enclosure into a restrained state surface without
    // changing input geometry or the native blob renderer.
    // Print remains an application shortcut while the shell owns keyboard
    // focus. Release Exclusive focus one frame before launching the compositor
    // capture UI, then restore the active drawer/Search focus after it exits.
    Shortcut {
        id: modalScreenshotShortcut
        sequence: "Print"
        context: Qt.ApplicationShortcut
        enabled: root.modalShellOwnsKeyboard && root.shellScreenshotSupported
            && !root.screenshotBridgeActive
        autoRepeat: false
        onActivated: {
            root.screenshotBridgeActive = true
            modalScreenshotStartDelay.restart()
        }
    }

    Timer {
        id: modalScreenshotStartDelay
        interval: 45
        repeat: false
        onTriggered: {
            if (!modalScreenshotProcess.running)
                modalScreenshotProcess.running = true
            else
                root.screenshotBridgeActive = false
        }
    }

    Process {
        id: modalScreenshotProcess
        command: [
            "python3",
            Quickshell.shellDir + "/scripts/stage-screenshot.py",
            "--backend", root.shellCompositorName
        ]
        running: false
        onRunningChanged: {
            if (running || !root.screenshotBridgeActive)
                return
            root.screenshotBridgeActive = false
            Qt.callLater(() => {
                if (topDrawer.windowVisible)
                    topDrawer.focusActivePanel()
                else if (searchDrawer.open)
                    searchDrawer.restoreFocus()
            })
        }
    }

    LivingFrame {
        id: livingFrame
        anchors.fill: parent
        opacity: root.shellMorphOpacity
        theme: bar
        popoutHost: topDrawer
        barHeight: root.barHeight
        frameThickness: root.frameThickness
        sceneMode: root.settings ? root.settings.sceneMode : "normal"
    }

    // Click-away dismissal lives below the bar and drawer controls in stacking
    // order. Their own MouseAreas receive clicks first; blank desktop space
    // reaches this catcher and retracts the active drawer.
    MouseArea {
        id: drawerDismissArea
        anchors.fill: parent
        enabled: topDrawer.windowVisible && !root.stageOwnsInput
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        onPressed: event => {
            const insideDrawer = event.x >= topDrawer.bodyX
                && event.x <= topDrawer.bodyX + topDrawer.bodyWidth
                && event.y >= topDrawer.bodyY
                && event.y <= topDrawer.bodyY + topDrawer.bodyHeight

            if (event.y >= root.barHeight && !insideDrawer)
                topDrawer.closeHost()
        }
    }

    Collective.Bar {
        id: bar
        enabled: !root.stageOwnsInput
        opacity: root.shellMorphOpacity
        x: 0
        y: 0
        width: parent.width
        // Desktop reservation remains root.barHeight. The Bar item itself is
        // taller only so the protruding circular Hub receives pointer events.
        height: Math.max(root.barHeight, bar.cornerHubY + bar.cornerHubButtonSize)
        compositor: root.compositor
        quickSettings: root.quickSettings
        stats: root.stats
        settings: root.settings
        stageController: root.stageController
        barWindow: root
        popoutHost: topDrawer
        screenName: root.screenName
        wallpaperPaletteScreenName: root.screenName
    }

    ContextOsd {
        id: contextOsd
        shellMorphOpacity: root.shellMorphOpacity
        theme: bar
        bar: bar
        barHeight: root.barHeight
        z: 2
    }

    PopoutHost {
        id: topDrawer
        opacity: root.shellMorphOpacity
        theme: bar
        stats: root.stats
        barWindow: root
        deformationMatrix: topBlob.deformMatrix

        onRequestFullMixer: bar.toggleFullMixer()
    }

    // Background dismissal target. Its lower z keeps every real shell control and
    // Search result above it; only otherwise-unhandled outside clicks reach here.
    // Like the existing drawer contract, this dismissal click is consumed rather
    // than replayed to an application underneath.
    MouseArea {
        id: searchOutsideDismiss
        anchors.fill: parent
        z: -1
        visible: searchDrawer.windowVisible && !topDrawer.windowVisible && !root.stageOwnsInput
        enabled: visible
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: searchDrawer.closeDrawer()
    }

    SearchDrawer {
        id: searchDrawer
        enabled: !root.stageOwnsInput
        opacity: root.shellMorphOpacity
        theme: bar
        topDrawer: topDrawer
        deformationMatrix: searchBlob.deformMatrix
    }

    Connections {
        target: topDrawer

        function onWindowVisibleChanged() {
            if (topDrawer.windowVisible)
                searchDrawer.closeDrawer()
            if (root.stageController)
                root.stageController.recordEvent("drawer",
                    topDrawer.windowVisible ? "Drawer opened" : "Drawer closed",
                    String(topDrawer.activeKind || "shell"),
                    "drawer-" + String(topDrawer.activeKind || "shell") + "-" + (topDrawer.windowVisible ? "open" : "close"), 180)
        }
    }

    Connections {
        target: searchDrawer

        function onOpenChanged() {
            if (root.stageController)
                root.stageController.recordEvent("search",
                    searchDrawer.open ? "Collective Search opened" : "Collective Search closed",
                    root.screenName, searchDrawer.open ? "search-open" : "search-close", 180)
        }
    }

    Connections {
        target: root.stageController
        function onOpening(output) {
            if (String(output || "") !== root.screenName)
                return
            // Stage now owns a separate output-sized overlay surface. The normal
            // shell only needs to retract transient UI before that surface takes
            // focus; it no longer hosts Stage geometry or Stage input itself.
            topDrawer.closeHost()
            searchDrawer.closeDrawer()
        }
    }
}
