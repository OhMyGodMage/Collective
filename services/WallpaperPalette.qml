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
    // Cached palette values remain immutable source colors. User adjustments
    // are additive RGB offsets applied after extraction, so new wallpapers
    // continue to influence the result instead of being replaced by fixed tints.
    property color baseWallpaperPrimary: "#a997c7"
    property color baseWallpaperSecondary: "#6aa9c4"
    property color baseWallpaperMuted: "#786f88"
    property real wallpaperLuminance: 0.25
    property bool wallpaperIsDark: true
    property color baseHubColor: "#c4a36a"
    property color baseCenterColor: "#a997c7"
    property color baseStatusColor: "#6aa9c4"
    property color baseMaterialHubColor: "#241d20"
    property color baseMaterialCenterColor: "#211f23"
    property color baseMaterialStatusColor: "#1e2225"
    property var colorAdjustments: ({
        frame: ({ r: 0, g: 0, b: 0 }),
        material: ({ r: 0, g: 0, b: 0 }),
        accent: ({ r: 0, g: 0, b: 0 })
    })
    property bool configWriting: false

    readonly property color wallpaperPrimary: root.adjustColor(root.baseWallpaperPrimary, "accent")
    readonly property color wallpaperSecondary: root.adjustColor(root.baseWallpaperSecondary, "accent")
    readonly property color wallpaperMuted: root.adjustColor(root.baseWallpaperMuted, "accent")
    readonly property color hubColor: root.adjustColor(root.baseHubColor, "frame")
    readonly property color centerColor: root.adjustColor(root.baseCenterColor, "frame")
    readonly property color statusColor: root.adjustColor(root.baseStatusColor, "frame")
    readonly property color materialHubColor: root.adjustColor(root.baseMaterialHubColor, "material")
    readonly property color materialCenterColor: root.adjustColor(root.baseMaterialCenterColor, "material")
    readonly property color materialStatusColor: root.adjustColor(root.baseMaterialStatusColor, "material")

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

    function adjustColor(color, group) {
        const adjustment = root.colorAdjustments && root.colorAdjustments[group]
            ? root.colorAdjustments[group] : ({})
        return Qt.rgba(
            root.clamp(color.r + Number(adjustment.r || 0) / 255, 0, 1),
            root.clamp(color.g + Number(adjustment.g || 0) / 255, 0, 1),
            root.clamp(color.b + Number(adjustment.b || 0) / 255, 0, 1),
            color.a)
    }

    function cleanAdjustmentGroup(value) {
        const source = value && typeof value === "object" ? value : ({})
        function channel(name) {
            const parsed = Number(source[name] === undefined ? 0 : source[name])
            return root.clamp(Number.isFinite(parsed) ? parsed : 0, -96, 96)
        }
        return { r: channel("r"), g: channel("g"), b: channel("b") }
    }

    function adjustmentValue(group, channel) {
        const values = root.colorAdjustments && root.colorAdjustments[group]
            ? root.colorAdjustments[group] : ({})
        return Number(values[channel] || 0)
    }

    function rgbAdjustmentsObject() {
        return {
            frame: root.cleanAdjustmentGroup(root.colorAdjustments.frame),
            material: root.cleanAdjustmentGroup(root.colorAdjustments.material),
            accent: root.cleanAdjustmentGroup(root.colorAdjustments.accent)
        }
    }

    function setAdjustment(group, channel, value, persist) {
        if (["frame", "material", "accent"].indexOf(group) < 0
                || ["r", "g", "b"].indexOf(channel) < 0)
            return false
        const next = root.rgbAdjustmentsObject()
        next[group][channel] = root.clamp(Number(value), -96, 96)
        root.colorAdjustments = next
        return persist ? root.persistConfig({ adjustments: next }) : true
    }

    function setStrength(group, value, persist) {
        const strength = root.clamp(Number(value), 0, 1)
        if (group === "frame")
            root.frameStrength = strength
        else if (group === "material")
            root.materialStrength = strength
        else
            return false
        const values = group === "frame" ? { frameStrength: strength } : { materialStrength: strength }
        return persist ? root.persistConfig(values) : true
    }

    function setEnabled(value) {
        root.enabled = !!value
        root.mode = "wallpaper-aware"
        return root.persistConfig({ enabled: root.enabled, mode: root.mode })
    }

    function resetAdjustments() {
        root.colorAdjustments = ({
            frame: ({ r: 0, g: 0, b: 0 }),
            material: ({ r: 0, g: 0, b: 0 }),
            accent: ({ r: 0, g: 0, b: 0 })
        })
        root.frameStrength = 1.0
        root.materialStrength = 0.88
        return root.persistConfig({
            adjustments: root.rgbAdjustmentsObject(),
            frameStrength: 1.0,
            materialStrength: 0.88
        })
    }

    function persistConfig(values) {
        if (!configView.loaded || root.configWriting)
            return false
        let data = ({})
        const raw = configView.text()
        if (raw && raw.trim().length > 0) {
            try {
                data = JSON.parse(raw)
            } catch (error) {
                console.warn("Collective wallpaper settings are invalid; refusing to overwrite them:", error)
                return false
            }
        }
        if (!data || typeof data !== "object" || Array.isArray(data))
            return false
        for (const key in values)
            data[key] = values[key]
        root.configWriting = true
        configView.setText(JSON.stringify(data, null, 2) + "\n")
        return true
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
        const adjustments = data.adjustments && typeof data.adjustments === "object" ? data.adjustments : ({})
        root.colorAdjustments = {
            frame: root.cleanAdjustmentGroup(adjustments.frame),
            material: root.cleanAdjustmentGroup(adjustments.material),
            accent: root.cleanAdjustmentGroup(adjustments.accent)
        }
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
            root.baseHubColor = entry.hubColor || "#c4a36a"
            root.baseCenterColor = entry.centerColor || "#a997c7"
            root.baseStatusColor = entry.statusColor || "#6aa9c4"
            root.baseMaterialHubColor = entry.materialHubColor || "#241d20"
            root.baseMaterialCenterColor = entry.materialCenterColor || "#211f23"
            root.baseMaterialStatusColor = entry.materialStatusColor || "#1e2225"
            root.baseWallpaperPrimary = entry.wallpaperPrimary || root.baseCenterColor
            root.baseWallpaperSecondary = entry.wallpaperSecondary || root.baseStatusColor
            root.baseWallpaperMuted = entry.wallpaperMuted || "#786f88"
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

        root.baseHubColor = hub
        root.baseCenterColor = center
        root.baseStatusColor = status
        root.baseMaterialHubColor = materialHub
        root.baseMaterialCenterColor = materialCenter
        root.baseMaterialStatusColor = materialStatus
        root.baseWallpaperPrimary = center
        root.baseWallpaperSecondary = status
        root.baseWallpaperMuted = muted
        root.wallpaperLuminance = edgeLum
        root.wallpaperIsDark = edgeLum < 0.48

        const fingerprint = root.pendingFingerprint
        const palettes = root.cacheObject.palettes || ({})
        palettes[fingerprint] = {
            "wallpaperPrimary": root.toHex(root.baseWallpaperPrimary),
            "wallpaperSecondary": root.toHex(root.baseWallpaperSecondary),
            "wallpaperMuted": root.toHex(root.baseWallpaperMuted),
            "hubColor": root.toHex(root.baseHubColor),
            "centerColor": root.toHex(root.baseCenterColor),
            "statusColor": root.toHex(root.baseStatusColor),
            "materialHubColor": root.toHex(root.baseMaterialHubColor),
            "materialCenterColor": root.toHex(root.baseMaterialCenterColor),
            "materialStatusColor": root.toHex(root.baseMaterialStatusColor),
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
        atomicWrites: true
        watchChanges: true
        blockLoading: true
        onLoaded: root.loadConfig()
        onFileChanged: this.reload()
        onSaved: {
            root.configWriting = false
            root.loadConfig()
        }
        onSaveFailed: error => {
            root.configWriting = false
            console.warn("Collective wallpaper settings save failed:", error)
        }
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
