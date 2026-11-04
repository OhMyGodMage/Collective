import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Collective Stage controller.
//
// Rich Stage UI remains lazy-loaded by the per-output StageSurface. Timeline is intentionally
// a small, bounded session model fed only from signals already present in the
// shell (compositor event stream, MPRIS, Stage and scene changes).
QtObject {
    id: root

    property var compositor: null
    property var settings: null
    property var notificationSource: null

    readonly property string collectiveVersion: "4.10.8"
    readonly property int notificationCount: root.notificationSource ? Number(root.notificationSource.count || 0) : 0
    readonly property bool notificationDnd: !!(root.notificationSource && root.notificationSource.dnd)
    readonly property bool notificationInhibited: !!(root.notificationSource && root.notificationSource.inhibited)
    readonly property string notificationState: root.notificationSource
        ? String(root.notificationSource.state || "unknown") : "unavailable"
    readonly property string notificationSummary: root.notificationSource
        ? String(root.notificationSource.summary || "SwayNC") : "SwayNC bridge unavailable"

    property bool visible: false
    property string outputName: ""
    property string experience: "home"
    // Remember explicit page choices separately from temporary media takeover.
    property string lastVisitedExperience: ""
    property string lastNonMusicExperience: ""
    property int explicitExperienceRevision: 0
    property int mediaTakeoverStartRevision: -1
    property string mediaTakeoverReturnExperience: ""
    property bool mediaTakeoverReturnPending: false
    property string originKind: "shell"
    property var originContext: ({})
    property string mediaQuery: ""
    property int mediaQuerySerial: 0
    // True while Collective owns an embedded libmpv session. This is intentionally
    // independent from Stage visibility so playback may survive a modal close.
    property bool mediaSessionActive: false
    // Distinguish Stage-native playback from an external player taken over by Stage.
    property string mediaSessionKind: "none"
    property int serial: 0

    property var timelineEvents: []
    readonly property var flightEvents: root.timelineEvents
    property int timelineLimit: 200
    property var timelineLastByKey: ({})
    property int eventSequence: 0
    property int copySerial: 0
    property string copyStatus: ""
    property int coalesceWindowMs: 2600

    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const playing = root.players.find(player => player && player.isPlaying)
        return playing || root.players[0] || null
    }

    readonly property var validExperiences: ["home", "diorama", "game", "music", "timeline", "recorder", "observatory"]

    signal opening(string output)
    signal closing()
    signal experienceChangedByUser(string experience)
    signal mediaToggleRequested()

    function outputExists(name) {
        const wanted = String(name || "")
        if (!wanted)
            return false
        const screens = Quickshell.screens
        if (!screens)
            return false
        for (let i = 0; i < screens.length; ++i) {
            const screen = screens[i]
            if (screen && String(screen.name || "") === wanted)
                return true
        }
        return false
    }

    function focusedOutput() {
        if (root.compositor && Array.isArray(root.compositor.workspaces)) {
            const focused = root.compositor.workspaces.find(ws => ws && ws.is_focused)
            if (focused && focused.output)
                return String(focused.output)
            const active = root.compositor.workspaces.find(ws => ws && ws.is_active)
            if (active && active.output)
                return String(active.output)
        }
        const screens = Quickshell.screens
        return screens && screens.length > 0 && screens[0] ? String(screens[0].name || "") : ""
    }

    function startExperience() {
        const configured = root.settings ? String(root.settings.stageStartView || "home") : "home"
        return configured === "diorama" ? "diorama" : "home"
    }

    function normalizeExperience(value) {
        const requested = String(value || "home").toLowerCase()
        return root.validExperiences.indexOf(requested) >= 0 ? requested : "home"
    }

    function setOrigin(kind, context) {
        root.originKind = String(kind || "shell")
        root.originContext = context && typeof context === "object" ? context : ({})
    }

    function cleanLine(value) {
        return String(value === undefined || value === null ? "" : value).replace(/\s+/g, " ").trim()
    }

    function contextNoun() {
        return root.compositor ? String(root.compositor.contextNoun || "Workspace") : "Workspace"
    }

    function currentWorkspaceState() {
        if (!root.compositor)
            return null
        const output = root.outputName || root.focusedOutput()
        return root.compositor.focusedWorkspace(output)
    }

    function currentWindowState() {
        if (!root.compositor || !Array.isArray(root.compositor.windows))
            return null
        const wanted = Number(root.compositor.focusedWindowId)
        const byId = root.compositor.windows.find(win => win && Number(win.id) === wanted)
        return byId || root.compositor.windows.find(win => win && win.is_focused) || null
    }

    function eventsForCategory(category) {
        const wanted = String(category || "all").toLowerCase()
        if (wanted === "all")
            return root.timelineEvents
        return root.timelineEvents.filter(event => event && String(event.category || "").toLowerCase() === wanted)
    }

    function eventsForCategories(categories, limit) {
        const wanted = Array.isArray(categories)
            ? categories.map(value => String(value || "").toLowerCase()) : []
        const maximum = Math.max(0, Number(limit || 0))
        const selected = wanted.length === 0
            ? root.timelineEvents
            : root.timelineEvents.filter(event => event
                && wanted.indexOf(String(event.category || "").toLowerCase()) >= 0)
        return maximum > 0 ? selected.slice(0, maximum) : selected
    }

    function evidenceCategories(scope) {
        const key = String(scope || "context").toLowerCase()
        if (key === "scene") return ["scene"]
        if (key === "motion") return ["scene", "game", "stage"]
        if (key === "attention") return ["notification", "scene"]
        if (key === "stage") return ["stage", "search", "drawer"]
        if (key === "frame") return ["scene", "shell"]
        if (key === "recorder") return []
        return ["focus", "workspace", "window", "media", "scene"]
    }

    function timestampText(value) {
        const date = new Date(Number(value || 0))
        if (!Number.isFinite(date.getTime()))
            return "unknown-time"
        return date.toISOString().replace("T", " ").replace("Z", "")
    }

    function observationCount(events) {
        const list = Array.isArray(events) ? events : []
        let total = 0
        for (const event of list)
            total += Math.max(1, Number(event && event.count || 1))
        return total
    }

    function formatEvent(event) {
        if (!event)
            return ""
        const category = root.cleanLine(event.category || "event").toUpperCase()
        const count = Math.max(1, Number(event.count || 1))
        const title = root.cleanLine(event.title || "Event") + (count > 1 ? " ×" + count : "")
        const detail = root.cleanLine(event.detail || "")
        return "[" + root.timestampText(event.timestamp) + "] " + category + "  " + title
            + (detail.length > 0 ? "  ·  " + detail : "")
    }

    function exportEvents(events, title) {
        const list = Array.isArray(events) ? events : []
        const lines = [
            root.cleanLine(title || "Collective session events"),
            "Version: " + root.collectiveVersion,
            "Events: " + list.length,
            ""
        ]
        if (list.length === 0)
            lines.push("No events.")
        else
            list.forEach(event => lines.push(root.formatEvent(event)))
        return lines.join("\n")
    }

    function copyEvents(events, title, kind) {
        const text = root.exportEvents(events, title)
        Quickshell.clipboardText = text
        root.copyStatus = "Copied " + root.cleanLine(kind || "events")
        root.copySerial += 1
        root.recordEvent("shell", "Copied session evidence", root.cleanLine(kind || "events"),
                         "copy-" + root.cleanLine(kind || "events"), 120)
        return true
    }

    function diagnosticText() {
        const workspace = root.currentWorkspaceState()
        const win = root.currentWindowState()
        const player = root.activePlayer
        const workspaceLabel = workspace && root.compositor
            ? root.compositor.workspaceLabel(workspace, root.settings) : "unknown"
        const lines = [
            "Collective Diagnostic Report",
            "Version: " + root.collectiveVersion,
            "Generated: " + root.timestampText(Date.now()),
            "Output: " + root.cleanLine(root.outputName || root.focusedOutput() || "unknown"),
            "Scene: " + root.cleanLine(root.settings ? root.settings.sceneMode : "normal"),
            root.contextNoun() + ": " + root.cleanLine(workspaceLabel),
            "Focused app: " + root.cleanLine(win ? win.app_id : ""),
            "Focused window: " + root.cleanLine(win ? win.title : ""),
            "Media: " + root.cleanLine(player ? player.trackTitle : ""),
            "Media artist: " + root.cleanLine(player ? player.trackArtist : ""),
            "Notifications: " + root.notificationCount + " queued · " + root.cleanLine(root.notificationState),
            "Notification DND: " + String(root.notificationDnd),
            "Notification inhibited: " + String(root.notificationInhibited),
            "Session events: " + root.timelineEvents.length,
            "",
            "Recent events:"
        ]
        const recent = root.timelineEvents.slice(0, 40)
        if (recent.length === 0)
            lines.push("No events.")
        else
            recent.forEach(event => lines.push(root.formatEvent(event)))
        return lines.join("\n")
    }

    function copyDiagnosticReport() {
        Quickshell.clipboardText = root.diagnosticText()
        root.copyStatus = "Copied diagnostic report"
        root.copySerial += 1
        root.recordEvent("shell", "Copied diagnostic report", "Recent session evidence", "copy-diagnostic", 120)
        return true
    }

    function policyFlag(name) {
        const policy = root.settings && root.settings.effectiveAttentionPolicy
            ? root.settings.effectiveAttentionPolicy : ({})
        return policy[name] === true
    }

    function motionReason() {
        if (!root.settings)
            return "settings unavailable"
        if (String(root.settings.sceneMode || "normal") === "gaming")
            return "Gaming scene suppresses decorative motion"
        if (root.settings.animationsEnabled === false)
            return "Animations disabled"
        if (root.policyFlag("reduceMotion"))
            return "Attention policy requests reduced motion"
        return "Standard motion policy"
    }

    function evidencePackText() {
        const workspace = root.currentWorkspaceState()
        const win = root.currentWindowState()
        const player = root.activePlayer
        const workspaceLabel = workspace && root.compositor
            ? root.compositor.workspaceLabel(workspace, root.settings) : "unknown"
        const policy = root.settings && root.settings.effectiveAttentionPolicy
            ? root.settings.effectiveAttentionPolicy : ({})
        const lines = [
            "Collective Evidence Pack",
            "Version: " + root.collectiveVersion,
            "Generated: " + root.timestampText(Date.now()),
            "",
            "Context:",
            "Output: " + root.cleanLine(root.outputName || root.focusedOutput() || "unknown"),
            "Scene: " + root.cleanLine(root.settings ? root.settings.sceneMode : "normal"),
            root.contextNoun() + ": " + root.cleanLine(workspaceLabel),
            "Focused app: " + root.cleanLine(win ? win.app_id : ""),
            "Focused window: " + root.cleanLine(win ? win.title : ""),
            "Stage: " + (root.visible ? "open · " + root.experience : "closed"),
            "Media: " + root.cleanLine(player ? player.trackTitle : ""),
            "Media artist: " + root.cleanLine(player ? player.trackArtist : ""),
            "",
            "Rules:",
            "Motion: " + root.motionReason(),
            "Stage enabled: " + String(!root.settings || root.settings.stageEnabled !== false),
            "Frame enabled: " + String(!root.settings || root.settings.frameEnabled !== false),
            "Blob effects: " + String(!root.settings || root.settings.blobEffectsEnabled !== false),
            "Suppress low priority: " + String(policy.suppressLowPriority === true),
            "Reduce motion: " + String(policy.reduceMotion === true),
            "Gaming VRR intent: " + String(policy.gamingVrrIntent === true),
            "Restore DND after focus: " + String(root.settings ? root.settings.focusRestoreDnd === true : false),
            "Notification queue: " + root.notificationCount,
            "Notification state: " + root.cleanLine(root.notificationState),
            "Notification DND: " + String(root.notificationDnd),
            "Notification inhibited: " + String(root.notificationInhibited),
            "",
            "Recorder:",
            "Groups: " + root.timelineEvents.length,
            "Observations: " + root.observationCount(root.timelineEvents),
            "Coalescing window: " + root.coalesceWindowMs + " ms",
            "",
            "Recent coalesced events:"
        ]
        const recent = root.timelineEvents.slice(0, 30)
        if (recent.length === 0)
            lines.push("No events.")
        else
            recent.forEach(event => lines.push(root.formatEvent(event)))
        return lines.join("\n")
    }

    function copyEvidencePack() {
        Quickshell.clipboardText = root.evidencePackText()
        root.copyStatus = "Copied Evidence Pack"
        root.copySerial += 1
        root.recordEvent("shell", "Copied Evidence Pack", "Context · rules · recent events", "copy-evidence", 120)
        return true
    }

    function focusedEvidenceText(scope) {
        const key = String(scope || "context").toLowerCase()
        const workspace = root.currentWorkspaceState()
        const win = root.currentWindowState()
        const player = root.activePlayer
        const workspaceLabel = workspace && root.compositor
            ? root.compositor.workspaceLabel(workspace, root.settings) : "unknown"
        const policy = root.settings && root.settings.effectiveAttentionPolicy
            ? root.settings.effectiveAttentionPolicy : ({})
        const output = root.cleanLine(root.outputName || root.focusedOutput() || "unknown")
        const lines = [
            "Collective Focused Evidence",
            "Version: " + root.collectiveVersion,
            "Generated: " + root.timestampText(Date.now()),
            "Scope: " + key,
            "",
            "Context:",
            "Output: " + output,
            "Scene: " + root.cleanLine(root.settings ? root.settings.sceneMode : "normal"),
            root.contextNoun() + ": " + root.cleanLine(workspaceLabel),
            "Focused app: " + root.cleanLine(win ? win.app_id : ""),
            "Focused window: " + root.cleanLine(win ? win.title : ""),
            "Media: " + root.cleanLine(player ? player.trackTitle : ""),
            ""
        ]

        if (key === "scene") {
            lines.push("Scene chain:")
            lines.push("Configured scene: " + root.cleanLine(root.settings ? root.settings.sceneMode : "normal"))
            lines.push("Suppress low priority: " + String(policy.suppressLowPriority === true))
            lines.push("Reduce motion: " + String(policy.reduceMotion === true))
            lines.push("Gaming VRR intent: " + String(policy.gamingVrrIntent === true))
        } else if (key === "motion") {
            lines.push("Motion chain:")
            lines.push("Motion reason: " + root.motionReason())
            lines.push("Animations enabled: " + String(!root.settings || root.settings.animationsEnabled !== false))
            lines.push("Reduce motion: " + String(policy.reduceMotion === true))
        } else if (key === "attention") {
            lines.push("Attention chain:")
            lines.push("Suppress low priority: " + String(policy.suppressLowPriority === true))
            lines.push("Notification queue: " + root.notificationCount)
            lines.push("SwayNC state: " + root.cleanLine(root.notificationState))
            lines.push("DND: " + String(root.notificationDnd))
            lines.push("Inhibited: " + String(root.notificationInhibited))
        } else if (key === "stage") {
            lines.push("Stage chain:")
            lines.push("Stage enabled: " + String(!root.settings || root.settings.stageEnabled !== false))
            lines.push("Stage state: " + (root.visible ? "open · " + root.experience : "closed"))
            lines.push("Target output: " + output)
            lines.push("Origin: " + root.cleanLine(root.originKind || "shell"))
        } else if (key === "frame") {
            lines.push("Frame chain:")
            lines.push("Frame enabled: " + String(!root.settings || root.settings.frameEnabled !== false))
            lines.push("Frame thickness: " + String(root.settings ? root.settings.frameThickness : 0) + " px")
            lines.push("Blob effects: " + String(!root.settings || root.settings.blobEffectsEnabled !== false))
        } else if (key === "recorder") {
            lines.push("Recorder chain:")
            lines.push("Groups: " + root.timelineEvents.length)
            lines.push("Observations: " + root.observationCount(root.timelineEvents))
            lines.push("Group cap: " + root.timelineLimit)
            lines.push("Coalescing window: " + root.coalesceWindowMs + " ms")
            lines.push("Persistence: session only")
        } else {
            lines.push("Context chain:")
            lines.push("Stage: " + (root.visible ? "open · " + root.experience : "closed"))
            lines.push("Notifications: " + root.notificationCount + " queued")
            lines.push("Motion: " + root.motionReason())
        }

        lines.push("")
        lines.push("Recent relevant events:")
        const recent = root.eventsForCategories(root.evidenceCategories(key), 20)
        if (recent.length === 0)
            lines.push("No relevant session events.")
        else
            recent.forEach(event => lines.push(root.formatEvent(event)))
        return lines.join("\n")
    }

    function copyFocusedEvidence(scope) {
        const key = String(scope || "context").toLowerCase()
        Quickshell.clipboardText = root.focusedEvidenceText(key)
        root.copyStatus = "Copied " + key + " evidence"
        root.copySerial += 1
        root.recordEvent("shell", "Copied focused evidence", key, "copy-focused-" + key, 120)
        return true
    }

    function openNotifications() {
        Quickshell.execDetached(["swaync-client", "-t", "-sw"])
        root.recordEvent("notification", "Opened notification center", root.notificationSummary,
                         "notification-center-open", 250)
        return true
    }

    function toggleNotificationDnd() {
        Quickshell.execDetached(["swaync-client", "-d", "-sw"])
        root.recordEvent("notification", "Toggled Do Not Disturb", root.notificationSummary,
                         "notification-dnd-toggle", 250)
        return true
    }

    function coalesceWindowFor(category) {
        const value = String(category || "").toLowerCase()
        if (["stage", "search", "drawer", "focus", "notification"].indexOf(value) >= 0)
            return root.coalesceWindowMs
        if (value === "workspace" || value === "game")
            return 1600
        return 0
    }

    function recordEvent(category, title, detail, key, minimumIntervalMs) {
        const now = Date.now()
        const eventKey = String(key || category || title || "event")
        const minimum = Math.max(0, Number(minimumIntervalMs || 0))
        const last = Number(root.timelineLastByKey[eventKey] || 0)

        // Coalesce short bursts into one movable group instead of spending the
        // 200-event budget on repeated focus/search/stage chatter. This is still
        // entirely event-driven: no timer, persistence or background sampling.
        const next = root.timelineEvents.slice()
        const windowMs = root.coalesceWindowFor(category)
        if (windowMs > 0) {
            const scan = Math.min(12, next.length)
            for (let i = 0; i < scan; ++i) {
                const previous = next[i]
                if (!previous || String(previous.key || "") !== eventKey)
                    continue
                if (now - Number(previous.timestamp || 0) > windowMs)
                    continue
                next.splice(i, 1)
                const coalescedLast = Object.assign({}, root.timelineLastByKey)
                coalescedLast[eventKey] = now
                root.timelineLastByKey = coalescedLast
                next.unshift(Object.assign({}, previous, {
                    timestamp: now,
                    category: String(category || previous.category || "system"),
                    title: String(title || previous.title || "Event"),
                    detail: String(detail || previous.detail || ""),
                    count: Math.max(1, Number(previous.count || 1)) + 1
                }))
                root.timelineEvents = next
                return true
            }
        }

        if (minimum > 0 && now - last < minimum)
            return false

        const nextLast = Object.assign({}, root.timelineLastByKey)
        nextLast[eventKey] = now
        root.timelineLastByKey = nextLast
        root.eventSequence += 1
        next.unshift({
            sequence: root.eventSequence,
            timestamp: now,
            category: String(category || "system"),
            title: String(title || "Event"),
            detail: String(detail || ""),
            key: eventKey,
            count: 1
        })
        if (next.length > root.timelineLimit)
            next.length = root.timelineLimit
        root.timelineEvents = next
        return true
    }

    function clearTimeline() {
        root.timelineEvents = []
        root.timelineLastByKey = ({})
        root.eventSequence = 0
        root.copyStatus = "Session evidence cleared"
    }

    function open(requestedOutput) {
        if (root.settings && root.settings.stageEnabled === false)
            return false

        let output = String(requestedOutput || "")
        // A persistent embedded-media session is owned by the StageSurface where
        // it was created. Reopening Stage must return to that output rather than
        // moving the session and destroying its live libmpv object.
        if (root.mediaSessionActive && root.outputExists(root.outputName))
            output = root.outputName
        else if (!root.outputExists(output))
            output = root.focusedOutput()
        if (!root.outputExists(output)) {
            console.warn("collective: Stage could not resolve a usable output; requested="
                + String(requestedOutput || "") + " resolved=" + output)
            return false
        }

        if (root.visible) {
            if (root.outputName !== output) {
                root.opening(output)
                root.outputName = output
                root.serial += 1
            }
            return true
        }

        root.outputName = output
        const hasRememberedExperience = root.lastVisitedExperience !== ""
            && root.validExperiences.indexOf(root.lastVisitedExperience) >= 0
        // Native Stage playback keeps the established Music-on-reopen behavior.
        // An external takeover returns to the pre-takeover page unless an explicit
        // navigation changed the revision afterward; an explicit Music choice wins too.
        const activeExternalTakeover = root.mediaSessionActive
            && root.mediaSessionKind === "takeover"
            && root.mediaTakeoverReturnPending
        const takeoverNavigationSuperseded = activeExternalTakeover
            && root.explicitExperienceRevision !== root.mediaTakeoverStartRevision
        const nextExperience = root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"
            : (activeExternalTakeover
                ? (takeoverNavigationSuperseded && hasRememberedExperience
                    ? root.lastVisitedExperience
                    : (root.validExperiences.indexOf(root.mediaTakeoverReturnExperience) >= 0
                        && root.mediaTakeoverReturnExperience !== "music"
                        ? root.mediaTakeoverReturnExperience : root.startExperience()))
                : (hasRememberedExperience ? root.lastVisitedExperience : root.startExperience()))
        const retainedExperienceChanged = root.experience !== nextExperience
        root.experience = nextExperience
        // Automatic routing does not overwrite the remembered explicit destination.
        if (!root.mediaSessionActive && !hasRememberedExperience) {
            root.lastVisitedExperience = nextExperience
            if (nextExperience !== "music")
                root.lastNonMusicExperience = nextExperience
        }
        if (retainedExperienceChanged)
            root.experienceChangedByUser(nextExperience)
        root.opening(output)
        root.visible = true
        root.serial += 1
        root.recordEvent("stage", "Stage opened", root.originKind + " · " + output,
                         "stage-open-" + root.originKind, 450)
        return true
    }

    function close() {
        if (!root.visible)
            return false
        root.recordEvent("stage", "Stage closed", root.experience, "stage-close", 300)
        root.closing()
        root.visible = false
        root.serial += 1
        return true
    }

    function toggle(requestedOutput) {
        if (root.visible)
            return root.close()
        return root.open(requestedOutput || "")
    }

    function setMediaQuery(value) {
        const next = String(value || "").replace(/\s+/g, " ").trim().slice(0, 180)
        root.mediaQuery = next
        root.mediaQuerySerial += 1
        return next.length > 0
    }

    function setMediaSessionActive(value, kind) {
        const next = !!value
        if (next) {
            const nextKind = String(kind || "native").toLowerCase() === "takeover"
                ? "takeover" : "native"
            if (root.mediaSessionActive && root.mediaSessionKind === nextKind)
                return true

            if (nextKind === "takeover") {
                let returnExperience = root.lastNonMusicExperience
                if (root.validExperiences.indexOf(returnExperience) < 0 || returnExperience === "music")
                    returnExperience = root.startExperience()
                if (root.validExperiences.indexOf(returnExperience) < 0 || returnExperience === "music")
                    returnExperience = "home"
                root.mediaTakeoverReturnExperience = returnExperience
                root.mediaTakeoverStartRevision = root.explicitExperienceRevision
                root.mediaTakeoverReturnPending = true
            } else {
                // A native play request supersedes an earlier external takeover.
                root.mediaTakeoverReturnPending = false
                root.mediaTakeoverReturnExperience = ""
                root.mediaTakeoverStartRevision = -1
            }
            root.mediaSessionKind = nextKind
            root.mediaSessionActive = true
        } else {
            if (!root.mediaSessionActive && root.mediaSessionKind === "none")
                return false

            const previousKind = root.mediaSessionKind
            // Restore the captured page only if no explicit destination was chosen
            // while the external player was owned by Stage.
            if (previousKind === "takeover"
                    && root.mediaTakeoverReturnPending
                    && root.explicitExperienceRevision === root.mediaTakeoverStartRevision
                    && root.lastVisitedExperience === "music"
                    && root.validExperiences.indexOf(root.mediaTakeoverReturnExperience) >= 0
                    && root.mediaTakeoverReturnExperience !== "music") {
                root.lastVisitedExperience = root.mediaTakeoverReturnExperience
            }

            root.mediaSessionActive = false
            root.mediaSessionKind = "none"
            root.mediaTakeoverReturnPending = false
            root.mediaTakeoverReturnExperience = ""
            root.mediaTakeoverStartRevision = -1
        }

        root.serial += 1
        root.recordEvent("media", next ? "Stage media retained" : "Stage media released",
                         next ? String(root.outputName || "Stage") : "external",
                         "stage-media-session", 250)
        return next
    }

    function showExperience(value) {
        const next = root.normalizeExperience(value)
        if (!root.visible && !root.open(""))
            return false
        root.explicitExperienceRevision += 1
        if (next !== "music")
            root.lastNonMusicExperience = next
        if (root.experience === next) {
            root.lastVisitedExperience = next
            return true
        }
        root.lastVisitedExperience = next
        root.experience = next
        root.serial += 1
        root.recordEvent("stage", "Stage view", next, "stage-view-" + next, 250)
        root.experienceChangedByUser(next)
        return true
    }

    function cycleExperience(step) {
        if (!root.visible || root.validExperiences.length === 0)
            return false
        const current = root.validExperiences.indexOf(root.experience)
        const start = current >= 0 ? current : 0
        const delta = Number(step) < 0 ? -1 : 1
        const count = root.validExperiences.length
        const next = (start + delta + count) % count
        return root.showExperience(root.validExperiences[next])
    }

    function requestMediaToggle() {
        // Plain Space is a Music-room transport shortcut, not a Stage-wide one.
        // Retained playback may continue while another page is visible, but those
        // pages keep Space available for their own present/future interactions.
        if (!root.visible || root.experience !== "music" || !root.mediaSessionActive)
            return false
        root.mediaToggleRequested()
        return true
    }

    function back() {
        if (!root.visible)
            return false
        if (root.experience !== "home") {
            root.showExperience("home")
            return true
        }
        return root.close()
    }

    property var compositorTimelineConnections: Connections {
        target: root.compositor
        ignoreUnknownSignals: true
        function onWorkspaceActivatedEvent(id, output, index, focused) {
            if (focused)
                root.recordEvent("workspace", root.contextNoun() + " " + index, output, "workspace-" + id, 400)
        }
        function onWindowOpenedEvent(id, appId, title) {
            root.recordEvent("window", "Opened " + (title || appId || "window"), appId, "window-open-" + id, 0)
        }
        function onWindowClosedEvent(id, appId, title) {
            root.recordEvent("window", "Closed " + (title || appId || "window"), appId, "window-close-" + id, 0)
        }
        function onWindowFocusEvent(id, appId, title) {
            if (id >= 0)
                root.recordEvent("focus", title || appId || "Focused window", appId, "window-focus-" + id, 1200)
        }
    }

    property var sceneTimelineConnections: Connections {
        target: root.settings
        ignoreUnknownSignals: true
        function onSceneModeChanged() {
            if (root.settings)
                root.recordEvent("scene", "Scene changed", String(root.settings.sceneMode || "normal"), "scene", 250)
        }
    }

    property var mediaTimelineConnections: Connections {
        target: root.activePlayer
        ignoreUnknownSignals: true
        function onTrackTitleChanged() {
            if (!root.activePlayer)
                return
            const title = String(root.activePlayer.trackTitle || "")
            if (title)
                root.recordEvent("media", title, String(root.activePlayer.trackArtist || ""), "media-" + title, 1200)
        }
        function onPostTrackChanged() {
            if (!root.activePlayer)
                return
            const title = String(root.activePlayer.trackTitle || "")
            if (title)
                root.recordEvent("media", title, String(root.activePlayer.trackArtist || ""), "media-" + title, 1200)
        }
    }

    onActivePlayerChanged: {
        if (root.activePlayer && root.activePlayer.trackTitle)
            root.recordEvent("media", String(root.activePlayer.trackTitle), String(root.activePlayer.trackArtist || ""),
                             "media-" + String(root.activePlayer.trackTitle), 1200)
    }

    Component.onCompleted: root.recordEvent("shell", "Flight recorder started",
                                            "Collective " + root.collectiveVersion, "recorder-start", 0)
}
