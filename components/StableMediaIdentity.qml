import QtQuick

// Stabilizes metadata from noisy MPRIS producers (notably browser Media Session
// implementations). Controls always target the live player; only presentation
// metadata is delayed/held so transient hover previews do not immediately replace
// the track Collective is presenting.
Item {
    id: root
    width: 0
    height: 0
    visible: false

    property var player: null
    property bool locked: false
    property string contextTitle: ""
    property int settleMs: 3200
    property int browserSettleMs: 12000

    property string title: ""
    property string artist: ""
    property string album: ""
    property string artUrl: ""
    property string url: ""
    property string committedKey: ""
    property string committedPlayerKey: ""
    property string pendingKey: ""
    property string rejectedKey: ""
    property int revision: 0

    readonly property string playerKey: root.player
        ? String(root.player.dbusName || root.player.desktopEntry || root.player.identity || "player")
        : ""
    readonly property string playerDescriptor: root.player
        ? (String(root.player.identity || "") + " " + String(root.player.desktopEntry || "")
            + " " + String(root.player.dbusName || "")).toLowerCase()
        : ""
    readonly property bool browserLike: /firefox|zen|chrom|brave|vivaldi|browser/.test(root.playerDescriptor)
    readonly property string candidateTitle: root.player ? String(root.player.trackTitle || "") : ""
    readonly property string candidateArtist: root.player ? String(root.player.trackArtist || "") : ""
    readonly property string candidateAlbum: root.player ? String(root.player.trackAlbum || "") : ""
    readonly property string candidateArtUrl: root.player ? String(root.player.trackArtUrl || "") : ""
    readonly property string candidateUrl: {
        if (!root.player || !root.player.metadata)
            return ""
        const value = root.player.metadata["xesam:url"]
        return value === undefined || value === null ? "" : String(value)
    }
    readonly property string candidateKey: root.player
        ? root.playerKey + "|" + String(root.player.uniqueId === undefined ? "" : root.player.uniqueId)
            + "|" + root.candidateTitle + "|" + root.candidateArtist + "|" + root.candidateAlbum
        : ""
    readonly property bool pending: root.pendingKey.length > 0 && root.pendingKey !== root.committedKey
    readonly property bool youtubeContext: root.browserLike
        && String(root.contextTitle || "").toLowerCase().indexOf("youtube") >= 0

    function normalizeTitle(value) {
        return String(value || "").toLowerCase()
            .replace(/youtube music/g, " ")
            .replace(/youtube/g, " ")
            .replace(/[^a-z0-9]+/g, " ")
            .replace(/\s+/g, " ")
            .trim()
    }

    function contextMatchesCandidate() {
        const context = root.normalizeTitle(root.contextTitle)
        const candidate = root.normalizeTitle(root.candidateTitle)
        if (candidate.length < 4 || context.length < 4)
            return false
        return context.indexOf(candidate) >= 0 || candidate.indexOf(context) >= 0
    }

    function contextTrackTitle() {
        return String(root.contextTitle || "")
            .replace(/\s*[-–—|•]\s*YouTube Music\s*$/i, "")
            .replace(/\s*[-–—|•]\s*YouTube\s*$/i, "")
            .trim()
    }

    function commitContextFallback() {
        settleTimer.stop()
        root.title = root.contextTrackTitle()
        root.artist = ""
        root.album = ""
        root.artUrl = ""
        root.url = ""
        root.committedKey = "context|" + root.playerKey + "|" + root.normalizeTitle(root.contextTitle)
        root.committedPlayerKey = root.playerKey
        root.pendingKey = root.candidateKey
        root.revision += 1
    }

    function clear() {
        settleTimer.stop()
        root.title = ""
        root.artist = ""
        root.album = ""
        root.artUrl = ""
        root.url = ""
        root.committedKey = ""
        root.committedPlayerKey = ""
        root.pendingKey = ""
        root.rejectedKey = ""
        root.revision += 1
    }

    function commitCurrent() {
        if (!root.player) {
            root.clear()
            return
        }
        settleTimer.stop()
        root.title = root.candidateTitle
        root.artist = root.candidateArtist
        root.album = root.candidateAlbum
        root.artUrl = root.candidateArtUrl
        root.url = root.candidateUrl
        root.committedKey = root.candidateKey
        root.committedPlayerKey = root.playerKey
        root.pendingKey = ""
        root.rejectedKey = ""
        root.revision += 1
    }

    function considerCandidate() {
        if (!root.player) {
            if (root.committedKey.length > 0)
                root.clear()
            return
        }

        const key = root.candidateKey
        if (!key)
            return

        // When the focused browser is visibly on YouTube, its window title is
        // useful corroborating evidence. Hover previews often replace Media
        // Session metadata without changing the actual page title.
        if (root.youtubeContext && !root.contextMatchesCandidate()) {
            root.pendingKey = key
            root.rejectedKey = key
            settleTimer.stop()
            if (!root.committedKey || root.committedPlayerKey !== root.playerKey)
                root.commitContextFallback()
            return
        }

        // A YouTube hover candidate that was explicitly rejected stays rejected
        // even after focus leaves the browser. It can only become current if the
        // page title later corroborates it or a different candidate arrives.
        if (root.rejectedKey.length > 0 && key === root.rejectedKey) {
            root.pendingKey = key
            settleTimer.stop()
            return
        }

        // A real source switch should feel immediate. The guard is for metadata
        // churn inside one producer, not for switching between players.
        if (!root.committedKey || root.committedPlayerKey !== root.playerKey) {
            root.commitCurrent()
            return
        }

        // Corroborated YouTube metadata can be adopted immediately. This keeps
        // real navigation responsive while rejecting recommendation previews.
        if (root.youtubeContext && root.contextMatchesCandidate() && !root.locked) {
            root.commitCurrent()
            return
        }

        if (key === root.committedKey) {
            root.pendingKey = ""
            settleTimer.stop()
            // Artwork often arrives slightly after the rest of the MPRIS track.
            if (root.candidateArtUrl !== root.artUrl)
                root.artUrl = root.candidateArtUrl
            if (root.candidateUrl !== root.url)
                root.url = root.candidateUrl
            return
        }

        root.pendingKey = key
        if (root.locked) {
            settleTimer.stop()
            return
        }

        settleTimer.interval = root.browserLike ? root.browserSettleMs : root.settleMs
        settleTimer.restart()
    }

    function adoptPending() {
        root.commitCurrent()
    }

    onPlayerChanged: Qt.callLater(root.considerCandidate)
    onCandidateKeyChanged: Qt.callLater(root.considerCandidate)
    onContextTitleChanged: Qt.callLater(root.considerCandidate)
    onCandidateArtUrlChanged: {
        if (root.candidateKey === root.committedKey)
            root.artUrl = root.candidateArtUrl
    }
    onCandidateUrlChanged: {
        if (root.candidateKey === root.committedKey)
            root.url = root.candidateUrl
    }

    Component.onCompleted: Qt.callLater(root.considerCandidate)

    Timer {
        id: settleTimer
        repeat: false
        onTriggered: {
            if (!root.locked && root.player && root.candidateKey === root.pendingKey)
                root.commitCurrent()
        }
    }
}
