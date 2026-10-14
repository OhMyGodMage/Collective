import QtQuick
import Quickshell
import Quickshell.Io

// Single scene/DND transaction owner. Scene persistence is confirmed before
// Focus mutates SwayNC, so a failed settings save never leaves presentation
// state and notification state disagreeing.
Item {
    id: root

    property var theme: null
    readonly property var settings: theme ? theme.settings : null

    property bool dndEnabled: false
    property bool dndKnown: false
    property bool scenePending: false
    property string pendingMode: ""
    property string pendingPrevious: ""
    property bool pendingRestoreDnd: false
    property string errorText: ""
    property bool focusDndTarget: false

    readonly property string sceneMode: settings ? settings.sceneMode : "normal"

    function validScene(mode) {
        return ["normal", "focus", "gaming", "media"].indexOf(String(mode)) >= 0
    }

    function sceneLabel(mode) {
        return mode === "focus" ? "Focus"
            : mode === "gaming" ? "Gaming"
            : mode === "media" ? "Media" : "Normal"
    }

    function sceneIcon(mode) {
        if (!theme)
            return ""
        return mode === "focus" ? theme.drawer.icons.focus
            : mode === "gaming" ? theme.drawer.icons.gaming
            : mode === "media" ? theme.drawer.icons.media : theme.drawer.icons.normal
    }

    function sceneExplanation(mode) {
        const policy = settings && settings.effectiveAttentionPolicy
            ? settings.effectiveAttentionPolicy : ({})
        const globalQuiet = !!policy.suppressLowPriority
        const reduced = !!policy.reduceMotion
        if (mode === "focus")
            return "Focus is quieting background attention and secondary chrome"
                + (reduced ? " with reduced motion." : ".")
        if (mode === "gaming")
            return "Gaming is suppressing low-priority feedback and extra shell motion; controls and urgent events remain available."
        if (mode === "media")
            return "Media is emphasizing playback while other shell elements recede"
                + (globalQuiet ? "; global quiet attention is also active." : ".")
        return globalQuiet
            ? "Normal presentation is active; global quiet background attention is also enabled."
            : "Normal presentation is active with standard Collective feedback."
    }

    function refreshDnd() {
        if (!dndProbe.running)
            dndProbe.exec(["swaync-client", "--get-dnd", "-sw"])
    }

    function toggleDnd() {
        if (!dndToggle.running)
            dndToggle.exec(["swaync-client", "-d", "-sw"])
    }

    function applyDndState(enabled) {
        if (focusDnd.running)
            focusDnd.running = false
        root.focusDndTarget = !!enabled
        focusDnd.exec(["swaync-client", enabled ? "-dn" : "-df", "-sw"])
    }

    function setScene(mode) {
        mode = String(mode || "").toLowerCase()
        if (!settings || !validScene(mode) || scenePending)
            return false

        const previous = settings.sceneMode
        if (previous === mode)
            return true

        const restoreDnd = mode === "focus"
            ? (dndKnown && dndEnabled)
            : previous === "focus" ? !!settings.focusRestoreDnd : false

        pendingMode = mode
        pendingPrevious = previous
        pendingRestoreDnd = restoreDnd
        scenePending = true
        errorText = ""

        const ok = settings.writeGlobalSettings("interface", {
            scene: mode,
            focusMode: mode === "focus",
            focusRestoreDnd: mode === "focus" ? restoreDnd : false
        })
        if (!ok) {
            scenePending = false
            errorText = settings.settingsWriteError || "Scene could not be saved"
            if (theme)
                theme.showOsd("error", theme.drawer.icons.warning, "Scene save failed", -1, -1)
            return false
        }
        return true
    }

    Connections {
        target: root.settings
        ignoreUnknownSignals: true

        function onSettingsWriteFinished(section, success) {
            if (section !== "interface" || !root.scenePending)
                return

            const mode = root.pendingMode
            const previous = root.pendingPrevious
            const restoreDnd = root.pendingRestoreDnd
            root.scenePending = false
            root.pendingMode = ""
            root.pendingPrevious = ""

            if (!success) {
                root.errorText = root.settings.settingsWriteError || "Scene could not be saved"
                if (root.theme)
                    root.theme.showOsd("error", root.theme.drawer.icons.warning, "Scene save failed", -1, -1)
                return
            }

            if (mode === "focus")
                root.applyDndState(true)
            else if (previous === "focus")
                root.applyDndState(restoreDnd)

            if (root.theme) {
                root.theme.showOsd("scene", root.sceneIcon(mode),
                    root.sceneLabel(mode) + " scene", -1, -1)
            }
        }

        function onSceneModeChanged() {
            if (!root.scenePending && root.settings && root.settings.sceneMode === "focus")
                Qt.callLater(() => root.applyDndState(true))
        }
    }

    Process {
        id: dndProbe
        stdout: StdioCollector { id: dndOutput }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                root.dndKnown = false
                return
            }
            const value = dndOutput.text.trim().toLowerCase()
            root.dndEnabled = value === "true" || value === "1"
                || value === "yes" || value === "on"
            root.dndKnown = true
        }
    }

    Process {
        id: dndToggle
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && exitStatus === 0)
                Qt.callLater(() => root.refreshDnd())
            else
                root.dndKnown = false
        }
    }

    Process {
        id: focusDnd
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && exitStatus === 0) {
                root.dndEnabled = root.focusDndTarget
                root.dndKnown = true
                Qt.callLater(() => root.refreshDnd())
            } else {
                root.dndKnown = false
            }
        }
    }

    Component.onCompleted: {
        Qt.callLater(() => root.refreshDnd())
        if (settings && settings.sceneMode === "focus")
            Qt.callLater(() => root.applyDndState(true))
    }
}
