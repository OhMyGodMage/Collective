import QtQuick
import Quickshell.Services.Pipewire
import "../components"

DrawerPage {
    id: root
    scrollEnabled: true
    scrollFadeEnabled: true
    scrollIndicatorEnabled: true
    objectName: "audioPanel"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    // Keep explicit typed snapshots of the PipeWire graph. Collect audio
    // streams first, bind them, then classify playback vs capture.
    property var streamNodes: []
    property var linkGroups: []

    readonly property var playbackStreams: root.streamNodes.filter(node =>
        root.isPlaybackStream(node))
    readonly property var captureLinks: root.linkGroups.filter(group =>
        group && group.target && group.target.isStream && group.target.isSink)
    readonly property var activeCaptureLinks: root.captureLinks.filter(group =>
        group && group.state === PwLinkState.Active)
    readonly property var captureStreams: {
        const result = []
        const seen = new Set()
        for (const group of root.activeCaptureLinks) {
            const node = group ? group.target : null
            if (!node || seen.has(node.id))
                continue
            seen.add(node.id)
            result.push(node)
        }
        return result
    }

    property bool outputPickerOpen: false
    property bool inputPickerOpen: false
    signal requestFullMixer()

    PwObjectTracker {
        objects: [root.sink, root.source].concat(root.streamNodes).filter(node => !!node)
    }
    PwObjectTracker { objects: root.linkGroups }

    function streamTypeName(node) {
        if (!node)
            return ""
        try {
            return String(PwNodeType.toString(node.type) || "")
        } catch (error) {
            return ""
        }
    }

    function streamMediaClass(node) {
        if (!node)
            return ""
        try {
            const props = node.properties || ({})
            return String(props["media.class"] || "")
        } catch (error) {
            return ""
        }
    }

    function isPlaybackStream(node) {
        if (!node || !node.isStream || !node.audio)
            return false

        // Quickshell's PwNode.type is a flag set, not the literal media.class.
        const typeName = root.streamTypeName(node).toLowerCase()
        if (typeName === "audiooutstream")
            return true
        if (typeName === "audioinstream")
            return false

        // Bound PipeWire properties are the next strongest source of truth.
        const mediaClass = root.streamMediaClass(node).toLowerCase()
        if (mediaClass === "stream/output/audio")
            return true
        if (mediaClass === "stream/input/audio")
            return false

        // Quickshell defines AudioOutStream as Audio | Sink | Stream and
        // AudioInStream as Audio | Source | Stream. Prefer showing an
        // incompletely classified stream over silently hiding it.
        return !node.isSink
    }

    function refreshPipewireGraph() {
        const nodes = Pipewire.nodes && Pipewire.nodes.values ? Pipewire.nodes.values : []
        const links = Pipewire.linkGroups && Pipewire.linkGroups.values ? Pipewire.linkGroups.values : []
        root.streamNodes = nodes.filter(node => node && node.isStream && node.audio)
        root.linkGroups = links.filter(group => !!group)
    }

    Component.onCompleted: {
        root.refreshPipewireGraph()
        Qt.callLater(() => root.refreshPipewireGraph())
    }

    Connections {
        target: Pipewire
        function onReadyChanged() {
            if (Pipewire.ready)
                root.refreshPipewireGraph()
        }
    }

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { root.refreshPipewireGraph() }
    }

    Connections {
        target: Pipewire.linkGroups
        function onValuesChanged() { root.refreshPipewireGraph() }
    }

    function nodeLabel(node) {
        return node ? node.description || node.nickname || node.name || "Audio device" : "No device available"
    }

    function streamLabel(node) {
        if (!node)
            return "Application"
        const props = node.properties || {}
        return String(props["application.name"]
            || props["application.process.binary"]
            || node.description || node.nickname || node.name || "Application")
    }

    function streamDetail(node) {
        if (!node)
            return ""
        const props = node.properties || {}
        return String(props["media.name"] || props["media.title"] || "Using microphone")
    }

    function hardwareNodes(output) {
        return Pipewire.nodes.values.filter(node =>
            node && node.audio && !node.isStream && node.isSink === output)
    }

    function cycleNode(output) {
        const nodes = root.hardwareNodes(output)
        if (nodes.length < 2)
            return
        const current = output ? root.sink : root.source
        let index = nodes.indexOf(current)
        if (index < 0)
            index = -1
        root.selectNode(nodes[(index + 1) % nodes.length], output)
    }

    function selectNode(node, output) {
        if (!node)
            return
        if (output)
            Pipewire.preferredDefaultAudioSink = node
        else
            Pipewire.preferredDefaultAudioSource = node
        if (output)
            root.outputPickerOpen = false
        else
            root.inputPickerOpen = false
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        title: "Audio"
        subtitle: root.playbackStreams.length > 0
            ? root.playbackStreams.length + " application stream" + (root.playbackStreams.length === 1 ? "" : "s")
            : Pipewire.ready
                ? "No playback applications detected"
                : "Discovering PipeWire streams…"
        iconText: theme.drawer.icons.audio
        onCloseClicked: root.closeRequested()
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        label: "Current route"
        iconText: root.theme.drawer.icons.route
        summary: root.nodeLabel(root.sink)

        AudioControlRow {
            width: parent.width
            theme: root.theme
            title: "Output"
            objectName: "audioOutput"
            detail: root.nodeLabel(root.sink)
            deviceCount: root.hardwareNodes(true).length
            devicePresent: !!root.sink
            available: !!root.sink && root.sink.ready && !!root.sink.audio
            value: available ? root.sink.audio.volume : 0
            muted: available && root.sink.audio.muted
            pickerOpen: root.outputPickerOpen
            onValueEdited: value => { if (available) root.sink.audio.volume = value }
            onCycleRequested: root.cycleNode(true)
            onMuteToggled: { if (available) root.sink.audio.muted = !root.sink.audio.muted }
            onDeviceClicked: {
                root.outputPickerOpen = !root.outputPickerOpen
                if (root.outputPickerOpen) root.inputPickerOpen = false
            }
        }

        DevicePicker {
            width: parent.width
            theme: root.theme
            visible: root.outputPickerOpen
            devices: root.hardwareNodes(true)
            currentDevice: root.sink
            onDeviceChosen: device => root.selectNode(device, true)
        }

        AudioControlRow {
            width: parent.width
            theme: root.theme
            title: "Input"
            objectName: "audioInput"
            iconText: theme.drawer.icons.mic
            mutedIcon: theme.drawer.icons.micMuted
            detail: root.nodeLabel(root.source)
            deviceCount: root.hardwareNodes(false).length
            devicePresent: !!root.source
            available: !!root.source && root.source.ready && !!root.source.audio
            value: available ? root.source.audio.volume : 0
            muted: available && root.source.audio.muted
            pickerOpen: root.inputPickerOpen
            onValueEdited: value => { if (available) root.source.audio.volume = value }
            onCycleRequested: root.cycleNode(false)
            onMuteToggled: { if (available) root.source.audio.muted = !root.source.audio.muted }
            onDeviceClicked: {
                root.inputPickerOpen = !root.inputPickerOpen
                if (root.inputPickerOpen) root.outputPickerOpen = false
            }
        }

        DevicePicker {
            width: parent.width
            theme: root.theme
            visible: root.inputPickerOpen
            devices: root.hardwareNodes(false)
            currentDevice: root.source
            onDeviceChosen: device => root.selectNode(device, false)
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 1
        width: parent.width
        theme: root.theme
        label: "Applications"
        summary: "Independent playback volume"
        dividerVisible: true

        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            Text {
                width: parent.width
                visible: root.playbackStreams.length === 0
                text: Pipewire.ready
                    ? "No application playback streams detected"
                    : "Discovering application playback streams…"
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.playbackStreams
                delegate: StreamControlRow {
                    required property var modelData
                    width: parent.width
                    theme: root.theme
                    node: modelData
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 2
        width: parent.width
        theme: root.theme
        visible: root.captureStreams.length > 0
        label: "Microphone use"
        summary: root.captureStreams.length + " capturing application"
            + (root.captureStreams.length === 1 ? "" : "s")
        dividerVisible: true

        Column {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            Repeater {
                model: root.captureStreams
                delegate: Item {
                    required property var modelData
                    width: parent.width
                    height: captureRow.implicitHeight

                    PwObjectTracker { objects: modelData ? [modelData] : [] }

                    ActivityRow {
                        id: captureRow
                        anchors.fill: parent
                        theme: root.theme
                        iconText: root.theme.drawer.icons.mic
                        titleText: root.streamLabel(modelData)
                        detailText: root.streamDetail(modelData)
                        accent: true
                        interactive: false
                    }
                }
            }
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 3
        width: parent.width
        theme: root.theme
        label: "Deeper control"
        summary: "PipeWire mixer"
        dividerVisible: true

        ActionTile {
            width: parent.width
            theme: root.theme
            horizontal: true
            text: "Open full mixer"
            iconText: theme.drawer.icons.settings
            onClicked: root.requestFullMixer()
        }
    }
}
