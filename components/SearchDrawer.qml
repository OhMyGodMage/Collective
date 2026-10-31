import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Collective's shell-native Elephant command surface. Walker remains a
// deliberate alternate frontend/fallback, not the normal Enter path.
Item {
    id: root

    property var theme
    property var topDrawer
    property var deformationMatrix

    property bool open: false
    property real morph: open ? 1 : 0
    property var results: []
    property int currentIndex: results.length > 0 ? 0 : -1
    property bool querying: false
    // True while a debounced query is waiting to start. This is distinct from
    // querying so the empty-state UI cannot leak through during debounce.
    property bool queryPending: false
    property bool queryError: false
    property bool restartPending: false
    property bool busyVisible: false
    property string queuedQuery: ""
    property string processQuery: ""
    property bool handleDragHandled: false
    property int actionIndex: 0
    property string activationLabel: ""
    property string activationProvider: ""
    property string activationAction: ""
    property int handleDragThreshold: 14

    readonly property var selectedItem: root.currentIndex >= 0 && root.currentIndex < root.results.length
        ? root.results[root.currentIndex] : null
    readonly property var selectedActions: root.actionList(root.selectedItem)

    readonly property int frameThickness: theme && theme.settings && theme.settings.frameEnabled
        ? theme.settings.frameThickness : 0
    readonly property bool handleEnabled: !theme || !theme.settings || theme.settings.launcherHandleEnabled
    readonly property int maximumResults: theme && theme.settings
        ? theme.settings.searchMaxResults : 7
    readonly property int debounceMs: theme && theme.settings
        ? theme.settings.searchDebounceMs : 120
    readonly property real configuredWidth: theme && theme.settings
        ? theme.settings.searchWidth : 620
    readonly property real desiredWidth: Math.max(1, Math.min(Math.max(1, width - 48), configuredWidth))
    // Keep the opening envelope independent from asynchronous Elephant results.
    // Changing results.length while morph is in flight used to retarget the
    // surface height mid-animation, producing the brief compact "Searching
    // Elephant…" popup and an apparent skipped-frame jump.
    readonly property int resultCapacity: Math.max(1, maximumResults)
    readonly property real desiredHeight: Math.max(1, Math.min(Math.max(1, height - 96),
        132 + resultCapacity * 48))
    readonly property real closedWidth: theme && theme.settings
        ? theme.settings.searchHandleClosedWidth : 104
    readonly property real openHandleWidth: theme && theme.settings
        ? theme.settings.searchHandleOpenWidth : 144
    readonly property real closedInputWidth: handleEnabled ? openHandleWidth : 0
    // Closed Search owns only the visible bottom-frame band.
    // DragHandler keeps its grab after the press begins, so an upward pull
    // can start on the frame and continue outside the original hit area.
    readonly property real closedInputHeight: handleEnabled ? frameThickness : 0

    // Keep the larger gesture target only after Search is actually open.
    readonly property real openInputHeight: handleEnabled
        ? Math.max(frameThickness + 14, 44)
        : 0
    readonly property real bodyWidth: closedWidth + (desiredWidth - closedWidth) * morph
    readonly property real bodyHeight: desiredHeight * morph
    readonly property real deformPhase: Math.sin(Math.PI * Math.max(0, Math.min(1, morph)))
    readonly property real deformExtra: desiredWidth * 0.10 * deformPhase
    readonly property real surfaceWidth: bodyWidth + deformExtra
    readonly property real surfaceHeight: frameThickness + bodyHeight
    readonly property real surfaceX: width / 2 - surfaceWidth / 2
    readonly property real surfaceY: height - surfaceHeight
    readonly property real bodyX: width / 2 - bodyWidth / 2
    readonly property real bodyY: height - frameThickness - bodyHeight
    readonly property bool windowVisible: open || morph > 0.001

    anchors.fill: parent

    Behavior on morph {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
            easing.type: root.theme && root.theme.motion ? root.theme.motion.easeSpatial : Easing.OutQuart
        }
    }

    function cleanProtocolField(value) {
        return String(value === undefined || value === null ? "" : value).split(";").join(" ")
    }

    function singleLine(value) {
        return String(value === undefined || value === null ? "" : value)
            .replace(/\s+/g, " ")
            .trim()
    }

    function providerExpression() {
        const configured = root.theme && root.theme.settings ? root.theme.settings.searchProviders : []
        const valid = Array.isArray(configured)
            ? configured.map(value => String(value).trim()).filter(value => /^[A-Za-z0-9_-]+$/.test(value))
            : []
        return (valid.length > 0 ? valid : ["desktopapplications"]).join(",")
    }

    function localActionResults(query) {
        const q = root.singleLine(query).toLowerCase()

        const definitions = [
            {id: "open-stage", text: "Open Collective Stage", subtext: "Active context, windows and workspaces", icon: "view-grid", keys: "stage overview workspace context"},
            {id: "open-game-room", text: "Open Game Room", subtext: "Collective Stage · focused-session controls", icon: "applications-games", keys: "stage game gaming room scene"},
            {id: "open-music-room", text: "Open Music Room", subtext: "Collective Stage · listen and discover", icon: "multimedia-player", keys: "stage music room youtube discovery"},
            {id: "open-timeline", text: "Open Timeline", subtext: "Collective Stage · categorized session history", icon: "view-calendar", keys: "stage timeline history session activity"},
            {id: "open-recorder", text: "Open Flight Recorder", subtext: "Collective Stage · copyable session evidence", icon: "utilities-system-monitor", keys: "stage recorder flight evidence diagnostic shell"},
            {id: "open-observatory", text: "Open Rule Observatory", subtext: "Collective Stage · active rules and reasons", icon: "preferences-system", keys: "stage observe observatory rules policy why context evidence"},
            {id: "open-audio", text: "Open Audio", subtext: "Collective · application streams and microphone use", icon: "audio-volume-high", keys: "audio volume mixer applications sound"},
            {id: "open-connectivity", text: "Open Connectivity", subtext: "Collective · network and Bluetooth", icon: "network-wireless", keys: "connectivity network wifi bluetooth"},
            {id: "open-media", text: "Open Media", subtext: "Collective · player controls", icon: "multimedia-player", keys: "media music player playback"},
            {id: "open-window", text: "Open Window Controls", subtext: "Collective · focused compositor window", icon: "preferences-system-windows", keys: "window fullscreen floating workspace compositor hyprland halley"},
            {id: "open-lab", text: "Open Collective Lab", subtext: "Collective · presentation policy", icon: "preferences-system", keys: "lab settings policy attention presentation"},
            {id: "open-notifications", text: "Open Notifications", subtext: "SwayNC · notification center", icon: "preferences-desktop-notification", keys: "notifications notification center alerts attention swaync"},
            {id: "toggle-dnd", text: "Toggle Do Not Disturb", subtext: "SwayNC · notification attention", icon: "notifications-disabled", keys: "notifications dnd do not disturb quiet attention swaync"},
            {id: "scene-normal", text: "Normal scene", subtext: "Collective scene", icon: "media-record", keys: "scene normal"},
            {id: "scene-focus", text: "Focus scene", subtext: "Collective scene · quiet attention + DND", icon: "preferences-desktop-notification", keys: "scene focus dnd quiet"},
            {id: "scene-gaming", text: "Gaming scene", subtext: "Collective scene · low-distraction presentation", icon: "applications-games", keys: "scene gaming game"},
            {id: "scene-media", text: "Media scene", subtext: "Collective scene · playback emphasis", icon: "multimedia-player", keys: "scene media music"},
            {id: "mute-output", text: "Toggle output mute", subtext: "Collective audio", icon: "audio-volume-muted", keys: "mute output speakers audio"},
            {id: "mute-input", text: "Toggle microphone mute", subtext: "Collective audio", icon: "microphone-sensitivity-muted", keys: "mute microphone mic input"}
        ]

        if (q.length === 0) {
            return definitions.slice(0, 5).map((definition, index) => ({
                provider: "collective", identifier: definition.id, text: definition.text,
                subtext: definition.subtext, icon: definition.icon, actions: [], score: 1600 - index
            }))
        }

        const words = q.split(/\s+/).filter(Boolean)
        const matches = []
        for (const definition of definitions) {
            const haystack = (definition.text + " " + definition.subtext + " " + definition.keys).toLowerCase()
            if (!words.every(word => haystack.indexOf(word) >= 0))
                continue
            let score = 1200
            if (definition.text.toLowerCase().startsWith(q))
                score += 300
            matches.push({
                provider: "collective",
                identifier: definition.id,
                text: definition.text,
                subtext: definition.subtext,
                icon: definition.icon,
                actions: [],
                score: score
            })
        }
        return matches
    }

    function runShellAction(identifier) {
        if (!root.theme)
            return
        const id = String(identifier || "")
        root.closeDrawer()
        Qt.callLater(() => {
            if (id === "open-audio") root.theme.openAudio()
            else if (id === "open-stage") root.theme.openStage("home", "search", ({}))
            else if (id === "open-game-room") root.theme.openStage("game", "search", ({}))
            else if (id === "open-music-room") root.theme.openStage("music", "search", ({}))
            else if (id === "open-timeline") root.theme.openStage("timeline", "search", ({}))
            else if (id === "open-recorder") root.theme.openStage("recorder", "search", ({}))
            else if (id === "open-observatory") root.theme.openStage("observatory", "search", ({}))
            else if (id === "open-connectivity") root.theme.openConnectivity()
            else if (id === "open-media") root.theme.openMedia()
            else if (id === "open-window") root.theme.openWindow()
            else if (id === "open-lab") root.theme.openLab()
            else if (id === "open-notifications") Quickshell.execDetached(["swaync-client", "-t", "-sw"])
            else if (id === "toggle-dnd") Quickshell.execDetached(["swaync-client", "-d", "-sw"])
            else if (id === "scene-normal") root.theme.requestScene("normal")
            else if (id === "scene-focus") root.theme.requestScene("focus")
            else if (id === "scene-gaming") root.theme.requestScene("gaming")
            else if (id === "scene-media") root.theme.requestScene("media")
            else if (id === "mute-output") root.theme.toggleOutputMute()
            else if (id === "mute-input") root.theme.toggleInputMute()
        })
    }

    function moveSelection(delta) {
        if (root.results.length === 0)
            return
        root.currentIndex = (root.currentIndex + delta + root.results.length) % root.results.length
    }

    function restoreFocus() {
        if (!root.open)
            return
        Qt.callLater(() => searchField.forceActiveFocus())
        focusDelay.restart()
    }

    function openDrawer() {
        if (root.open) {
            focusDelay.restart()
            return
        }
        if (root.topDrawer)
            root.topDrawer.closeHost()
        root.open = true
        root.queryError = false
        // Empty Search is immediately useful: local Collective actions appear
        // synchronously, while non-empty text still takes the bounded Elephant
        // path after debounce. A short second focus request lets layer-shell
        // Exclusive focus settle before the TextInput asks the QML focus scope.
        root.scheduleQuery()
        root.restoreFocus()
    }

    function closeDrawer() {
        root.open = false
        root.restartPending = false
        root.queryPending = false
        root.querying = false
        root.queryError = false
        root.busyVisible = false
        root.queuedQuery = ""
        root.processQuery = ""
        if (queryProcess.running)
            queryProcess.running = false
        queryDelay.stop()
        busyDelay.stop()
        searchField.text = ""
        root.results = []
        root.currentIndex = -1
    }

    function toggleDrawer() {
        if (root.open)
            root.closeDrawer()
        else
            root.openDrawer()
    }

    function scheduleQuery() {
        if (!root.open)
            return

        const query = root.singleLine(searchField.text)
        if (query.length === 0) {
            queryDelay.stop()
            busyDelay.stop()
            if (queryProcess.running)
                queryProcess.running = false
            root.restartPending = false
            root.queryPending = false
            root.querying = false
            root.queryError = false
            root.busyVisible = false
            root.queuedQuery = ""
            root.processQuery = ""
            root.results = root.localActionResults("").slice(0, root.maximumResults)
            root.currentIndex = root.results.length > 0 ? 0 : -1
            root.actionIndex = 0
            return
        }

        root.queryPending = true
        root.queryError = false
        root.busyVisible = false
        busyDelay.stop()
        queryDelay.restart()
    }

    function queueQuery(text) {
        if (!root.open)
            return
        root.queuedQuery = text
        if (queryProcess.running) {
            root.restartPending = true
            queryProcess.running = false
            return
        }
        root.startQuery()
    }

    function startQuery() {
        if (!root.open)
            return
        root.restartPending = false
        root.queryPending = false
        root.processQuery = root.queuedQuery
        root.querying = true
        root.queryError = false
        root.busyVisible = false
        busyDelay.restart()
        queryProcess.exec([
            "elephant",
            "query",
            "--json",
            root.providerExpression() + ";"
                + root.cleanProtocolField(root.processQuery)
                + ";" + String(root.maximumResults) + ";false"
        ])
    }

    function parseResults(raw) {
        const found = root.localActionResults(root.processQuery)
        const seen = new Set(found.map(item => item.provider + "\u0000" + item.identifier))
        const lines = String(raw || "").split("\n")

        for (const line of lines) {
            const trimmed = line.trim()
            if (!trimmed)
                continue
            try {
                const response = JSON.parse(trimmed)
                const item = response.item
                if (!item || !item.provider || !item.identifier)
                    continue
                const key = item.provider + "\u0000" + item.identifier
                if (seen.has(key))
                    continue
                seen.add(key)
                found.push(item)
            } catch (error) {
                console.warn("collective-search: ignored malformed Elephant response:", error)
            }
        }

        found.sort((a, b) => Number(b.score || 0) - Number(a.score || 0))
        root.results = found.slice(0, root.maximumResults)
        root.currentIndex = root.results.length > 0 ? 0 : -1
    }

    function actionList(item) {
        if (!item || !Array.isArray(item.actions))
            return []
        const result = []
        for (const value of item.actions) {
            if (value === undefined || value === null)
                continue
            if (typeof value === "object") {
                // Elephant/Walker action records use `action` as the executable
                // action id. Older Collective code only inspected display/id
                // fields, so a normal desktop result could render correctly but
                // left-click would activate with an empty action and do nothing.
                const id = String(value.action || value.id || value.identifier || value.name || value.label || "")
                if (id)
                    result.push({
                        id: id,
                        label: String(value.label || value.name || id),
                        isDefault: value.default === true
                    })
            } else {
                const id = String(value)
                if (id) result.push({id: id, label: id, isDefault: false})
            }
            if (result.length >= 8) break
        }
        return result
    }

    function providerDefaultAction(item) {
        const provider = String(item && item.provider || "").toLowerCase()
        // Mirror Walker's normal primary actions. These are only fallbacks for
        // providers/items that do not expose an explicit default action.
        if (provider === "desktopapplications") return "start"
        if (provider === "files") return "open"
        if (provider === "calc") return "copy"
        if (provider === "clipboard") return "copy"
        if (provider === "symbols" || provider === "unicode") return "run_cmd"
        if (provider === "runner") return "run"
        if (provider === "providerlist") return "activate"
        if (provider === "websearch") return "search"
        if (provider === "bookmarks") return "open"
        if (provider === "niriactions") return "execute"
        return ""
    }

    function defaultAction(item) {
        const actions = root.actionList(item)
        const declared = actions.find(action => action && action.isDefault === true)
        if (declared)
            return declared.id
        const providerFallback = root.providerDefaultAction(item)
        if (providerFallback.length > 0)
            return providerFallback
        return actions.length > 0 ? actions[0].id : ""
    }

    function activateWithAction(item, action) {
        if (!item) return
        if (String(item.provider || "") === "collective") {
            root.runShellAction(item.identifier)
            return
        }
        const chosenAction = String(action || root.defaultAction(item) || "")
        root.activationLabel = root.singleLine(item.text || item.identifier || "Search result")
        root.activationProvider = root.cleanProtocolField(item.provider)
        root.activationAction = chosenAction
        activationProcess.exec([
            "elephant", "activate",
            root.cleanProtocolField(item.provider) + ";"
                + root.cleanProtocolField(item.identifier) + ";"
                + root.cleanProtocolField(chosenAction) + ";"
                + root.cleanProtocolField(searchField.text) + ";"
        ])
        root.closeDrawer()
    }

    function activate(item) {
        if (!item)
            return
        if (String(item.provider || "") === "collective") {
            root.runShellAction(item.identifier)
            return
        }
        root.activateWithAction(item, root.defaultAction(item))
    }

    function activateCurrent() {
        if (root.currentIndex >= 0 && root.currentIndex < root.results.length)
            root.activate(root.results[root.currentIndex])
    }

    function moveAction(delta) {
        if (root.selectedActions.length === 0)
            return
        root.actionIndex = (root.actionIndex + delta + root.selectedActions.length) % root.selectedActions.length
    }

    function openWalker() {
        root.closeDrawer()
        Quickshell.execDetached(["walker"])
    }

    onCurrentIndexChanged: {
        root.actionIndex = 0
        Qt.callLater(() => {
            if (root.currentIndex >= 0 && resultList.count > 0)
                resultList.positionViewAtIndex(root.currentIndex, ListView.Contain)
        })
    }

    Timer {
        id: focusDelay
        interval: 35
        repeat: false
        onTriggered: {
            if (root.open)
                searchField.forceActiveFocus()
        }
    }

    Timer {
        id: queryDelay
        interval: root.debounceMs
        repeat: false
        onTriggered: {
            root.queryPending = false
            root.queueQuery(searchField.text)
        }
    }

    // Fast Elephant queries should not flash a transient loading label. If a
    // query actually takes long enough to matter, reveal the status after the
    // shell has already begun its stable full-height expansion.
    Timer {
        id: busyDelay
        interval: 180
        repeat: false
        onTriggered: {
            if (root.open && root.querying)
                root.busyVisible = true
        }
    }

    Process {
        id: queryProcess

        stdout: StdioCollector { id: queryOutput }
        stderr: StdioCollector { id: queryErrors }

        onExited: (exitCode, exitStatus) => {
            busyDelay.stop()
            root.busyVisible = false

            // Keep the UI in a querying state while a cancelled request is
            // handed off to its replacement. Dropping querying here creates a
            // one-frame empty-state flash before startQuery() runs.
            if (root.restartPending && root.open) {
                Qt.callLater(() => root.startQuery())
                return
            }

            root.restartPending = false
            if (!root.open) {
                root.querying = false
                return
            }

            // A cancelled non-empty query can still report an exit after the
            // user clears the field. Empty Search must remain Collective-only.
            if (root.singleLine(searchField.text).length === 0) {
                root.queryPending = false
                root.querying = false
                root.queryError = false
                root.processQuery = ""
                root.results = root.localActionResults("").slice(0, root.maximumResults)
                root.currentIndex = root.results.length > 0 ? 0 : -1
                root.actionIndex = 0
                return
            }

            if (exitCode === 0) {
                // Commit Elephant results before clearing querying. The empty
                // state is visible only when !querying && results.length === 0,
                // so this ordering prevents the transient “Type to search…”
                // frame that used to appear between process exit and parsing.
                root.parseResults(queryOutput.text)
                root.queryError = false
                root.querying = false
            } else {
                root.results = root.localActionResults(root.processQuery).slice(0, root.maximumResults)
                root.currentIndex = root.results.length > 0 ? 0 : -1
                root.queryError = root.results.length === 0
                root.querying = false
                console.warn("collective-search: Elephant query failed:", queryErrors.text)
            }
        }
    }

    Process {
        id: activationProcess

        stdout: StdioCollector { id: activationOutput }
        stderr: StdioCollector { id: activationErrors }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                if (root.theme && root.theme.stageController)
                    root.theme.stageController.recordEvent("search", "Activated " + root.activationLabel,
                        root.activationProvider + " · " + root.activationAction,
                        "search-activate-" + root.activationProvider + "-" + root.activationAction, 220)
                return
            }
            const detail = root.singleLine(activationErrors.text || activationOutput.text || "Elephant activation failed")
            console.warn("collective-search: activation failed:", root.activationProvider, root.activationAction, detail)
            if (root.theme && typeof root.theme.publishCollectiveAttention === "function")
                root.theme.publishCollectiveAttention("search", "actionable", "Search action failed",
                    root.activationLabel + (detail.length > 0 ? " · " + detail : ""), "search", "")
        }
    }

    // Persistent bottom-border handle is the primary Search entrance. Walker
    // remains available explicitly from inside Search as an alternate frontend.
    Item {
        id: handle
        visible: root.handleEnabled
        enabled: visible
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: handleHover.hovered || root.open ? root.openHandleWidth : root.closedWidth
        height: root.open
            ? root.openInputHeight
            : root.closedInputHeight

        Behavior on width {
            NumberAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.spatial : 320
                easing.type: root.theme && root.theme.motion ? root.theme.motion.easeSpatial : Easing.OutQuart
            }
        }

        SearchSlit {
            id: handleSlit
            width: 74
            height: 18
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.max(0, root.frameThickness / 2 - 4)
            theme: root.theme
            active: root.open
            hovered: handleHover.hovered
        }

        // Pointer Handlers are used instead of MouseArea position tracking for
        // the pull gesture. DragHandler keeps the compositor-level pointer grab
        // once the press begins, so motion remains observable while the pointer
        // leaves the narrow closed seam. TapHandler preserves the existing click.
        HoverHandler {
            id: handleHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: handleTap
            acceptedButtons: Qt.LeftButton
            onPressedChanged: {
                if (pressed)
                    root.handleDragHandled = false
            }
            onTapped: {
                if (!root.handleDragHandled)
                    root.toggleDrawer()
            }
        }

        DragHandler {
            id: handlePull
            target: null
            acceptedButtons: Qt.LeftButton
            dragThreshold: 4
            xAxis.enabled: false
            yAxis.enabled: true
            onActiveTranslationChanged: {
                if (!active || root.handleDragHandled)
                    return
                const delta = activeTranslation.y
                if (!root.open && delta <= -root.handleDragThreshold) {
                    root.handleDragHandled = true
                    root.openDrawer()
                } else if (root.open && delta >= root.handleDragThreshold) {
                    root.handleDragHandled = true
                    root.closeDrawer()
                }
            }
        }
    }

    // Match the transformed item's local bounds to BlobRect exactly so content
    // and native material share the same deformation matrix.
    Item {
        id: deformationHost
        x: root.surfaceX
        y: root.surfaceY
        width: root.surfaceWidth
        height: root.surfaceHeight
        visible: root.windowVisible

        transform: Matrix4x4 {
            matrix: root.deformationMatrix
        }

        Item {
            id: bodyClip
            x: root.bodyX - deformationHost.x
            y: root.bodyY - deformationHost.y
            width: root.bodyWidth
            height: root.bodyHeight
            clip: true

            Item {
                id: content
                x: root.desiredWidth / 2 - bodyClip.width / 2
                y: bodyClip.height - root.desiredHeight
                width: root.desiredWidth
                height: root.desiredHeight
                opacity: Math.min(1, root.morph * 3)

                Rectangle {
                    id: actionPane
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: searchBox.top
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottomMargin: 8
                    height: root.selectedActions.length > 0 ? 42 : 0
                    visible: height > 0
                    radius: 10
                    color: root.theme ? root.theme.withAlpha(root.theme.wallpaperCenterMaterial, 0.74) : "transparent"
                    border.width: 1
                    border.color: root.theme ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.18) : "white"
                    clip: true

                    Row {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 6
                        Repeater {
                            model: root.selectedActions
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                height: parent.height
                                width: Math.max(72, Math.min(150, actionText.implicitWidth + 22))
                                radius: 7
                                color: index === root.actionIndex
                                    ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.14)
                                    : actionMouse.containsMouse ? root.theme.withAlpha(root.theme.text, 0.06) : "transparent"
                                border.width: 1
                                border.color: index === root.actionIndex
                                    ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.44)
                                    : root.theme.withAlpha(root.theme.border, 0.12)
                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: root.singleLine(modelData.label)
                                    color: root.theme.text
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.actionIndex = index
                                    onClicked: root.activateWithAction(root.selectedItem, modelData.id)
                                }
                            }
                        }
                    }
                }

                ListView {
                    id: resultList
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        bottom: actionPane.visible ? actionPane.top : searchBox.top
                        margins: 14
                        bottomMargin: 8
                    }
                    model: root.results
                    spacing: 4
                    clip: true
                    currentIndex: root.currentIndex
                    interactive: contentHeight > height

                    highlightFollowsCurrentItem: false
                    highlight: Rectangle {
                        y: resultList.currentItem ? resultList.currentItem.y : 0
                        width: resultList.width
                        height: resultList.currentItem ? resultList.currentItem.height : 44
                        radius: 8
                        color: root.theme ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.13) : Qt.rgba(1, 1, 1, 0.12)

                        Behavior on y {
                            NumberAnimation {
                                duration: root.theme && root.theme.motion ? root.theme.motion.fast : 110
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    delegate: Item {
                        id: resultRow
                        required property var modelData
                        required property int index
                        width: resultList.width
                        height: 44
                        clip: true

                        IconImage {
                            id: resultIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 24
                            source: Quickshell.iconPath(resultRow.modelData.icon || "application-x-executable", true)
                        }

                        Column {
                            anchors.left: resultIcon.right
                            anchors.leftMargin: 10
                            anchors.right: providerLabel.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: root.singleLine(resultRow.modelData.text || resultRow.modelData.identifier)
                                color: root.theme ? root.theme.text : "white"
                                font.family: root.theme ? root.theme.fontFamily : "sans-serif"
                                font.pixelSize: 13
                                wrapMode: Text.NoWrap
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                clip: true
                            }
                            Text {
                                width: parent.width
                                text: root.singleLine(resultRow.modelData.subtext || resultRow.modelData.identifier)
                                color: root.theme ? root.theme.textMuted : Qt.rgba(1, 1, 1, 0.68)
                                font.family: "sans-serif"
                                font.pixelSize: 10
                                wrapMode: Text.NoWrap
                                maximumLineCount: 1
                                elide: Text.ElideMiddle
                                clip: true
                            }
                        }

                        Text {
                            id: providerLabel
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(resultRow.modelData.provider || "").toUpperCase()
                            color: root.theme ? root.theme.textDim : Qt.rgba(1, 1, 1, 0.42)
                            font.family: "sans-serif"
                            font.pixelSize: 9
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.currentIndex = resultRow.index
                            onClicked: root.activate(resultRow.modelData)
                        }
                    }
                }

                Text {
                    anchors.centerIn: resultList
                    visible: (!root.queryPending && root.queryError)
                        || root.busyVisible
                        || (!root.queryPending && !root.querying
                            && root.results.length === 0 && root.morph > 0.72)
                    text: root.busyVisible
                        ? "Searching Elephant…"
                        : root.queryError
                            ? "Elephant is unavailable · Ctrl+Enter opens Walker"
                            : "Search Collective · Ctrl+Enter opens Walker"
                    color: root.theme ? root.theme.textMuted : "white"
                    font.family: "sans-serif"
                    font.pixelSize: 12
                }

                Rectangle {
                    id: searchBox
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        margins: 14
                    }
                    height: 48
                    radius: 12
                    color: root.theme ? root.theme.moduleBgHover : "#28102b"
                    border.width: 1
                    border.color: searchField.activeFocus
                        ? (root.theme ? root.theme.borderStrong : "white")
                        : (root.theme ? root.theme.border : Qt.rgba(1, 1, 1, 0.48))

                    Item {
                        id: searchMagnifier
                        width: 22
                        height: 22
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter

                        readonly property color glyphColor: searchField.activeFocus
                            ? (root.theme ? root.theme.borderStrong : "white")
                            : (root.theme ? root.theme.textMuted : Qt.rgba(1, 1, 1, 0.72))

                        Rectangle {
                            x: 3
                            y: 3
                            width: 11
                            height: 11
                            radius: width / 2
                            color: "transparent"
                            border.width: 1.6
                            border.color: searchMagnifier.glyphColor
                            antialiasing: true
                        }

                        Rectangle {
                            x: 12
                            y: 13
                            width: 7
                            height: 1.6
                            radius: height / 2
                            color: searchMagnifier.glyphColor
                            rotation: 45
                            transformOrigin: Item.Left
                            antialiasing: true
                        }
                    }

                    TextInput {
                        id: searchField
                        anchors.left: searchMagnifier.right
                        anchors.leftMargin: 10
                        anchors.right: walkerButton.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.theme ? root.theme.text : "white"
                        selectionColor: root.theme ? root.theme.accentSoft : Qt.rgba(1, 1, 1, 0.15)
                        selectedTextColor: root.theme ? root.theme.text : "white"
                        // HeavyData is used throughout the shell, but its punctuation
                        // coverage is incomplete on some installations. Search input is
                        // arbitrary user text, so use the system monospace alias here to
                        // guarantee visible ASCII operators/brackets such as + = [ \ .
                        font.family: "monospace"
                        font.pixelSize: 14
                        clip: true
                        focus: root.open

                        onTextChanged: root.scheduleQuery()
                        Keys.onEscapePressed: root.closeDrawer()
                        Keys.onUpPressed: root.moveSelection(-1)
                        Keys.onDownPressed: root.moveSelection(1)
                        Keys.onReturnPressed: event => {
                            if (event.modifiers & Qt.ControlModifier)
                                root.openWalker()
                            else
                                root.activateCurrent()
                            event.accepted = true
                        }
                        Keys.onEnterPressed: event => {
                            if (event.modifiers & Qt.ControlModifier)
                                root.openWalker()
                            else
                                root.activateCurrent()
                            event.accepted = true
                        }
                        Keys.onPressed: event => {
                            if (!(event.modifiers & Qt.ControlModifier))
                                return
                            if (event.key === Qt.Key_J) {
                                root.moveSelection(1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_K) {
                                root.moveSelection(-1)
                                event.accepted = true
                            }
                        }
                        Keys.onTabPressed: event => {
                            if (root.selectedActions.length > 0) {
                                root.moveAction(1)
                                event.accepted = true
                            }
                        }
                        Keys.onBacktabPressed: event => {
                            if (root.selectedActions.length > 0) {
                                root.moveAction(-1)
                                event.accepted = true
                            }
                        }
                    }

                    Text {
                        anchors.left: searchField.left
                        anchors.verticalCenter: parent.verticalCenter
                        visible: searchField.text.length === 0
                        text: root.theme && root.theme.settings
                            ? root.theme.settings.searchPlaceholder
                            : "Search apps, files, windows, web…"
                        color: root.theme ? root.theme.textDim : Qt.rgba(1, 1, 1, 0.42)
                        font.family: "sans-serif"
                        font.pixelSize: 13
                    }

                    Rectangle {
                        id: walkerButton
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 78
                        height: 32
                        radius: 8
                        color: walkerMouse.containsMouse
                            ? (root.theme ? root.theme.accentSoft : Qt.rgba(1, 1, 1, 0.13))
                            : "transparent"
                        border.width: 1
                        border.color: root.theme ? root.theme.border : Qt.rgba(1, 1, 1, 0.48)

                        Text {
                            anchors.centerIn: parent
                            text: "Walker"
                            color: root.theme ? root.theme.textMuted : "white"
                            font.family: "sans-serif"
                            font.pixelSize: 10
                        }

                        MouseArea {
                            id: walkerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openWalker()
                        }
                    }
                }
            }
        }
    }
}
