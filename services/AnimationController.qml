import QtQuick
import Quickshell
import Quickshell.Io

// Collective v4.0.0 compositor-animation transaction controller.
// Filesystem truth remains authoritative; this service only brokers bounded
// helper calls while the Lab is visible. No idle polling is introduced.
Item {
    id: root
    visible: false
    width: 0
    height: 0

    readonly property string helper: Quickshell.env("HOME") + "/.config/quickshell/collective/scripts/niri-animations.py"
    property bool busy: false
    property string operation: ""
    property bool resetCandidateAfterResult: false
    property string currentProfile: "baseline"
    property string candidateProfile: "baseline"
    property string previewProfile: ""
    property bool previewActive: false
    property int previewRemaining: 0
    property bool configValid: false
    property bool rollbackReady: false
    property bool drift: false
    property string niriVersion: ""
    property string sourceRevision: ""
    property string message: ""
    property string error: ""
    property var profiles: []

    signal operationFinished(string operation, bool success, string message)

    function execute(args, op, resetCandidate) {
        if (root.busy)
            return false
        root.busy = true
        root.operation = op
        root.resetCandidateAfterResult = !!resetCandidate
        root.error = ""
        runner.exec(["python", root.helper].concat(args))
        return true
    }

    function refresh(resetCandidate) {
        return root.execute(["status"], "status", !!resetCandidate)
    }
    function preview(name) {
        if (!name || root.drift)
            return false
        return root.execute(["preview", name, "--seconds", "20"], "preview", false)
    }
    function apply(name) {
        if (!name || root.drift)
            return false
        return root.execute(["apply", name], "apply", true)
    }
    function revertPreview() {
        if (!root.previewActive)
            return false
        return root.execute(["revert-preview"], "revert-preview", true)
    }
    function testWindow() {
        return root.execute(["test-window"], "test-window", false)
    }
    function qualify(name, status) {
        if (!name || name === "baseline")
            return false
        return root.execute(["qualify", name, status], "qualify", false)
    }
    function recheckLibrary() {
        return root.execute(["recheck-library"], "recheck-library", false)
    }

    function absorb(result) {
        if (!result)
            return
        if (result.current !== undefined)
            root.currentProfile = String(result.current)
        if (result.preview !== undefined)
            root.previewProfile = String(result.preview || "")
        root.previewActive = !!result.previewActive
        if (result.previewRemaining !== undefined)
            root.previewRemaining = Math.max(0, Number(result.previewRemaining))
        if (result.configValid !== undefined)
            root.configValid = !!result.configValid
        if (result.rollbackReady !== undefined)
            root.rollbackReady = !!result.rollbackReady
        if (result.drift !== undefined)
            root.drift = !!result.drift
        if (result.niriVersion !== undefined)
            root.niriVersion = String(result.niriVersion)
        if (result.sourceRevision !== undefined)
            root.sourceRevision = String(result.sourceRevision)
        if (result.profiles !== undefined)
            root.profiles = result.profiles
        if (root.resetCandidateAfterResult || !root.candidateProfile)
            root.candidateProfile = root.currentProfile
        root.message = result.message ? String(result.message) : ""
    }

    Process {
        id: runner
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }
        onExited: (exitCode, exitStatus) => {
            let result = null
            try {
                result = JSON.parse(output.text)
            } catch (e) {
                result = null
            }
            const op = root.operation
            const ok = exitCode === 0 && !!result && result.ok === true
            if (result)
                root.absorb(result)
            if (!ok) {
                root.error = result && result.error
                    ? String(result.error)
                    : (errors.text && errors.text.trim().length > 0
                        ? errors.text.trim() : "Animation helper failed")
            }
            root.busy = false
            root.operation = ""
            root.operationFinished(op, ok, ok ? root.message : root.error)
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.previewActive
        onTriggered: {
            root.previewRemaining = Math.max(0, root.previewRemaining - 1)
            if (root.previewRemaining <= 0) {
                stop()
                // The detached helper watchdog owns restoration. Refresh once
                // after expiry so UI state catches up without polling Niri.
                refreshDelay.restart()
            }
        }
    }
    Timer {
        id: refreshDelay
        interval: 450
        repeat: false
        onTriggered: root.refresh(true)
    }
}
