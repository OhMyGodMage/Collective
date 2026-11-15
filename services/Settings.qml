import QtQuick
import Quickshell
import Quickshell.Io
import "RuntimeStore.js" as Policy

Scope {
    id: root

    // Optional Caelestia-inspired monitor overlay:
    // ~/.config/collective/monitors/<output-name>/bar.json
    // The global bar.json is always loaded first and remains the fallback.
    property string screenName: ""
    property bool useMonitorOverride: true
    // Per-output instances reuse the shell's single global settings owner.
    property var globalSettingsOwner: null
    property var globalSettingsData: null
    // Candidate launches can use a seeded, per-checkout settings directory.
    readonly property string settingsRoot: {
        const override = Quickshell.env("COLLECTIVE_SETTINGS_DIR")
        return override && override.length > 0
            ? override : Quickshell.env("HOME") + "/.config/collective"
    }
    property string musicViewingScene: "live"
    property var musicSavedMoments: []
    property string hubAnimationPath: ""

    property bool animationsEnabled: true
    property int animationFast: 110
    property int animationEffects: 140
    property int animationStandard: 180
    property int animationEmphasized: 260
    property int animationSpatial: 320
    property int systemPollMs: 2000

    property string materialColor: "#130714"
    property string materialHoverColor: "#28102b"
    property string textColor: "#ffffff"
    property string borderColor: "#28102b"
    property string accentColor: "#f2c96d"
    property string accentStrongColor: "#bd8d36"
    property string urgentColor: "#b84d68"
    property string fontFamily: "HeavyData Nerd Font"
    property int fontSize: 14

    property int barHeight: 30
    property int moduleHeight: 26
    property int moduleRadius: 6
    property int moduleGap: 4
    property int sideMargin: 8

    property bool frameEnabled: true
    property int frameThickness: 10
    property int frameInnerRadius: 18
    property int frameOutlineWidth: 1
    property real frameOutlineOpacity: 0.94
    property bool launcherHandleEnabled: true

    property bool blobEffectsEnabled: true
    property int drawerAttachmentDepth: 16
    property real blobSmoothing: 20
    property real blobStiffness: 200
    property real blobDamping: 16
    property real drawerDeformScale: 0.000015
    property real searchDeformScale: 0.000010

    property int drawerSideMargin: 18
    property int drawerContentDelayMs: 95

    // Scene Engine: one persistent presentation state coordinates shell emphasis
    // while keeping Normal backwards-compatible with the former Focus toggle.
    property var attentionPolicy: Policy.defaults()
    // Optional transient preview used by Collective Lab. It is never written
    // to disk and is cleared automatically by the Lab or when the drawer closes.
    property var attentionPreview: null
    readonly property var effectiveAttentionPolicy: root.attentionPreview
        ? root.attentionPreview : root.attentionPolicy
    property var workspaceLabels: ({main: "1"})
    property var workspaceIcons: ({})
    property string sceneMode: "normal"
    property bool focusModeEnabled: false
    property bool focusRestoreDnd: false
    property bool stageEnabled: true
    property string stageStartView: "home"

    property int searchWidth: 620
    property int searchMaxResults: 7
    property int searchDebounceMs: 120
    property string searchPlaceholder: "Search apps, files, windows, web…"
    property int searchHandleClosedWidth: 104
    property int searchHandleOpenWidth: 144
    // Dock pin order is global so every monitor presents the same application set.
    property var dockPinnedApps: []

    property var searchProviders: [
        "desktopapplications",
        "files",
        "websearch",
        "clipboard",
        "calc",
        "unicode",
        "providerlist",
        "runner",
        "windows"
    ]

    readonly property string monitorSettingsPath: root.useMonitorOverride && root.screenName.length > 0
        ? root.settingsRoot + "/monitors/" + root.screenName + "/bar.json"
        : ""

    function resetDefaults() {
        root.animationsEnabled = true
        root.animationFast = 110
        root.animationEffects = 140
        root.animationStandard = 180
        root.animationEmphasized = 260
        root.animationSpatial = 320
        root.systemPollMs = 2000
        root.musicViewingScene = "live"
        root.musicSavedMoments = []
        root.hubAnimationPath = ""

        root.materialColor = "#130714"
        root.materialHoverColor = "#28102b"
        root.textColor = "#ffffff"
        root.borderColor = "#28102b"
        root.accentColor = "#f2c96d"
        root.accentStrongColor = "#bd8d36"
        root.urgentColor = "#b84d68"
        root.fontFamily = "HeavyData Nerd Font"
        root.fontSize = 14

        root.barHeight = 30
        root.moduleHeight = 26
        root.moduleRadius = 6
        root.moduleGap = 4
        root.sideMargin = 8

        root.frameEnabled = true
        root.frameThickness = 10
        root.frameInnerRadius = 18
        root.frameOutlineWidth = 1
        root.frameOutlineOpacity = 0.94
        root.launcherHandleEnabled = true

        root.blobEffectsEnabled = true
        root.drawerAttachmentDepth = 16
        root.blobSmoothing = 20
        root.blobStiffness = 200
        root.blobDamping = 16
        root.drawerDeformScale = 0.000015
        root.searchDeformScale = 0.000010

        root.drawerSideMargin = 18
        root.drawerContentDelayMs = 95
        root.attentionPolicy = Policy.defaults()
        root.attentionPreview = null
        root.workspaceLabels = {main: "1"}
        root.workspaceIcons = {}
        root.sceneMode = "normal"
        root.focusModeEnabled = false
        root.focusRestoreDnd = false
        root.stageEnabled = true
        root.stageStartView = "home"

        root.searchWidth = 620
        root.searchMaxResults = 7
        root.searchDebounceMs = 120
        root.searchPlaceholder = "Search apps, files, windows, web…"
        root.searchHandleClosedWidth = 104
        root.searchHandleOpenWidth = 144
        root.dockPinnedApps = []
        root.searchProviders = [
            "desktopapplications",
            "files",
            "websearch",
            "clipboard",
            "calc",
            "unicode",
            "providerlist",
            "runner",
            "windows"
        ]
    }

    function clampNumber(value, minimum, maximum) {
        const number = Number(value)
        if (!isFinite(number))
            return minimum
        return Math.max(minimum, Math.min(maximum, number))
    }

    function sanitizeMusicMoments(values) {
        if (!Array.isArray(values))
            return []
        const result = []
        for (let i = 0; i < values.length && result.length < 200; ++i) {
            const value = values[i]
            if (!value || typeof value !== "object")
                continue
            const mediaKey = String(value.mediaKey || "").slice(0, 256)
            const time = Number(value.time)
            if (!mediaKey || !isFinite(time) || time < 0)
                continue
            result.push({
                mediaKey: mediaKey,
                title: String(value.title || "").slice(0, 160),
                artist: String(value.artist || "").slice(0, 160),
                time: Math.floor(time),
                createdAt: Math.max(0, Number(value.createdAt) || 0)
            })
        }
        return result
    }

    function applyObject(data) {
        if (!data || typeof data !== "object")
            return

        if (data.hub && typeof data.hub === "object" && data.hub.animationPath !== undefined) {
            const animationPath = String(data.hub.animationPath || "").trim()
            root.hubAnimationPath = animationPath.startsWith("file:///") ? animationPath : ""
        }

        if (data.music && typeof data.music === "object") {
            const scene = String(data.music.viewingScene || "live").toLowerCase()
            root.musicViewingScene = ["cinema", "live", "study"].indexOf(scene) >= 0 ? scene : "live"
            if (Array.isArray(data.music.savedMoments))
                root.musicSavedMoments = root.sanitizeMusicMoments(data.music.savedMoments)
        }

        if (data.animations) {
            if (data.animations.enabled !== undefined)
                root.animationsEnabled = !!data.animations.enabled
            if (data.animations.fast !== undefined)
                root.animationFast = root.clampNumber(data.animations.fast, 0, 5000)
            if (data.animations.effects !== undefined)
                root.animationEffects = root.clampNumber(data.animations.effects, 0, 5000)
            if (data.animations.standard !== undefined)
                root.animationStandard = root.clampNumber(data.animations.standard, 0, 5000)
            if (data.animations.emphasized !== undefined)
                root.animationEmphasized = root.clampNumber(data.animations.emphasized, 0, 5000)
            if (data.animations.spatial !== undefined)
                root.animationSpatial = root.clampNumber(data.animations.spatial, 0, 5000)
        }

        if (data.system && data.system.pollIntervalMs !== undefined)
            root.systemPollMs = root.clampNumber(data.system.pollIntervalMs, 500, 60000)

        if (data.appearance) {
            if (data.appearance.material !== undefined)
                root.materialColor = String(data.appearance.material)
            if (data.appearance.materialHover !== undefined)
                root.materialHoverColor = String(data.appearance.materialHover)
            if (data.appearance.text !== undefined)
                root.textColor = String(data.appearance.text)
            if (data.appearance.border !== undefined)
                root.borderColor = String(data.appearance.border)
            if (data.appearance.accent !== undefined)
                root.accentColor = String(data.appearance.accent)
            if (data.appearance.accentStrong !== undefined)
                root.accentStrongColor = String(data.appearance.accentStrong)
            if (data.appearance.urgent !== undefined)
                root.urgentColor = String(data.appearance.urgent)
            if (data.appearance.fontFamily !== undefined)
                root.fontFamily = String(data.appearance.fontFamily)
            if (data.appearance.fontSize !== undefined)
                root.fontSize = root.clampNumber(data.appearance.fontSize, 8, 32)
        }

        if (data.layout) {
            if (data.layout.barHeight !== undefined)
                root.barHeight = root.clampNumber(data.layout.barHeight, 24, 72)
            if (data.layout.moduleHeight !== undefined)
                root.moduleHeight = root.clampNumber(data.layout.moduleHeight, 18, root.barHeight)
            if (data.layout.moduleRadius !== undefined)
                root.moduleRadius = root.clampNumber(data.layout.moduleRadius, 0, 30)
            if (data.layout.moduleGap !== undefined)
                root.moduleGap = root.clampNumber(data.layout.moduleGap, 0, 24)
            if (data.layout.sideMargin !== undefined)
                root.sideMargin = root.clampNumber(data.layout.sideMargin, 0, 64)
        }

        if (data.frame) {
            if (data.frame.enabled !== undefined)
                root.frameEnabled = !!data.frame.enabled
            if (data.frame.thickness !== undefined)
                root.frameThickness = root.clampNumber(data.frame.thickness, 0, 64)
            if (data.frame.innerRadius !== undefined)
                root.frameInnerRadius = root.clampNumber(data.frame.innerRadius, 0, 64)
            if (data.frame.outlineWidth !== undefined)
                root.frameOutlineWidth = root.clampNumber(data.frame.outlineWidth, 0, 6)
            if (data.frame.outlineOpacity !== undefined)
                root.frameOutlineOpacity = root.clampNumber(data.frame.outlineOpacity, 0, 1)
            if (data.frame.launcherHandle !== undefined)
                root.launcherHandleEnabled = !!data.frame.launcherHandle
        }

        if (data.blobs) {
            if (data.blobs.enabled !== undefined)
                root.blobEffectsEnabled = !!data.blobs.enabled
            if (data.blobs.smoothing !== undefined)
                root.blobSmoothing = root.clampNumber(data.blobs.smoothing, 1, 100)
            if (data.blobs.stiffness !== undefined)
                root.blobStiffness = root.clampNumber(data.blobs.stiffness, 1, 1000)
            if (data.blobs.damping !== undefined)
                root.blobDamping = root.clampNumber(data.blobs.damping, 0, 100)
            if (data.blobs.drawerDeformScale !== undefined)
                root.drawerDeformScale = root.clampNumber(data.blobs.drawerDeformScale, 0, 0.001)
            if (data.blobs.searchDeformScale !== undefined)
                root.searchDeformScale = root.clampNumber(data.blobs.searchDeformScale, 0, 0.001)
            if (data.blobs.attachmentDepth !== undefined)
                root.drawerAttachmentDepth = root.clampNumber(data.blobs.attachmentDepth, 4, root.barHeight)
        }

        if (data.drawers) {
            if (data.drawers.sideMargin !== undefined)
                root.drawerSideMargin = root.clampNumber(data.drawers.sideMargin, 0, 96)
            if (data.drawers.contentDelayMs !== undefined)
                root.drawerContentDelayMs = root.clampNumber(data.drawers.contentDelayMs, 0, 2000)
        }

        if (data.attention && typeof data.attention === "object")
            root.attentionPolicy = Policy.copy(Object.assign({}, root.attentionPolicy, data.attention))
        if (data.workspaces && typeof data.workspaces === "object") {
            const labels = Object.assign({}, root.workspaceLabels)
            const icons = Object.assign({}, root.workspaceIcons)
            for (const key in data.workspaces.labels || {}) {
                const value = data.workspaces.labels[key]
                if (typeof value === "string" && value.length <= 32) labels[key.toLowerCase()] = value
            }
            for (const key in data.workspaces.icons || {}) {
                const value = data.workspaces.icons[key]
                if (typeof value === "string" && value.length <= 8) icons[key.toLowerCase()] = value
            }
            root.workspaceLabels = labels
            root.workspaceIcons = icons
        }

        if (data.interface) {
            let sceneApplied = false
            if (data.interface.scene !== undefined) {
                const scene = String(data.interface.scene).toLowerCase()
                if (["normal", "focus", "gaming", "media"].indexOf(scene) >= 0) {
                    root.sceneMode = scene
                    root.focusModeEnabled = scene === "focus"
                    sceneApplied = true
                }
            }
            // Backward compatibility for v3.2 and earlier settings. A legacy
            // Focus toggle only drives scene state when no explicit scene exists.
            if (!sceneApplied && data.interface.focusMode !== undefined) {
                root.focusModeEnabled = !!data.interface.focusMode
                root.sceneMode = root.focusModeEnabled ? "focus" : "normal"
            }
            if (data.interface.focusRestoreDnd !== undefined)
                root.focusRestoreDnd = !!data.interface.focusRestoreDnd
        }

        if (data.stage && typeof data.stage === "object") {
            if (typeof data.stage.enabled === "boolean") root.stageEnabled = data.stage.enabled
            if (["home", "diorama"].indexOf(data.stage.startView) >= 0) root.stageStartView = data.stage.startView
        }

        if (data.dock && typeof data.dock === "object" && Array.isArray(data.dock.pinned)) {
            const pinned = []
            for (const value of data.dock.pinned) {
                const id = String(value || "").trim().slice(0, 240)
                if (id.length > 0 && id.indexOf("/") < 0 && id.indexOf("\\") < 0
                    && !/[\u0000-\u001f]/.test(id)
                    && pinned.indexOf(id) < 0 && pinned.length < 48)
                    pinned.push(id)
            }
            root.dockPinnedApps = pinned
        }

        if (data.search) {
            if (data.search.width !== undefined)
                root.searchWidth = root.clampNumber(data.search.width, 280, 2400)
            if (data.search.maxResults !== undefined)
                root.searchMaxResults = root.clampNumber(data.search.maxResults, 1, 20)
            if (data.search.debounceMs !== undefined)
                root.searchDebounceMs = root.clampNumber(data.search.debounceMs, 0, 2000)
            if (data.search.placeholder !== undefined)
                root.searchPlaceholder = String(data.search.placeholder)
            if (data.search.handleClosedWidth !== undefined)
                root.searchHandleClosedWidth = root.clampNumber(data.search.handleClosedWidth, 48, 400)
            if (data.search.handleOpenWidth !== undefined)
                root.searchHandleOpenWidth = root.clampNumber(data.search.handleOpenWidth, root.searchHandleClosedWidth, 500)
            if (Array.isArray(data.search.providers)) {
                const providers = data.search.providers
                    .map(value => String(value).trim())
                    .filter(value => /^[A-Za-z0-9_-]+$/.test(value))
                if (providers.length > 0)
                    root.searchProviders = providers
            }
        }
    }

    property string localSettingsWriteError: ""
    property bool localSettingsWriting: false
    property bool monitorSettingsWriting: false
    property string monitorSettingsWriteError: ""
    readonly property string settingsWriteError: root.globalSettingsOwner
        ? root.globalSettingsOwner.settingsWriteError : root.localSettingsWriteError
    readonly property bool settingsWriting: root.globalSettingsOwner
        ? root.globalSettingsOwner.settingsWriting : root.localSettingsWriting
    property string writingSection: ""
    property var writingValues: ({})
    signal settingsWriteFinished(string section, bool success)

    function writeGlobalSettings(section, values) {
        if (root.globalSettingsOwner)
            return root.globalSettingsOwner.writeGlobalSettings(section, values)
        if (root.settingsWriting) {
            root.localSettingsWriteError = "A settings write is already in progress"
            return false
        }
        if (!globalSettingsFile.loaded) {
            root.localSettingsWriteError = "Settings file is not loaded"
            return false
        }

        let data = {}
        const raw = globalSettingsFile.text()
        if (raw && raw.trim().length > 0) {
            try {
                data = JSON.parse(raw)
            } catch (e) {
                root.localSettingsWriteError = "Settings JSON is invalid"
                return false
            }
        }

        if (!data[section] || typeof data[section] !== "object" || Array.isArray(data[section]))
            data[section] = {}
        for (const key in values)
            data[section][key] = values[key]
        root.localSettingsWriteError = ""
        root.writingSection = section
        root.writingValues = Object.assign({}, values)
        root.localSettingsWriting = true
        globalSettingsFile.setText(JSON.stringify(data, null, 2) + "\n")
        return true
    }

    // Update only an already-present per-monitor override. This preserves
    // unrelated monitor customizations and avoids creating empty override files.
    function writeMonitorSettings(section, values) {
        if (!root.useMonitorOverride || root.screenName.length === 0)
            return true
        if (root.monitorSettingsWriting || !monitorSettingsFile.loaded)
            return false

        const raw = monitorSettingsFile.text()
        if (!raw || !raw.trim())
            return true

        let data
        try {
            data = JSON.parse(raw)
        } catch (e) {
            root.monitorSettingsWriteError = "Monitor settings JSON is invalid"
            return false
        }

        if (!data[section] || typeof data[section] !== "object" || Array.isArray(data[section]))
            return true

        let changed = false
        for (const key in values) {
            if (data[section][key] !== undefined && data[section][key] !== values[key]) {
                data[section][key] = values[key]
                changed = true
            }
        }
        if (!changed)
            return true

        root.monitorSettingsWriteError = ""
        root.monitorSettingsWriting = true
        monitorSettingsFile.setText(JSON.stringify(data, null, 2) + "\n")
        return true
    }

    function writeGlobalSetting(section, key, value) {
        const values = {}
        values[key] = value
        return root.writeGlobalSettings(section, values)
    }

    function parseView(view, label) {
        if (!view || !view.loaded)
            return null
        const raw = view.text()
        if (!raw || !raw.trim())
            return null
        try {
            return JSON.parse(raw)
        } catch (e) {
            console.warn("collective: invalid " + label + ":", e)
            return null
        }
    }

    function reloadSettings() {
        root.resetDefaults()

        const globalData = root.globalSettingsOwner
            ? root.globalSettingsOwner.globalSettingsData
            : root.parseView(globalSettingsFile, root.settingsRoot + "/bar.json")
        if (!root.globalSettingsOwner)
            root.globalSettingsData = globalData
        root.applyObject(globalData)

        if (root.useMonitorOverride && root.screenName.length > 0) {
            const monitorData = root.parseView(monitorSettingsFile,
                root.settingsRoot + "/monitors/" + root.screenName + "/bar.json")
            root.applyObject(monitorData)
        }
    }

    FileView {
        id: globalSettingsFile
        objectName: root.globalSettingsOwner ? "sharedGlobalSettingsFile" : "globalSettingsFile"
        atomicWrites: true
        path: root.globalSettingsOwner ? "/dev/null" : root.settingsRoot + "/bar.json"
        printErrors: false
        watchChanges: !root.globalSettingsOwner
        blockLoading: true

        onLoaded: root.reloadSettings()
        onFileChanged: {
            this.reload()
            Qt.callLater(() => root.reloadSettings())
        }
        onSaved: {
            const section = root.writingSection
            if (section === "attention") {
                root.attentionPolicy = Policy.copy(root.writingValues)
                root.attentionPreview = null
            } else if (section === "interface") {
                if (root.writingValues.scene !== undefined) {
                    const scene = String(root.writingValues.scene).toLowerCase()
                    if (["normal", "focus", "gaming", "media"].indexOf(scene) >= 0) {
                        root.sceneMode = scene
                        root.focusModeEnabled = scene === "focus"
                    }
                }
                if (root.writingValues.focusMode !== undefined)
                    root.focusModeEnabled = !!root.writingValues.focusMode
                if (root.writingValues.focusRestoreDnd !== undefined)
                    root.focusRestoreDnd = !!root.writingValues.focusRestoreDnd
            } else if (section === "hub") {
                const animationPath = String(root.writingValues.animationPath || "").trim()
                root.hubAnimationPath = animationPath.startsWith("file:///") ? animationPath : ""
            } else if (section === "stage") {
                if (typeof root.writingValues.enabled === "boolean") root.stageEnabled = root.writingValues.enabled
                if (["home", "diorama"].indexOf(root.writingValues.startView) >= 0) root.stageStartView = root.writingValues.startView
            } else if (section === "music") {
                if (root.writingValues.viewingScene !== undefined) {
                    const scene = String(root.writingValues.viewingScene).toLowerCase()
                    if (["cinema", "live", "study"].indexOf(scene) >= 0) root.musicViewingScene = scene
                }
                if (Array.isArray(root.writingValues.savedMoments))
                    root.musicSavedMoments = root.sanitizeMusicMoments(root.writingValues.savedMoments)
            } else if (section === "animations" && root.writingValues.enabled !== undefined) {
                root.animationsEnabled = !!root.writingValues.enabled
            } else if (section === "blobs" && root.writingValues.enabled !== undefined) {
                root.blobEffectsEnabled = !!root.writingValues.enabled
            } else if (section === "frame" && root.writingValues.launcherHandle !== undefined) {
                root.launcherHandleEnabled = !!root.writingValues.launcherHandle
            } else if (section === "dock" && Array.isArray(root.writingValues.pinned)) {
                root.dockPinnedApps = root.writingValues.pinned.slice(0, 48)
            }
            root.localSettingsWriting = false
            root.writingSection = ""
            root.localSettingsWriteError = ""
            root.globalSettingsData = root.parseView(globalSettingsFile, root.settingsRoot + "/bar.json")
            root.settingsWriteFinished(section, true)
        }
        onSaveFailed: error => {
            const section = root.writingSection
            root.localSettingsWriting = false
            root.writingSection = ""
            root.localSettingsWriteError = "Could not save Collective settings"
            root.settingsWriteFinished(section, false)
            console.warn("collective: settings write failed:", error)
        }
    }

    Connections {
        target: root.globalSettingsOwner
        ignoreUnknownSignals: true
        function onGlobalSettingsDataChanged() { root.reloadSettings() }
        function onSettingsWriteFinished(section, success) {
            root.settingsWriteFinished(section, success)
        }
    }

    FileView {
        id: monitorSettingsFile
        objectName: "monitorSettingsFile"
        path: root.monitorSettingsPath.length > 0 ? root.monitorSettingsPath : "/dev/null"
        atomicWrites: true
        printErrors: false
        watchChanges: true
        blockLoading: false

        onLoaded: root.reloadSettings()
        onFileChanged: {
            this.reload()
            Qt.callLater(() => root.reloadSettings())
        }
        onSaved: {
            root.monitorSettingsWriting = false
            root.monitorSettingsWriteError = ""
        }
        onSaveFailed: error => {
            root.monitorSettingsWriting = false
            root.monitorSettingsWriteError = "Could not save monitor settings"
            console.warn("collective: monitor settings write failed:", error)
        }
    }

    onMonitorSettingsPathChanged: Qt.callLater(() => root.reloadSettings())

    Component.onCompleted: Qt.callLater(() => root.reloadSettings())
}
