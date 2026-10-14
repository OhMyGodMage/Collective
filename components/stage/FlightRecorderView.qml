import QtQuick

// Raw session evidence surface backed by StageController's single capped event
// buffer. No persistence, timers or polling are introduced here.
Item {
    id: root

    property var controller
    property var theme
    property string filterCategory: "all"

    readonly property var categories: ["all", "shell", "stage", "search", "drawer", "game", "scene", "workspace", "window", "focus", "media", "notification"]
    readonly property var events: root.controller ? root.controller.eventsForCategory(root.filterCategory) : []

    function filterLabel(value) {
        const text = String(value || "all")
        return text === "all" ? "All" : text.charAt(0).toUpperCase() + text.slice(1)
    }

    function visibleEvents() {
        if (root.events.length === 0)
            return []
        let first = recorderList.indexAt(1, recorderList.contentY + 1)
        if (first < 0) first = 0
        let last = recorderList.indexAt(1, recorderList.contentY + recorderList.height - 1)
        if (last < first) last = Math.min(root.events.length - 1, first + 10)
        return root.events.slice(first, last + 1)
    }

    function copyVisible() {
        if (root.controller)
            root.controller.copyEvents(root.visibleEvents(), "Collective Flight Recorder · visible", "recorder visible")
    }
    function copyFiltered() {
        if (root.controller)
            root.controller.copyEvents(root.events, "Collective Flight Recorder · " + root.filterLabel(root.filterCategory), "recorder filtered")
    }
    function copySession() {
        if (root.controller)
            root.controller.copyEvents(root.controller.timelineEvents, "Collective Flight Recorder · full session", "recorder session")
    }

    Column {
        anchors.fill: parent
        spacing: 10

        Row {
            width: parent.width
            height: 42
            spacing: 8

            Column {
                width: Math.max(1, parent.width - copyRow.width - 12)
                spacing: 1
                Text {
                    text: "Shell Flight Recorder"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    text: (root.controller ? root.controller.timelineEvents.length : 0)
                        + " groups · " + (root.controller ? root.controller.observationCount(root.controller.timelineEvents) : 0)
                        + " observations · " + (root.controller ? root.controller.timelineLimit : 200)
                        + " group cap · session only · event-driven"
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                }
            }

            Row {
                id: copyRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater {
                    model: [
                        {label: "Copy visible", action: "visible"},
                        {label: "Copy filtered", action: "filtered"},
                        {label: "Copy session", action: "session"},
                        {label: "Diagnostic", action: "diagnostic"},
                        {label: "Evidence", action: "evidence"},
                        {label: "Clear", action: "clear"}
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        width: modelData.action === "diagnostic" ? 78 : modelData.action === "filtered" ? 92 : modelData.action === "evidence" ? 74 : 82
                        height: 29; radius: 9
                        color: copyMouse.containsMouse
                            ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.14)
                            : root.theme.withAlpha(root.theme.text, 0.04)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.border, 0.14)
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                        }
                        MouseArea {
                            id: copyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.controller) return
                                if (modelData.action === "visible") root.copyVisible()
                                else if (modelData.action === "filtered") root.copyFiltered()
                                else if (modelData.action === "session") root.copySession()
                                else if (modelData.action === "diagnostic") root.controller.copyDiagnosticReport()
                                else if (modelData.action === "evidence") root.controller.copyEvidencePack()
                                else root.controller.clearTimeline()
                            }
                        }
                    }
                }
            }
        }

        Row {
            width: parent.width
            height: 28
            spacing: 6
            Repeater {
                model: root.categories
                delegate: Rectangle {
                    required property string modelData
                    width: Math.max(54, filterText.implicitWidth + 18)
                    height: 25; radius: 8
                    color: root.filterCategory === modelData
                        ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.14)
                        : filterMouse.containsMouse
                            ? root.theme.withAlpha(root.theme.text, 0.055)
                            : "transparent"
                    border.width: root.filterCategory === modelData ? 1 : 0
                    border.color: root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.34)
                    Text {
                        id: filterText
                        anchors.centerIn: parent
                        text: root.filterLabel(modelData)
                        color: root.filterCategory === modelData ? root.theme.wallpaperCenterFrame : root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                    }
                    MouseArea {
                        id: filterMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.filterCategory = modelData
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !!root.controller && root.controller.copyStatus.length > 0
                text: root.controller ? root.controller.copyStatus : ""
                color: root.theme.goldLight
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 8
            }
        }

        ListView {
            id: recorderList
            width: parent.width
            height: Math.max(1, parent.height - 90)
            model: root.events
            spacing: 5
            clip: true
            interactive: contentHeight > height

            delegate: Rectangle {
                required property var modelData
                width: recorderList.width
                height: 54
                radius: 11
                color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.48), 0.74)
                border.width: 1
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.48), 0.12)

                Row {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 10
                    Text {
                        width: 34
                        anchors.verticalCenter: parent.verticalCenter
                        text: "#" + String(modelData.sequence || 0)
                        color: root.theme.wallpaperCenterFrame
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Column {
                        width: Math.max(1, parent.width - 248)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: String(modelData.title || "Event") + (Number(modelData.count || 1) > 1 ? " ×" + Number(modelData.count || 1) : "")
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: String(modelData.detail || "") + (modelData.key ? "  ·  " + String(modelData.key) : "")
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        width: 92
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(modelData.category || "event").toUpperCase()
                        color: root.theme.drawer.muted
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignRight
                    }
                    Text {
                        width: 92
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatTime(new Date(Number(modelData.timestamp || 0)), "hh:mm:ss AP")
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.events.length === 0
                text: "No recorder events match this filter."
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
            }
        }
    }
}
