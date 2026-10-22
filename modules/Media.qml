import QtQuick
import Quickshell.Services.Mpris
import "../components"

Capsule {
    id: root
    property var barTheme
    property var popoutHost
    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const playing = root.players.find(player => player && player.isPlaying)
        return playing || root.players[0] || null
    }
    StableMediaIdentity {
        id: stableIdentity
        player: root.activePlayer
        contextTitle: root.barTheme && root.barTheme.compositor
            ? String(root.barTheme.compositor.focusedTitle || "") : ""
        settleMs: 3200
        browserSettleMs: 12000
    }
    property bool contextVisible: false
    property string contextTitle: ""

    function revealTrack() {
        if (!root.activePlayer)
            return
        const title = stableIdentity.title || root.activePlayer.identity || "Media"
        root.contextTitle = title.length > 24 ? title.slice(0, 23) + "…" : title
        root.contextVisible = true
        contextTimer.restart()
    }

    theme: barTheme
    drawerHost: root.popoutHost
    drawerKind: "media"
    maximumWidth: 230
    // The bar module draws its own record icon instead of depending on a
    // private-use font glyph. This avoids icon-codepoint mismatches between
    // Nerd Font versions while keeping the panel-level shared token separate.
    text: root.contextVisible && root.contextTitle.length > 0
        ? "    " + root.contextTitle : ""
    visible: players.length > 0
    active: root.popoutHost && root.popoutHost.activeKind === "media"
    normalText: barTheme.goldLight
    activeText: barTheme.goldLight
    outlined: false
    tooltipText: root.activePlayer
        ? (stableIdentity.title || root.activePlayer.identity || "Media controls")
        : "Media controls"

    readonly property color recordColor: root.active
        ? root.activeText
        : root.normalText

    Canvas {
        id: recordIcon
        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter
        x: root.contextVisible ? 7 : Math.round((parent.width - width) / 2)
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const c = width / 2
            const outer = 6.1

            ctx.strokeStyle = root.recordColor
            ctx.fillStyle = root.recordColor
            ctx.lineCap = "round"

            // Outer vinyl edge.
            ctx.lineWidth = 1.55
            ctx.beginPath()
            ctx.arc(c, c, outer, 0, Math.PI * 2)
            ctx.stroke()

            // Two offset groove arcs make the symbol read as a record instead
            // of a generic target/radio button.
            ctx.globalAlpha = 0.52
            ctx.lineWidth = 0.85
            ctx.beginPath()
            ctx.arc(c, c, 4.3, -0.25, 2.55)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(c, c, 3.0, 2.8, 5.75)
            ctx.stroke()

            // Label + spindle hole.
            ctx.globalAlpha = 1
            ctx.beginPath()
            ctx.arc(c, c, 1.7, 0, Math.PI * 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(c, c, 0.65, 0, Math.PI * 2)
            ctx.fill()

            // Small specular dash gives the disc a physical vinyl read.
            ctx.globalAlpha = 0.66
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.arc(c, c, 5.15, 4.0, 4.55)
            ctx.stroke()
            ctx.globalAlpha = 1
        }

        Connections {
            target: root
            function onActiveChanged() { recordIcon.requestPaint() }
            function onNormalTextChanged() { recordIcon.requestPaint() }
            function onActiveTextChanged() { recordIcon.requestPaint() }
            function onContextVisibleChanged() { recordIcon.requestPaint() }
        }
    }

    Timer {
        id: contextTimer
        interval: 2400
        repeat: false
        onTriggered: root.contextVisible = false
    }

    Connections {
        target: stableIdentity
        function onRevisionChanged() {
            if (root.activePlayer)
                root.revealTrack()
        }
    }

    onActivePlayerChanged: {
        if (root.activePlayer)
            Qt.callLater(() => root.revealTrack())
    }

    HoldIndicator {
        id: stageHold
        anchors.fill: parent
        z: 120
        theme: root.barTheme
        onTriggered: if (root.barTheme) root.barTheme.openStage("music", "media", ({}))
    }

    onPressed: stageHold.begin()
    onReleased: stageHold.release()
    onCanceled: stageHold.cancel()
    onClicked: {
        if (stageHold.consumed) return
        root.contextVisible = false
        if (root.popoutHost)
            root.popoutHost.toggle("media", root)
    }
}

