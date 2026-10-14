import QtQuick

Item {
    id: root

    property var controller
    property var theme
    property string filterCategory: "all"

    readonly property var categories: ["all", "workspace", "window", "focus", "media", "scene", "stage", "search", "drawer", "game", "shell", "notification"]
    readonly property var events: root.controller ? root.controller.eventsForCategory(root.filterCategory) : []

    function categoryPosition(category) {
        const value = String(category || "")
        return value === "workspace" ? 0.24
            : value === "window" || value === "focus" ? 0.34
            : value === "game" ? 0.46
            : value === "media" ? 0.78
            : value === "scene" ? 0.62
            : value === "stage" ? 0.48
            : value === "search" ? 0.56
            : value === "drawer" ? 0.42
            : value === "notification" ? 0.70
            : value === "shell" ? 0.88
            : 0.40
    }

    function filterLabel(value) {
        const text = String(value || "all")
        return text === "all" ? "All" : text.charAt(0).toUpperCase() + text.slice(1)
    }

    function visibleEvents() {
        if (root.events.length === 0)
            return []
        let first = timelineList.indexAt(1, timelineList.contentY + 1)
        if (first < 0) first = 0
        let last = timelineList.indexAt(1, timelineList.contentY + timelineList.height - 1)
        if (last < first) last = Math.min(root.events.length - 1, first + 9)
        return root.events.slice(first, last + 1)
    }

    function copyVisible() {
        if (root.controller)
            root.controller.copyEvents(root.visibleEvents(), "Collective Timeline · visible", "timeline visible")
    }
    function copyFiltered() {
        if (root.controller)
            root.controller.copyEvents(root.events, "Collective Timeline · " + root.filterLabel(root.filterCategory), "timeline filtered")
    }
    function copySession() {
        if (root.controller)
            root.controller.copyEvents(root.controller.timelineEvents, "Collective Timeline · full session", "timeline session")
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
                    text: "Interactive Timeline"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    text: root.events.length + " visible groups · "
                        + (root.controller ? root.controller.observationCount(root.events) : 0)
                        + " observations · memory only · event-driven"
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
                    width: Math.max(52, filterText.implicitWidth + 18)
                    height: 25; radius: 8
                    color: root.filterCategory === modelData
                        ? root.theme.withAlpha(root.theme.wallpaperFrameAt(root.categoryPosition(modelData)), 0.13)
                        : filterMouse.containsMouse
                            ? root.theme.withAlpha(root.theme.text, 0.055)
                            : "transparent"
                    border.width: root.filterCategory === modelData ? 1 : 0
                    border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(root.categoryPosition(modelData)), 0.34)
                    Text {
                        id: filterText
                        anchors.centerIn: parent
                        text: root.filterLabel(modelData)
                        color: root.filterCategory === modelData
                            ? root.theme.wallpaperFrameAt(root.categoryPosition(modelData))
                            : root.theme.drawer.muted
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
            id: timelineList
            width: parent.width
            height: Math.max(1, parent.height - 90)
            model: root.events
            spacing: 7
            clip: true
            interactive: contentHeight > height

            delegate: Rectangle {
                id: eventCard
                required property var modelData
                width: timelineList.width
                height: 62
                radius: 12
                readonly property real palettePosition: root.categoryPosition(modelData.category)
                color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(palettePosition), 0.84)
                border.width: 1
                border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(palettePosition), 0.18)

                Row {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    Rectangle {
                        width: 34; height: 34; radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.theme.withAlpha(root.theme.wallpaperFrameAt(eventCard.palettePosition), 0.10)
                        border.width: 1
                        border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(eventCard.palettePosition), 0.16)
                        Text {
                            anchors.centerIn: parent
                            text: String(modelData.category || "event").slice(0, 1).toUpperCase()
                            color: root.theme.wallpaperFrameAt(eventCard.palettePosition)
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                    }

                    Column {
                        width: Math.max(1, parent.width - 170)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: String(modelData.title || "Event") + (Number(modelData.count || 1) > 1 ? " ×" + Number(modelData.count || 1) : "")
                            textFormat: Text.PlainText
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: String(modelData.detail || "")
                            visible: text.length > 0
                            textFormat: Text.PlainText
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }

                    Column {
                        width: 116
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: Qt.formatTime(new Date(Number(modelData.timestamp || 0)), "hh:mm:ss AP")
                            horizontalAlignment: Text.AlignRight
                            color: root.theme.drawer.text
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 9
                        }
                        Text {
                            width: parent.width
                            text: String(modelData.category || "event").toUpperCase()
                            horizontalAlignment: Text.AlignRight
                            color: root.theme.drawer.muted
                            font.family: root.theme.drawer.labelFont
                            font.pixelSize: 8
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.events.length === 0
                text: root.filterCategory === "all"
                    ? "No session events yet. Timeline records meaningful changes as they happen."
                    : "No " + root.filterLabel(root.filterCategory).toLowerCase() + " events in this session."
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
            }
        }
    }
}
