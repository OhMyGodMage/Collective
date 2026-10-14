import QtQuick
import Quickshell
import Quickshell.Io

// Collective v3.9.3 wallpaper palette service.
//
// This service is intentionally event-driven. It watches the small state file
// written by collective-waypaper-sync and quantizes only when the current
// wallpaper fingerprint is not already present in the palette cache.
Item {
    id: root
    visible: false
    width: 0
    height: 0

    property string screenName: ""
    // Passive consumers reuse the active ShellSurface cache without quantizing
    // or launching Waypaper sync themselves. This lets the Bar theme consume the
    // same per-wallpaper palette without duplicating extraction work.
    property bool passive: false

    readonly property string homePath: Quickshell.env("HOME")
    readonly property string settingsRoot: {
        const override = Quickshell.env("COLLECTIVE_SETTINGS_DIR")
        return override && override.length > 0
            ? override : homePath + "/.config/collective"
    }
    readonly property string cacheRoot: {
        const override = Quickshell.env("COLLECTIVE_CACHE_DIR")
        return override && override.length > 0
            ? override : homePath + "/.cache/collective"
    }
    readonly property string statePath: Qt.resolvedUrl("file://" + homePath + "/.cache/collective/waypaper-state.json")
    readonly property string cachePath: Qt.resolvedUrl("file://" + cacheRoot + "/wallpaper-palettes.json")
    readonly property string configPath: Qt.resolvedUrl("file://" + settingsRoot + "/wallpaper.json")
    readonly property string syncHelper: homePath + "/.local/bin/collective-waypaper-sync"
    readonly property string waypaperConfigPath: Qt.resolvedUrl("file://" + homePath + "/.config/waypaper/config.ini")

    // Waypaper may update its config without preserving post_command. Collective
    // therefore watches the config itself as the authoritative event source.
    // Changes are debounced and trigger the same one-shot sync helper; no polling.
    property bool syncQueued: false

    property bool enabled: true
    property string mode: "wallpaper-aware"
    property real frameStrength: 1.0
    property real materialStrength: 0.88

    // Public palette contract.
    property color wallpaperPrimary: "#a997c7"
    property color wallpaperSecondary: "#6aa9c4"
    property color wallpaperMuted: "#786f88"
    property real wallpaperLuminance: 0.25
    property bool wallpaperIsDark: true

    // Spatial palette used by the native SDF gradient.
    // Frame colours track the sampled wallpaper closely. Material colours are
    // separately re-toned dark so the shell can follow the wallpaper without
    // becoming bright or washing out text/icons.
    property color hubColor: "#c4a36a"
    property color centerColor: wallpaperPrimary
    property color statusColor: wallpaperSecondary
    property color materialHubColor: "#241d20"
    property color materialCenterColor: "#211f23"
    property color materialStatusColor: "#1e2225"

    readonly property int gradientMode: {
        if (!root.enabled || root.mode === "off")
            return 0
        if (root.mode === "horizontal")
            return 1
        if (root.mode === "vertical")
            return 2
        if (root.mode === "radial-from-hub")
            return 3
        return 4 // wallpaper-aware hub sweep
    }

    property string wallpaperPath: ""
    property string wallpaperFingerprint: ""
    property int wallpaperWidth: 0
    property int wallpaperHeight: 0
    property string pendingFingerprint: ""
    property bool quantizeActive: false
    property bool leftReady: false
    property bool centerReady: false
    property bool rightReady: false
    property var cacheObject: ({ "version": 3, "palettes": ({}) })

    function clamp(value, low, high) {
        return Math.max(low, Math.min(high, value))
    }

    function mixColor(a, b, amount) {
        const t = root.clamp(amount, 0, 1)
        return Qt.rgba(
            a.r + (b.r - a.r) * t,
            a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t,
            1)
    }

    function rgbToHsl(c) {
        const r = c.r
        const g = c.g
        const b = c.b
        const maxv = Math.max(r, g, b)
        const minv = Math.min(r, g, b)
        const d = maxv - minv
        let h = 0
        const l = (maxv + minv) / 2
        let s = 0
        if (d > 0.0001) {
            s = d / (1 - Math.abs(2 * l - 1))
            if (maxv === r)
                h = ((g - b) / d) % 6
            else if (maxv === g)
                h = (b - r) / d + 2
            else
                h = (r - g) / d + 4
            h /= 6
            if (h < 0)
                h += 1
        }
        return [h, s, l]
    }

    function hueToRgb(p, q, t) {
        let tt = t
        if (tt < 0) tt += 1
        if (tt > 1) tt -= 1
        if (tt < 1 / 6) return p + (q - p) * 6 * tt
        if (tt < 1 / 2) return q
        if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6
        return p
    }

    function hslToColor(h, s, l) {
        if (s <= 0.0001)
            return Qt.rgba(l, l, l, 1)
        const q = l < 0.5 ? l * (1 + s) : l + s - l * s
        const p = 2 * l - q
        return Qt.rgba(
            root.hueToRgb(p, q, h + 1 / 3),
            root.hueToRgb(p, q, h),
            root.hueToRgb(p, q, h - 1 / 3),
            1)
    }

    function luminance(c) {
        function linear(v) {
            return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    function representative(colors) {
        if (!colors || colors.length === 0)
            return Qt.rgba(0.55, 0.50, 0.65, 1)
        let best = colors[0]
        let bestScore = -1
        for (let i = 0; i < colors.length; ++i) {
            const c = colors[i]
            const hsl = root.rgbToHsl(c)
            const chromaScore = root.clamp(hsl[1], 0, 0.75)
            const lightScore = 1 - Math.min(1, Math.abs(hsl[2] - 0.50) / 0.50)
            const score = chromaScore * 0.62 + lightScore * 0.38
            if (score > bestScore) {
                bestScore = score
                best = c
            }
        }
        return best
    }

    function normalizeWallpaper(c, targetLight, maxSat) {
        const hsl = root.rgbToHsl(c)
        // v3.9.2 keeps monochrome wallpapers genuinely monochrome. Colourful
        // wallpapers retain their hue/chroma, but frame luminance stays bounded.
        const sourceSat = root.clamp(hsl[1], 0, 1)
        const sat = sourceSat < 0.10
            ? root.clamp(sourceSat * 0.35, 0, 0.04)
            : root.clamp(sourceSat * 0.94, 0.16, maxSat)
        const light = root.clamp(hsl[2] * 0.38 + targetLight * 0.62,
                                 targetLight - 0.09, targetLight + 0.09)
        return root.hslToColor(hsl[0], sat, light)
    }

    function brandBias(source, maximum) {
        const sat = root.clamp(root.rgbToHsl(source)[1], 0, 1)
        // No brand tint at all for neutral wallpapers. Bias ramps in only when
        // the wallpaper itself carries meaningful chroma.
        const chroma = root.clamp((sat - 0.10) / 0.42, 0, 1)
        return maximum * chroma
    }

    function materialTone(c, targetLight, maxSat) {
        const hsl = root.rgbToHsl(c)
        const sourceSat = root.clamp(hsl[1], 0, 1)
        const sat = sourceSat < 0.08
            ? root.clamp(sourceSat * 0.30, 0, 0.025)
            : root.clamp(sourceSat * 0.72, 0.10, maxSat)
        return root.hslToColor(hsl[0], sat, targetLight)
    }

    function toHex(c) {
        function channel(v) {
            const n = Math.round(root.clamp(v, 0, 1) * 255)
            const s = n.toString(16)
            return s.length < 2 ? "0" + s : s
        }
        return "#" + channel(c.r) + channel(c.g) + channel(c.b)
    }

    function colorAt(t) {
        const x = root.clamp(t, 0, 1)
        if (x <= 0.5)
            return root.mixColor(root.hubColor, root.centerColor, x * 2)
        return root.mixColor(root.centerColor, root.statusColor, (x - 0.5) * 2)
    }

    // Match detached QML outline fragments to the exact palette blend used by
    // outlineBlobGroup. This keeps the settled drawer rim visually continuous
    // with the native frame instead of using an over-saturated raw palette color.
    function frameColorAt(t, baseColor) {
        if (!root.enabled || root.gradientMode === 0)
            return baseColor
        return root.mixColor(baseColor, root.colorAt(t), root.frameStrength)
    }

    function sampleRect(region) {
        const w = root.wallpaperWidth
        const h = root.wallpaperHeight
        if (w <= 0 || h <= 0)
            return undefined
        const topH = Math.max(1, h * 0.24)
        if (region === 0)
            return Qt.rect(0, 0, Math.max(1, w * 0.38), topH)
        if (region === 1)
            return Qt.rect(w * 0.31, 0, Math.max(1, w * 0.38), topH)
        return Qt.rect(w * 0.62, 0, Math.max(1, w * 0.38), topH)
    }

    function parseJson(view, fallback) {
        try {
            const text = view.text()
            if (!text || text.trim().length === 0)
                return fallback
            return JSON.parse(text)
        } catch (error) {
            console.warn("Collective wallpaper JSON parse failed:", error)
            return fallback
        }
    }

    function loadConfig() {
        const data = root.parseJson(configView, ({}))
        root.enabled = data.enabled === undefined ? true : !!data.enabled
        root.mode = data.mode || "wallpaper-aware"
        root.frameStrength = root.clamp(Number(data.frameStrength === undefined ? 1.0 : data.frameStrength), 0, 1)
        root.materialStrength = root.clamp(Number(data.materialStrength === undefined ? 0.88 : data.materialStrength), 0, 1)
    }

    function loadCache() {
        const parsed = root.parseJson(cacheView, ({ "version": 3, "palettes": ({}) }))
        // Palette v3 invalidates the v3.9.1 cache so every wallpaper is regenerated
        // with separate frame/material palettes and zero brand tint for neutrals.
        if (Number(parsed.version || 0) !== 3 || !parsed.palettes) {
            root.cacheObject = ({ "version": 3, "palettes": ({}) })
            return
        }
        root.cacheObject = parsed
    }

    function applyCached(entry) {
        if (!entry)
            return false
        try {
            root.hubColor = entry.hubColor || "#c4a36a"
            root.centerColor = entry.centerColor || "#a997c7"
            root.statusColor = entry.statusColor || "#6aa9c4"
            root.materialHubColor = entry.materialHubColor || "#241d20"
            root.materialCenterColor = entry.materialCenterColor || "#211f23"
            root.materialStatusColor = entry.materialStatusColor || "#1e2225"
            root.wallpaperPrimary = entry.wallpaperPrimary || root.centerColor
            root.wallpaperSecondary = entry.wallpaperSecondary || root.statusColor
            root.wallpaperMuted = entry.wallpaperMuted || "#786f88"
            root.wallpaperLuminance = Number(entry.wallpaperLuminance === undefined ? 0.25 : entry.wallpaperLuminance)
            root.wallpaperIsDark = entry.wallpaperIsDark === undefined ? root.wallpaperLuminance < 0.48 : !!entry.wallpaperIsDark
            return true
        } catch (error) {
            console.warn("Collective wallpaper cache entry invalid:", error)
            return false
        }
    }

    function selectOutput(state) {
        if (!state || !state.outputs)
            return null
        if (root.screenName && state.outputs[root.screenName])
            return state.outputs[root.screenName]
        const keys = Object.keys(state.outputs)
        return keys.length > 0 ? state.outputs[keys[0]] : null
    }

    function loadState() {
        root.loadCache()
        const state = root.parseJson(stateView, ({ "outputs": ({}) }))
        const output = root.selectOutput(state)
        if (!output || !output.wallpaper || !output.fingerprint)
            return

        root.wallpaperPath = output.wallpaper
        root.wallpaperFingerprint = output.fingerprint
        root.wallpaperWidth = Number(output.width || 0)
        root.wallpaperHeight = Number(output.height || 0)

        const cached = root.cacheObject.palettes[root.wallpaperFingerprint]
        if (cached && root.applyCached(cached)) {
            root.quantizeActive = false
            root.leftReady = false
            root.centerReady = false
            root.rightReady = false
            root.pendingFingerprint = ""
            return
        }

        // Passive palette consumers never quantize. They wait for the active
        // ShellSurface instance to publish this fingerprint into the shared cache;
        // cacheView then reloads and applies it.
        if (root.passive) {
            root.quantizeActive = false
            root.leftReady = false
            root.centerReady = false
            root.rightReady = false
            root.pendingFingerprint = ""
            return
        }

        // Force an empty-source boundary even when a wallpaper file is replaced
        // in-place at the same path. Ready flags prevent one new region from being
        // combined with stale colors from another quantizer.
        root.quantizeActive = false
        root.leftReady = false
        root.centerReady = false
        root.rightReady = false
        root.pendingFingerprint = root.wallpaperFingerprint
        const generation = root.pendingFingerprint
        Qt.callLater(function() {
            if (root.pendingFingerprint === generation)
                root.quantizeActive = true
        })
    }

    function maybeFinalizeQuantization() {
        if (!root.quantizeActive || root.pendingFingerprint.length === 0)
            return
        if (!root.leftReady || !root.centerReady || !root.rightReady)
            return
        if (leftQuantizer.colors.length === 0 || centerQuantizer.colors.length === 0 || rightQuantizer.colors.length === 0)
            return

        const leftRaw = root.representative(leftQuantizer.colors)
        const centerRaw = root.representative(centerQuantizer.colors)
        const rightRaw = root.representative(rightQuantizer.colors)
        const edgeLum = (root.luminance(leftRaw) + root.luminance(centerRaw) + root.luminance(rightRaw)) / 3

        const leftNorm = root.normalizeWallpaper(leftRaw, 0.56, 0.58)
        const centerNorm = root.normalizeWallpaper(centerRaw, 0.57, 0.62)
        const rightNorm = root.normalizeWallpaper(rightRaw, 0.56, 0.60)

        const brandGold = Qt.rgba(0.77, 0.64, 0.42, 1)
        const brandLavender = Qt.rgba(0.66, 0.59, 0.78, 1)
        const brandCool = Qt.rgba(0.42, 0.66, 0.77, 1)

        // Wallpaper hue is authoritative in v3.9.2. Collective brand anchors
        // contribute only a small chroma-dependent bias, and contribute nothing
        // to monochrome/near-monochrome wallpapers.
        const hub = root.mixColor(leftNorm, brandGold, root.brandBias(leftRaw, 0.10))
        const center = root.mixColor(centerNorm, brandLavender, root.brandBias(centerRaw, 0.08))
        const status = root.mixColor(rightNorm, brandCool, root.brandBias(rightRaw, 0.08))
        const muted = root.mixColor(root.mixColor(center, status, 0.5), Qt.rgba(0.42, 0.42, 0.42, 1), 0.24)

        // Material uses the same wallpaper hue but a dark, bounded luminance.
        // This removes the residual purple base from grayscale wallpapers without
        // making colourful wallpapers turn the bar into a bright strip.
        const materialLight = root.clamp(0.145 + edgeLum * 0.075, 0.145, 0.205)
        const materialHub = root.materialTone(hub, materialLight, 0.34)
        const materialCenter = root.materialTone(center, materialLight + 0.006, 0.36)
        const materialStatus = root.materialTone(status, materialLight, 0.34)

        root.hubColor = hub
        root.centerColor = center
        root.statusColor = status
        root.materialHubColor = materialHub
        root.materialCenterColor = materialCenter
        root.materialStatusColor = materialStatus
        root.wallpaperPrimary = center
        root.wallpaperSecondary = status
        root.wallpaperMuted = muted
        root.wallpaperLuminance = edgeLum
        root.wallpaperIsDark = edgeLum < 0.48

        const fingerprint = root.pendingFingerprint
        const palettes = root.cacheObject.palettes || ({})
        palettes[fingerprint] = {
            "wallpaperPrimary": root.toHex(root.wallpaperPrimary),
            "wallpaperSecondary": root.toHex(root.wallpaperSecondary),
            "wallpaperMuted": root.toHex(root.wallpaperMuted),
            "hubColor": root.toHex(root.hubColor),
            "centerColor": root.toHex(root.centerColor),
            "statusColor": root.toHex(root.statusColor),
            "materialHubColor": root.toHex(root.materialHubColor),
            "materialCenterColor": root.toHex(root.materialCenterColor),
            "materialStatusColor": root.toHex(root.materialStatusColor),
            "wallpaperLuminance": root.wallpaperLuminance,
            "wallpaperIsDark": root.wallpaperIsDark
        }
        root.cacheObject = ({ "version": 3, "palettes": palettes })
        cacheView.setText(JSON.stringify(root.cacheObject, null, 2) + "\n")

        root.quantizeActive = false
        root.leftReady = false
        root.centerReady = false
        root.rightReady = false
        root.pendingFingerprint = ""
    }

    FileView {
        id: configView
        path: root.configPath
        watchChanges: true
        blockLoading: true
        onLoaded: root.loadConfig()
        onFileChanged: this.reload()
    }

    FileView {
        id: stateView
        path: root.statePath
        watchChanges: true
        blockLoading: false
        onLoaded: root.loadState()
        onFileChanged: this.reload()
    }

    FileView {
        id: cacheView
        path: root.cachePath
        // The active palette owns cache writes. Passive Bar-theme consumers watch
        // those writes and apply the matching fingerprint without re-quantizing.
        watchChanges: root.passive
        blockLoading: true
        onLoaded: {
            root.loadCache()
            if (root.passive && root.wallpaperFingerprint.length > 0) {
                const cached = root.cacheObject.palettes[root.wallpaperFingerprint]
                if (cached)
                    root.applyCached(cached)
            }
        }
        onFileChanged: {
            if (root.passive)
                this.reload()
        }
    }

    function scheduleSync() {
        root.syncQueued = true
        syncDebounce.restart()
    }

    Timer {
        id: syncDebounce
        interval: 140
        repeat: false
        onTriggered: {
            if (wallpaperSync.running) {
                root.syncQueued = true
                return
            }
            root.syncQueued = false
            wallpaperSync.running = true
        }
    }

    Process {
        id: wallpaperSync
        command: [root.syncHelper]
        stdout: StdioCollector {}
        stderr: StdioCollector {
            onStreamFinished: {
                if (this.text && this.text.trim().length > 0)
                    console.warn("Collective wallpaper sync:", this.text.trim())
            }
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0)
                stateView.reload()
            if (root.syncQueued) {
                root.syncQueued = false
                syncDebounce.restart()
            }
        }
    }

    // Primary live-change path. Waypaper writes config.ini when a wallpaper is
    // selected; watching it keeps Collective synchronized even if Waypaper later
    // rewrites/removes post_command. The hook remains as a redundant fast path.
    FileView {
        id: waypaperConfigView
        path: root.waypaperConfigPath
        watchChanges: !root.passive
        blockLoading: false
        onFileChanged: {
            if (!root.passive) {
                this.reload()
                root.scheduleSync()
            }
        }
    }

    ColorQuantizer {
        id: leftQuantizer
        source: root.quantizeActive && root.wallpaperPath.length > 0 ? encodeURI("file://" + root.wallpaperPath) : ""
        imageRect: root.sampleRect(0)
        depth: 2
        rescaleSize: 48
        onColorsChanged: {
            if (root.quantizeActive && colors.length > 0)
                root.leftReady = true
            root.maybeFinalizeQuantization()
        }
    }

    ColorQuantizer {
        id: centerQuantizer
        source: root.quantizeActive && root.wallpaperPath.length > 0 ? encodeURI("file://" + root.wallpaperPath) : ""
        imageRect: root.sampleRect(1)
        depth: 2
        rescaleSize: 48
        onColorsChanged: {
            if (root.quantizeActive && colors.length > 0)
                root.centerReady = true
            root.maybeFinalizeQuantization()
        }
    }

    ColorQuantizer {
        id: rightQuantizer
        source: root.quantizeActive && root.wallpaperPath.length > 0 ? encodeURI("file://" + root.wallpaperPath) : ""
        imageRect: root.sampleRect(2)
        depth: 2
        rescaleSize: 48
        onColorsChanged: {
            if (root.quantizeActive && colors.length > 0)
                root.rightReady = true
            root.maybeFinalizeQuantization()
        }
    }

    onScreenNameChanged: root.loadState()

    Component.onCompleted: {
        root.loadConfig()
        root.loadCache()
        if (root.passive)
            stateView.reload()
        else
            root.scheduleSync()
    }
}
