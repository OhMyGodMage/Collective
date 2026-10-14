import QtQuick
import QtQuick.Controls
import "../services"
import "../services/RuntimeStore.js" as Policy

// Collective v4.0.1 Lab: controlled experimentation and qualification surface.
// Stable preferences remain normal shell settings; Lab owns previews, evidence
// and experimental policy without silently promoting candidates into truth.
DrawerPage {
    id: root
    objectName: "configurationLab"

    readonly property var settings: theme ? theme.settings : null
    property string section: "presentation"
    property var applied: Policy.defaults()
    property var candidate: Policy.defaults()
    property bool pending: false
    property string message: ""
    property int previewSeconds: 0
    property string animationSearch: ""
    property string animationFilter: "all"
    // Collective v4.0.1 Lab close transaction: restore a compositor preview before
    // retracting the shared drawer, so the Niri reload cannot race the Hub origin.
    property bool closePending: false

    readonly property bool previewActive: previewSeconds > 0
    readonly property bool dirty: !Policy.equal(applied, candidate)
    readonly property bool conflicted: !!settings && !Policy.equal(applied, settings.attentionPolicy)
    readonly property var presentationOptions: [
        {key: "suppressLowPriority", title: "Quiet background attention",
            detail: "Direct actions and urgent events still appear", icon: "󰂛"},
        {key: "reduceMotion", title: "Reduce attention motion",
            detail: "Static feedback; quiet focus and workspace travel", icon: "󰑓"}
    ]
    readonly property var guardianOptions: [
        {key: "gamingPowerProfileIntent", title: "Power profile intention",
            detail: "Saved intention only; does not change the profile", icon: "󰖙"},
        {key: "gamingVrrIntent", title: "VRR intention",
            detail: "Saved intention only; does not change the display", icon: "󰍹"},
        {key: "gamingSuspendAiIntent", title: "Background AI intention",
            detail: "Saved intention only; does not stop any process", icon: "󰚩"}
    ]
    readonly property var filteredAnimations: {
        const source = animationController.profiles || []
        const q = root.animationSearch.trim().toLowerCase()
        return source.filter(item => {
            const status = String(item.status || "experimental")
            if (root.animationFilter === "featured" && !item.featured) return false
            if (root.animationFilter === "experimental" && status !== "experimental") return false
            if (root.animationFilter === "qualified" && status !== "qualified") return false
            if (root.animationFilter === "rejected" && status !== "rejected") return false
            if (!q) return true
            const haystack = [item.id, item.title, item.author, item.description,
                item.source, item.license, (item.tags || []).join(" "), status].join(" ").toLowerCase()
            return haystack.indexOf(q) >= 0
        })
    }
    readonly property var selectedAnimation: {
        const source = animationController.profiles || []
        for (let i = 0; i < source.length; ++i)
            if (source[i].id === animationController.candidateProfile) return source[i]
        return null
    }

    AnimationController { id: animationController }

    function stopPreview() {
        previewTimer.stop()
        previewSeconds = 0
        if (settings)
            settings.attentionPreview = null
    }
    function resetCandidate() {
        if (pending)
            return
        stopPreview()
        applied = Policy.copy(settings ? settings.attentionPolicy : null)
        candidate = Policy.copy(applied)
        message = ""
    }
    function toggle(key) {
        const next = Policy.copy(candidate)
        next[key] = !next[key]
        candidate = next
        if (previewActive && settings)
            settings.attentionPreview = Policy.copy(candidate)
    }
    function startPreview() {
        if (!settings || pending || conflicted)
            return
        settings.attentionPreview = Policy.copy(candidate)
        previewSeconds = 20
        message = "Previewing candidate presentation for 20 seconds"
        previewTimer.restart()
    }
    function applyCandidate() {
        if (!settings || pending || !dirty || conflicted)
            return
        stopPreview()
        pending = true
        message = "Saving…"
        if (!settings.writeGlobalSettings("attention", Policy.copy(candidate))) {
            pending = false
            message = settings.settingsWriteError || "Settings could not be saved"
        }
    }
    function cycleAnimationFilter() {
        const order = ["all", "featured", "experimental", "qualified", "rejected"]
        const index = order.indexOf(root.animationFilter)
        root.animationFilter = order[(index + 1) % order.length]
    }
    function animationFilterLabel() {
        return root.animationFilter === "featured" ? "Featured"
            : root.animationFilter === "experimental" ? "Experimental"
            : root.animationFilter === "qualified" ? "Qualified"
            : root.animationFilter === "rejected" ? "Rejected" : "All"
    }
    function finishLabClose() {
        root.closePending = false
        closeDelay.restart()
    }
    function requestLabClose() {
        root.stopPreview()
        if (animationController.previewActive) {
            root.closePending = true
            if (!animationController.revertPreview()) {
                root.closePending = false
                root.message = "Preview restore is busy · Lab kept open"
            }
            return
        }
        root.finishLabClose()
    }

    onVisibleChanged: {
        if (visible) {
            resetCandidate()
            animationController.refresh(true)
        } else {
            stopPreview()
            if (animationController.previewActive)
                animationController.revertPreview()
        }
    }

    Timer {
        id: closeDelay
        interval: 120
        repeat: false
        onTriggered: root.closeRequested()
    }

    Timer {
        id: previewTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.previewSeconds--
            if (root.previewSeconds <= 0) {
                root.stopPreview()
                root.message = "Preview ended · saved policy restored"
            }
        }
    }

    Connections {
        target: root.settings
        function onSettingsWriteFinished(section, success) {
            if (section !== "attention" || !root.pending)
                return
            root.pending = false
            if (success) {
                root.applied = Policy.copy(root.candidate)
                root.message = "Saved · presentation policies are persistent"
                root.theme.showOsd("policy", root.theme.drawer.icons.check,
                    "Presentation policies saved", -1, root.theme.popoutHost.originCenter)
            } else {
                root.message = root.settings.settingsWriteError || "Settings could not be saved"
                root.theme.showOsd("error", root.theme.drawer.icons.warning,
                    "Policy save failed", -1, root.theme.popoutHost.originCenter)
            }
        }
    }

    Connections {
        target: animationController
        function onOperationFinished(operation, success, detail) {
            if (root.closePending && operation === "revert-preview") {
                if (success) {
                    root.finishLabClose()
                } else {
                    root.closePending = false
                    root.message = detail || "Preview restore failed · Lab kept open"
                }
                return
            }
            if (!root.visible)
                return
            root.message = detail
            if (!success)
                root.theme.showOsd("error", root.theme.drawer.icons.warning,
                    "Animation Lab · " + detail, -1, root.theme.popoutHost.originCenter)
            else if (operation === "apply")
                root.theme.showOsd("policy", root.theme.drawer.icons.check,
                    "Window animation applied", -1, root.theme.popoutHost.originCenter)
        }
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        title: "Collective Lab"
        iconText: root.theme.drawer.icons.settings
        subtitle: "Experiment · preview · qualify · " + root.theme.sceneLabel(root.theme.sceneMode)
        onCloseClicked: root.requestLabClose()
    }

    Row {
        width: parent.width
        spacing: root.theme.drawer.smallGap
        Repeater {
            model: [
                {id: "presentation", text: "Presentation", icon: root.theme.drawer.icons.settings},
                {id: "animations", text: "Animations", icon: root.theme.drawer.icons.preview},
                {id: "scenes", text: "Scenes", icon: root.theme.drawer.icons.normal},
                {id: "stage", text: "Stage", icon: root.theme.drawer.icons.workspace},
                {id: "experimental", text: "Experimental", icon: root.theme.drawer.icons.warning}
            ]
            delegate: ActionTile {
                required property var modelData
                width: (root.width - 4 * root.theme.drawer.smallGap) / 5
                height: 34
                theme: root.theme
                horizontal: true
                text: modelData.text
                iconText: modelData.icon
                checked: root.section === modelData.id
                showCheck: false
                onClicked: root.section = modelData.id
            }
        }
    }

    DepthSection {
        visible: root.section === "stage"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Collective Stage"
        summary: "A place for windows, workspaces and music"
        ActionTile {
            width: parent.width; height: 40; theme: root.theme; horizontal: true
            text: "Enable Stage"; checked: !!root.settings && root.settings.stageEnabled
            iconText: root.theme.drawer.icons.workspace
            enabled: !!root.settings && !root.settings.settingsWriting
            onClicked: root.settings.writeGlobalSetting("stage", "enabled", !root.settings.stageEnabled)
        }
        ActionTile {
            width: parent.width; height: 40; theme: root.theme; horizontal: true
            text: "Start in Diorama"; checked: !!root.settings && root.settings.stageStartView === "diorama"
            iconText: root.theme.drawer.icons.window
            enabled: !!root.settings && !root.settings.settingsWriting
            onClicked: root.settings.writeGlobalSetting("stage", "startView", checked ? "home" : "diorama")
        }
        Text {
            width: parent.width; wrapMode: Text.WordWrap
            text: "Stage uses app identities and your real Niri layout. Window video previews are unavailable on this runtime. Native Overview remains on Mod+Tab."
            color: root.theme.drawer.muted; font.pixelSize: 12
        }
        Text {
            width: parent.width; wrapMode: Text.WordWrap
            text: root.settings ? root.settings.settingsWriteError : ""
            visible: text.length > 0; color: root.theme.drawer.danger; font.pixelSize: 12
        }
        ActionTile {
            width: parent.width; height: 40; theme: root.theme; horizontal: true
            text: "Open Stage"; iconText: root.theme.drawer.icons.preview
            enabled: !!root.settings && root.settings.stageEnabled
            onClicked: root.theme.openStage("")
        }
    }

    DepthSection {
        visible: root.section === "presentation"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Effective behavior"
        summary: root.theme.sceneController
            ? root.theme.sceneController.sceneLabel(root.theme.sceneMode) + " scene"
            : root.theme.sceneLabel(root.theme.sceneMode)
        Text {
            width: parent.width
            text: root.theme.sceneController
                ? root.theme.sceneController.sceneExplanation(root.theme.sceneMode)
                : "Scene defaults combine with the global preferences below."
            wrapMode: Text.WordWrap
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 11
        }
    }

    DepthSection {
        visible: root.section === "presentation"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 1
        label: "Presentation policies"
        summary: root.dirty ? "Review candidate differences" : "No differences"
        dividerVisible: true
        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: root.presentationOptions
                delegate: Column {
                    required property var modelData
                    width: parent.width
                    spacing: 3
                    QuickToggle {
                        width: parent.width
                        theme: root.theme
                        objectName: "lab-" + modelData.key
                        text: modelData.title
                        detail: modelData.detail
                        iconText: modelData.icon
                        checked: !!root.candidate[modelData.key]
                        enabled: !root.pending
                        onClicked: root.toggle(modelData.key)
                    }
                    Text {
                        x: 12
                        width: parent.width - 24
                        text: "Current " + (root.applied[modelData.key] ? "On" : "Off")
                            + "   →   Candidate " + (root.candidate[modelData.key] ? "On" : "Off")
                            + (root.applied[modelData.key] !== root.candidate[modelData.key] ? "   ·   Changed" : "   ·   Unchanged")
                        color: root.applied[modelData.key] !== root.candidate[modelData.key]
                            ? root.theme.drawer.accent : root.theme.drawer.muted
                        font.pixelSize: 10
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    DepthSection {
        visible: root.section === "animations"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Niri animation safety"
        summary: animationController.previewActive
            ? "Preview · " + animationController.previewRemaining + "s"
            : animationController.drift ? "External change detected"
            : animationController.configValid ? "Validated · rollback ready" : "Validation required"
        Column {
            width: parent.width
            spacing: 4
            Text {
                width: parent.width
                text: "Current " + animationController.currentProfile
                    + (animationController.previewActive ? "   ·   Preview " + animationController.previewProfile : "")
                color: animationController.drift ? root.theme.drawer.accent : root.theme.drawer.text
                font.pixelSize: 11
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: "Niri " + animationController.niriVersion
                    + " · library " + animationController.sourceRevision.slice(0, 12)
                color: root.theme.drawer.muted
                font.pixelSize: 9
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: animationController.drift
                text: "The active include changed outside Lab. Collective will not overwrite it until you reconcile the external change."
                color: root.theme.drawer.accent
                wrapMode: Text.WordWrap
                font.pixelSize: 10
            }
        }
    }

    DepthSection {
        visible: root.section === "animations"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 1
        label: "Animation library"
        summary: root.filteredAnimations.length + " / " + animationController.profiles.length + " profiles"
        dividerVisible: true
        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Row {
                width: parent.width
                spacing: root.theme.drawer.smallGap
                TextField {
                    id: animationSearchField
                    width: parent.width - 126
                    height: 34
                    placeholderText: "Search animation, author, trait…"
                    text: root.animationSearch
                    color: root.theme.drawer.text
                    placeholderTextColor: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 11
                    onTextChanged: root.animationSearch = text
                    background: Rectangle {
                        radius: root.theme.drawer.radius
                        color: root.theme.drawer.surface
                        border.width: animationSearchField.activeFocus ? 1 : 0
                        border.color: root.theme.drawer.accent
                    }
                }
                ActionTile {
                    width: 118
                    height: 34
                    theme: root.theme
                    horizontal: true
                    text: root.animationFilterLabel()
                    iconText: root.theme.drawer.icons.settings
                    onClicked: root.cycleAnimationFilter()
                }
            }

            Rectangle {
                width: parent.width
                height: 274
                radius: root.theme.drawer.radius
                color: root.theme.drawer.surface
                clip: true
                ListView {
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
                    spacing: 3
                    model: root.filteredAnimations
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: 56
                        radius: root.theme.drawer.radius
                        readonly property bool selected: animationController.candidateProfile === modelData.id
                        color: selected ? root.theme.drawer.selected : mouse.containsMouse ? root.theme.drawer.hover : "transparent"
                        border.width: selected ? 1 : 0
                        border.color: root.theme.drawer.accent
                        opacity: modelData.valid === false ? 0.48 : 1
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: statusText.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width
                                text: (modelData.featured ? "★ " : "") + modelData.title
                                color: root.theme.drawer.text
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: modelData.valid === false ? "Unsupported by validated Niri · " + modelData.author
                                    : modelData.description + " · " + modelData.author
                                color: root.theme.drawer.muted
                                font.family: root.theme.drawer.labelFont
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            id: statusText
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.status
                            color: modelData.status === "qualified" ? root.theme.drawer.accent : root.theme.drawer.muted
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: modelData.valid === false ? Qt.ArrowCursor : Qt.PointingHandCursor
                            enabled: modelData.valid !== false && !animationController.busy && !animationController.previewActive
                            onClicked: animationController.candidateProfile = modelData.id
                        }
                    }
                }
            }
        }
    }

    DepthSection {
        visible: root.section === "animations"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 2
        label: "Candidate"
        summary: root.selectedAnimation ? root.selectedAnimation.title : "Select an animation"
        dividerVisible: true
        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Text {
                width: parent.width
                text: root.selectedAnimation
                    ? "Source " + root.selectedAnimation.source + " · " + root.selectedAnimation.author
                        + (root.selectedAnimation.license ? " · " + root.selectedAnimation.license : "")
                        + " · " + root.selectedAnimation.status
                    : ""
                color: root.theme.drawer.muted
                font.pixelSize: 10
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: root.selectedAnimation && root.selectedAnimation.tags
                    ? "Traits · " + root.selectedAnimation.tags.join(" · ")
                    : ""
                visible: text.length > 0
                color: root.theme.drawer.muted
                font.pixelSize: 9
                elide: Text.ElideRight
            }
            Row {
                width: parent.width
                spacing: root.theme.drawer.smallGap
                ActionTile {
                    width: (parent.width - 3 * parent.spacing) / 4
                    theme: root.theme; horizontal: true
                    text: animationController.previewActive ? "Restore" : "Preview 20s"
                    iconText: root.theme.drawer.icons.preview
                    checked: animationController.previewActive
                    showCheck: animationController.previewActive
                    enabled: !animationController.busy && !animationController.drift && !!root.selectedAnimation && root.selectedAnimation.valid !== false
                    onClicked: animationController.previewActive
                        ? animationController.revertPreview()
                        : animationController.preview(animationController.candidateProfile)
                }
                ActionTile {
                    width: (parent.width - 3 * parent.spacing) / 4
                    theme: root.theme; horizontal: true
                    text: "Test"
                    iconText: root.theme.drawer.icons.normal
                    enabled: !animationController.busy
                    onClicked: animationController.testWindow()
                }
                ActionTile {
                    width: (parent.width - 3 * parent.spacing) / 4
                    theme: root.theme; horizontal: true
                    text: "Revert"
                    iconText: root.theme.drawer.icons.repeat
                    enabled: !animationController.busy
                    onClicked: {
                        if (animationController.previewActive)
                            animationController.revertPreview()
                        else
                            animationController.candidateProfile = animationController.currentProfile
                    }
                }
                ActionTile {
                    width: (parent.width - 3 * parent.spacing) / 4
                    theme: root.theme; horizontal: true
                    text: animationController.busy ? "Working…" : "Apply"
                    iconText: root.theme.drawer.icons.check
                    enabled: !animationController.busy && !animationController.drift
                        && animationController.candidateProfile !== animationController.currentProfile
                        && !!root.selectedAnimation && root.selectedAnimation.valid !== false
                    onClicked: animationController.apply(animationController.candidateProfile)
                }
            }
            Row {
                width: parent.width
                spacing: root.theme.drawer.smallGap
                visible: !!root.selectedAnimation && animationController.candidateProfile !== "baseline"
                ActionTile {
                    width: (parent.width - 2 * parent.spacing) / 3
                    height: 32; theme: root.theme; horizontal: true
                    text: "Mark tested"; iconText: root.theme.drawer.icons.preview
                    enabled: !animationController.busy
                    onClicked: animationController.qualify(animationController.candidateProfile, "tested")
                }
                ActionTile {
                    width: (parent.width - 2 * parent.spacing) / 3
                    height: 32; theme: root.theme; horizontal: true
                    text: "Qualify"; iconText: root.theme.drawer.icons.check
                    enabled: !animationController.busy && !!root.selectedAnimation && root.selectedAnimation.valid !== false
                    onClicked: animationController.qualify(animationController.candidateProfile, "qualified")
                }
                ActionTile {
                    width: (parent.width - 2 * parent.spacing) / 3
                    height: 32; theme: root.theme; horizontal: true
                    text: "Reject"; iconText: root.theme.drawer.icons.warning
                    enabled: !animationController.busy
                    onClicked: animationController.qualify(animationController.candidateProfile, "rejected")
                }
            }
        }
    }

    DepthSection {
        visible: root.section === "scenes"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Scene animation profiles"
        summary: "Visible groundwork · automation disabled"
        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: [
                    {scene: "Normal", profile: "Collective Baseline", detail: "Balanced profile will graduate from qualified Lab candidates."},
                    {scene: "Focus", profile: "Collective Baseline", detail: "Restrained motion target; no automatic mutation yet."},
                    {scene: "Gaming", profile: "Collective Baseline", detail: "Minimal motion target; performance acceptance required."},
                    {scene: "Media", profile: "Collective Baseline", detail: "Cinematic profile target; remains presentation-only."}
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: parent.width
                    height: 54
                    radius: root.theme.drawer.radius
                    color: root.theme.drawer.surface
                    Row {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10
                        Column {
                            width: 92
                            Text { text: modelData.scene; color: root.theme.drawer.text; font.pixelSize: 11; font.weight: Font.DemiBold }
                            Text { text: modelData.profile; color: root.theme.drawer.accent; font.pixelSize: 9; elide: Text.ElideRight; width: parent.width }
                        }
                        Text {
                            width: parent.width - 102
                            text: modelData.detail
                            color: root.theme.drawer.muted
                            wrapMode: Text.WordWrap
                            font.pixelSize: 9
                        }
                    }
                }
            }
            Text {
                width: parent.width
                text: "Scene → Collective profile → qualified implementation. Upstream shader names are deliberately not baked into SceneController."
                color: root.theme.drawer.muted
                wrapMode: Text.WordWrap
                font.pixelSize: 10
            }
        }
    }

    DepthSection {
        visible: root.section === "experimental"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 0
        label: "Gaming Guardian · future"
        summary: "Saved intentions · no operational effect"
        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: root.guardianOptions
                delegate: Column {
                    required property var modelData
                    width: parent.width
                    spacing: 3
                    QuickToggle {
                        width: parent.width; theme: root.theme
                        objectName: "lab-" + modelData.key
                        text: modelData.title; detail: modelData.detail; iconText: modelData.icon
                        checked: !!root.candidate[modelData.key]
                        enabled: !root.pending
                        onClicked: root.toggle(modelData.key)
                    }
                    Text {
                        x: 12; width: parent.width - 24
                        text: "Current " + (root.applied[modelData.key] ? "On" : "Off")
                            + "   →   Candidate " + (root.candidate[modelData.key] ? "On" : "Off")
                        color: root.applied[modelData.key] !== root.candidate[modelData.key]
                            ? root.theme.drawer.accent : root.theme.drawer.muted
                        font.pixelSize: 10; elide: Text.ElideRight
                    }
                }
            }
        }
    }

    DepthSection {
        visible: root.section === "experimental"
        width: parent.width
        theme: root.theme
        sceneProgress: root.sceneProgress
        depthIndex: 1
        label: "Research boundary"
        summary: "Interesting · intentionally not operational"
        dividerVisible: true
        Column {
            width: parent.width
            spacing: 7
            Text { width: parent.width; text: "Contextual per-app animation · waiting for a deterministic, race-free selector."; color: root.theme.drawer.muted; wrapMode: Text.WordWrap; font.pixelSize: 10 }
            Text { width: parent.width; text: "Wallpaper-derived shader parameters · future; wallpaper may inform colour, not behavior."; color: root.theme.drawer.muted; wrapMode: Text.WordWrap; font.pixelSize: 10 }
            Text { width: parent.width; text: "Scene animation automation · disabled until profiles are qualified at high refresh and gaming acceptance points."; color: root.theme.drawer.muted; wrapMode: Text.WordWrap; font.pixelSize: 10 }
            ActionTile {
                width: parent.width; height: 34; theme: root.theme; horizontal: true
                text: animationController.busy ? "Checking compatibility…" : "Recheck installed animation library"
                iconText: root.theme.drawer.icons.repeat
                enabled: !animationController.busy && !animationController.previewActive
                onClicked: animationController.recheckLibrary()
            }
        }
    }

    Text {
        width: parent.width
        visible: text.length > 0
        wrapMode: Text.WordWrap
        color: root.conflicted || animationController.error.length > 0 ? root.theme.drawer.accent : root.theme.drawer.muted
        font.pixelSize: 10
        text: root.conflicted
            ? "Settings changed elsewhere. Revert to load the current policy before editing."
            : animationController.error.length > 0 ? animationController.error : root.message
    }

    Row {
        visible: root.section === "presentation" || root.section === "experimental"
        width: parent.width
        spacing: root.theme.drawer.smallGap
        ActionTile {
            width: (parent.width - 2 * parent.spacing) / 3
            theme: root.theme; horizontal: true
            text: "Revert"; iconText: root.theme.drawer.icons.repeat
            enabled: !root.pending
            onClicked: root.resetCandidate()
        }
        ActionTile {
            width: (parent.width - 2 * parent.spacing) / 3
            theme: root.theme; horizontal: true
            text: root.previewActive ? "Preview " + root.previewSeconds + "s" : "Preview 20s"
            iconText: root.theme.drawer.icons.preview
            checked: root.previewActive; showCheck: root.previewActive
            enabled: !root.pending && !root.conflicted
            onClicked: root.previewActive ? root.stopPreview() : root.startPreview()
        }
        ActionTile {
            width: (parent.width - 2 * parent.spacing) / 3
            theme: root.theme; horizontal: true
            text: root.pending ? "Saving…" : "Apply"; iconText: root.theme.drawer.icons.check
            enabled: root.dirty && !root.pending && !root.conflicted
            onClicked: root.applyCandidate()
        }
    }
}
