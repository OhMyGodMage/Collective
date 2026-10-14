import QtQuick
import QtQuick.Controls
import Quickshell
import Collective.Media as NativeMedia
import "../.." as Collective

Rectangle {
    id: root

    required property var room
    required property var theme

    signal stageLoaded()
    signal stageLoadFailed(string message)

    readonly property alias backendReady: videoPlayer.backendReady
    readonly property alias active: videoPlayer.active
    readonly property alias loading: videoPlayer.loading
    readonly property alias playing: videoPlayer.playing
    readonly property alias position: videoPlayer.position
    readonly property alias duration: videoPlayer.duration
    readonly property alias mediaTitle: videoPlayer.title
    readonly property alias errorString: videoPlayer.errorString
    readonly property alias volume: videoPlayer.volume
    readonly property alias videoAspect: videoPlayer.videoAspect
    readonly property alias playlistIndex: videoPlayer.playlistIndex
    readonly property alias playlistCount: videoPlayer.playlistCount
    readonly property bool seeking: progressSlider.pressed
    readonly property bool videoAvailable: root.room.playbackOwner === "stage"
    property var chapterMarkers: []
    property bool cinemaControlsVisible: false
    readonly property real artworkSourceAspect: art.status === Image.Ready && art.sourceSize.height > 0
        ? Math.max(0.35, Math.min(3.2, Number(art.sourceSize.width) / Number(art.sourceSize.height)))
        : 1.0
    readonly property bool artworkWide: root.artworkSourceAspect > 1.18
    readonly property string effectiveHeroMode: {
        const requested = String(root.room.heroMode || "auto")
        if (requested === "video")
            return root.videoAvailable ? "video" : "art"
        if (requested === "art")
            return "art"
        return root.videoAvailable ? "video" : "art"
    }

    radius: root.room.videoExpanded ? 0 : 28
    color: root.room.videoExpanded ? "transparent" : root.room.stageMaterial(0.27, 0.66)
    border.width: root.room.videoExpanded ? 0 : 1
    border.color: root.room.stageFrame(0.27, root.room.playbackPlaying ? 0.46 : 0.20)


    function loadPlaylist(urls, startIndex, startSeconds, autoplay) {
        videoPlayer.loadPlaylist(urls, startIndex, startSeconds, autoplay)
    }

    function appendSource(url) {
        videoPlayer.appendSource(url)
    }

    function removePlaylistIndex(index) {
        videoPlayer.removePlaylistIndex(index)
    }

    function movePlaylistIndex(from, to) {
        videoPlayer.movePlaylistIndex(from, to)
    }

    function playPlaylistIndex(index) {
        videoPlayer.playPlaylistIndex(index)
    }

    function next() {
        videoPlayer.playlistNext()
    }

    function previous() {
        videoPlayer.playlistPrevious()
    }

    function togglePause() {
        videoPlayer.togglePause()
    }

    function play() {
        videoPlayer.play()
    }

    function pause() {
        videoPlayer.pause()
    }

    function seek(seconds) {
        videoPlayer.seek(seconds)
    }

    function setVolume(value) {
        videoPlayer.volume = Math.max(0, Math.min(1, Number(value)))
    }

    function refreshChapterMarkers() {
        if (!root.videoAvailable || !videoPlayer.backendReady || Number(root.duration || 0) <= 0) {
            root.chapterMarkers = []
            return
        }
        try {
            // mpv chapter-list is optional. Unsupported formats/properties fail closed.
            const raw = videoPlayer.getProperty("chapter-list")
            const entries = Array.isArray(raw) ? raw
                : (raw && Array.isArray(raw.value) ? raw.value : [])
            const duration = Number(root.duration || 0)
            const result = []
            for (let i = 0; i < entries.length && result.length < 100; ++i) {
                const entry = entries[i]
                const time = Number(entry && (entry.time !== undefined ? entry.time : entry.start))
                if (!isFinite(time) || time < 0 || time >= duration)
                    continue
                result.push({
                    time: time,
                    title: String(entry.title || ("Chapter " + (i + 1))).slice(0, 120)
                })
            }
            root.chapterMarkers = result
        } catch (error) {
            root.chapterMarkers = []
        }
    }


    function setFrameFill(value) {
        root.room.videoFrameFill = !!value
    }

    function stopPlayback() {
        videoPlayer.stop()
    }

    function configureYoutubeResolver() {
        const resolver = Quickshell.shellDir + "/scripts/ytdlp-resolver.py"
        videoPlayer.setProperty("script-opts", "ytdl_hook-ytdl_path=" + resolver)
    }

    Connections {
        target: videoPlayer
        function onDurationChanged() { Qt.callLater(() => root.refreshChapterMarkers()) }
        function onTitleChanged() { Qt.callLater(() => root.refreshChapterMarkers()) }
        function onPlaylistIndexChanged() { Qt.callLater(() => root.refreshChapterMarkers()) }
        function onActiveChanged() { Qt.callLater(() => root.refreshChapterMarkers()) }
        function onPlayingChanged() { Qt.callLater(() => root.refreshChapterMarkers()) }
    }

    Column {
        anchors.fill: parent
        anchors.margins: root.room.videoExpanded ? 0 : 20
        spacing: root.room.videoExpanded ? 0 : 9

        Item {
            width: parent.width
            height: root.room.videoExpanded ? 0 : 28
            visible: !root.room.videoExpanded

            // Content mode belongs to the left edge; video presentation belongs
            // to the right edge so AUTO/VIDEO/ART no longer reads as one mixed
            // control group with FIT/FILL/FULL.
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: [
                        {key: "auto", label: "AUTO"},
                        {key: "video", label: "VIDEO"},
                        {key: "art", label: "ART"}
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool selected: String(root.room.heroMode || "auto") === modelData.key
                        readonly property bool modeEnabled: modelData.key !== "video" || root.videoAvailable
                        width: 60
                        height: 26
                        radius: 8
                        opacity: modeEnabled ? 1 : 0.38
                        color: selected
                            ? root.room.stageFrame(0.28, 0.18)
                            : heroModeMouse.containsMouse && modeEnabled
                                ? root.room.stageFrame(0.28, 0.10)
                                : root.room.stageMaterial(0.28, 0.36)
                        border.width: 1
                        border.color: selected
                            ? root.room.stageFrame(0.28, 0.48)
                            : root.room.stageFrame(0.28, 0.16)

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            font.weight: parent.selected ? Font.DemiBold : Font.Medium
                            font.letterSpacing: 0.6
                        }

                        MouseArea {
                            id: heroModeMouse
                            anchors.fill: parent
                            enabled: parent.modeEnabled
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.room.heroMode = modelData.key
                        }
                    }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Repeater {
                    model: [
                        {key: "cinema", label: "CINEMA"},
                        {key: "live", label: "LIVE"},
                        {key: "study", label: "STUDY"}
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool selected: root.room.viewingScene === modelData.key
                        readonly property bool enabledForScene: root.videoAvailable
                        width: modelData.key === "cinema" ? 68 : 58
                        height: 26
                        radius: 8
                        opacity: enabledForScene ? 1 : 0.38
                        color: selected
                            ? root.room.stageFrame(0.30, 0.18)
                            : sceneMouse.containsMouse && enabledForScene
                                ? root.room.stageFrame(0.30, 0.10)
                                : root.room.stageMaterial(0.30, 0.36)
                        border.width: 1
                        border.color: selected
                            ? root.room.stageFrame(0.30, 0.48)
                            : root.room.stageFrame(0.30, 0.16)

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.35
                        }
                        MouseArea {
                            id: sceneMouse
                            anchors.fill: parent
                            enabled: parent.enabledForScene
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.room.setViewingScene(modelData.key)
                        }
                    }
                }
            }
        }

        Rectangle {
            id: mediaFrame
            readonly property real sourceAspect: Math.max(0.25, Math.min(4.0, Number(root.videoAspect || (16 / 9))))
            readonly property real videoMaxHeight: root.room.videoExpanded
                ? Math.max(1, parent.height) : Math.max(1, parent.height * 0.55)
            readonly property real aspectWidth: root.room.videoExpanded
                ? parent.width : Math.min(parent.width, videoMaxHeight * sourceAspect)
            readonly property real aspectHeight: root.room.videoExpanded
                ? parent.height : aspectWidth / sourceAspect
            readonly property real artworkMaxHeight: root.room.videoExpanded
                ? Math.max(1, parent.height) : Math.max(220, parent.height * 0.54)
            readonly property real artworkWidth: root.room.videoExpanded
                ? parent.width : Math.min(parent.width, artworkMaxHeight * root.artworkSourceAspect)
            readonly property real artworkHeight: root.room.videoExpanded
                ? parent.height : Math.min(artworkMaxHeight, artworkWidth / root.artworkSourceAspect)
            width: root.effectiveHeroMode === "video"
                ? (root.room.videoFrameFill || root.room.videoExpanded ? aspectWidth : parent.width)
                : artworkWidth
            height: root.effectiveHeroMode === "video"
                ? (root.room.videoFrameFill || root.room.videoExpanded
                    ? aspectHeight
                    : Math.min(videoMaxHeight, width * 9 / 16))
                : artworkHeight
            anchors.horizontalCenter: parent.horizontalCenter
            radius: root.room.videoExpanded ? 0
                : root.artworkWide && root.effectiveHeroMode === "art" ? 24 : 28
            color: root.room.videoExpanded ? "#000000" : root.theme.wallpaperMaterialAt(0.27)
            border.width: root.room.videoExpanded ? 0 : 1
            border.color: root.room.playbackPlaying
                ? root.room.stageFrame(0.27, 0.78)
                : root.room.stageFrame(0.27, 0.28)
            clip: true

            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            NativeMedia.MpvVideoItem {
                id: videoPlayer
                anchors.fill: parent
                // Preserve source aspect in every scene. In Cinema, crop-to-fill hides
                // unused side space by cropping excess image, never by stretching it.
                cropToFill: root.room.videoExpanded
                visible: root.effectiveHeroMode === "video" && root.videoAvailable
                onBackendReadyChanged: {
                    if (backendReady)
                        root.configureYoutubeResolver()
                }
                Component.onCompleted: {
                    if (backendReady)
                        root.configureYoutubeResolver()
                }
                onMediaLoaded: root.stageLoaded()
                onLoadFailed: message => root.stageLoadFailed(message)
            }

            Image {
                id: art
                anchors.fill: parent
                anchors.margins: 1
                source: root.room.displayArtUrl
                asynchronous: true
                cache: true
                fillMode: Image.PreserveAspectFit
                visible: root.effectiveHeroMode === "art" && status === Image.Ready

                Behavior on opacity { NumberAnimation { duration: 180 } }
            }

            Collective.MediaFingerprint {
                anchors.fill: parent
                anchors.margins: 28
                visible: root.effectiveHeroMode === "art" && art.status !== Image.Ready
                theme: root.theme
                seed: root.room.displayTitle + "|" + root.room.displayArtist + "|" + root.room.displayAlbum
                progress: root.room.progress
                barCount: 28
                barGap: 4
            }

            Rectangle {
                anchors.fill: parent
                visible: root.videoAvailable && root.effectiveHeroMode === "video" && videoPlayer.loading
                color: root.theme.withAlpha(root.theme.background, 0.40)

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "LOADING IN STAGE"
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.0
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "libmpv · hardware decode"
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 42
                color: root.room.stageMaterial(0.27, 0.86)
                visible: root.room.playbackOwner === "external" && root.room.stablePending

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(1, parent.width - adoptPending.width - 20)
                        text: root.room.trackLocked
                            ? "Track locked · browser update held"
                            : "Preview guard · verifying metadata change"
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        id: adoptPending
                        anchors.verticalCenter: parent.verticalCenter
                        width: 58
                        height: 25
                        radius: 8
                        color: adoptMouse.containsMouse
                            ? root.room.stageFrame(0.28, 0.20)
                            : root.room.stageFrame(0.28, 0.10)
                        border.width: 1
                        border.color: root.room.stageFrame(0.28, 0.30)
                        Text {
                            anchors.centerIn: parent
                            text: "Adopt"
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: adoptMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.room.adoptPendingTrack()
                        }
                    }
                }
            }
 
            // Cinema controls are presentation-only. They call the existing room
            // playback/seek APIs and never replace or recreate the MPV playback owner.
            HoverHandler {
                id: cinemaPointer
                enabled: root.room.videoExpanded
                onPointChanged: {
                    const x = point.position.x
                    const y = point.position.y
                    const inTopZone = y >= 14 && y <= 54
                        && x >= cinemaTopBar.x && x <= cinemaTopBar.x + cinemaTopBar.width
                    const inBottomZone = y >= parent.height - 102 && y <= parent.height - 14
                        && x >= 16 && x <= parent.width - 16
                    if (inTopZone || inBottomZone) {
                        root.cinemaControlsVisible = true
                        cinemaControlsIdle.restart()
                    } else if (!cinemaTopHover.hovered && !cinemaBottomHover.hovered) {
                        root.cinemaControlsVisible = false
                        cinemaControlsIdle.stop()
                    }
                }
                onHoveredChanged: {
                    if (!hovered) {
                        cinemaControlsIdle.stop()
                        root.cinemaControlsVisible = false
                    }
                }
            }

            Timer {
                id: cinemaControlsIdle
                interval: 2400
                repeat: false
                onTriggered: {
                    if (cinemaTopHover.hovered || cinemaBottomHover.hovered)
                        restart()
                    else
                        root.cinemaControlsVisible = false
                }
            }

            Connections {
                target: root.room
                function onVideoExpandedChanged() {
                    if (root.room.videoExpanded) {
                        root.cinemaControlsVisible = false
                        cinemaControlsIdle.stop()
                    } else {
                        cinemaControlsIdle.stop()
                        root.cinemaControlsVisible = false
                    }
                }
            }

            Item {
                id: cinemaControlsOverlay
                anchors.fill: parent
                z: 100
                visible: root.room.videoExpanded
                opacity: root.cinemaControlsVisible ? 1 : 0
                enabled: visible && root.cinemaControlsVisible
                Behavior on opacity {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

            Rectangle {
                id: cinemaTopBar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.topMargin: 14
                width: Math.min(parent.width - 32, Math.max(220, Math.min(760, cinemaTitleLabel.implicitWidth + 28)))
                height: 40
                radius: 12
                color: root.room.stageMaterial(0.23, 0.68)
                border.width: 1
                border.color: root.room.stageFrame(0.23, 0.38)
                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    height: 1
                    radius: 1
                    color: root.room.stageFrame(0.23, 0.24)
                }

                HoverHandler {
                    id: cinemaTopHover
                    onHoveredChanged: {
                        if (hovered) {
                            root.cinemaControlsVisible = true
                            cinemaControlsIdle.restart()
                        }
                    }
                }

                Text {
                    id: cinemaTitleLabel
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: Text.AlignVCenter
                    text: String(root.room.displayTitle || "Cinema")
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            Rectangle {
                id: cinemaBottomBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.bottomMargin: 14
                height: 88
                radius: 14
                clip: true
                color: root.room.stageMaterial(0.23, 0.72)
                border.width: 1
                border.color: root.room.stageFrame(0.23, 0.40)

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    height: 1
                    radius: 1
                    color: root.room.stageFrame(0.23, 0.26)
                }

                HoverHandler {
                    id: cinemaBottomHover
                    onHoveredChanged: {
                        if (hovered) {
                            root.cinemaControlsVisible = true
                            cinemaControlsIdle.restart()
                        }
                    }
                }

                Column {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 3

                    Row {
                        width: parent.width
                        height: 12
                        Text {
                            width: parent.width * 0.50
                            text: root.room.timelineAvailable
                                ? root.room.timeText(root.room.displayPosition) : "LIVE"
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            width: parent.width * 0.50
                            text: root.room.timelineAvailable
                                ? root.room.timeText(root.room.playbackLength) : "SEEK UNAVAILABLE"
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            horizontalAlignment: Text.AlignRight
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    Slider {
                        id: cinemaProgressSlider
                        width: parent.width
                        height: 16
                        from: 0
                        to: root.room.timelineAvailable ? Math.max(1, Number(root.room.playbackLength)) : 1
                        value: root.room.displayPosition
                        enabled: root.room.absoluteSeekAvailable
                        onMoved: root.room.displayPosition = value
                        onPressedChanged: {
                            if (!pressed && root.room.absoluteSeekAvailable)
                                root.room.seekPlayback(value)
                        }
                        background: Rectangle {
                            x: cinemaProgressSlider.leftPadding
                            y: cinemaProgressSlider.topPadding
                                + cinemaProgressSlider.availableHeight / 2 - height / 2
                            width: cinemaProgressSlider.availableWidth
                            height: 4
                            radius: 2
                            color: root.theme.drawer.track
                            Rectangle {
                                width: cinemaProgressSlider.visualPosition * parent.width
                                height: parent.height
                                radius: parent.radius
                                color: root.theme.drawer.accent
                            }
                            Repeater {
                                model: root.chapterMarkers
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property real markerTime: Math.max(0, Number(modelData.time || 0))
                                    width: 3
                                    height: 8
                                    radius: 1
                                    x: Math.max(0, Math.min(parent.width - width,
                                        markerTime / Math.max(1, root.room.playbackLength) * parent.width - width / 2))
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: root.theme.drawer.muted
                                }
                            }
                            Repeater {
                                model: root.room.momentsForCurrentMedia()
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property real markerTime: Math.max(0, Number(modelData.time || 0))
                                    width: 4
                                    height: 10
                                    radius: 1
                                    x: Math.max(0, Math.min(parent.width - width,
                                        markerTime / Math.max(1, root.room.playbackLength) * parent.width - width / 2))
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: root.theme.drawer.accent
                                }
                            }
                        }
                        handle: Rectangle {
                            visible: cinemaProgressSlider.enabled
                            x: cinemaProgressSlider.leftPadding
                                + cinemaProgressSlider.visualPosition * (cinemaProgressSlider.availableWidth - width)
                            y: cinemaProgressSlider.topPadding
                                + cinemaProgressSlider.availableHeight / 2 - height / 2
                            width: 9
                            height: 9
                            radius: 5
                            color: root.theme.drawer.text
                            border.width: 1
                            border.color: root.theme.drawer.accent
                        }
                    }

                    Item {
                        width: parent.width
                        height: 30

                        Row {
                            id: cinemaMainControls
                            anchors.left: parent.left
                            anchors.right: cinemaSceneSwitcher.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            height: 30
                            spacing: 7

                            Collective.MediaControlButton {
                                theme: root.theme
                                width: 30
                                height: 30
                                iconText: root.theme.drawer.icons.previous
                                enabled: root.room.playbackCanPrevious
                                tooltipText: "Previous"
                                onClicked: root.room.previousPlayback()
                            }
                            Collective.MediaControlButton {
                                theme: root.theme
                                primary: true
                                width: 30
                                height: 30
                                selected: root.room.playbackPlaying
                                iconText: root.room.playbackPlaying
                                    ? root.theme.drawer.icons.pause : root.theme.drawer.icons.play
                                enabled: root.room.playbackCanToggle
                                tooltipText: root.room.playbackPlaying ? "Pause" : "Play"
                                onClicked: root.room.togglePlayback()
                            }
                            Collective.MediaControlButton {
                                theme: root.theme
                                width: 30
                                height: 30
                                iconText: root.theme.drawer.icons.next
                                enabled: root.room.playbackCanNext
                                tooltipText: "Next"
                                onClicked: root.room.nextPlayback()
                            }

                            Rectangle {
                                id: cinemaVolumeGroup
                                width: 172
                                height: 24
                                radius: 8
                                color: root.room.stageMaterial(0.30, 0.42)
                                border.width: 1
                                border.color: root.room.stageFrame(0.30, 0.22)
                                transform: Translate { y: 3 }
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6
                                    Text {
                                        width: 23
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "VOL"
                                        color: root.theme.drawer.muted
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 7
                                        font.weight: Font.DemiBold
                                    }
                                    Slider {
                                        id: cinemaVolumeSlider
                                        width: 92
                                        height: 22
                                        anchors.verticalCenter: parent.verticalCenter
                                        from: 0
                                        to: 100
                                        value: Math.max(0, Math.min(100, Number(root.volume || 0) * 100))
                                        onMoved: root.setVolume(value / 100.0)
                                        background: Rectangle {
                                            x: cinemaVolumeSlider.leftPadding
                                            y: cinemaVolumeSlider.topPadding
                                                + cinemaVolumeSlider.availableHeight / 2 - height / 2
                                            width: cinemaVolumeSlider.availableWidth
                                            height: 4
                                            radius: 2
                                            color: root.theme.drawer.track
                                            Rectangle {
                                                width: cinemaVolumeSlider.visualPosition * parent.width
                                                height: parent.height
                                                radius: parent.radius
                                                color: root.theme.drawer.accent
                                            }
                                        }
                                        handle: Rectangle {
                                            x: cinemaVolumeSlider.leftPadding
                                                + cinemaVolumeSlider.visualPosition * (cinemaVolumeSlider.availableWidth - width)
                                            y: cinemaVolumeSlider.topPadding
                                                + cinemaVolumeSlider.availableHeight / 2 - height / 2
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: root.theme.drawer.text
                                            border.width: 1
                                            border.color: root.theme.drawer.accent
                                        }
                                    }
                                    Text {
                                        width: 29
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Math.round(Math.max(0, Math.min(1, Number(root.volume || 0))) * 100) + "%"
                                        color: root.theme.drawer.text
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 8
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }

                            Row {
                                id: cinemaSavedMomentStrip
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter
                                visible: root.room.momentsForCurrentMedia().length > 0
                                Repeater {
                                    model: root.room.momentsForCurrentMedia().slice(0, 3)
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: 46
                                        height: 22
                                        radius: 7
                                        color: cinemaSavedMomentMouse.containsMouse
                                            ? root.room.stageFrame(0.35, 0.18)
                                            : root.room.stageMaterial(0.35, 0.42)
                                        border.width: 1
                                        border.color: root.theme.drawer.accent
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.room.timeText(modelData.time)
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 7
                                        }
                                        MouseArea {
                                            id: cinemaSavedMomentMouse
                                            anchors.fill: parent
                                            enabled: root.room.absoluteSeekAvailable
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: root.room.seekSavedMoment(modelData)
                                            ToolTip.visible: containsMouse
                                            ToolTip.text: String(modelData.title || "Saved moment")
                                                + " · " + root.room.timeText(modelData.time)
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            id: cinemaSceneSwitcher
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Repeater {
                                model: [
                                    {key: "cinema", label: "CINEMA"},
                                    {key: "live", label: "LIVE"},
                                    {key: "study", label: "STUDY"}
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool selected: root.room.viewingScene === modelData.key
                                    width: modelData.key === "cinema" ? 65 : 54
                                    height: 24
                                    radius: 8
                                    color: selected
                                        ? root.room.stageFrame(0.30, 0.20)
                                        : cinemaSceneMouse.containsMouse
                                            ? root.room.stageFrame(0.30, 0.10)
                                            : root.room.stageMaterial(0.30, 0.38)
                                    border.width: 1
                                    border.color: selected
                                        ? root.room.stageFrame(0.30, 0.50)
                                        : root.room.stageFrame(0.30, 0.20)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: root.theme.drawer.text
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 7
                                        font.weight: parent.selected ? Font.DemiBold : Font.Medium
                                        font.letterSpacing: 0.25
                                    }
                                    MouseArea {
                                        id: cinemaSceneMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.room.setViewingScene(modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            }
        }

        Text {
            width: parent.width
            visible: !root.room.videoExpanded
            text: root.room.displayTitle
            color: root.theme.drawer.text
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 24
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            maximumLineCount: 2
            wrapMode: Text.Wrap
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: !root.room.videoExpanded
            text: root.room.displayArtist
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: !root.room.videoExpanded && root.room.displayAlbum.length > 0
            text: root.room.displayAlbum
            color: root.theme.withAlpha(root.theme.drawer.muted, 0.74)
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 8
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Collective.MediaFingerprint {
            width: parent.width
            height: 34
            visible: !root.room.videoExpanded
            theme: root.theme
            seed: root.room.displayTitle + "|" + root.room.displayArtist + "|" + root.room.displayAlbum
            progress: root.room.progress
        }

        Slider {
            id: progressSlider
            width: parent.width
            visible: !root.room.videoExpanded
            height: 20
            from: 0
            to: root.room.timelineAvailable ? Math.max(1, root.room.playbackLength) : 1
            value: root.room.displayPosition
            enabled: root.room.absoluteSeekAvailable
            onMoved: root.room.displayPosition = value
            onPressedChanged: {
                if (!pressed && root.room.absoluteSeekAvailable)
                    root.room.seekPlayback(value)
            }
            background: Rectangle {
                x: progressSlider.leftPadding
                y: progressSlider.topPadding + progressSlider.availableHeight / 2 - height / 2
                width: progressSlider.availableWidth
                height: 5
                radius: 3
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
                width: 10
                height: 10
                radius: 5
                color: root.theme.drawer.text
                border.width: 2
                border.color: root.theme.drawer.accent
            }
        }

        Item {
            id: frameglassTimeline
            width: parent.width
            height: visible ? 14 : 0
            visible: !root.room.videoExpanded && root.room.viewingScene === "study"
                && root.room.timelineAvailable

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 2
                radius: 1
                color: root.theme.drawer.track
            }
            Repeater {
                model: root.chapterMarkers
                delegate: Rectangle {
                    required property var modelData
                    readonly property real markerTime: Math.max(0, Number(modelData.time || 0))
                    width: 3
                    height: 9
                    radius: 1
                    x: Math.max(0, Math.min(frameglassTimeline.width - width,
                        markerTime / Math.max(1, root.room.playbackLength) * frameglassTimeline.width - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.theme.drawer.muted
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.room.seekPlayback(modelData.time)
                        ToolTip.visible: containsMouse
                        ToolTip.text: modelData.title
                    }
                }
            }
            Repeater {
                model: root.room.momentsForCurrentMedia()
                delegate: Rectangle {
                    required property var modelData
                    readonly property real markerTime: Math.max(0, Number(modelData.time || 0))
                    width: 5
                    height: 12
                    radius: 2
                    x: Math.max(0, Math.min(frameglassTimeline.width - width,
                        markerTime / Math.max(1, root.room.playbackLength) * frameglassTimeline.width - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.theme.drawer.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.room.seekSavedMoment(modelData)
                        ToolTip.visible: containsMouse
                        ToolTip.text: root.room.timeText(modelData.time) + " · Saved moment"
                    }
                }
            }
        }

        Row {
            width: parent.width
            visible: !root.room.videoExpanded
            Text {
                width: parent.width / 2
                text: root.room.timeText(root.room.displayPosition)
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 8
            }
            Text {
                width: parent.width / 2
                text: root.room.timelineAvailable ? root.room.timeText(root.room.playbackLength) : "--:--"
                horizontalAlignment: Text.AlignRight
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 8
            }
        }

        Row {
            width: parent.width
            height: visible ? 24 : 0
            visible: !root.room.videoExpanded && root.room.viewingScene === "study"
            spacing: 5

            Rectangle {
                width: 98
                height: 22
                radius: 7
                opacity: root.room.timelineAvailable && root.room.absoluteSeekAvailable ? 1 : 0.38
                color: saveMomentMouse.containsMouse
                    ? root.room.stageFrame(0.34, 0.17) : root.room.stageMaterial(0.34, 0.38)
                border.width: 1
                border.color: root.room.stageFrame(0.34, 0.30)
                Text {
                    anchors.centerIn: parent
                    text: "+ SAVE MOMENT"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: saveMomentMouse
                    anchors.fill: parent
                    enabled: root.room.timelineAvailable && root.room.absoluteSeekAvailable
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.room.saveCurrentMoment()
                }
            }

            Repeater {
                model: root.room.momentsForCurrentMedia().slice(0, 4)
                delegate: Rectangle {
                    required property var modelData
                    width: 66
                    height: 22
                    radius: 7
                    color: momentMouse.containsMouse
                        ? root.room.stageFrame(0.35, 0.17) : root.room.stageMaterial(0.35, 0.38)
                    border.width: 1
                    border.color: root.theme.drawer.accent
                    Text {
                        anchors.centerIn: parent
                        text: root.room.timeText(modelData.time)
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                    }
                    MouseArea {
                        id: momentMouse
                        anchors.fill: parent
                        enabled: root.room.absoluteSeekAvailable
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.room.seekSavedMoment(modelData)
                        ToolTip.visible: containsMouse
                        ToolTip.text: String(modelData.title || "Saved moment") + " · " + root.room.timeText(modelData.time)
                    }
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.room.videoExpanded
            spacing: 13

            Collective.MediaControlButton {
                theme: root.theme
                iconText: root.theme.drawer.icons.previous
                enabled: root.room.playbackCanPrevious
                tooltipText: "Previous"
                onClicked: root.room.previousPlayback()
            }
            Collective.MediaControlButton {
                theme: root.theme
                primary: true
                selected: root.room.playbackPlaying
                iconText: root.room.playbackPlaying
                    ? root.theme.drawer.icons.pause
                    : root.theme.drawer.icons.play
                enabled: root.room.playbackCanToggle
                tooltipText: root.room.playbackPlaying ? "Pause" : "Play"
                onClicked: root.room.togglePlayback()
            }
            Collective.MediaControlButton {
                theme: root.theme
                iconText: root.theme.drawer.icons.next
                enabled: root.room.playbackCanNext
                tooltipText: "Next"
                onClicked: root.room.nextPlayback()
            }
        }

        Row {
            width: parent.width
            visible: !root.room.videoExpanded
            spacing: 7

            Rectangle {
                width: (parent.width - 7) / 2
                height: 30
                radius: 9
                color: root.room.playbackOwner === "stage"
                    ? root.room.stageFrame(0.31, 0.13)
                    : trackLockMouse.containsMouse
                        ? root.room.stageFrame(0.31, 0.15)
                        : root.room.stageMaterial(0.31, 0.43)
                border.width: 1
                border.color: root.room.playbackOwner === "stage" || root.room.trackLocked
                    ? root.room.stageFrame(0.31, 0.52)
                    : root.room.stageFrame(0.31, 0.18)
                Text {
                    anchors.centerIn: parent
                    text: root.room.playbackOwner === "stage"
                        ? "Stage owns playback"
                        : root.room.trackLocked ? "Track locked" : "Lock track"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    font.weight: root.room.playbackOwner === "stage" || root.room.trackLocked
                        ? Font.DemiBold : Font.Medium
                }
                MouseArea {
                    id: trackLockMouse
                    anchors.fill: parent
                    enabled: root.room.playbackOwner === "external" && root.room.hasPlayer
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.room.trackLocked = !root.room.trackLocked
                }
            }

            Rectangle {
                width: (parent.width - 7) / 2
                height: 30
                radius: 9
                color: stageExitMouse.containsMouse && stageExitMouse.enabled
                    ? root.room.stageFrame(0.34, 0.15)
                    : root.room.playbackOwner === "stage" || root.room.playerPinned
                        ? root.room.stageFrame(0.34, 0.13)
                        : root.room.stageMaterial(0.34, 0.43)
                border.width: 1
                border.color: root.room.playbackOwner === "stage" || root.room.playerPinned
                    ? root.room.stageFrame(0.34, 0.46)
                    : root.room.stageFrame(0.34, 0.18)
                Text {
                    anchors.centerIn: parent
                    text: root.room.playbackOwner === "stage"
                        ? (root.room.takeoverPlayer ? "Return to source" : "Stop Stage")
                        : root.room.playerPinned ? "Pinned source" : "Auto source"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    font.weight: root.room.playbackOwner === "stage" ? Font.DemiBold : Font.Medium
                }
                MouseArea {
                    id: stageExitMouse
                    anchors.fill: parent
                    enabled: root.room.playbackOwner === "stage" || root.room.playerPinned
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.room.playbackOwner === "stage") {
                            if (root.room.takeoverPlayer)
                                root.room.returnToSource(false)
                            else
                                root.room.stopStagePlayback()
                        } else {
                            root.room.useAutomaticSource()
                        }
                    }
                }
            }
        }
    }
}
