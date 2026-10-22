import QtQuick

// Rule Observatory: explanation-first view over Collective's live state.
// It remains event-driven and session-only: no polling, persistence or hidden
// sampler is introduced. Cards select a subsystem; the lower surface explains
// the active causal chain and shows relevant Flight Recorder evidence.
Item {
    id: root

    property var controller
    property var compositor
    property var theme
    property var settings
    property string selectedRule: "attention"

    readonly property var policy: root.settings && root.settings.effectiveAttentionPolicy
        ? root.settings.effectiveAttentionPolicy : ({})
    readonly property var workspace: root.controller ? root.controller.currentWorkspaceState() : null
    readonly property var focusedWindow: root.controller ? root.controller.currentWindowState() : null
    readonly property var player: root.controller ? root.controller.activePlayer : null
    readonly property bool quietMotion: !!(root.theme && root.theme.quietMotion)
    readonly property var selectedCard: root.cardForKey(root.selectedRule)
    readonly property var traceEvents: root.controller
        ? root.controller.eventsForCategories(root.traceCategories(root.selectedRule), 9) : []
    readonly property var ruleSteps: root.ruleChain(root.selectedRule)
    readonly property var actions: root.actionsFor(root.selectedRule)
    readonly property var latestRelevantEvent: root.traceEvents.length > 0 ? root.traceEvents[0] : null

    function compact(value, fallback) {
        const text = String(value === undefined || value === null ? "" : value).replace(/\s+/g, " ").trim()
        return text.length > 0 ? text : fallback
    }

    function workspaceLabel() {
        if (!root.workspace || !root.compositor)
            return "Unknown"
        return root.compositor.workspaceLabel(root.workspace, root.settings)
    }

    function motionDetail() {
        if (!root.settings)
            return "Settings unavailable"
        if (String(root.settings.sceneMode || "normal") === "gaming")
            return "Gaming scene is the active quiet-motion trigger."
        if (root.settings.animationsEnabled === false)
            return "Global shell animations are disabled."
        if (root.policy.reduceMotion === true)
            return "Attention policy requests reduced motion."
        return "Standard motion profile is active."
    }

    function attentionDetail() {
        const parts = []
        parts.push(root.policy.suppressLowPriority === true ? "low priority suppressed" : "low priority allowed")
        parts.push(root.policy.reduceMotion === true ? "reduced motion requested" : "normal motion allowed")
        if (root.controller) {
            parts.push(root.controller.notificationCount + " notifications queued")
            parts.push(root.controller.notificationDnd ? "SwayNC DND" : "SwayNC open")
            if (root.controller.notificationInhibited)
                parts.push("notifications inhibited")
        }
        return parts.join(" · ")
    }

    readonly property var cards: [
        {
            key: "scene", title: "SCENE ENGINE",
            state: root.theme ? root.theme.sceneLabel(root.theme.sceneMode) : "Normal",
            detail: root.theme && root.theme.sceneController
                ? root.theme.sceneController.sceneExplanation(root.theme.sceneMode)
                : "Persistent scene state coordinates shell presentation.",
            position: 0.18
        },
        {
            key: "motion", title: "MOTION POLICY",
            state: root.quietMotion ? "QUIET" : "FULL",
            detail: root.motionDetail(), position: 0.34
        },
        {
            key: "attention", title: "ATTENTION / NOTIFICATIONS",
            state: (root.policy.suppressLowPriority === true ? "FILTERING" : "OPEN")
                + (root.controller && root.controller.notificationCount > 0
                    ? " · " + root.controller.notificationCount : ""),
            detail: root.attentionDetail(), position: 0.50
        },
        {
            key: "stage", title: "STAGE ROUTING",
            state: root.settings && root.settings.stageEnabled === false ? "DISABLED" : "ENABLED",
            detail: (root.controller && root.controller.visible ? "Open on " : "Target output ")
                + root.compact(root.controller ? root.controller.outputName : "", "auto")
                + (root.controller && root.controller.visible ? " · " + root.controller.experience : ""),
            position: 0.64
        },
        {
            key: "frame", title: "FRAME / MATERIAL",
            state: root.settings && root.settings.frameEnabled === false ? "FRAME OFF" : "FRAME ON",
            detail: (root.settings ? root.settings.frameThickness : 0) + "px frame · "
                + (root.settings && root.settings.blobEffectsEnabled === false ? "static geometry" : "blob effects")
                + " · wallpaper palette",
            position: 0.78
        },
        {
            key: "recorder", title: "FLIGHT RECORDER",
            state: (root.controller ? root.controller.timelineEvents.length : 0) + " GROUPS",
            detail: (root.controller ? root.controller.observationCount(root.controller.timelineEvents) : 0)
                + " observations · " + (root.controller ? root.controller.coalesceWindowMs : 2600)
                + "ms burst coalescing · session only",
            position: 0.90
        }
    ]

    function cardForKey(key) {
        const wanted = String(key || "attention")
        return root.cards.find(card => card.key === wanted) || root.cards[2]
    }

    function traceCategories(key) {
        const wanted = String(key || "attention")
        if (wanted === "scene") return ["scene"]
        if (wanted === "motion") return ["scene", "game", "stage"]
        if (wanted === "attention") return ["notification", "scene"]
        if (wanted === "stage") return ["stage", "search", "drawer"]
        if (wanted === "frame") return ["scene", "shell"]
        return []
    }

    function ruleChain(key) {
        const wanted = String(key || "attention")
        const scene = root.settings ? String(root.settings.sceneMode || "normal") : "normal"
        if (wanted === "scene") return [
            {kind: "TRIGGER", title: "Configured scene", detail: root.theme ? root.theme.sceneLabel(scene) : scene, source: "Settings.sceneMode"},
            {kind: "RULE", title: "Attention policy", detail: (root.policy.suppressLowPriority ? "suppress low priority" : "allow low priority") + " · " + (root.policy.reduceMotion ? "reduce motion" : "normal motion"), source: "effectiveAttentionPolicy"},
            {kind: "EFFECT", title: "Presentation", detail: root.quietMotion ? "quiet motion" : "full motion", source: "CollectiveRuntime"}
        ]
        if (wanted === "motion") return [
            {kind: "TRIGGER", title: "Scene", detail: scene, source: "Settings.sceneMode"},
            {kind: "RULE", title: "Animations", detail: root.settings && root.settings.animationsEnabled === false ? "globally disabled" : "enabled", source: "Settings.animationsEnabled"},
            {kind: "RULE", title: "Reduce-motion policy", detail: root.policy.reduceMotion ? "requested" : "not requested", source: "effectiveAttentionPolicy"},
            {kind: "EFFECT", title: "Effective motion", detail: root.quietMotion ? "quiet" : "full", source: "theme.quietMotion"}
        ]
        if (wanted === "attention") return [
            {kind: "TRIGGER", title: "Scene attention policy", detail: root.policy.suppressLowPriority ? "low priority filtered" : "low priority allowed", source: "effectiveAttentionPolicy"},
            {kind: "RULE", title: "SwayNC gate", detail: root.controller && root.controller.notificationDnd ? "DND enabled" : "DND disabled", source: "swaync-client --subscribe-waybar"},
            {kind: "RULE", title: "Notification inhibition", detail: root.controller && root.controller.notificationInhibited ? "inhibited" : "not inhibited", source: "SwayNC"},
            {kind: "EFFECT", title: "Current queue", detail: (root.controller ? root.controller.notificationCount : 0) + " notifications queued", source: "NotificationBridge"}
        ]
        if (wanted === "stage") return [
            {kind: "TRIGGER", title: "Stage request", detail: root.controller ? root.compact(root.controller.originKind, "shell") : "shell", source: "StageController"},
            {kind: "RULE", title: "Stage availability", detail: root.settings && root.settings.stageEnabled === false ? "disabled" : "enabled", source: "Settings.stageEnabled"},
            {kind: "RULE", title: "Output routing", detail: root.compact(root.controller ? root.controller.outputName : "", "focused output"), source: "CompositorState / Quickshell screens"},
            {kind: "EFFECT", title: "Input ownership", detail: root.controller && root.controller.visible ? "Stage owns input · " + root.controller.experience : "desktop owns input", source: "StageSurface"}
        ]
        if (wanted === "frame") return [
            {kind: "TRIGGER", title: "Frame policy", detail: root.settings && root.settings.frameEnabled === false ? "disabled" : "enabled", source: "Settings.frameEnabled"},
            {kind: "RULE", title: "Geometry", detail: (root.settings ? root.settings.frameThickness : 0) + "px structural frame", source: "bar.json"},
            {kind: "RULE", title: "Material", detail: root.settings && root.settings.blobEffectsEnabled === false ? "static geometry" : "blob effects", source: "LivingFrame"},
            {kind: "EFFECT", title: "Palette", detail: "wallpaper-aware material", source: "WallpaperPalette"}
        ]
        return [
            {kind: "TRIGGER", title: "Shell signals", detail: (root.compositor ? root.compositor.compositorName : "Wayland") + " · Stage · Search · media · notifications", source: "existing event streams"},
            {kind: "RULE", title: "Burst coalescing", detail: (root.controller ? root.controller.coalesceWindowMs : 2600) + "ms for noisy categories", source: "StageController.recordEvent"},
            {kind: "RULE", title: "Session boundary", detail: "memory only · no persistence", source: "StageController.timelineEvents"},
            {kind: "EFFECT", title: "Evidence budget", detail: (root.controller ? root.controller.timelineEvents.length : 0) + "/" + (root.controller ? root.controller.timelineLimit : 200) + " groups", source: "Flight Recorder"}
        ]
    }

    function actionsFor(key) {
        const wanted = String(key || "attention")
        if (wanted === "attention") return [
            {id: "notifications", label: "Open Notifications"},
            {id: "dnd", label: "Toggle DND"}
        ]
        if (wanted === "scene") return [
            {id: "scene-normal", label: "Normal"},
            {id: "scene-focus", label: "Focus"},
            {id: "scene-gaming", label: "Gaming"},
            {id: "scene-media", label: "Media"}
        ]
        if (wanted === "recorder") return [
            {id: "recorder", label: "Open Recorder"},
            {id: "copy-session", label: "Copy Session"}
        ]
        if (wanted === "stage") return [
            {id: "home", label: "Stage Home"},
            {id: "recorder", label: "Recorder"}
        ]
        return []
    }

    function runAction(id) {
        if (!root.controller)
            return
        const action = String(id || "")
        if (action === "notifications") root.controller.openNotifications()
        else if (action === "dnd") root.controller.toggleNotificationDnd()
        else if (action === "recorder") root.controller.showExperience("recorder")
        else if (action === "home") root.controller.showExperience("home")
        else if (action === "copy-session") root.controller.copyEvents(root.controller.timelineEvents, "Collective Flight Recorder · full session", "observatory session")
        else if (action.indexOf("scene-") === 0 && root.theme)
            root.theme.requestScene(action.slice(6))
    }

    function eventTime(event) {
        if (!event)
            return ""
        return Qt.formatTime(new Date(Number(event.timestamp || 0)), "hh:mm:ss AP")
    }

    Column {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            width: parent.width
            height: 64
            radius: 15
            color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.52), 0.80)
            border.width: 1
            border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.52), 0.18)

            Row {
                anchors.fill: parent
                anchors.margins: 11
                spacing: 10

                Column {
                    width: Math.max(1, parent.width - evidenceRow.width - 14)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: "Rule Observatory"
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: parent.width
                        text: "Current policy, trigger and context · explain first · no polling"
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }

                Row {
                    id: evidenceRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        width: 128; height: 32; radius: 9
                        color: focusedEvidenceMouse.containsMouse
                            ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.16)
                            : root.theme.withAlpha(root.theme.text, 0.045)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.28)
                        Text { anchors.centerIn: parent; text: "Copy Selected Evidence"; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold }
                        MouseArea {
                            id: focusedEvidenceMouse
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.controller) root.controller.copyFocusedEvidence(root.selectedRule)
                        }
                    }
                    Rectangle {
                        width: 112; height: 32; radius: 9
                        color: fullEvidenceMouse.containsMouse
                            ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.16)
                            : root.theme.withAlpha(root.theme.text, 0.045)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.28)
                        Text { anchors.centerIn: parent; text: "Copy Evidence Pack"; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold }
                        MouseArea {
                            id: fullEvidenceMouse
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.controller) root.controller.copyEvidencePack()
                        }
                    }
                }
            }
        }

        Grid {
            width: parent.width
            columns: 2
            columnSpacing: 10
            rowSpacing: 8

            Repeater {
                model: root.cards
                delegate: Rectangle {
                    required property var modelData
                    width: Math.max(1, (root.width - 10) / 2)
                    height: 84
                    radius: 13
                    color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(modelData.position),
                                               root.selectedRule === modelData.key ? 0.86 : 0.74)
                    border.width: root.selectedRule === modelData.key ? 2 : 1
                    border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(modelData.position),
                                                       root.selectedRule === modelData.key ? 0.52 : 0.15)

                    Column {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 5
                        Row {
                            width: parent.width
                            spacing: 8
                            Text {
                                width: Math.max(1, parent.width - stateText.width - 8)
                                text: modelData.title
                                color: root.theme.wallpaperFrameAt(modelData.position)
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                                elide: Text.ElideRight
                            }
                            Text {
                                id: stateText
                                text: modelData.state
                                color: root.theme.drawer.text
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                        Text {
                            width: parent.width
                            text: modelData.detail
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectedRule = modelData.key
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: Math.max(260, root.height - 64 - 10 - 3 * 84 - 2 * 8 - 20)
            radius: 14
            color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.50), 0.70)
            border.width: 1
            border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.50), 0.13)

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                Row {
                    width: parent.width
                    height: Math.max(132, parent.height - contextBand.height - 10)
                    spacing: 10

                    Rectangle {
                        width: Math.max(1, parent.width * 0.43)
                        height: parent.height
                        radius: 12
                        color: root.theme.withAlpha(root.theme.text, 0.025)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.12)

                        Column {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 8
                            Row {
                                width: parent.width
                                Text {
                                    width: Math.max(1, parent.width - selectedState.width - 8)
                                    text: "CURRENT RULE CHAIN · " + String(root.selectedCard.title || "SYSTEM")
                                    color: root.theme.wallpaperCenterFrame
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.7
                                    elide: Text.ElideRight
                                }
                                Text {
                                    id: selectedState
                                    text: String(root.selectedCard.state || "")
                                    color: root.theme.drawer.text
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 8
                                    font.weight: Font.Bold
                                }
                            }
                            Repeater {
                                model: root.ruleSteps
                                delegate: Rectangle {
                                    required property var modelData
                                    width: parent.width
                                    height: 46
                                    radius: 9
                                    color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.48), 0.58)
                                    Row {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 8
                                        Rectangle {
                                            width: 50; height: 20; radius: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.10)
                                            Text { anchors.centerIn: parent; text: modelData.kind; color: root.theme.wallpaperCenterFrame; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; font.weight: Font.Bold }
                                        }
                                        Column {
                                            width: Math.max(1, parent.width - 58)
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 1
                                            Text { width: parent.width; text: modelData.title + "  ·  " + modelData.detail; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; elide: Text.ElideRight }
                                            Text { width: parent.width; text: "source: " + modelData.source; color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; elide: Text.ElideRight }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: Math.max(1, parent.width - (parent.width * 0.43) - 10)
                        height: parent.height
                        radius: 12
                        color: root.theme.withAlpha(root.theme.text, 0.025)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.12)

                        Column {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 7
                            Row {
                                width: parent.width
                                spacing: 6
                                Text {
                                    width: Math.max(1, parent.width - actionRow.width - 8)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "RECENT RULE TRACE"
                                    color: root.theme.wallpaperCenterFrame
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.7
                                }
                                Row {
                                    id: actionRow
                                    spacing: 5
                                    Repeater {
                                        model: root.actions
                                        delegate: Rectangle {
                                            required property var modelData
                                            width: Math.max(54, actionText.implicitWidth + 16)
                                            height: 24; radius: 7
                                            color: actionMouse.containsMouse
                                                ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.14)
                                                : root.theme.withAlpha(root.theme.text, 0.035)
                                            border.width: 1
                                            border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.16)
                                            Text { id: actionText; anchors.centerIn: parent; text: modelData.label; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 7 }
                                            MouseArea { id: actionMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(modelData.id) }
                                        }
                                    }
                                }
                            }

                            ListView {
                                width: parent.width
                                height: Math.max(1, parent.height - 33)
                                model: root.traceEvents
                                spacing: 4
                                clip: true
                                interactive: contentHeight > height
                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 42
                                    radius: 8
                                    color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.54), 0.54)
                                    Row {
                                        anchors.fill: parent
                                        anchors.margins: 7
                                        spacing: 8
                                        Text { width: 78; anchors.verticalCenter: parent.verticalCenter; text: root.eventTime(modelData); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7 }
                                        Column {
                                            width: Math.max(1, parent.width - 166)
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 1
                                            Text { width: parent.width; text: String(modelData.title || "Event") + (Number(modelData.count || 1) > 1 ? " ×" + Number(modelData.count || 1) : ""); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                            Text { width: parent.width; text: String(modelData.detail || ""); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; elide: Text.ElideRight }
                                        }
                                        Text { width: 72; anchors.verticalCenter: parent.verticalCenter; text: String(modelData.category || "event").toUpperCase(); color: root.theme.wallpaperFrameAt(0.70); font.family: root.theme.drawer.labelFont; font.pixelSize: 7; horizontalAlignment: Text.AlignRight }
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: root.traceEvents.length === 0
                                    text: "No relevant changes recorded in this session."
                                    color: root.theme.drawer.muted
                                    font.family: root.theme.drawer.labelFont
                                    font.pixelSize: 9
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: contextBand
                    width: parent.width
                    height: 96
                    radius: 11
                    color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.46), 0.56)
                    border.width: 1
                    border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.46), 0.11)

                    Row {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 16
                        Column {
                            width: Math.max(1, parent.width * 0.28)
                            spacing: 2
                            Text { text: "ACTIVE CONTEXT"; color: root.theme.wallpaperCenterFrame; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                            Text { width: parent.width; text: root.compact(root.focusedWindow ? root.focusedWindow.title : "", "No focused window"); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 9; elide: Text.ElideRight }
                            Text { width: parent.width; text: root.compact(root.focusedWindow ? root.focusedWindow.app_id : "", "Application unavailable"); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; elide: Text.ElideRight }
                        }
                        Column {
                            width: Math.max(1, parent.width * 0.16)
                            spacing: 2
                            Text { text: "WORKSPACE"; color: root.theme.wallpaperFrameAt(0.42); font.family: root.theme.drawer.labelFont; font.pixelSize: 7; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                            Text { text: root.workspaceLabel(); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 9 }
                            Text { text: root.compact(root.controller ? root.controller.outputName : "", "auto output"); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7 }
                        }
                        Column {
                            width: Math.max(1, parent.width * 0.27)
                            spacing: 2
                            Text { text: "MEDIA"; color: root.theme.wallpaperFrameAt(0.76); font.family: root.theme.drawer.labelFont; font.pixelSize: 7; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                            Text { width: parent.width; text: root.player ? root.compact(root.player.trackTitle, "Media source") : "No active media"; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 9; elide: Text.ElideRight }
                            Text { width: parent.width; text: root.player ? root.compact(root.player.trackArtist || root.player.identity, "MPRIS") : "—"; color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; elide: Text.ElideRight }
                        }
                        Column {
                            width: Math.max(1, parent.width * 0.24)
                            spacing: 2
                            Text { text: "MOST RELEVANT CHANGE"; color: root.theme.wallpaperFrameAt(0.88); font.family: root.theme.drawer.labelFont; font.pixelSize: 7; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                            Text { width: parent.width; text: root.latestRelevantEvent ? root.compact(root.latestRelevantEvent.title, "Event") : "No matching session change"; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 9; elide: Text.ElideRight }
                            Text { width: parent.width; text: root.latestRelevantEvent ? root.eventTime(root.latestRelevantEvent) + " · " + root.compact(root.latestRelevantEvent.category, "event") : "Select a subsystem to inspect its trace"; color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 7; elide: Text.ElideRight }
                        }
                    }
                }
            }
        }

        Text {
            visible: !!root.controller && root.controller.copyStatus.length > 0
            text: root.controller ? root.controller.copyStatus : ""
            color: root.theme.goldLight
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 8
        }
    }
}
