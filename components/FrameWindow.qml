import QtQuick
import Quickshell

// Visual-only desktop frame. The window spans the output but its input mask is
// intentionally empty, so it can never steal clicks from applications.
PanelWindow {
    id: root

    property var theme
    property var screenTarget
    property real activity: 0

    screen: screenTarget

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }

    exclusiveZone: 0
    aboveWindows: true
    focusable: false
    color: "transparent"

    mask: Region {
        width: 0
        height: 0
    }

    visible: root.theme && root.theme.settings ? root.theme.settings.frameEnabled : true

    readonly property int restThickness: root.theme && root.theme.settings
        ? root.theme.settings.frameRestThickness : 2
    readonly property int activeThickness: root.theme && root.theme.settings
        ? root.theme.settings.frameActiveThickness : 4
    readonly property real clampedActivity: Math.max(0, Math.min(1, root.activity))
    readonly property real edgeThickness: root.restThickness
        + (root.activeThickness - root.restThickness) * root.clampedActivity

    readonly property real restOpacity: root.theme && root.theme.settings
        ? root.theme.settings.frameRestOpacity : 0.16
    readonly property real activeOpacity: root.theme && root.theme.settings
        ? root.theme.settings.frameActiveOpacity : 0.30
    readonly property real edgeOpacity: root.restOpacity
        + (root.activeOpacity - root.restOpacity) * root.clampedActivity

    // Left / right / bottom rails form a persistent but deliberately restrained
    // desktop envelope. They brighten and widen while a Collective surface is
    // active, tying popouts back to the screen edge language.
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.edgeThickness
        color: root.theme ? root.theme.moduleBg : "black"
        opacity: root.edgeOpacity

        Behavior on width { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320; easing.type: Easing.OutQuart } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.edgeThickness
        color: root.theme ? root.theme.moduleBg : "black"
        opacity: root.edgeOpacity

        Behavior on width { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320; easing.type: Easing.OutQuart } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.edgeThickness
        color: root.theme ? root.theme.moduleBg : "black"
        opacity: root.edgeOpacity

        Behavior on height { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320; easing.type: Easing.OutQuart } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    // Fine inner highlight keeps the frame visible on very dark wallpapers
    // without turning it into a thick decorative border.
    Rectangle {
        x: root.edgeThickness
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: root.theme ? root.theme.borderStrong : "white"
        opacity: root.edgeOpacity * 0.75
        Behavior on x { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320 } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    Rectangle {
        x: parent.width - root.edgeThickness - 1
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: root.theme ? root.theme.borderStrong : "white"
        opacity: root.edgeOpacity * 0.75
        Behavior on x { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320 } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        y: parent.height - root.edgeThickness - 1
        height: 1
        color: root.theme ? root.theme.borderStrong : "white"
        opacity: root.edgeOpacity * 0.75
        Behavior on y { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320 } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    // This is intentionally non-interactive for now. It establishes the visual
    // origin for the later Elephant-backed bottom search surface without
    // duplicating Walker or claiming any input region yet.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - Math.max(1, root.edgeThickness - 1)

        width: 82 + 42 * root.clampedActivity
        height: 3 + root.clampedActivity
        radius: height / 2
        color: root.theme ? root.theme.accentLight : "white"
        opacity: 0.20 + 0.22 * root.clampedActivity

        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
        Behavior on height { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180 } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
        Behavior on y { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320 } }
    }
}
