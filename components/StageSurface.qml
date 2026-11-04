import QtQuick
import Quickshell
import Quickshell.Wayland
import "stage"

// Stage is a true output-sized modal shell surface.
//
// It deliberately does not share ShellSurface's frame/bar layer-shell window,
// so compositor reservations, frame insets and compositor-independent enclosure geometry
// cannot reduce the Stage canvas. Internal Stage views may still choose their
// own content margins, but the visual/input plane always spans the full output.
PanelWindow {
    id: root

    property var screenTarget
    property var compositor
    property var stageController
    property var theme
    property var settings
    property string screenName: ""
    property bool stageTransitionOpening: false
    property bool stageTransitionClosing: false

    readonly property bool controllerOwnsOutput: !!root.stageController
        && root.stageController.outputName === root.screenName
        && root.stageController.visible
    readonly property bool stageOwnsInput: root.controllerOwnsOutput
        || root.stageTransitionOpening || root.stageTransitionClosing
    readonly property bool mediaOwnsOutput: !!root.stageController
        && root.stageController.outputName === root.screenName
        && root.stageController.mediaSessionActive
    // Keep the QML/player object graph and its QQuickWindow mapped while a retained
    // media session exists. MpvQt owns a QQuickFramebufferObject renderer; unmapping
    // the window can destroy libmpv's render context even though the mpv core/audio
    // continue. The mapped background surface is transparent and has an empty input
    // region, so applications still receive pointer/keyboard input normally.
    readonly property bool keepStageLoaded: root.stageOwnsInput || root.mediaOwnsOutput
    readonly property real transitionProgress: stageLoader.item
        && stageLoader.item.transitionProgress !== undefined
        ? Number(stageLoader.item.transitionProgress)
        : (root.controllerOwnsOutput ? 1 : 0)

    screen: root.screenTarget
    anchors { top: true; left: true; right: true; bottom: true }
    // Do not set exclusiveZone here: PanelWindow documents that assigning it
    // switches exclusionMode back to Normal, which would place Stage below
    // Collective's top reservation. Stage must ignore all shell reservations.
    aboveWindows: true
    color: "transparent"
    visible: root.keepStageLoaded
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.stageOwnsInput
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        x: 0
        y: 0
        width: root.stageOwnsInput ? root.width : 0
        height: root.stageOwnsInput ? root.height : 0
    }

    Connections {
        target: root.stageController
        function onOpening(output) {
            if (String(output || "") !== root.screenName)
                return
            stageCloseRelease.stop()
            root.stageTransitionClosing = false
            root.stageTransitionOpening = true
            if (stageLoader.item && typeof stageLoader.item.beginOpen === "function")
                stageLoader.item.beginOpen()
            Qt.callLater(() => {
                root.stageTransitionOpening = false
                if (stageLoader.item)
                    stageLoader.item.forceActiveFocus()
            })
        }
        function onClosing() {
            if (!root.stageController || root.stageController.outputName !== root.screenName)
                return
            root.stageTransitionOpening = false
            root.stageTransitionClosing = true
            let hold = 460
            if (stageLoader.item) {
                if (typeof stageLoader.item.beginClose === "function")
                    stageLoader.item.beginClose()
                if (stageLoader.item.closeDuration !== undefined)
                    hold = Number(stageLoader.item.closeDuration) + 40
            }
            stageCloseRelease.interval = Math.max(1, hold)
            stageCloseRelease.restart()
        }
    }

    Timer {
        id: stageCloseRelease
        repeat: false
        interval: 500
        onTriggered: root.stageTransitionClosing = false
    }

    Loader {
        id: stageLoader
        anchors.fill: parent
        active: root.keepStageLoaded
        // Keep the scene graph/render context alive while background media owns this
        // output, but make Stage visually absent once its close transition finishes.
        opacity: root.stageOwnsInput ? 1 : 0
        sourceComponent: Component {
            StageCanvas {
                controller: root.stageController
                compositor: root.compositor
                theme: root.theme
                settings: root.settings
                screenName: root.screenName
            }
        }
        onLoaded: Qt.callLater(() => {
            if (stageLoader.item && root.stageOwnsInput)
                stageLoader.item.forceActiveFocus()
        })
    }
}
