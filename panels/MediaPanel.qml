import QtQuick
import QtQuick.Controls
import Quickshell.Services.Mpris
import "../components"

DrawerPage {
    id: root
    scrollEnabled: true
    scrollFadeEnabled: true
    scrollIndicatorEnabled: true

    property var manualPlayer: null
    property bool playerPinned: false
    property bool trackLocked: false
    property real displayPosition: 0
    property real trackScenePulse: 0
    property bool spotlightMode: false
    readonly property bool mediaSceneActive: !!root.theme && root.theme.sceneMode === "media"
    readonly property bool immersiveMode: root.spotlightMode || root.mediaSceneActive
    // v4.0: the media scene inherits the wallpaper material at its drawer origin.
    // Real album artwork is never colorized; only surrounding material/fallbacks use this token.
    readonly property real mediaPalettePosition: root.theme && root.theme.width > 0 && root.theme.popoutHost
        ? Math.max(0, Math.min(1, root.theme.popoutHost.originCenter / root.theme.width)) : 0.82
    readonly property color mediaMaterial: root.theme && root.theme.wallpaperAwareModules
        ? root.theme.wallpaperMaterialAt(root.mediaPalettePosition)
        : (root.theme ? root.theme.background : "#130714")

    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const manualAvailable = root.manualPlayer && root.players.indexOf(root.manualPlayer) >= 0
        if (root.playerPinned && manualAvailable)
            return root.manualPlayer
        const playing = root.players.find(player => player && player.isPlaying)
        return playing || root.players[0] || null
    }
    // StableMediaIdentity owns presentation metadata derived from trackArtUrl/title/artist.
    StableMediaIdentity {
        id: stableIdentity
        player: root.activePlayer
        locked: root.trackLocked
        contextTitle: root.theme && root.theme.compositor
            ? String(root.theme.compositor.focusedTitle || "") : ""
        settleMs: 3200
        browserSettleMs: 12000
    }
    readonly property string displayTitle: stableIdentity.title.length > 0
        ? stableIdentity.title : (root.activePlayer ? root.playerName(root.activePlayer) : "")
    readonly property string displayArtist: stableIdentity.artist.length > 0
        ? stableIdentity.artist : (root.activePlayer ? root.playerName(root.activePlayer) : "")
    readonly property string displayAlbum: stableIdentity.album
    readonly property string displayArtUrl: stableIdentity.artUrl
    readonly property bool hasPlayer: !!root.activePlayer
    readonly property bool timelineAvailable: root.hasPlayer
        && root.activePlayer.lengthSupported && root.activePlayer.length > 0
    readonly property bool absoluteSeekAvailable: root.timelineAvailable
        && root.activePlayer.canSeek && root.activePlayer.positionSupported
    readonly property real trackProgress: root.timelineAvailable
        ? Math.max(0, Math.min(1, root.displayPosition / root.activePlayer.length)) : 0
    readonly property string fingerprintSeed: root.hasPlayer
        ? root.displayTitle + "|" + root.displayArtist + "|" + root.displayAlbum
        : "Collective"

    function pulseTrackScene() {
        trackSceneAnimation.restart()
    }

    function playerName(player) {
        return player ? (player.identity || player.desktopEntry || "Media player") : "No active player"
    }

    function timeText(seconds) {
        if (!isFinite(seconds) || seconds < 0)
            return "--:--"
        const whole = Math.floor(seconds)
        const minutes = Math.floor(whole / 60)
        const remainder = whole % 60
        return minutes + ":" + (remainder < 10 ? "0" : "") + remainder
    }

    function syncPosition() {
        if (!root.activePlayer || !root.activePlayer.positionSupported) {
            root.displayPosition = 0
            return
        }
        if (!progressSlider.pressed)
            root.displayPosition = root.activePlayer.position
    }

    function seekAbsolute(seconds) {
        if (!root.absoluteSeekAvailable)
            return
        root.activePlayer.position = Math.max(0, Math.min(root.activePlayer.length, seconds))
        root.displayPosition = root.activePlayer.position
    }

    function seekRelative(seconds) {
        if (root.activePlayer && root.activePlayer.canSeek)
            root.activePlayer.seek(seconds)
    }

    function loopLabel() {
        if (!root.activePlayer || !root.activePlayer.loopSupported)
            return "Repeat"
        if (root.activePlayer.loopState === MprisLoopState.Track)
            return "Repeat one"
        if (root.activePlayer.loopState === MprisLoopState.Playlist)
            return "Repeat all"
        return "Repeat off"
    }

    function loopActive() {
        return root.activePlayer && root.activePlayer.loopSupported
            && root.activePlayer.loopState !== MprisLoopState.None
    }

    function cycleLoop() {
        if (!root.activePlayer || !root.activePlayer.canControl || !root.activePlayer.loopSupported)
            return
        if (root.activePlayer.loopState === MprisLoopState.None)
            root.activePlayer.loopState = MprisLoopState.Track
        else if (root.activePlayer.loopState === MprisLoopState.Track)
            root.activePlayer.loopState = MprisLoopState.Playlist
        else
            root.activePlayer.loopState = MprisLoopState.None
    }

    onActivePlayerChanged: {
        root.spotlightMode = false
        root.trackLocked = false
        Qt.callLater(() => root.syncPosition())
    }
    onHasPlayerChanged: {
        if (!root.hasPlayer)
            root.spotlightMode = false
    }
    onPlayersChanged: {
        if (root.manualPlayer && root.players.indexOf(root.manualPlayer) < 0) {
            root.manualPlayer = null
            root.playerPinned = false
        }
    }
    onVisibleChanged: {
        if (visible)
            Qt.callLater(() => root.syncPosition())
    }

    Connections {
        target: root.activePlayer
        ignoreUnknownSignals: true
        function onPositionChanged() {
            if (!progressSlider.pressed)
                root.syncPosition()
        }
        function onPostTrackChanged() {
            root.pulseTrackScene()
            Qt.callLater(() => root.syncPosition())
        }
        function onTrackArtUrlChanged() { root.pulseTrackScene() }
    }

    SequentialAnimation {
        id: trackSceneAnimation
        NumberAnimation {
            target: root
            property: "trackScenePulse"
            to: 1
            duration: root.theme && root.theme.motion ? root.theme.motion.fast : 110
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "trackScenePulse"
            to: 0
            duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
            easing.type: Easing.OutCubic
        }
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: theme.drawer.icons.media
        title: "Now playing"
        subtitle: root.hasPlayer ? root.playerName(root.activePlayer) : "Your media scene"
        onCloseClicked: root.closeRequested()
    }

    // Media is Collective's most expressive drawer. The hero behaves like a
    // compact album sleeve: layered cover art, ambient background, metadata,
    // transport and a deterministic track fingerprint all share one scene.
    Rectangle {
        id: mediaHero
        width: parent.width
        height: root.hasPlayer ? (root.immersiveMode ? 326 : 252) : 170
        radius: root.theme.drawer.radius + 4
        color: root.mediaMaterial
        border.width: root.hasPlayer && root.activePlayer.isPlaying ? 1 : 0
        border.color: root.theme.withAlpha(root.theme.drawer.accent, 0.68)
        clip: true
        opacity: Math.max(0, Math.min(1, root.sceneProgress * 1.18))
        transform: [
            Translate { y: (1 - Math.min(1, root.sceneProgress)) * 9 },
            Scale {
                origin.x: mediaHero.width / 2
                origin.y: mediaHero.height / 2
                xScale: 0.985 + 0.015 * Math.min(1, root.sceneProgress)
                yScale: 0.985 + 0.015 * Math.min(1, root.sceneProgress)
            }
        ]

        Behavior on height {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: Easing.OutQuart
            }
        }
        Behavior on border.color { ColorAnimation { duration: root.theme.drawer.duration } }

        Image {
            anchors.fill: parent
            source: root.visible && root.hasPlayer ? root.displayArtUrl : ""
            visible: status === Image.Ready
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            opacity: root.immersiveMode
                ? (root.activePlayer && root.activePlayer.isPlaying ? 0.38 : 0.27)
                : (root.activePlayer && root.activePlayer.isPlaying ? 0.29 : 0.18)
            scale: 1.035 + root.trackScenePulse * 0.028
            Behavior on opacity { NumberAnimation { duration: 220 } }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.theme.withAlpha(root.mediaMaterial, 0.95) }
                GradientStop { position: 0.48; color: root.theme.withAlpha(root.mediaMaterial, root.immersiveMode ? 0.72 : 0.80) }
                GradientStop { position: 1.0; color: root.theme.withAlpha(root.mediaMaterial, root.immersiveMode ? 0.52 : 0.64) }
            }
        }

        // Large watermark creates depth without another card or animation loop.
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.top: parent.top
            anchors.topMargin: 8
            text: root.theme.drawer.icons.media
            color: root.theme.drawer.text
            opacity: 0.045
            font.family: root.theme.drawer.iconFont
            font.pixelSize: root.immersiveMode ? 106 : 82
            Behavior on font.pixelSize {
                NumberAnimation { duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320 }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            visible: root.hasPlayer
            color: root.activePlayer && root.activePlayer.isPlaying
                ? root.theme.drawer.accent : root.theme.drawer.outline
            opacity: root.activePlayer && root.activePlayer.isPlaying ? 0.90 : 0.5
            Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
        }

        Rectangle {
            anchors.fill: parent
            color: root.theme.drawer.accent
            opacity: root.trackScenePulse * 0.075
        }

        Item {
            id: heroContent
            anchors.fill: parent
            anchors.margins: root.immersiveMode ? 18 : 15
            visible: root.hasPlayer

            Item {
                id: artStack
                width: root.immersiveMode ? 178 : 148
                height: width
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    x: 7
                    y: 2
                    width: parent.width - 2
                    height: parent.height - 2
                    radius: 14
                    rotation: 3
                    color: root.theme.withAlpha(root.theme.moduleBgHover, 0.76)
                    border.width: 1
                    border.color: root.theme.withAlpha(root.theme.border, 0.12)
                }

                Rectangle {
                    x: -4
                    y: 7
                    width: parent.width - 1
                    height: parent.height - 1
                    radius: 14
                    rotation: -2.2
                    color: root.theme.withAlpha(root.theme.drawer.accent, 0.22)
                }

                Rectangle {
                    id: artFrame
                    anchors.fill: parent
                    radius: 13
                    color: root.mediaMaterial
                    border.width: 1
                    border.color: root.activePlayer && root.activePlayer.isPlaying
                        ? root.theme.withAlpha(root.theme.drawer.accent, 0.62)
                        : root.theme.drawer.outline
                    clip: true

                    Image {
                        id: albumArt
                        anchors.fill: parent
                        source: root.visible && root.hasPlayer ? root.displayArtUrl : ""
                        visible: status === Image.Ready
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        scale: 1 + root.trackScenePulse * 0.018
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: albumArt.status !== Image.Ready
                        text: root.theme.drawer.icons.media
                        color: root.activePlayer && root.activePlayer.isPlaying
                            ? root.theme.drawer.accent : root.theme.drawer.text
                        font.family: root.theme.drawer.iconFont
                        font.pixelSize: root.immersiveMode ? 42 : 34
                    }
                }
            }

            Column {
                id: metadataColumn
                anchors.left: artStack.right
                anchors.leftMargin: root.immersiveMode ? 22 : 18
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: root.immersiveMode ? 8 : 6

                Row {
                    spacing: 6
                    StatusPill {
                        theme: root.theme
                        iconText: root.activePlayer && root.activePlayer.isPlaying
                            ? root.theme.drawer.icons.play : root.theme.drawer.icons.pause
                        text: root.activePlayer && root.activePlayer.isPlaying ? "Playing" : "Paused"
                        active: !!root.activePlayer && root.activePlayer.isPlaying
                    }
                    StatusPill {
                        theme: root.theme
                        iconText: root.theme.drawer.icons.device
                        text: root.playerName(root.activePlayer)
                    }
                    StatusPill {
                        visible: root.immersiveMode
                        theme: root.theme
                        iconText: root.theme.drawer.icons.spotlight
                        text: root.mediaSceneActive ? "Media scene" : "Spotlight"
                        important: true
                    }
                }

                Text {
                    width: parent.width
                    text: root.activePlayer ? root.displayTitle : ""
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: root.immersiveMode ? 25 : 21
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.activePlayer ? root.displayArtist : ""
                    color: root.theme.drawer.text
                    opacity: 0.90
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: root.immersiveMode ? 14 : 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.activePlayer ? root.displayAlbum : ""
                    visible: text.length > 0
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }

                Item { width: 1; height: root.immersiveMode ? 3 : 1 }

                Row {
                    width: parent.width
                    Text {
                        width: parent.width / 2
                        text: "TRACK SIGNAL"
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.1
                    }
                    Text {
                        width: parent.width / 2
                        text: root.timelineAvailable ? Math.round(root.trackProgress * 100) + "%" : "LIVE"
                        horizontalAlignment: Text.AlignRight
                        color: root.activePlayer && root.activePlayer.isPlaying
                            ? root.theme.drawer.accent : root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }
                }

                MediaFingerprint {
                    width: parent.width
                    height: root.immersiveMode ? 52 : 36
                    theme: root.theme
                    seed: root.fingerprintSeed
                    progress: root.trackProgress
                }

                Item { width: 1; height: root.immersiveMode ? 4 : 1 }

                Row {
                    spacing: 10
                    anchors.horizontalCenter: parent.horizontalCenter

                    MediaControlButton {
                        theme: root.theme
                        iconText: root.theme.drawer.icons.previous
                        enabled: !!root.activePlayer && root.activePlayer.canGoPrevious
                        tooltipText: "Previous"
                        onClicked: root.activePlayer.previous()
                    }
                    MediaControlButton {
                        theme: root.theme
                        primary: true
                        selected: !!root.activePlayer && root.activePlayer.isPlaying
                        iconText: root.activePlayer && root.activePlayer.isPlaying
                            ? root.theme.drawer.icons.pause : root.theme.drawer.icons.play
                        enabled: !!root.activePlayer && root.activePlayer.canTogglePlaying
                        tooltipText: root.activePlayer && root.activePlayer.isPlaying ? "Pause" : "Play"
                        onClicked: root.activePlayer.togglePlaying()
                    }
                    MediaControlButton {
                        theme: root.theme
                        iconText: root.theme.drawer.icons.next
                        enabled: !!root.activePlayer && root.activePlayer.canGoNext
                        tooltipText: "Next"
                        onClicked: root.activePlayer.next()
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 330)
            spacing: 10
            visible: !root.hasPlayer

            MediaFingerprint {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 240)
                height: 34
                theme: root.theme
                seed: "Collective idle media"
                progress: 0
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.theme.drawer.icons.media
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 34
            }
            Text {
                width: parent.width
                text: "Nothing playing"
                horizontalAlignment: Text.AlignHCenter
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: "Start playback in an MPRIS-compatible app and Collective will build the scene here."
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        visible: root.hasPlayer
        label: "Timeline"
        iconText: root.theme.drawer.icons.clock
        summary: root.timelineAvailable
            ? root.timeText(root.displayPosition) + " / " + root.timeText(root.activePlayer.length)
            : "Position unavailable"

        Column {
            width: parent.width
            spacing: 6

            Slider {
                id: progressSlider
                width: parent.width
                height: 22
                from: 0
                to: root.timelineAvailable ? Math.max(1, root.activePlayer.length) : 1
                value: root.displayPosition
                enabled: root.absoluteSeekAvailable
                hoverEnabled: true

                onMoved: root.displayPosition = value
                onPressedChanged: {
                    if (!pressed)
                        root.seekAbsolute(value)
                }

                background: Rectangle {
                    x: progressSlider.leftPadding
                    y: progressSlider.topPadding + progressSlider.availableHeight / 2 - height / 2
                    width: progressSlider.availableWidth
                    height: 6
                    radius: height / 2
                    color: root.theme.drawer.track
                    Rectangle {
                        width: progressSlider.visualPosition * parent.width
                        height: parent.height
                        radius: parent.radius
                        color: root.theme.drawer.accent
                    }
                }
                handle: Rectangle {
                    visible: progressSlider.enabled
                    x: progressSlider.leftPadding + progressSlider.visualPosition * (progressSlider.availableWidth - width)
                    y: progressSlider.topPadding + progressSlider.availableHeight / 2 - height / 2
                    width: progressSlider.pressed ? 14 : 11
                    height: width
                    radius: width / 2
                    color: root.theme.drawer.text
                    border.width: 2
                    border.color: root.theme.drawer.accent
                    Behavior on width { NumberAnimation { duration: root.theme.drawer.duration } }
                }
            }

            Row {
                width: parent.width
                Text {
                    width: parent.width / 2
                    text: root.timeText(root.displayPosition)
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 10
                }
                Text {
                    width: parent.width / 2
                    text: root.timelineAvailable
                        ? "−" + root.timeText(Math.max(0, root.activePlayer.length - root.displayPosition))
                        : "--:--"
                    horizontalAlignment: Text.AlignRight
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 10
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                visible: root.activePlayer && root.activePlayer.canSeek

                MediaControlButton {
                    width: 34; height: 34
                    theme: root.theme
                    iconText: root.theme.drawer.icons.rewind
                    tooltipText: "Back 10 seconds"
                    onClicked: root.seekRelative(-10)
                }
                StatusPill {
                    theme: root.theme
                    iconText: root.absoluteSeekAvailable ? root.theme.drawer.icons.check : root.theme.drawer.icons.clock
                    text: root.absoluteSeekAvailable ? "Seekable" : "Relative seek"
                    active: root.absoluteSeekAvailable
                }
                MediaControlButton {
                    width: 34; height: 34
                    theme: root.theme
                    iconText: root.theme.drawer.icons.forward
                    tooltipText: "Forward 10 seconds"
                    onClicked: root.seekRelative(10)
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 1
        width: parent.width
        theme: root.theme
        visible: root.hasPlayer
        label: "Playback"
        summary: root.mediaSceneActive ? "Media scene" : (root.spotlightMode ? "Spotlight scene" : (root.activePlayer && root.activePlayer.isPlaying ? "Active session" : "Session controls"))

        Flow {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            ActionTile {
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.spotlight
                text: "Spotlight"
                checked: root.spotlightMode
                showCheck: true
                onClicked: root.spotlightMode = !root.spotlightMode
            }
            ActionTile {
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.playerPinned ? root.theme.drawer.icons.unpin : root.theme.drawer.icons.pin
                text: root.playerPinned ? "Release source" : "Pin source"
                checked: root.playerPinned
                showCheck: true
                onClicked: {
                    if (root.playerPinned) {
                        root.playerPinned = false
                        root.manualPlayer = null
                    } else if (root.activePlayer) {
                        root.manualPlayer = root.activePlayer
                        root.playerPinned = true
                    }
                }
            }
            ActionTile {
                visible: !!root.activePlayer
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.pin
                text: root.trackLocked ? "Unlock track" : "Lock track"
                checked: root.trackLocked
                showCheck: true
                onClicked: root.trackLocked = !root.trackLocked
            }
            ActionTile {
                visible: stableIdentity.pending
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.media
                text: "Adopt update"
                onClicked: stableIdentity.adoptPending()
            }
            ActionTile {
                visible: root.activePlayer && root.activePlayer.shuffleSupported && root.activePlayer.canControl
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.shuffle
                text: root.activePlayer && root.activePlayer.shuffle ? "Shuffle on" : "Shuffle off"
                checked: !!root.activePlayer && root.activePlayer.shuffle
                onClicked: root.activePlayer.shuffle = !root.activePlayer.shuffle
            }
            ActionTile {
                visible: root.activePlayer && root.activePlayer.loopSupported && root.activePlayer.canControl
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.repeat
                text: root.loopLabel()
                checked: root.loopActive()
                onClicked: root.cycleLoop()
            }
            ActionTile {
                visible: root.activePlayer && root.activePlayer.canRaise
                width: 132; height: 34
                theme: root.theme; horizontal: true
                iconText: root.theme.drawer.icons.focus
                text: "Focus player"
                onClicked: root.activePlayer.raise()
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 2
        width: parent.width
        theme: root.theme
        visible: root.players.length > 1
        label: "Sources"
        iconText: root.theme.drawer.icons.route
        summary: root.players.length + " players"

        Flow {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            Repeater {
                model: root.players
                delegate: MediaSourceCard {
                    required property var modelData
                    width: Math.max(154, Math.min(228, (root.width - root.theme.drawer.smallGap) / 2))
                    theme: root.theme
                    title: root.playerName(modelData)
                    subtitle: modelData.isPlaying ? "Playing now"
                        : modelData === root.activePlayer ? "Selected source" : "Available source"
                    selected: modelData === root.activePlayer
                    playing: !!modelData.isPlaying
                    onClicked: {
                        root.manualPlayer = modelData
                        root.playerPinned = true
                        root.trackLocked = false
                        root.spotlightMode = false
                        Qt.callLater(() => {
                            stableIdentity.adoptPending()
                            root.syncPosition()
                        })
                    }
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 3
        width: parent.width
        theme: root.theme
        label: "Visual Music Room"
        iconText: root.theme.drawer.icons.search
        summary: "YouTube search in Collective Stage"

        Row {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            TextField {
                id: mediaYoutubeSearch
                width: Math.max(1, parent.width - openMusicRoom.width - root.theme.drawer.smallGap)
                height: 38
                placeholderText: "Search YouTube…"
                color: root.theme.drawer.text
                placeholderTextColor: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
                selectByMouse: true
                background: Rectangle {
                    radius: 10
                    color: root.theme.withAlpha(root.theme.text, 0.045)
                    border.width: 1
                    border.color: mediaYoutubeSearch.activeFocus
                        ? root.theme.withAlpha(root.theme.drawer.accent, 0.72)
                        : root.theme.withAlpha(root.theme.border, 0.14)
                }
                leftPadding: 12
                rightPadding: 12
                onAccepted: {
                    if (text.trim().length > 0)
                        root.theme.openMusicSearch(text)
                    else
                        root.theme.openStage("music")
                }
            }

            ActionTile {
                id: openMusicRoom
                width: 122
                height: 38
                theme: root.theme
                horizontal: true
                iconText: root.theme.drawer.icons.media
                text: mediaYoutubeSearch.text.trim().length > 0 ? "Search" : "Open room"
                onClicked: {
                    if (mediaYoutubeSearch.text.trim().length > 0)
                        root.theme.openMusicSearch(mediaYoutubeSearch.text)
                    else
                        root.theme.openStage("music")
                }
            }
        }

        Text {
            width: parent.width
            text: "YouTube queries are opt-in and run only after you submit them. Stage unloads the search process when it closes."
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 9
            wrapMode: Text.WordWrap
        }
    }

    Timer {
        interval: 750
        repeat: true
        running: root.visible && !!root.activePlayer && root.activePlayer.isPlaying
        onTriggered: {
            if (!root.activePlayer)
                return
            root.activePlayer.positionChanged()
            if (!progressSlider.pressed)
                root.syncPosition()
        }
    }
}
