import QtQuick
import Quickshell.Services.Mpris

// Collective's frame is also a low-noise state surface. It reacts only to
// discrete shell state changes: drawer origin/selection, shell scenes and Media.
// There are no repeating animations or idle timers here.
Item {
    id: root

    property var theme
    property var popoutHost
    property int barHeight: 30
    property int frameThickness: 10
    property string sceneMode: "normal"
    readonly property bool focusMode: root.sceneMode === "focus"
    readonly property bool gamingMode: root.sceneMode === "gaming"
    readonly property bool mediaMode: root.sceneMode === "media"

    readonly property bool drawerOpen: !!root.popoutHost && root.popoutHost.windowVisible
    readonly property string activeKind: root.drawerOpen ? root.popoutHost.activeKind : ""
    readonly property real originCenter: root.popoutHost ? root.popoutHost.originCenter : width / 2
    readonly property real originWidth: root.popoutHost ? root.popoutHost.originWidth : 28
    readonly property real originUnderlineWidth: Math.max(16, Math.min(44, root.originWidth - 2))
    readonly property bool hubOriginActive: root.activeKind === "hub"
    readonly property real drawerMorph: root.popoutHost ? root.popoutHost.morph : 0
    readonly property real originPalettePosition: root.width > 0
        ? Math.max(0, Math.min(1, root.originCenter / root.width)) : 0.5
    readonly property color originMaterial: root.theme && root.theme.wallpaperAwareModules
        ? root.theme.wallpaperMaterialAt(root.originPalettePosition)
        : (root.theme ? root.theme.background : "#130714")
    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const playing = root.players.find(player => player && player.isPlaying)
        return playing || root.players[0] || null
    }
    readonly property bool mediaScene: root.activeKind === "media" && !!root.activePlayer

    // A brief event pulse gives the frame a causal response when the active
    // drawer changes. It settles completely after the transition.
    property real eventPulse: 0
    function pulse() {
        pulseAnimation.restart()
    }

    onActiveKindChanged: pulse()
    onDrawerOpenChanged: pulse()

    SequentialAnimation {
        id: pulseAnimation
        NumberAnimation {
            target: root
            property: "eventPulse"
            to: 1
            duration: root.theme && root.theme.motion ? root.theme.motion.fast : 110
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "eventPulse"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260
            easing.type: Easing.OutCubic
        }
    }

    // Media album space: the current artwork lightly inhabits only the bar
    // region around the module's origin. It is clipped, low opacity and loaded
    // only for the visible Media scene; no blur or colour-extraction loop.
    Item {
        id: mediaAura
        x: Math.max(0, Math.min(root.width - width, root.originCenter - width / 2))
        y: 0
        width: Math.min(250, root.width)
        height: root.barHeight
        visible: root.mediaScene
        opacity: root.mediaScene ? 1 : 0
        clip: true

        Behavior on opacity {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            }
        }

        Image {
            anchors.fill: parent
            source: root.mediaScene && root.activePlayer ? root.activePlayer.trackArtUrl : ""
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            opacity: status === Image.Ready ? 0.12 : 0

            Behavior on opacity {
                NumberAnimation { duration: 220 }
            }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.theme ? root.theme.withAlpha(root.originMaterial, 0.96) : "#f51e2225" }
                GradientStop { position: 0.50; color: root.theme ? root.theme.withAlpha(root.originMaterial, 0.70) : "#b31e2225" }
                GradientStop { position: 1.0; color: root.theme ? root.theme.withAlpha(root.originMaterial, 0.96) : "#f51e2225" }
            }
        }
    }

    // The origin trace visually carries the click from the selected module into
    // its drawer. The Corner Hub now owns its own active-state language, so the
    // generic underline is suppressed there to avoid reading as a leftover line
    // beneath the medallion.
    Rectangle {
        id: originTrace
        x: Math.max(0, Math.min(root.width - width, root.originCenter - width / 2))
        y: Math.max(0, root.barHeight - height)
        width: root.drawerOpen && !root.hubOriginActive ? root.originUnderlineWidth * (0.58 + 0.42 * root.drawerMorph) : 0
        height: 2
        radius: 1
        color: root.theme ? root.theme.goldLight : "#c1a36a"
        opacity: root.drawerOpen && !root.hubOriginActive ? (root.focusMode ? 0.40 : 0.72 + 0.12 * root.eventPulse) : 0

        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            }
        }
    }

    // A short bottom-frame echo gives the enclosure a second, quieter point of
    // response. Its position corresponds to the selected drawer category.
    Rectangle {
        id: bottomTrace
        readonly property var order: ["hub", "storage", "system", "profile", "calendar", "media", "audio"]
        readonly property int slot: Math.max(0, order.indexOf(root.activeKind))
        readonly property real fraction: order.length > 1 ? slot / (order.length - 1) : 0.5
        x: Math.max(root.frameThickness + 6,
                    Math.min(root.width - root.frameThickness - width - 6,
                             (root.width - width) * fraction))
        y: Math.max(0, root.height - Math.max(2, root.frameThickness / 2))
        width: root.drawerOpen ? 72 + 24 * root.eventPulse : 0
        height: 2
        radius: 1
        color: root.theme ? root.theme.goldLight : "#c1a36a"
        opacity: root.drawerOpen ? (root.focusMode ? 0.18 : 0.38) : 0

        Behavior on x {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            }
        }
    }

    // Scene signatures live in the enclosure instead of consuming permanent
    // bar space. Each settles to a static mark once the scene changes.
    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: Math.max(2, root.frameThickness / 2 - 1)
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: root.focusMode ? 84 : 0
        radius: 1
        color: root.theme ? root.theme.goldLight : "#c1a36a"
        opacity: root.focusMode ? 0.42 : 0

        Behavior on height {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: Math.max(2, root.frameThickness / 2 - 1)
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: root.gamingMode ? 84 : 0
        radius: 1
        color: root.theme ? root.theme.goldLight : "#c1a36a"
        opacity: root.gamingMode ? 0.46 : 0
        Behavior on height { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(2, root.frameThickness / 2 - 1)
        width: root.mediaMode ? Math.min(132, Math.max(72, root.width * 0.08)) : 0
        height: 2
        radius: 1
        color: root.theme ? root.theme.goldLight : "#c1a36a"
        opacity: root.mediaMode ? 0.40 : 0
        Behavior on width { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140 } }
    }

    AttentionFrame {
        anchors.fill: parent
        host: root
        z: 900
    }
}
