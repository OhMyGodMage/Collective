import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../.." as Collective

Item {
    id: root

    property var controller
    property var theme
    property var settings

    property var manualPlayer: null
    property bool playerPinned: false
    property bool trackLocked: false
    property string deckMode: "now"
    property string heroMode: "auto"
    property string playbackOwner: "external"
    property string viewingScene: root.settings && ["cinema", "live", "study"].indexOf(String(root.settings.musicViewingScene || "live")) >= 0
        ? String(root.settings.musicViewingScene || "live") : "live"
    property var savedMoments: root.settings && Array.isArray(root.settings.musicSavedMoments)
        ? root.settings.musicSavedMoments : []
    property bool musicSettingsWritePending: false
    // FILL matches source aspect in contained scenes without cropping.
    // Cinema allocates the full viewport; native video remains uncropped.
    property bool videoFrameFill: true
    // Page-full expands only the Music hero inside Stage; it is deliberately
    // separate from compositor fullscreen and from Stage's own modal surface.
    property bool videoExpanded: false
    property real displayPosition: 0
    // Plain Space controls retained media only while Music is the visible Stage page;
    // a focused Discover field must continue accepting literal spaces for queries.
    readonly property bool textEntryActive: searchField.activeFocus
    property var stagePlaybackResults: []
    property bool stageQueueLinked: false
    property var takeoverPlayer: null
    property bool takeoverWasPlaying: false

    property var searchResults: []
    property var searchRanking: ({})
    property bool searchBusy: false
    property bool searchAvailable: true
    property string searchError: ""
    property string submittedQuery: ""
    property string selectedResultUrl: ""
    property var queuedResults: []
    property bool actionBusy: false
    property string actionStatus: ""
    property string actionError: ""
    property var youtubeContext: ({configured: false, connected: false, affinity: ({})})
    property bool youtubeContextBusy: false
    property string youtubeContextError: ""
    property string youtubeAuthState: "idle"
    property string youtubeAuthMessage: ""
    property bool youtubeAuthStatusBusy: false
    property bool youtubeAuthRefreshPending: false
    readonly property bool youtubeAuthInProgress: ["starting", "waiting_for_browser", "exchanging_token", "syncing"].indexOf(root.youtubeAuthState) >= 0
    readonly property bool youtubeContextConfigured: !!(root.youtubeContext && root.youtubeContext.configured === true)
    readonly property bool youtubeContextConnected: !!(root.youtubeContext && root.youtubeContext.connected === true)
    readonly property var youtubeContextCounts: root.youtubeContext && root.youtubeContext.counts ? root.youtubeContext.counts : ({})
    readonly property var youtubeSyncInfo: root.youtubeContext && root.youtubeContext.sync ? root.youtubeContext.sync : ({})
    readonly property string youtubeContextSyncStatus: String(root.youtubeSyncInfo.status || "")
    readonly property int youtubeSubscriptionCount: root.youtubeContext ? Number(root.youtubeContext.subscription_count || 0) : 0
    readonly property int youtubeLikedCount: root.youtubeContext ? Number(root.youtubeContext.liked_count || 0) : 0
    readonly property int youtubePlaylistCount: root.youtubeContext ? Number(root.youtubeContext.playlist_count || 0) : 0
    readonly property int maxQueueItems: 24

    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const manualAvailable = root.manualPlayer && root.players.indexOf(root.manualPlayer) >= 0
        if (root.playerPinned && manualAvailable)
            return root.manualPlayer
        const playing = root.players.find(player => player && player.isPlaying)
        return playing || root.players[0] || null
    }
    readonly property bool hasPlayer: !!root.activePlayer
    readonly property bool stagePlaybackActive: root.playbackOwner === "stage"
    readonly property bool hasPlayback: root.stagePlaybackActive || root.hasPlayer
    readonly property var stageCurrentResult: {
        if (!root.stagePlaybackActive || root.stagePlaybackResults.length === 0)
            return null
        const index = hero.playlistIndex >= 0 ? hero.playlistIndex : 0
        return index < root.stagePlaybackResults.length ? root.stagePlaybackResults[index] : root.stagePlaybackResults[0]
    }
    readonly property real playbackLength: root.stagePlaybackActive
        ? Math.max(0, Number(hero.duration || 0))
        : root.hasPlayer && root.activePlayer.lengthSupported ? Math.max(0, Number(root.activePlayer.length || 0)) : 0
    readonly property bool timelineAvailable: root.playbackLength > 0
    readonly property bool absoluteSeekAvailable: root.stagePlaybackActive
        ? root.timelineAvailable && hero.backendReady
        : root.timelineAvailable && root.activePlayer.canSeek && root.activePlayer.positionSupported
    readonly property bool playbackPlaying: root.stagePlaybackActive
        ? hero.playing : !!root.activePlayer && !!root.activePlayer.isPlaying
    readonly property bool playbackCanToggle: root.stagePlaybackActive
        ? hero.backendReady : !!root.activePlayer && !!root.activePlayer.canTogglePlaying
    readonly property bool playbackCanPrevious: root.stagePlaybackActive
        ? hero.playlistIndex > 0 : !!root.activePlayer && !!root.activePlayer.canGoPrevious
    readonly property bool playbackCanNext: root.stagePlaybackActive
        ? hero.playlistIndex >= 0 && hero.playlistIndex + 1 < hero.playlistCount
        : !!root.activePlayer && !!root.activePlayer.canGoNext
    readonly property bool playbackVolumeAvailable: root.stagePlaybackActive
        ? hero.backendReady
        : !!root.activePlayer && !!root.activePlayer.volumeSupported && !!root.activePlayer.canControl
    readonly property real playbackVolume: root.stagePlaybackActive
        ? Math.max(0, Math.min(1, Number(hero.volume || 0)))
        : root.activePlayer ? Math.max(0, Math.min(1, Number(root.activePlayer.volume || 0))) : 0
    readonly property real progress: root.timelineAvailable
        ? Math.max(0, Math.min(1, root.displayPosition / root.playbackLength)) : 0
    readonly property bool stablePending: stableIdentity.pending
    readonly property string takeoverUrl: String(stableIdentity.url || "")
    readonly property bool takeoverAvailable: !root.stagePlaybackActive && root.hasPlayer
        && hero.backendReady
        && root.isSupportedStageUrl(root.takeoverUrl)
        && (!root.activePlayer.isPlaying || root.activePlayer.canPause || root.activePlayer.canTogglePlaying)

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioSinks: Pipewire.ready
        ? Pipewire.nodes.values.filter(node => node && node.isSink && !node.isStream && node.audio)
        : []

    readonly property string displayTitle: root.stagePlaybackActive
        ? (root.stageCurrentResult && root.stageCurrentResult.title
            ? String(root.stageCurrentResult.title)
            : hero.mediaTitle.length > 0 ? hero.mediaTitle : "Playing in Stage")
        : stableIdentity.title.length > 0
            ? stableIdentity.title : (root.hasPlayer ? root.playerName(root.activePlayer) : "Nothing playing")
    readonly property string displayArtist: root.stagePlaybackActive
        ? (root.stageCurrentResult && root.stageCurrentResult.channel
            ? String(root.stageCurrentResult.channel) : "Collective Stage")
        : stableIdentity.artist.length > 0
            ? stableIdentity.artist : (root.hasPlayer
                ? root.playerName(root.activePlayer) : "Start a player or discover something new")
    readonly property string displayAlbum: root.stagePlaybackActive ? "Playing in Stage" : stableIdentity.album
    readonly property string displayArtUrl: root.stagePlaybackActive && root.stageCurrentResult
        ? String(root.stageCurrentResult.thumbnail || "") : stableIdentity.artUrl

    function setMediaSessionActive(value, kind) {
        if (root.controller && typeof root.controller.setMediaSessionActive === "function")
            root.controller.setMediaSessionActive(value, kind)
    }

    function stageMaterial(position, alpha) {
        return root.theme.withAlpha(root.theme.wallpaperMaterialAt(position), alpha)
    }

    function stageFrame(position, alpha) {
        return root.theme.withAlpha(root.theme.wallpaperFrameAt(position), alpha)
    }

    function playerName(player) {
        return player ? String(player.identity || player.desktopEntry || "Media player") : "No source"
    }

    function sinkName(node) {
        return node ? String(node.description || node.nickname || node.name || "Audio output") : "No audio output"
    }

    function timeText(seconds) {
        if (!isFinite(seconds) || seconds < 0)
            return "--:--"
        const value = Math.floor(Number(seconds))
        const hours = Math.floor(value / 3600)
        const minutes = Math.floor((value % 3600) / 60)
        const secs = value % 60
        if (hours > 0)
            return hours + ":" + (minutes < 10 ? "0" : "") + minutes + ":" + (secs < 10 ? "0" : "") + secs
        return minutes + ":" + (secs < 10 ? "0" : "") + secs
    }

    function syncPosition() {
        if (hero.seeking)
            return
        if (root.stagePlaybackActive) {
            root.displayPosition = Math.max(0, Number(hero.position || 0))
            return
        }
        if (!root.activePlayer || !root.activePlayer.positionSupported) {
            root.displayPosition = 0
            return
        }
        root.displayPosition = root.activePlayer.position
    }

    function seekPlayback(seconds) {
        if (!root.absoluteSeekAvailable)
            return
        const target = Math.max(0, Math.min(root.playbackLength, Number(seconds || 0)))
        if (root.stagePlaybackActive)
            hero.seek(target)
        else
            root.activePlayer.position = target
        root.displayPosition = target
    }

    function togglePlayback() {
        if (!root.playbackCanToggle)
            return
        if (root.stagePlaybackActive)
            hero.togglePause()
        else
            root.activePlayer.togglePlaying()
    }

    function toggleVideoExpanded() {
        if (!root.stagePlaybackActive) {
            root.videoExpanded = false
            return false
        }
        root.videoExpanded = !root.videoExpanded
        return true
    }

    function validViewingScene(value) {
        const scene = String(value || "").toLowerCase()
        return ["cinema", "live", "study"].indexOf(scene) >= 0 ? scene : "live"
    }

    function applyViewingScene(value) {
        const scene = root.validViewingScene(value)
        root.viewingScene = scene
        // Cinema expands the in-page Stage presentation; Study uses a contained frame.
        // These properties affect geometry only and never touch the playback session.
        root.videoFrameFill = scene !== "study"
        root.videoExpanded = root.stagePlaybackActive && scene === "cinema"
        return scene
    }

    function setViewingScene(value) {
        root.applyViewingScene(value)
        root.persistMusicSettings()
    }

    function persistMusicSettings() {
        if (!root.settings || typeof root.settings.writeGlobalSettings !== "function")
            return false
        root.musicSettingsWritePending = true
        if (root.settings.settingsWriting)
            return true
        const values = {
            viewingScene: root.validViewingScene(root.viewingScene),
            savedMoments: Array.isArray(root.savedMoments) ? root.savedMoments.slice(0, 200) : []
        }
        if (!root.settings.writeGlobalSettings("music", values)) {
            root.musicSettingsWritePending = false
            root.actionError = String(root.settings.settingsWriteError || "Could not save Music viewing settings")
            root.actionStatus = ""
            return false
        }
        root.musicSettingsWritePending = false
        return true
    }

    function currentMediaKey() {
        const url = String(root.stagePlaybackActive
            ? root.resultUrl(root.stageCurrentResult) : root.takeoverUrl || "")
        const match = url.match(/(?:youtube\.com\/(?:watch\?(?:.*?&)?v=|shorts\/|embed\/)|youtu\.be\/)([A-Za-z0-9_-]{6,})/i)
        if (match)
            return "youtube:" + match[1]
        return "meta:" + (String(root.displayTitle || "").trim().toLowerCase().slice(0, 120))
            + "|" + String(root.displayArtist || "").trim().toLowerCase().slice(0, 120)
    }

    function momentsForCurrentMedia() {
        const key = root.currentMediaKey()
        const moments = Array.isArray(root.savedMoments) ? root.savedMoments : []
        return moments.filter(moment => moment && String(moment.mediaKey || "") === key)
            .slice().sort((a, b) => Number(b.time || 0) - Number(a.time || 0))
    }

    function saveCurrentMoment() {
        if (!root.timelineAvailable || !root.absoluteSeekAvailable) {
            root.actionError = "A seekable timeline is not available for this media"
            root.actionStatus = ""
            return false
        }
        const key = root.currentMediaKey()
        const time = Math.max(0, Math.floor(Number(root.displayPosition || 0)))
        const existing = Array.isArray(root.savedMoments) ? root.savedMoments : []
        for (let i = 0; i < existing.length; ++i) {
            if (existing[i] && String(existing[i].mediaKey || "") === key
                    && Math.abs(Number(existing[i].time || 0) - time) < 2) {
                root.actionStatus = "A saved moment already exists near " + root.timeText(time)
                root.actionError = ""
                return false
            }
        }
        const moment = {
            mediaKey: key,
            title: String(root.displayTitle || "").slice(0, 160),
            artist: String(root.displayArtist || "").slice(0, 160),
            time: time,
            createdAt: Date.now()
        }
        root.savedMoments = [moment].concat(existing).slice(0, 200)
        root.actionStatus = "Saved moment at " + root.timeText(time)
        root.actionError = ""
        root.persistMusicSettings()
        return true
    }

    function seekSavedMoment(moment) {
        if (!moment || !root.absoluteSeekAvailable)
            return false
        root.seekPlayback(Math.max(0, Number(moment.time || 0)))
        return true
    }


    function previousPlayback() {
        if (!root.playbackCanPrevious)
            return
        if (root.stagePlaybackActive)
            hero.previous()
        else
            root.activePlayer.previous()
    }

    function nextPlayback() {
        if (!root.playbackCanNext)
            return
        if (root.stagePlaybackActive)
            hero.next()
        else
            root.activePlayer.next()
    }

    function setPlaybackVolume(value) {
        if (!root.playbackVolumeAvailable)
            return
        const normalized = Math.max(0, Math.min(1, Number(value)))
        if (root.stagePlaybackActive)
            hero.setVolume(normalized)
        else if (root.activePlayer)
            root.activePlayer.volume = normalized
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

    function selectPlayer(player) {
        if (!player)
            return
        if (root.stagePlaybackActive)
            root.stopStagePlayback()
        root.manualPlayer = player
        root.playerPinned = true
        root.trackLocked = false
        Qt.callLater(() => {
            stableIdentity.adoptPending()
            root.syncPosition()
        })
    }

    function useAutomaticSource() {
        root.playerPinned = false
        root.manualPlayer = null
        root.trackLocked = false
        Qt.callLater(root.syncPosition)
    }

    function selectAudioSink(node) {
        if (node)
            Pipewire.preferredDefaultAudioSink = node
    }

    function adoptPendingTrack() {
        stableIdentity.adoptPending()
    }

    function isSupportedStageUrl(value) {
        const url = String(value || "").trim()
        return /^https?:\/\/(www\.)?(youtube\.com|youtu\.be)\//i.test(url)
    }

    function resultFromPlayer(player, url) {
        return {
            url: String(url || ""),
            title: root.displayTitle,
            channel: root.displayArtist,
            thumbnail: root.displayArtUrl,
            duration: player && player.lengthSupported ? Number(player.length || 0) : 0
        }
    }

    function startStagePlayback(results, startIndex, startSeconds, queueLinked, autoplay, sessionKind) {
        if (!hero.backendReady) {
            root.actionError = "Embedded player is still initializing"
            root.actionStatus = ""
            return false
        }
        const boundedResults = []
        const urls = []
        const source = Array.isArray(results) ? results : []
        for (let i = 0; i < source.length && urls.length < root.maxQueueItems; ++i) {
            const url = root.resultUrl(source[i])
            if (!root.isSupportedStageUrl(url))
                continue
            boundedResults.push(source[i])
            urls.push(url)
        }
        if (urls.length === 0) {
            root.actionError = "No Stage-playable YouTube URL was available"
            return false
        }
        const index = Math.max(0, Math.min(urls.length - 1, Number(startIndex || 0)))
        root.stagePlaybackResults = boundedResults
        root.stageQueueLinked = !!queueLinked
        root.playbackOwner = "stage"
        root.setMediaSessionActive(true, sessionKind === "takeover" ? "takeover" : "native")
        root.heroMode = "auto"
        root.actionBusy = true
        root.actionError = ""
        root.actionStatus = "Resolving YouTube source…"
        root.displayPosition = Math.max(0, Number(startSeconds || 0))
        const shouldAutoplay = autoplay === undefined ? true : !!autoplay
        hero.loadPlaylist(urls, index, root.displayPosition, shouldAutoplay)
        return true
    }

    function stopStagePlayback() {
        if (root.playbackOwner !== "stage")
            return
        hero.stopPlayback()
        root.playbackOwner = "external"
        root.stagePlaybackResults = []
        root.stageQueueLinked = false
        root.takeoverPlayer = null
        root.takeoverWasPlaying = false
        root.setMediaSessionActive(false)
        root.actionBusy = false
        root.actionStatus = "Stage playback stopped"
        Qt.callLater(root.syncPosition)
    }

    function resumeExternalPlayer(player) {
        if (!player || root.players.indexOf(player) < 0 || player.isPlaying)
            return
        if (player.canPlay)
            player.play()
        else if (player.canTogglePlaying)
            player.togglePlaying()
    }

    function takeOverActivePlayer() {
        if (!root.takeoverAvailable || !root.activePlayer)
            return
        const player = root.activePlayer
        const url = root.takeoverUrl
        const position = player.positionSupported ? Math.max(0, Number(player.position || 0)) : 0
        root.takeoverPlayer = player
        root.takeoverWasPlaying = !!player.isPlaying
        if (player.isPlaying) {
            if (player.canPause)
                player.pause()
            else if (player.canTogglePlaying)
                player.togglePlaying()
        }
        if (!root.startStagePlayback([root.resultFromPlayer(player, url)], 0, position, false, root.takeoverWasPlaying, "takeover")) {
            if (root.takeoverWasPlaying)
                root.resumeExternalPlayer(player)
            root.takeoverPlayer = null
            root.takeoverWasPlaying = false
        } else {
            root.actionStatus = "Taking over browser playback…"
        }
    }

    function returnToSource(raisePlayer) {
        const player = root.takeoverPlayer
        const shouldResume = root.takeoverWasPlaying
        const position = Math.max(0, Number(hero.position || 0))
        hero.stopPlayback()
        root.playbackOwner = "external"
        root.stagePlaybackResults = []
        root.stageQueueLinked = false
        root.takeoverPlayer = null
        root.takeoverWasPlaying = false
        root.setMediaSessionActive(false)
        root.actionBusy = false
        if (player && root.players.indexOf(player) >= 0) {
            if (position > 0 && player.positionSupported && player.canSeek)
                player.position = player.lengthSupported ? Math.min(player.length, position) : position
            if (shouldResume)
                root.resumeExternalPlayer(player)
            if (raisePlayer && player.canRaise)
                player.raise()
        }
        root.actionStatus = "Returned playback to source"
        Qt.callLater(root.syncPosition)
    }

    function handleStageLoaded() {
        root.actionBusy = false
        root.actionError = ""
        root.actionStatus = root.stageQueueLinked
            ? "Collective queue is playing in Stage" : "Playing in Stage"
        root.syncPosition()
    }

    function handleStageLoadFailed(message) {
        root.actionBusy = false
        const detail = String(message || "Stage player could not load this source")
        root.actionError = detail
        root.actionStatus = ""
        if (root.takeoverPlayer) {
            const player = root.takeoverPlayer
            const shouldResume = root.takeoverWasPlaying
            root.takeoverPlayer = null
            root.takeoverWasPlaying = false
            if (shouldResume && player && root.players.indexOf(player) >= 0)
                root.resumeExternalPlayer(player)
        }
        root.playbackOwner = "external"
        root.stagePlaybackResults = []
        root.stageQueueLinked = false
        root.setMediaSessionActive(false)
        Qt.callLater(root.syncPosition)
    }

    function releasePersistentSessionOnDestruction() {
        // Normal Stage close no longer destroys this object. If it is destroyed
        // while the controller still believes Collective owns playback (for
        // example output removal or shell shutdown), fail safe by releasing it.
        if (!root.stagePlaybackActive || !root.controller || !root.controller.mediaSessionActive)
            return
        if (root.takeoverPlayer)
            root.returnToSource(false)
        else
            root.stopStagePlayback()
    }

    function goToPlayer() {
        if (!root.activePlayer || !root.activePlayer.canRaise)
            return
        root.activePlayer.raise()
        if (root.controller)
            root.controller.close()
    }

    function youtubeContextScript() {
        return Quickshell.shellDir + "/scripts/youtube-context.py"
    }

    function youtubeSessionContext() {
        const current = root.stageCurrentResult
            ? ({id: String(root.stageCurrentResult.id || "").slice(0, 64),
                channel: String(root.stageCurrentResult.channel || "").slice(0, 160)}) : ({})
        const queued = []
        for (let i = 0; i < root.queuedResults.length && queued.length < 12; ++i) {
            const item = root.queuedResults[i]
            if (!item)
                continue
            queued.push({
                id: String(item.id || "").slice(0, 64),
                channel: String(item.channel || "").slice(0, 160)
            })
        }
        try {
            return JSON.stringify({current: current, queued: queued}).slice(0, 4096)
        } catch (error) {
            return "{}"
        }
    }

    function recentSearchTerms() {
        const output = []
        const local = root.youtubeContext && root.youtubeContext.local ? root.youtubeContext.local : ({})
        const searches = local && Array.isArray(local.searches) ? local.searches : []
        for (let i = 0; i < searches.length && output.length < 4; ++i) {
            const item = searches[i]
            const value = item && item.value ? String(item.value).replace(/\s+/g, " ").trim().slice(0, 48) : ""
            if (value.length > 0 && output.indexOf(value) < 0)
                output.push(value)
        }
        return output
    }

    function recallSearch(value) {
        const cleaned = String(value || "").replace(/\s+/g, " ").trim().slice(0, 180)
        if (!cleaned)
            return
        searchField.text = cleaned
        root.deckMode = "discover"
        root.submitSearch(cleaned)
    }

    function queueDurationSeconds() {
        let total = 0
        for (let i = 0; i < root.queuedResults.length; ++i)
            total += Math.max(0, Number(root.queuedResults[i] && root.queuedResults[i].duration || 0))
        return total
    }

    function queueSummaryText() {
        const count = root.queuedResults.length
        const duration = root.queueDurationSeconds()
        const countText = count + " item" + (count === 1 ? "" : "s")
        const durationText = duration > 0 ? " · " + root.timeText(duration) : ""
        const ownership = root.stagePlaybackActive && root.stageQueueLinked ? " · live Stage queue" : " · ready for Stage"
        return countText + durationText + ownership
    }

    function youtubeContextDetail() {
        if (!root.youtubeContextConnected)
            return root.youtubeContextConfigured ? "Read-only account context is ready to connect" : "Local-only discovery remains available"
        const local = root.youtubeContext && root.youtubeContext.local ? root.youtubeContext.local : ({})
        const channels = Math.max(0, Number(local.tracked_channels || 0))
        const videos = Math.max(0, Number(local.tracked_videos || 0))
        const sources = root.youtubeSyncInfo && root.youtubeSyncInfo.sources ? root.youtubeSyncInfo.sources : ({})
        let warning = ""
        for (const key of ["subscriptions", "playlists", "liked_videos"]) {
            const source = sources[key]
            if (source && source.warning) {
                warning = String(source.warning)
                break
            }
        }
        if (warning.length > 0)
            return warning
        return "Local learning · " + channels + " channels · " + videos + " videos · rank movement capped at ±2"
    }

    function sessionPulseItems() {
        const source = root.stagePlaybackActive ? "STAGE" : root.hasPlayer ? "EXTERNAL" : "IDLE"
        const context = root.youtubeContextConnected ? "CONNECTED" : root.youtubeContextConfigured ? "READY" : "LOCAL"
        const ranking = root.searchRanking && root.searchRanking.personalized === true ? "PERSONAL" : "BOUNDED"
        return [
            {label: "SOURCE", value: source},
            {label: "QUEUE", value: String(root.queuedResults.length)},
            {label: "CONTEXT", value: context},
            {label: "RANKING", value: ranking}
        ]
    }

    function resultRankingHint(result) {
        const meta = result && result._collective && typeof result._collective === "object"
            ? result._collective : null
        if (!meta)
            return ""
        const parts = []
        const delta = Number(meta.rank_delta || 0)
        if (delta > 0)
            parts.push("↑" + Math.min(2, Math.max(1, delta)))
        const reasons = Array.isArray(meta.reasons) ? meta.reasons : []
        for (let i = 0; i < reasons.length && parts.length < 3; ++i) {
            const value = String(reasons[i] || "").trim()
            if (value.length > 0 && parts.indexOf(value) < 0)
                parts.push(value)
        }
        return parts.join(" · ")
    }

    function parseYoutubeContext(raw) {
        let payload = null
        try {
            payload = JSON.parse(String(raw || "{}"))
        } catch (error) {
            payload = null
        }
        if (!payload || payload.ok === false) {
            root.youtubeContextError = payload && payload.error
                ? String(payload.error).slice(0, 220) : "YouTube context returned invalid data"
            return
        }
        root.youtubeContext = payload
        root.youtubeContextError = ""
    }

    function parseYoutubeAuthStatus(raw) {
        let payload = null
        try {
            payload = JSON.parse(String(raw || "{}"))
        } catch (error) {
            payload = null
        }
        if (!payload) {
            root.youtubeContextError = "YouTube authorization returned invalid status"
            root.youtubeAuthState = "error"
            root.youtubeAuthMessage = ""
            youtubeAuthPoll.stop()
            return
        }
        root.youtubeAuthState = String(payload.state || (payload.connected ? "complete" : "idle"))
        root.youtubeAuthMessage = String(payload.message || "").slice(0, 180)
        if (payload.ok === false) {
            root.youtubeContextError = payload.error
                ? String(payload.error).slice(0, 220) : "YouTube authorization failed"
            youtubeAuthPoll.stop()
            if (payload.connected === true && !youtubeContextProcess.running)
                root.runYoutubeContext("snapshot")
            return
        }
        root.youtubeContextError = ""
        if (root.youtubeAuthInProgress) {
            if (!youtubeAuthPoll.running)
                youtubeAuthPoll.start()
            return
        }
        youtubeAuthPoll.stop()
        if (root.youtubeAuthState === "complete" || payload.connected === true) {
            root.actionError = ""
            root.actionStatus = "YouTube context connected"
            if (youtubeContextProcess.running)
                root.youtubeAuthRefreshPending = true
            else {
                root.youtubeAuthRefreshPending = false
                root.runYoutubeContext("snapshot")
            }
        }
    }

    function runYoutubeAuthStatus() {
        if (youtubeAuthStatusProcess.running)
            return
        root.youtubeAuthStatusBusy = true
        youtubeAuthStatusProcess.exec(["python3", root.youtubeContextScript(), "auth-status"])
    }

    function runYoutubeContext(action) {
        if (youtubeContextProcess.running)
            return
        const requested = String(action || "snapshot")
        root.youtubeContextBusy = true
        root.youtubeContextError = ""
        youtubeContextProcess.contextAction = requested
        youtubeContextProcess.exec([
            "python3", root.youtubeContextScript(), requested === "authorize" ? "authorize-start" : requested
        ])
    }

    function recordYoutubeContext(kind, result, value) {
        const command = ["python3", root.youtubeContextScript(), "record", "--kind", String(kind || "search")]
        if (value)
            command.push("--value", String(value).slice(0, 180))
        if (result) {
            if (result.id) command.push("--video-id", String(result.id).slice(0, 64))
            if (result.title) command.push("--title", String(result.title).slice(0, 180))
            if (result.channel) command.push("--channel", String(result.channel).slice(0, 160))
        }
        Quickshell.execDetached(command)
    }

    function youtubeCountLabel(name, shortLabel, fallbackCount) {
        const info = root.youtubeContextCounts && root.youtubeContextCounts[name]
            ? root.youtubeContextCounts[name] : null
        const synced = info ? Math.max(0, Number(info.synced || 0)) : Math.max(0, Number(fallbackCount || 0))
        const rawTotal = info ? info.api_total : null
        const hasTotal = rawTotal !== null && rawTotal !== undefined && Number(rawTotal) >= 0
        if (!hasTotal)
            return synced + " " + shortLabel + " cached"
        const total = Math.max(0, Number(rawTotal))
        if ((info && info.complete === true) || synced >= total)
            return total + " " + shortLabel
        if (info && info.count_consistent === false && String(info.termination || "") === "exhausted")
            return synced + " " + shortLabel + " returned · API reports " + total
        return synced + "/" + total + " " + shortLabel + " cached"
    }

    function youtubeSyncAge(timestamp) {
        const stamp = Math.max(0, Number(timestamp || 0))
        if (stamp <= 0)
            return ""
        const age = Math.max(0, Math.floor(Date.now() / 1000 - stamp))
        if (age < 60)
            return "just now"
        if (age < 3600)
            return Math.max(1, Math.floor(age / 60)) + "m ago"
        if (age < 86400)
            return Math.max(1, Math.floor(age / 3600)) + "h ago"
        return Math.max(1, Math.floor(age / 86400)) + "d ago"
    }

    function youtubeSyncSuffix() {
        if (root.youtubeContextSyncStatus === "partial") {
            const lastFull = root.youtubeSyncInfo ? Number(root.youtubeSyncInfo.last_success_at || root.youtubeSyncInfo.last_complete_at || 0) : 0
            const age = root.youtubeSyncAge(lastFull)
            return age.length > 0 ? " · partial sync · full " + age : " · partial sync"
        }
        const age = root.youtubeSyncAge(root.youtubeContext ? root.youtubeContext.synced_at : 0)
        return age.length > 0 ? " · synced " + age : ""
    }

    function youtubeContextSummary() {
        if (root.youtubeAuthInProgress)
            return "YOUTUBE CONTEXT · " + (root.youtubeAuthMessage.length > 0
                ? root.youtubeAuthMessage : "authorization in progress…")
        if (root.youtubeContextBusy)
            return "YOUTUBE CONTEXT · working…"
        if (root.youtubeContextConnected) {
            const channel = root.youtubeContext && root.youtubeContext.channel
                ? String(root.youtubeContext.channel.title || "Primary account") : "Primary account"
            return "YOUTUBE CONTEXT · " + channel
                + " · " + root.youtubeCountLabel("subscriptions", "subs", root.youtubeSubscriptionCount)
                + " · " + root.youtubeCountLabel("liked_videos", "likes", root.youtubeLikedCount)
                + " · " + root.youtubeCountLabel("playlists", "playlists", root.youtubePlaylistCount)
                + root.youtubeSyncSuffix()
        }
        if (root.youtubeContextConfigured)
            return "YOUTUBE CONTEXT · OAuth client ready · connect primary account"
        return "YOUTUBE CONTEXT · add ~/.config/collective/youtube-oauth-client.json"
    }

    function submitSearch(query) {
        const cleaned = String(query || "").replace(/\s+/g, " ").trim().slice(0, 180)
        if (!cleaned || searchProcess.running)
            return
        root.submittedQuery = cleaned
        root.searchBusy = true
        root.searchError = ""
        root.actionError = ""
        root.actionStatus = ""
        root.selectedResultUrl = ""
        root.recordYoutubeContext("search", null, cleaned)
        searchProcess.exec([
            "python3",
            Quickshell.shellDir + "/scripts/youtube-search.py",
            "--limit", "8",
            "--session-context", root.youtubeSessionContext(),
            cleaned
        ])
    }

    function consumeControllerQuery() {
        if (!root.controller)
            return
        const query = String(root.controller.mediaQuery || "").trim()
        if (!query)
            return
        root.controller.mediaQuery = ""
        searchField.text = query
        root.deckMode = "discover"
        Qt.callLater(() => root.submitSearch(query))
    }

    function parseSearch(raw) {
        let payload
        try {
            payload = JSON.parse(String(raw || "{}"))
        } catch (error) {
            root.searchResults = []
            root.searchError = "YouTube search returned invalid data"
            return
        }
        root.searchAvailable = payload.available !== false
        root.searchRanking = payload.ranking && typeof payload.ranking === "object" ? payload.ranking : ({})
        root.searchResults = Array.isArray(payload.results) ? payload.results : []
        root.searchError = payload.ok === false ? String(payload.error || "YouTube search failed") : ""
    }

    function resultUrl(result) {
        return result && result.url ? String(result.url) : ""
    }

    function resultSelected(result) {
        const url = root.resultUrl(result)
        return url.length > 0 && url === root.selectedResultUrl
    }

    function resultQueued(result) {
        const url = root.resultUrl(result)
        if (!url)
            return false
        for (let i = 0; i < root.queuedResults.length; ++i)
            if (root.resultUrl(root.queuedResults[i]) === url)
                return true
        return false
    }

    function selectResult(result) {
        root.selectedResultUrl = root.resultUrl(result)
        root.actionError = ""
    }

    function runMediaAction(action, urls) {
        if (actionProcess.running)
            return
        const bounded = []
        for (let i = 0; i < urls.length && bounded.length < root.maxQueueItems; ++i) {
            const value = String(urls[i] || "")
            if (value.length > 0)
                bounded.push(value)
        }
        if (bounded.length === 0)
            return
        root.actionBusy = true
        root.actionError = ""
        root.actionStatus = "Opening in your browser…"
        const command = [
            "python3",
            Quickshell.shellDir + "/scripts/media-action.py",
            action
        ]
        for (let i = 0; i < bounded.length; ++i)
            command.push(bounded[i])
        actionProcess.exec(command)
    }

    function openResult(result) {
        const url = root.resultUrl(result)
        if (url)
            root.runMediaAction("browser", [url])
    }

    function playResult(result) {
        const url = root.resultUrl(result)
        if (!root.isSupportedStageUrl(url))
            return
        root.takeoverPlayer = null
        root.takeoverWasPlaying = false
        root.recordYoutubeContext("play", result, "")
        root.startStagePlayback([result], 0, 0, false, true)
    }

    function queueResult(result) {
        const url = root.resultUrl(result)
        if (!url || root.resultQueued(result))
            return
        if (root.queuedResults.length >= root.maxQueueItems) {
            root.actionError = "Music queue is full (" + root.maxQueueItems + ")"
            return
        }
        const next = root.queuedResults.slice()
        next.push(result)
        root.queuedResults = next
        root.recordYoutubeContext("queue", result, "")
        if (root.stagePlaybackActive && root.stageQueueLinked) {
            root.stagePlaybackResults = next.slice()
            hero.appendSource(url)
        }
        root.actionError = ""
        root.actionStatus = "Queued · " + next.length + " item" + (next.length === 1 ? "" : "s")
    }

    function queueNextResult(result) {
        const url = root.resultUrl(result)
        if (!url)
            return
        let index = -1
        for (let i = 0; i < root.queuedResults.length; ++i) {
            if (root.resultUrl(root.queuedResults[i]) === url) {
                index = i
                break
            }
        }
        if (index < 0) {
            const before = root.queuedResults.length
            root.queueResult(result)
            if (root.queuedResults.length === before)
                return
            index = root.queuedResults.length - 1
        }
        const target = root.stagePlaybackActive && root.stageQueueLinked
            ? Math.min(root.queuedResults.length - 1, Math.max(0, hero.playlistIndex + 1)) : 0
        while (index > target) {
            root.moveQueueIndex(index, -1)
            index -= 1
        }
        while (index < target) {
            root.moveQueueIndex(index, 1)
            index += 1
        }
        root.actionError = ""
        root.actionStatus = "Up next · " + String(result && result.title || "queued item").slice(0, 90)
    }

    function removeQueueIndex(index) {
        if (index < 0 || index >= root.queuedResults.length)
            return
        const next = root.queuedResults.slice()
        next.splice(index, 1)
        root.queuedResults = next
        if (root.stagePlaybackActive && root.stageQueueLinked) {
            root.stagePlaybackResults = next.slice()
            hero.removePlaylistIndex(index)
            if (next.length === 0)
                root.stopStagePlayback()
        }
    }

    function moveQueueIndex(index, delta) {
        const target = index + delta
        if (index < 0 || target < 0 || index >= root.queuedResults.length || target >= root.queuedResults.length)
            return
        const next = root.queuedResults.slice()
        const item = next[index]
        next.splice(index, 1)
        next.splice(target, 0, item)
        root.queuedResults = next
        if (root.stagePlaybackActive && root.stageQueueLinked) {
            root.stagePlaybackResults = next.slice()
            hero.movePlaylistIndex(index, target)
        }
    }

    function playQueue() {
        if (root.queuedResults.length === 0)
            return
        root.takeoverPlayer = null
        root.takeoverWasPlaying = false
        root.startStagePlayback(root.queuedResults, 0, 0, true, true)
    }

    function playQueueFrom(index) {
        if (root.queuedResults.length === 0)
            return
        root.takeoverPlayer = null
        root.takeoverWasPlaying = false
        root.startStagePlayback(root.queuedResults, Math.max(0, index), 0, true, true)
    }

    function clearQueue() {
        root.queuedResults = []
        if (root.stagePlaybackActive && root.stageQueueLinked)
            root.stopStagePlayback()
        root.actionError = ""
        root.actionStatus = "Queue cleared"
    }

    Connections {
        target: root.settings
        function onMusicViewingSceneChanged() {
            if (!root.settings || root.musicSettingsWritePending)
                return
            const scene = root.validViewingScene(root.settings.musicViewingScene)
            if (scene !== root.viewingScene)
                root.applyViewingScene(scene)
        }
        function onMusicSavedMomentsChanged() {
            if (root.musicSettingsWritePending)
                return
            if (root.settings && Array.isArray(root.settings.musicSavedMoments))
                root.savedMoments = root.settings.musicSavedMoments.slice(0, 200)
        }
        function onSettingsWriteFinished(section, success) {
            if (root.musicSettingsWritePending)
                Qt.callLater(() => root.persistMusicSettings())
        }
    }

    Collective.StableMediaIdentity {
        id: stableIdentity
        player: root.activePlayer
        locked: root.trackLocked
        contextTitle: root.controller && root.controller.compositor
            ? String(root.controller.compositor.focusedTitle || "") : ""
        settleMs: 3200
        browserSettleMs: 12000
    }

    onActivePlayerChanged: {
        if (!root.stagePlaybackActive)
            root.trackLocked = false
        Qt.callLater(root.syncPosition)
    }
    onPlaybackOwnerChanged: {
        root.videoExpanded = root.stagePlaybackActive && root.viewingScene === "cinema"
    }
    onPlayersChanged: {
        if (root.manualPlayer && root.players.indexOf(root.manualPlayer) < 0)
            root.useAutomaticSource()
    }

    Component.onCompleted: {
        Qt.callLater(() => root.applyViewingScene(root.viewingScene))
        Qt.callLater(root.syncPosition)
        Qt.callLater(root.consumeControllerQuery)
        Qt.callLater(() => root.runYoutubeContext("snapshot"))
        Qt.callLater(root.runYoutubeAuthStatus)
    }

    Component.onDestruction: {
        root.releasePersistentSessionOnDestruction()
        if (searchProcess.running)
            searchProcess.running = false
        if (actionProcess.running)
            actionProcess.running = false
        youtubeAuthPoll.stop()
        if (youtubeAuthStatusProcess.running)
            youtubeAuthStatusProcess.running = false
    }

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onMediaQuerySerialChanged() { root.consumeControllerQuery() }
        function onMediaToggleRequested() {
            if (root.stagePlaybackActive)
                root.togglePlayback()
        }
    }

    Connections {
        target: root.activePlayer
        ignoreUnknownSignals: true
        function onPositionChanged() { root.syncPosition() }
        function onTrackTitleChanged() { Qt.callLater(root.syncPosition) }
    }

    Rectangle {
        anchors.fill: parent
        color: root.stageMaterial(0.5, 0.88)
    }

    Column {
        anchors.fill: parent
        anchors.margins: root.videoExpanded ? 0 : 18
        spacing: root.videoExpanded ? 0 : 12

        Row {
            id: musicHeader
            width: parent.width
            height: visible ? 60 : 0
            visible: !root.videoExpanded
            spacing: 18

            Column {
                width: Math.max(320, parent.width - modeRail.width - 24)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: "COLLECTIVE / MUSIC"
                    color: root.theme.withAlpha(root.theme.drawer.muted, 0.82)
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.55
                }
                Text {
                    width: parent.width
                    text: root.hasPlayback ? root.displayTitle : "Visual Music Room"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.hasPlayback
                        ? root.displayArtist + " · " + root.sinkName(root.audioSink)
                        : "Listen · control · discover"
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 8
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                id: modeRail
                width: 330
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                radius: 13
                color: root.stageMaterial(0.66, 0.46)
                border.width: 1
                border.color: root.stageFrame(0.66, 0.18)

                Row {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    Repeater {
                        model: [
                            {key: "now", label: "Now Playing"},
                            {key: "queue", label: "Up Next"},
                            {key: "discover", label: "Discover"}
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool selected: root.deckMode === modelData.key
                            width: (modeRail.width - 16) / 3
                            height: 32
                            radius: 10
                            color: selected
                                ? root.stageFrame(0.66, 0.22)
                                : modeMouse.containsMouse ? root.stageFrame(0.66, 0.10) : "transparent"
                            border.width: selected ? 1 : 0
                            border.color: root.stageFrame(0.66, 0.54)

                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.key === "queue" && root.queuedResults.length > 0
                                    ? modelData.label + " · " + root.queuedResults.length : modelData.label
                                color: parent.selected ? root.theme.drawer.text : root.theme.drawer.muted
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 9
                                font.weight: parent.selected ? Font.DemiBold : Font.Medium
                            }
                            MouseArea {
                                id: modeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deckMode = modelData.key
                            }
                        }
                    }
                }
            }
        }

        Row {
            width: parent.width
            height: Math.max(1, parent.height - (musicHeader.visible ? 72 : 0))
            spacing: root.videoExpanded ? 0 : 14

            MusicHero {
                id: hero
                width: root.videoExpanded && root.stagePlaybackActive
                    ? parent.width
                    : root.stagePlaybackActive
                        ? Math.max(560, parent.width * 0.58)
                        : Math.max(430, parent.width * 0.50)
                height: parent.height
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                room: root
                theme: root.theme
                onPositionChanged: root.syncPosition()
                onStageLoaded: root.handleStageLoaded()
                onStageLoadFailed: message => root.handleStageLoadFailed(message)
            }

            Rectangle {
                id: deck
                width: root.videoExpanded ? 0 : Math.max(1, parent.width - hero.width - 14)
                height: parent.height
                visible: !root.videoExpanded
                radius: 28
                color: root.stageMaterial(0.73, 0.64)
                border.width: 1
                border.color: root.stageFrame(0.73, 0.22)
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Item {
                    anchors.fill: parent
                    anchors.margins: 20

                    // NOW PLAYING / SESSION CONTROLS
                    Flickable {
                        visible: root.deckMode === "now"
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: nowColumn.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: nowColumn
                            width: parent.width
                            spacing: 14

                            Column {
                                width: parent.width
                                spacing: 3
                                Text {
                                    text: "NOW PLAYING"
                                    color: root.theme.drawer.text
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.1
                                }
                                Text {
                                    width: parent.width
                                    text: root.stagePlaybackActive
                                        ? "Collective owns this playback session · closing Stage keeps audio playing"
                                        : stableIdentity.browserLike
                                            ? "Browser preview guard is active · controls still target the live player"
                                            : "Playback capabilities are exposed only when the active player supports them"
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 8
                                    wrapMode: Text.WordWrap
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 58
                                radius: 16
                                color: root.stageMaterial(0.675, 0.34)
                                border.width: 1
                                border.color: root.stageFrame(0.675, 0.16)

                                Flow {
                                    anchors.fill: parent
                                    anchors.margins: 9
                                    spacing: 7

                                    Repeater {
                                        model: root.sessionPulseItems()
                                        delegate: Rectangle {
                                            required property var modelData
                                            width: Math.max(92, (parent.width - 21) / 4)
                                            height: 36
                                            radius: 11
                                            color: root.stageFrame(0.675, 0.075)
                                            border.width: 1
                                            border.color: root.stageFrame(0.675, 0.15)
                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 1
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: modelData.label
                                                    color: root.theme.drawer.muted
                                                    font.family: root.theme.drawer.labelFont
                                                    font.pixelSize: 6
                                                    font.letterSpacing: 0.7
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: modelData.value
                                                    color: root.theme.drawer.text
                                                    font.family: root.theme.drawer.labelFont
                                                    font.pixelSize: 8
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: playbackFlow.implicitHeight + 24
                                radius: 14
                                color: root.stageMaterial(0.70, 0.48)
                                border.width: 1
                                border.color: root.stageFrame(0.70, 0.15)

                                Flow {
                                    id: playbackFlow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 12
                                    spacing: 7

                                    Rectangle {
                                        visible: !root.stagePlaybackActive && root.activePlayer && root.activePlayer.shuffleSupported && root.activePlayer.canControl
                                        width: 112; height: 32; radius: 9
                                        color: root.activePlayer && root.activePlayer.shuffle
                                            ? root.stageFrame(0.67, 0.17) : root.stageMaterial(0.67, 0.40)
                                        border.width: 1
                                        border.color: root.stageFrame(0.67, 0.22)
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.activePlayer && root.activePlayer.shuffle ? "Shuffle on" : "Shuffle off"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.activePlayer.shuffle = !root.activePlayer.shuffle
                                        }
                                    }

                                    Rectangle {
                                        visible: !root.stagePlaybackActive && root.activePlayer && root.activePlayer.loopSupported && root.activePlayer.canControl
                                        width: 112; height: 32; radius: 9
                                        color: root.activePlayer && root.activePlayer.loopState !== MprisLoopState.None
                                            ? root.stageFrame(0.70, 0.17) : root.stageMaterial(0.70, 0.40)
                                        border.width: 1
                                        border.color: root.stageFrame(0.70, 0.22)
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.loopLabel()
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.cycleLoop()
                                        }
                                    }

                                    Rectangle {
                                        visible: root.takeoverAvailable
                                        width: 132; height: 32; radius: 9
                                        color: takeoverMouse.containsMouse ? root.stageFrame(0.72, 0.18) : root.stageFrame(0.72, 0.09)
                                        border.width: 1
                                        border.color: root.theme.withAlpha(root.theme.drawer.accent, 0.32)
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Take over in Stage"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: takeoverMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.takeOverActivePlayer()
                                        }
                                    }

                                    Rectangle {
                                        visible: !root.stagePlaybackActive && root.activePlayer && root.activePlayer.canRaise
                                        width: 112; height: 32; radius: 9
                                        color: raiseMouse.containsMouse ? root.stageFrame(0.73, 0.13) : root.stageMaterial(0.73, 0.40)
                                        border.width: 1
                                        border.color: root.stageFrame(0.73, 0.22)
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Go to player"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                        }
                                        MouseArea {
                                            id: raiseMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.goToPlayer()
                                        }
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 8
                                Text {
                                    text: "PLAYERS"
                                    color: root.theme.wallpaperStatusFrame
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.8
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 8

                                    Repeater {
                                        model: root.players
                                        delegate: Collective.MediaSourceCard {
                                            required property var modelData
                                            width: Math.max(158, Math.min(230, (nowColumn.width - 8) / 2))
                                            theme: root.theme
                                            title: root.playerName(modelData)
                                            subtitle: modelData.isPlaying ? "Playing"
                                                : modelData === root.activePlayer ? "Selected" : "Available"
                                            selected: modelData === root.activePlayer
                                            playing: !!modelData.isPlaying
                                            onClicked: root.selectPlayer(modelData)
                                        }
                                    }
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 8
                                Text {
                                    text: "AUDIO DESTINATION"
                                    color: root.theme.wallpaperStatusFrame
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.8
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 7

                                    Repeater {
                                        model: root.audioSinks
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool selected: modelData === root.audioSink
                                            width: Math.max(155, Math.min(236, (nowColumn.width - 7) / 2))
                                            height: 42
                                            radius: 10
                                            color: selected ? root.stageFrame(0.78, 0.14)
                                                : sinkMouse.containsMouse ? root.stageFrame(0.78, 0.08) : root.stageMaterial(0.78, 0.36)
                                            border.width: 1
                                            border.color: selected ? root.stageFrame(0.78, 0.48) : root.stageFrame(0.78, 0.16)
                                            Text {
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.margins: 10
                                                text: root.sinkName(modelData)
                                                color: root.theme.drawer.text
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 8
                                                font.weight: parent.selected ? Font.DemiBold : Font.Medium
                                                elide: Text.ElideRight
                                            }
                                            MouseArea {
                                                id: sinkMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.selectAudioSink(modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            Column {
                                visible: root.playbackVolumeAvailable
                                width: parent.width
                                spacing: 7
                                Text {
                                    text: "PLAYER VOLUME · " + Math.round(root.playbackVolume * 100) + "%"
                                    color: root.theme.wallpaperStatusFrame
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                                Slider {
                                    width: parent.width
                                    from: 0
                                    to: 1
                                    value: root.playbackVolume
                                    onMoved: root.setPlaybackVolume(value)
                                }
                            }
                        }
                    }

                    // COLLECTIVE QUEUE
                    Item {
                        visible: root.deckMode === "queue"
                        anchors.fill: parent

                        Column {
                            anchors.fill: parent
                            spacing: 11

                            Row {
                                width: parent.width
                                height: 42
                                spacing: 8
                                Column {
                                    width: Math.max(1, parent.width - queueHeaderActions.width - 8)
                                    spacing: 2
                                    Text {
                                        text: "UP NEXT"
                                        color: root.theme.drawer.text
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 1.0
                                    }
                                    Text {
                                        width: parent.width
                                        text: root.stagePlaybackActive && root.stageQueueLinked
                                            ? "Collective-owned libmpv queue · edits apply to live Stage playback"
                                            : "Collective queue · ready for embedded Stage playback"
                                        color: root.theme.drawer.muted
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 8
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    id: queueHeaderActions
                                    spacing: 6
                                    Rectangle {
                                        width: 70; height: 30; radius: 9
                                        color: queuePlayMouse.containsMouse ? root.stageFrame(0.77, 0.18) : root.stageFrame(0.77, 0.09)
                                        border.width: 1
                                        border.color: root.stageFrame(0.77, 0.28)
                                        opacity: root.queuedResults.length > 0 && !root.actionBusy ? 1 : 0.4
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Play all"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: queuePlayMouse
                                            anchors.fill: parent
                                            enabled: root.queuedResults.length > 0 && !root.actionBusy
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: root.playQueue()
                                        }
                                    }
                                    Rectangle {
                                        width: 58; height: 30; radius: 9
                                        color: queueClearMouse.containsMouse ? root.stageFrame(0.82, 0.12) : root.stageMaterial(0.82, 0.38)
                                        border.width: 1
                                        border.color: root.stageFrame(0.82, 0.18)
                                        opacity: root.queuedResults.length > 0 ? 1 : 0.4
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Clear"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                        }
                                        MouseArea {
                                            id: queueClearMouse
                                            anchors.fill: parent
                                            enabled: root.queuedResults.length > 0
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: root.clearQueue()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 34
                                radius: 10
                                color: root.stageMaterial(0.755, 0.34)
                                border.width: 1
                                border.color: root.stageFrame(0.755, 0.14)
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 11
                                    text: root.queueSummaryText()
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 8
                                    elide: Text.ElideRight
                                }
                            }

                            ListView {
                                id: queueList
                                width: parent.width
                                height: Math.max(1, parent.height - 98)
                                model: root.queuedResults
                                spacing: 8
                                clip: true

                                delegate: Rectangle {
                                    id: queueCard
                                    required property var modelData
                                    required property int index
                                    width: queueList.width
                                    height: 82
                                    radius: 15
                                    color: root.stageMaterial(0.76, 0.42)
                                    border.width: 1
                                    border.color: root.stagePlaybackActive && root.stageQueueLinked && hero.playlistIndex === queueCard.index
                                        ? root.theme.withAlpha(root.theme.drawer.accent, 0.48)
                                        : root.stageFrame(0.76, 0.16)

                                    Row {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 10

                                        Rectangle {
                                            width: 112; height: 63; radius: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: root.stageMaterial(0.72, 0.68)
                                            clip: true
                                            Image {
                                                anchors.fill: parent
                                                source: String(modelData.thumbnail || "")
                                                asynchronous: true
                                                cache: true
                                                fillMode: Image.PreserveAspectCrop
                                            }
                                        }

                                        Column {
                                            width: Math.max(1, parent.width - 112 - queueItemActions.width - 30)
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4
                                            Text {
                                                width: parent.width
                                                text: String(modelData.title || "Queued video")
                                                color: root.theme.drawer.text
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: String(modelData.channel || "YouTube")
                                                    + (Number(modelData.duration || 0) > 0 ? " · " + root.timeText(Number(modelData.duration)) : "")
                                                color: root.theme.drawer.muted
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 8
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Row {
                                            id: queueItemActions
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4

                                            Repeater {
                                                model: [
                                                    {kind: "play", label: "▶"},
                                                    {kind: "up", label: "↑"},
                                                    {kind: "down", label: "↓"},
                                                    {kind: "remove", label: "×"}
                                                ]
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    width: 28; height: 28; radius: 8
                                                    color: queueActionMouse.containsMouse
                                                        ? root.stageFrame(0.80, 0.15) : root.stageMaterial(0.80, 0.40)
                                                    border.width: 1
                                                    border.color: root.stageFrame(0.80, 0.18)
                                                    opacity: (modelData.kind === "up" && queueCard.index === 0)
                                                        || (modelData.kind === "down" && queueCard.index === root.queuedResults.length - 1) ? 0.35 : 1
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData.label
                                                        color: root.theme.drawer.text
                                                        font.family: root.theme.drawer.labelFont
                                                        font.pixelSize: 11
                                                    }
                                                    MouseArea {
                                                        id: queueActionMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (modelData.kind === "play") root.playQueueFrom(queueCard.index)
                                                            else if (modelData.kind === "up") root.moveQueueIndex(queueCard.index, -1)
                                                            else if (modelData.kind === "down") root.moveQueueIndex(queueCard.index, 1)
                                                            else root.removeQueueIndex(queueCard.index)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: root.queuedResults.length === 0
                                    width: Math.min(parent.width - 50, 420)
                                    text: "Your Collective queue is empty.\nAdd results from Discover, then play them directly inside Stage."
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    // DISCOVER
                    Item {
                        visible: root.deckMode === "discover"
                        anchors.fill: parent

                        Column {
                            anchors.fill: parent
                            spacing: 9

                            Row {
                                width: parent.width
                                height: 46
                                spacing: 8

                                TextField {
                                    id: searchField
                                    width: Math.max(1, parent.width - searchButton.width - 8)
                                    height: 46
                                    placeholderText: "Search music, performances, mixes…"
                                    color: root.theme.drawer.text
                                    placeholderTextColor: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 11
                                    selectByMouse: true
                                    background: Rectangle {
                                        radius: 14
                                        color: root.stageMaterial(0.72, 0.46)
                                        border.width: 1
                                        border.color: searchField.activeFocus
                                            ? root.stageFrame(0.72, 0.72) : root.stageFrame(0.72, 0.18)
                                    }
                                    leftPadding: 13
                                    rightPadding: 13
                                    onAccepted: root.submitSearch(text)
                                }

                                Rectangle {
                                    id: searchButton
                                    width: 96; height: 46; radius: 14
                                    color: searchMouse.containsMouse ? root.stageFrame(0.72, 0.20) : root.stageFrame(0.72, 0.10)
                                    border.width: 1
                                    border.color: root.stageFrame(0.72, 0.34)
                                    opacity: root.searchBusy ? 0.55 : 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.searchBusy ? "Searching…" : "Search"
                                        color: root.theme.drawer.text
                                        font.family: root.theme.drawer.labelFont
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        id: searchMouse
                                        anchors.fill: parent
                                        enabled: !root.searchBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.submitSearch(searchField.text)
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 52
                                radius: 14
                                color: root.stageMaterial(0.74, 0.30)
                                border.width: 1
                                border.color: root.stageFrame(0.74, 0.14)

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 4
                                    spacing: 8

                                    Column {
                                        width: Math.max(1, parent.width - contextAction.width - 12)
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Text {
                                            width: parent.width
                                            text: root.youtubeContextError.length > 0
                                                ? "YOUTUBE CONTEXT · " + root.youtubeContextError
                                                : root.youtubeContextSummary()
                                            color: root.youtubeContextError.length > 0
                                                ? root.theme.urgent : root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 8
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: parent.width
                                            text: root.youtubeContextDetail()
                                            color: root.theme.drawer.muted
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 7
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        id: contextAction
                                        width: root.youtubeContextConnected ? 58 : root.youtubeAuthInProgress ? 84 : 72
                                        height: 22
                                        anchors.verticalCenter: parent.verticalCenter
                                        radius: 7
                                        opacity: (root.youtubeContextBusy || root.youtubeAuthInProgress) ? 0.45 : 1
                                        color: contextActionMouse.containsMouse && !root.youtubeContextBusy && !root.youtubeAuthInProgress
                                            ? root.stageFrame(0.74, 0.17) : root.stageFrame(0.74, 0.08)
                                        border.width: 1
                                        border.color: root.stageFrame(0.74, 0.24)
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.youtubeContextConnected ? "SYNC"
                                                : root.youtubeAuthInProgress ? "CONNECTING"
                                                : root.youtubeContextConfigured ? "CONNECT" : "SETUP"
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 7
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: contextActionMouse
                                            anchors.fill: parent
                                            enabled: !root.youtubeContextBusy && !root.youtubeAuthInProgress
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                if (root.youtubeContextConnected)
                                                    root.runYoutubeContext("sync")
                                                else if (root.youtubeContextConfigured)
                                                    root.runYoutubeContext("authorize")
                                                else
                                                    root.youtubeContextError = "Create a Desktop OAuth client and save its JSON at ~/.config/collective/youtube-oauth-client.json"
                                            }
                                        }
                                    }
                                }
                            }

                            Row {
                                id: recentSearchRow
                                width: parent.width
                                height: visible ? 28 : 0
                                visible: root.recentSearchTerms().length > 0
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "REVISIT"
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 7
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.7
                                }

                                Repeater {
                                    model: root.recentSearchTerms()
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: Math.min(132, Math.max(62, recentLabel.implicitWidth + 20))
                                        height: 26
                                        radius: 8
                                        color: recentMouse.containsMouse ? root.stageFrame(0.72, 0.14) : root.stageMaterial(0.72, 0.34)
                                        border.width: 1
                                        border.color: root.stageFrame(0.72, 0.17)
                                        Text {
                                            id: recentLabel
                                            anchors.centerIn: parent
                                            width: Math.max(1, parent.width - 14)
                                            text: String(modelData)
                                            color: root.theme.drawer.text
                                            font.family: root.theme.drawer.labelFont
                                            font.pixelSize: 7
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                        }
                                        MouseArea {
                                            id: recentMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.recallSearch(modelData)
                                        }
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                height: 20
                                text: root.actionError.length > 0 ? root.actionError
                                    : root.actionStatus.length > 0 ? root.actionStatus
                                    : root.searchError.length > 0 ? root.searchError
                                    : root.searchResults.length > 0
                                        ? root.searchResults.length + " YouTube results · "
                                            + (root.searchRanking && root.searchRanking.personalized === true
                                                ? "source relevance anchored · personalized locally"
                                                : root.searchRanking && root.searchRanking.reranked === true
                                                    ? "source relevance anchored · lexical refinement"
                                                    : "source relevance preserved")
                                    : root.searchAvailable
                                        ? "Search is explicit and bounded; there is no background YouTube polling."
                                        : "Install yt-dlp later to enable YouTube search."
                                color: root.actionError.length > 0 || root.searchError.length > 0
                                    ? root.theme.urgent : root.theme.drawer.muted
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }

                            ListView {
                                id: resultList
                                width: parent.width
                                height: Math.max(1, parent.height - (recentSearchRow.visible ? 187 : 153))
                                clip: true
                                spacing: 10
                                model: root.searchResults

                                delegate: Rectangle {
                                    id: resultCard
                                    required property var modelData
                                    readonly property var resultData: modelData
                                    readonly property bool selectedResult: root.resultSelected(resultData)
                                    width: resultList.width
                                    height: selectedResult ? 138 : 94
                                    radius: 16
                                    color: selectedResult
                                        ? root.stageFrame(0.72, 0.075)
                                        : resultMouse.containsMouse ? root.stageFrame(0.72, 0.045) : root.stageMaterial(0.72, 0.40)
                                    border.width: 1
                                    border.color: selectedResult ? root.stageFrame(0.72, 0.50) : root.stageFrame(0.72, 0.15)

                                    Row {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 7
                                        height: 78
                                        spacing: 12

                                        Rectangle {
                                            width: 138; height: 78; radius: 11
                                            color: root.stageMaterial(0.70, 0.74)
                                            clip: true
                                            Image {
                                                anchors.fill: parent
                                                source: String(resultCard.resultData.thumbnail || "")
                                                asynchronous: true
                                                cache: true
                                                fillMode: Image.PreserveAspectCrop
                                            }
                                            Rectangle {
                                                visible: Number(resultCard.resultData.duration || 0) > 0
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 4
                                                width: durationLabel.width + 9
                                                height: 17
                                                radius: 5
                                                color: root.stageMaterial(0.72, 0.92)
                                                Text {
                                                    id: durationLabel
                                                    anchors.centerIn: parent
                                                    text: root.timeText(Number(resultCard.resultData.duration || 0))
                                                    color: root.theme.drawer.text
                                                    font.family: root.theme.drawer.labelFont
                                                    font.pixelSize: 7
                                                }
                                            }
                                        }

                                        Column {
                                            width: Math.max(1, parent.width - 152)
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4
                                            Text {
                                                width: parent.width
                                                text: String(resultCard.resultData.title || "YouTube video")
                                                textFormat: Text.PlainText
                                                color: root.theme.drawer.text
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                maximumLineCount: 2
                                                wrapMode: Text.Wrap
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: String(resultCard.resultData.channel || "YouTube")
                                                color: root.theme.drawer.muted
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 8
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                visible: text.length > 0
                                                text: root.resultRankingHint(resultCard.resultData)
                                                color: root.theme.withAlpha(root.theme.drawer.accent, 0.72)
                                                font.family: root.theme.drawer.labelFont
                                                font.pixelSize: 7
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: resultMouse
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        height: 94
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selectResult(resultCard.resultData)
                                    }

                                    Row {
                                        id: resultActions
                                        visible: resultCard.selectedResult
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 7
                                        height: 27
                                        spacing: 6
                                        z: 3

                                        Repeater {
                                            model: [
                                                {kind: "browser", label: "Browser"},
                                                {kind: "stage", label: "Play in Stage"},
                                                {kind: "next", label: "Play next"},
                                                {kind: "queue", label: root.resultQueued(resultCard.resultData) ? "Queued" : "Queue"}
                                            ]
                                            delegate: Rectangle {
                                                required property var modelData
                                                readonly property bool alreadyQueued: modelData.kind === "queue"
                                                    && root.resultQueued(resultCard.resultData)
                                                width: Math.max(1, (resultActions.width - resultActions.spacing * 3) / 4)
                                                height: resultActions.height
                                                radius: 8
                                                color: actionMouse.containsMouse && actionMouse.enabled
                                                    ? root.stageFrame(0.72, 0.16) : root.stageFrame(0.72, 0.07)
                                                border.width: 1
                                                border.color: modelData.kind === "stage"
                                                    ? root.theme.withAlpha(root.theme.drawer.accent, 0.30)
                                                    : root.stageFrame(0.72, 0.24)
                                                opacity: alreadyQueued || root.actionBusy ? 0.52 : 1
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.label
                                                    color: root.theme.drawer.text
                                                    font.family: root.theme.drawer.labelFont
                                                    font.pixelSize: 8
                                                    font.weight: Font.DemiBold
                                                }
                                                MouseArea {
                                                    id: actionMouse
                                                    anchors.fill: parent
                                                    enabled: !parent.alreadyQueued && !root.actionBusy
                                                    hoverEnabled: true
                                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                    onClicked: {
                                                        if (modelData.kind === "browser") root.openResult(resultCard.resultData)
                                                        else if (modelData.kind === "stage") root.playResult(resultCard.resultData)
                                                        else if (modelData.kind === "next") root.queueNextResult(resultCard.resultData)
                                                        else root.queueResult(resultCard.resultData)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !root.searchBusy && root.searchResults.length === 0 && root.searchError.length === 0
                                    width: Math.min(parent.width - 40, 430)
                                    text: "Search for music, live performances, mixes, videos, or anything else on YouTube."
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Process {
        id: searchProcess
        stdout: StdioCollector { id: searchOutput }
        stderr: StdioCollector { id: searchErrors }
        onExited: (exitCode, exitStatus) => {
            root.searchBusy = false
            if (exitCode === 0) {
                root.parseSearch(searchOutput.text)
            } else {
                root.searchResults = []
                root.searchError = String(searchErrors.text || "YouTube search failed")
                    .replace(/\s+/g, " ").trim().slice(0, 220)
            }
        }
    }

    Timer {
        id: youtubeAuthPoll
        interval: 900
        repeat: true
        running: false
        onTriggered: root.runYoutubeAuthStatus()
    }

    Process {
        id: youtubeAuthStatusProcess
        stdout: StdioCollector { id: youtubeAuthStatusOutput }
        stderr: StdioCollector { id: youtubeAuthStatusErrors }
        onExited: (exitCode, exitStatus) => {
            root.youtubeAuthStatusBusy = false
            const raw = String(youtubeAuthStatusOutput.text || "")
            if (raw.length > 0) {
                root.parseYoutubeAuthStatus(raw)
            } else if (exitCode !== 0) {
                root.youtubeContextError = String(youtubeAuthStatusErrors.text || "YouTube authorization status failed")
                    .replace(/\s+/g, " ").trim().slice(0, 220)
                youtubeAuthPoll.stop()
            }
        }
    }

    Process {
        id: youtubeContextProcess
        property string contextAction: "snapshot"
        stdout: StdioCollector { id: youtubeContextOutput }
        stderr: StdioCollector { id: youtubeContextErrors }
        onExited: (exitCode, exitStatus) => {
            root.youtubeContextBusy = false
            if (contextAction === "authorize") {
                const raw = String(youtubeContextOutput.text || "")
                if (raw.length > 0) {
                    root.parseYoutubeAuthStatus(raw)
                    if (root.youtubeAuthInProgress)
                        root.runYoutubeAuthStatus()
                } else {
                    root.youtubeAuthState = "error"
                    root.youtubeContextError = String(youtubeContextErrors.text || "Could not start YouTube authorization")
                        .replace(/\s+/g, " ").trim().slice(0, 220)
                }
                return
            }
            if (exitCode === 0) {
                root.parseYoutubeContext(youtubeContextOutput.text)
                if (contextAction === "sync") {
                    root.actionError = ""
                    root.actionStatus = root.youtubeContextSyncStatus === "partial"
                        ? "YouTube context partially synced; previous cache preserved where needed"
                        : root.youtubeContextConnected ? "YouTube context synced" : "YouTube context updated"
                }
            } else {
                let payload = null
                try { payload = JSON.parse(String(youtubeContextOutput.text || "{}")) } catch (error) { payload = null }
                root.youtubeContextError = payload && payload.error
                    ? String(payload.error).slice(0, 220)
                    : String(youtubeContextErrors.text || "YouTube context failed").replace(/\s+/g, " ").trim().slice(0, 220)
            }
            if (root.youtubeAuthRefreshPending) {
                root.youtubeAuthRefreshPending = false
                Qt.callLater(() => root.runYoutubeContext("snapshot"))
            }
        }
    }

    Process {
        id: actionProcess
        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionErrors }
        onExited: (exitCode, exitStatus) => {
            root.actionBusy = false
            let payload = null
            try {
                payload = JSON.parse(String(actionOutput.text || "{}"))
            } catch (error) {
                payload = null
            }
            if (exitCode === 0 && payload && payload.ok === true) {
                root.actionError = ""
                root.actionStatus = String(payload.message || "Media action started")
            } else {
                root.actionStatus = ""
                root.actionError = payload && payload.error
                    ? String(payload.error).slice(0, 180)
                    : String(actionErrors.text || "Media action failed").replace(/\s+/g, " ").trim().slice(0, 180)
            }
        }
    }

    Timer {
        interval: 750
        repeat: true
        running: root.visible && !root.stagePlaybackActive && root.playbackPlaying
        onTriggered: {
            if (root.stagePlaybackActive) {
                root.syncPosition()
                return
            }
            if (!root.activePlayer)
                return
            root.activePlayer.positionChanged()
            root.syncPosition()
        }
    }
}
