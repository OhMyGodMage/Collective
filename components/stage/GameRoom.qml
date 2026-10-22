import QtQuick

// Gaming context/control room. Deliberately event-driven: it consumes the
// state Collective already owns and introduces no telemetry polling loop.
Item {
    id: root

    property var controller
    property var compositor
    property var theme
    property var settings

    readonly property var focusedWindow: root.controller ? root.controller.currentWindowState() : null
    readonly property var workspace: root.controller ? root.controller.currentWorkspaceState() : null
    readonly property var player: root.controller ? root.controller.activePlayer : null
    readonly property bool gamingScene: !!(root.theme && root.theme.gamingMode)
    readonly property bool dndKnown: !!(root.theme && root.theme.sceneController && root.theme.sceneController.dndKnown)
    readonly property bool dndEnabled: root.dndKnown && !!root.theme.sceneController.dndEnabled
    readonly property bool playbackActionAvailable: !!root.player && (
        root.player.isPlaying
            ? (!!root.player.canPause || !!root.player.canTogglePlaying)
            : (!!root.player.canPlay || !!root.player.canTogglePlaying))

    function line(value, fallback) {
        const text = String(value || "").replace(/\s+/g, " ").trim()
        return text.length > 0 ? text : fallback
    }

    function recordAction(title, detail) {
        if (root.controller)
            root.controller.recordEvent("game", title, detail || "Game Room", "game-action-" + title, 180)
    }

    function togglePlayback() {
        if (!root.player || !root.playbackActionAvailable)
            return false

        if (root.player.isPlaying) {
            if (root.player.canPause)
                root.player.pause()
            else if (root.player.canTogglePlaying)
                root.player.togglePlaying()
            else
                return false
        } else {
            if (root.player.canPlay)
                root.player.play()
            else if (root.player.canTogglePlaying)
                root.player.togglePlaying()
            else
                return false
        }
        root.recordAction("Media playback toggled", root.line(root.player.trackTitle, "MPRIS"))
        return true
    }

    function activate(action) {
        if (!root.theme || !root.controller)
            return
        if (action === "scene") {
            const target = root.gamingScene ? "normal" : "gaming"
            root.theme.requestScene(target)
            root.recordAction("Gaming scene", target)
        } else if (action === "output") {
            root.theme.toggleOutputMute()
            root.recordAction("Output mute toggled", "Audio")
        } else if (action === "input") {
            root.theme.toggleInputMute()
            root.recordAction("Microphone mute toggled", "Audio")
        } else if (action === "play") {
            root.togglePlayback()
        }
    }

    Column {
        anchors.fill: parent
        spacing: 14

        Row {
            width: parent.width
            height: 46
            spacing: 12

            Column {
                width: Math.max(1, parent.width - sceneBadge.width - 12)
                spacing: 2
                Text {
                    text: "Game Room"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "Focused-session controls · event-driven · no telemetry polling"
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                }
            }

            Rectangle {
                id: sceneBadge
                width: 118; height: 32; radius: 10
                anchors.verticalCenter: parent.verticalCenter
                color: root.gamingScene
                    ? root.theme.withAlpha(root.theme.goldLight, 0.12)
                    : root.theme.withAlpha(root.theme.text, 0.045)
                border.width: 1
                border.color: root.gamingScene
                    ? root.theme.withAlpha(root.theme.goldLight, 0.52)
                    : root.theme.withAlpha(root.theme.border, 0.16)
                Text {
                    anchors.centerIn: parent
                    text: root.gamingScene ? "GAMING SCENE" : "NORMAL SCENE"
                    color: root.gamingScene ? root.theme.goldLight : root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
            }
        }

        Row {
            width: parent.width
            height: 150
            spacing: 14

            Rectangle {
                width: Math.max(1, parent.width * 0.56 - 7)
                height: parent.height
                radius: 16
                color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.28), 0.86)
                border.width: 1
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.28), 0.20)

                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8
                    Text {
                        text: "ACTIVE SESSION CONTEXT"
                        color: root.theme.wallpaperFrameAt(0.28)
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.9
                    }
                    Text {
                        width: parent.width
                        text: root.line(root.focusedWindow ? root.focusedWindow.title : "", "No focused window")
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: root.line(root.focusedWindow ? root.focusedWindow.app_id : "", "Application unavailable")
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                    Row {
                        width: parent.width
                        spacing: 16
                        Text {
                            text: (root.compositor && root.compositor.compositorName === "Halley" ? "Context  " : "Workspace  ")
                                + (root.workspace && root.compositor
                                ? root.compositor.workspaceLabel(root.workspace, root.settings) : "—")
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 10
                        }
                        Text {
                            text: "Output  " + (root.controller ? root.controller.outputName : "—")
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 10
                        }
                    }
                }
            }

            Rectangle {
                width: Math.max(1, parent.width * 0.44 - 7)
                height: parent.height
                radius: 16
                color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.74), 0.84)
                border.width: 1
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.74), 0.18)

                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8
                    Text {
                        text: "SESSION READINESS"
                        color: root.theme.wallpaperFrameAt(0.74)
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.9
                    }
                    Text {
                        text: "Scene  ·  " + (root.gamingScene ? "Gaming" : root.theme.sceneLabel(root.theme.sceneMode))
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 11
                    }
                    Text {
                        text: "Quiet motion  ·  " + (root.theme.quietMotion ? "active" : "standard")
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 11
                    }
                    Text {
                        text: "Notifications  ·  " + (root.dndKnown ? (root.dndEnabled ? "DND" : "normal") : "unknown")
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 11
                    }
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 10

            Repeater {
                model: [
                    {id: "scene", label: root.gamingScene ? "Leave Gaming scene" : "Enter Gaming scene", icon: root.theme.drawer.icons.gaming, enabled: true},
                    {id: "output", label: "Toggle output mute", icon: root.theme.drawer.icons.media, enabled: true},
                    {id: "input", label: "Toggle microphone mute", icon: root.theme.drawer.icons.dnd, enabled: true},
                    {id: "play", label: root.player && root.player.isPlaying ? "Pause media" : "Play media", icon: root.player && root.player.isPlaying ? root.theme.drawer.icons.pause : root.theme.drawer.icons.play, enabled: root.playbackActionAvailable}
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: Math.max(220, (root.width - 10) / 2)
                    height: 56
                    radius: 13
                    opacity: modelData.enabled ? 1 : 0.42
                    color: actionMouse.containsMouse && modelData.enabled
                        ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.13)
                        : root.theme.withAlpha(root.theme.text, 0.042)
                    border.width: 1
                    border.color: modelData.id === "scene" && root.gamingScene
                        ? root.theme.withAlpha(root.theme.goldLight, 0.54)
                        : root.theme.withAlpha(root.theme.border, 0.14)
                    Row {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 9
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.icon
                            color: modelData.id === "scene" && root.gamingScene ? root.theme.goldLight : root.theme.drawer.text
                            font.family: root.theme.drawer.iconFont
                            font.pixelSize: 14
                        }
                        Text {
                            width: Math.max(1, parent.width - 28)
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        enabled: modelData.enabled
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.activate(modelData.id)
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 82
            radius: 15
            color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.58), 0.74)
            border.width: 1
            border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.58), 0.14)
            Row {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.theme.drawer.icons.media
                    color: root.theme.wallpaperFrameAt(0.58)
                    font.family: root.theme.drawer.iconFont
                    font.pixelSize: 18
                }
                Column {
                    width: Math.max(1, parent.width - 36)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        text: root.player ? root.line(root.player.trackTitle, "Media source") : "No active media"
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: root.player ? root.line(root.player.trackArtist || root.player.identity, "MPRIS")
                            : "Start an MPRIS-compatible player to expose playback controls here."
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
