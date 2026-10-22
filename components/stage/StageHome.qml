import QtQuick

Item {
    id: root

    property var controller
    property var compositor
    property var theme
    property var settings
    property real screenWidth: width
    property real screenHeight: height
    property var selectedWindowId: -1

    readonly property var currentWorkspace: root.compositor ? root.compositor.focusedWorkspace(root.controller ? root.controller.outputName : "") : null
    readonly property var outputWorkspaces: root.compositor ? root.compositor.workspacesForOutput(root.controller ? root.controller.outputName : "") : []
    readonly property var currentWindows: root.currentWorkspace && root.compositor ? root.compositor.windowsForWorkspace(root.currentWorkspace.id) : []
    readonly property var focusedWindow: root.controller ? root.controller.currentWindowState() : null
    readonly property var activePlayer: root.controller ? root.controller.activePlayer : null
    readonly property bool halleyMode: !!(root.compositor && root.compositor.compositorName === "Halley")
    readonly property string contextNoun: root.compositor ? String(root.compositor.contextNoun || "Workspace") : "Workspace"

    function displayContext(workspace) {
        if (!workspace || !root.compositor)
            return root.halleyMode ? "Field" : root.contextNoun
        const label = root.compositor.workspaceLabel(workspace, root.settings)
        return root.halleyMode ? label : root.contextNoun + " " + label
    }

    function compact(value, fallback) {
        const text = String(value || "").replace(/\s+/g, " ").trim()
        return text.length > 0 ? text : fallback
    }

    function ensureSelection() {
        if (!root.currentWorkspace || root.currentWindows.length === 0) {
            root.selectedWindowId = -1
            return
        }
        const stillExists = root.currentWindows.some(win => Number(win.id) === Number(root.selectedWindowId))
        if (stillExists)
            return
        const preferred = root.currentWindows.find(win => win && win.is_focused)
            || root.currentWindows.find(win => Number(win.id) === Number(root.currentWorkspace.active_window_id))
            || root.currentWindows[0]
        root.selectedWindowId = preferred ? preferred.id : -1
    }

    function focusWindow(id) {
        if (!root.compositor || Number(id) < 0)
            return
        root.compositor.focusWindow(id)
        if (root.controller)
            root.controller.close()
    }

    function moveWorkspace(delta) {
        if (!root.currentWorkspace || root.outputWorkspaces.length < 2)
            return
        const index = root.outputWorkspaces.findIndex(ws => Number(ws.id) === Number(root.currentWorkspace.id))
        if (index < 0)
            return
        const next = root.outputWorkspaces[(index + delta + root.outputWorkspaces.length) % root.outputWorkspaces.length]
        if (next)
            root.compositor.focusWorkspace(String(next.output || root.controller.outputName), root.compositor.workspaceIndex(next))
    }

    // Coalesce compositor-model churn without queueing a JavaScript closure that can
    // outlive this lazy-loaded StageHome instance. The Timer is owned by this
    // component, so unloading Stage cancels any pending selection refresh.
    Timer {
        id: selectionRefresh
        interval: 0
        repeat: false
        onTriggered: root.ensureSelection()
    }

    onCurrentWorkspaceChanged: selectionRefresh.restart()
    onCurrentWindowsChanged: selectionRefresh.restart()
    Component.onCompleted: {
        const requested = root.controller && root.controller.originContext
            ? root.controller.originContext.windowId : -1
        if (requested >= 0)
            root.selectedWindowId = requested
        selectionRefresh.restart()
    }

    StagePortal {
        id: dioramaPortal
        theme: root.theme
        width: Math.min(210, root.width * 0.18)
        anchors.left: parent.left
        anchors.leftMargin: Math.max(18, root.width * 0.035)
        anchors.verticalCenter: parent.verticalCenter
        iconText: root.theme.drawer.icons.workspace
        title: root.halleyMode ? "Field Diorama" : "Workspace Diorama"
        subtitle: root.outputWorkspaces.length + (root.halleyMode ? " contexts on " : " spaces on ")
            + (root.controller ? root.controller.outputName : "this output")
        emphasized: true
        palettePosition: 0.24
        onActivated: root.controller.showExperience("diorama")
    }

    StagePortal {
        id: gamePortal
        theme: root.theme
        width: Math.min(210, root.width * 0.18)
        anchors.left: parent.left
        anchors.leftMargin: Math.max(18, root.width * 0.035)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 70
        iconText: root.theme.drawer.icons.gaming
        title: "Game Room"
        subtitle: root.theme.gamingMode ? "Gaming scene active" : "Focused-session controls"
        emphasized: root.theme.gamingMode
        badge: root.theme.gamingMode ? "GAMING" : ""
        palettePosition: 0.36
        onActivated: root.controller.showExperience("game")
    }

    StagePortal {
        id: timelinePortal
        theme: root.theme
        width: Math.min(220, root.width * 0.20)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 4
        iconText: root.theme.drawer.icons.calendar
        title: "Interactive Timeline"
        subtitle: (root.controller ? root.controller.timelineEvents.length : 0) + " session events"
        palettePosition: 0.54
        onActivated: root.controller.showExperience("timeline")
    }

    StagePortal {
        id: musicPortal
        theme: root.theme
        width: Math.min(210, root.width * 0.18)
        anchors.right: parent.right
        anchors.rightMargin: Math.max(18, root.width * 0.035)
        anchors.verticalCenter: parent.verticalCenter
        iconText: root.theme.drawer.icons.media
        title: "Visual Music Room"
        subtitle: "Playback · YouTube search"
        emphasized: root.theme.mediaMode
        badge: root.theme.mediaMode ? "MEDIA" : ""
        palettePosition: 0.76
        onActivated: root.controller.showExperience("music")
    }


    StagePortal {
        id: observatoryPortal
        theme: root.theme
        width: Math.min(220, root.width * 0.19)
        anchors.right: parent.right
        anchors.rightMargin: Math.max(18, root.width * 0.035)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 70
        iconText: root.theme.drawer.icons.settings
        title: "Rule Observatory"
        subtitle: "Active rules · reasons · Evidence Pack"
        emphasized: root.quietMotion || (root.settings && root.settings.attentionPreview)
        badge: root.quietMotion ? "QUIET" : ""
        palettePosition: 0.88
        onActivated: root.controller.showExperience("observatory")
    }

    Column {
        id: centerColumn
        width: Math.min(root.width * 0.58, 980)
        height: Math.min(root.height * 0.72, 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Rectangle {
            id: contextRibbon
            width: parent.width
            height: 64
            radius: 14
            color: root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.50), 0.78)
            border.width: 1
            border.color: root.theme.withAlpha(root.theme.wallpaperFrameAt(0.50), 0.14)

            Row {
                anchors.fill: parent
                anchors.margins: 11
                spacing: 12

                Column {
                    width: Math.max(105, (parent.width - 36) * 0.31)
                    spacing: 2
                    Text { text: "FOCUS"; color: root.theme.wallpaperFrameAt(0.28); font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                    Text { width: parent.width; text: root.compact(root.focusedWindow ? root.focusedWindow.title : "", "No focused window"); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 10; elide: Text.ElideRight }
                    Text { width: parent.width; text: root.compact(root.focusedWindow ? root.focusedWindow.app_id : "", "Application unavailable"); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; elide: Text.ElideRight }
                }
                Column {
                    width: Math.max(80, (parent.width - 36) * 0.20)
                    spacing: 2
                    Text { text: "SPACE"; color: root.theme.wallpaperFrameAt(0.42); font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                    Text { width: parent.width; text: root.currentWorkspace ? root.displayContext(root.currentWorkspace) : (root.halleyMode ? "Field —" : root.contextNoun + " —"); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 10; elide: Text.ElideRight }
                    Text { text: root.currentWindows.length + (root.currentWindows.length === 1 ? " window" : " windows"); color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 8 }
                }
                Column {
                    width: Math.max(74, (parent.width - 36) * 0.18)
                    spacing: 2
                    Text { text: "SCENE"; color: root.theme.wallpaperFrameAt(0.62); font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                    Text { text: root.theme.sceneLabel(root.theme.sceneMode); color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 10 }
                    Text { text: root.theme.quietMotion ? "quiet motion" : "standard motion"; color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 8 }
                }
                Column {
                    width: Math.max(105, (parent.width - 36) * 0.31)
                    spacing: 2
                    Text { text: "MEDIA"; color: root.theme.wallpaperFrameAt(0.78); font.family: root.theme.drawer.labelFont; font.pixelSize: 8; font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                    Text { width: parent.width; text: root.activePlayer ? root.compact(root.activePlayer.trackTitle, "Media source") : "No active media"; color: root.theme.drawer.text; font.family: root.theme.drawer.labelFont; font.pixelSize: 10; elide: Text.ElideRight }
                    Text { width: parent.width; text: root.activePlayer ? root.compact(root.activePlayer.trackArtist || root.activePlayer.identity, "MPRIS") : "—"; color: root.theme.drawer.muted; font.family: root.theme.drawer.labelFont; font.pixelSize: 8; elide: Text.ElideRight }
                }

            }
        }

        Row {
            width: parent.width
            height: 34
            spacing: 8

            Rectangle {
                width: 34; height: 30; radius: 9
                color: prevMouse.containsMouse ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.16) : root.theme.withAlpha(root.theme.text, 0.045)
                border.width: 1; border.color: root.theme.withAlpha(root.theme.border, 0.15)
                Text { anchors.centerIn: parent; text: "‹"; color: root.theme.drawer.text; font.pixelSize: 20 }
                MouseArea { id: prevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.moveWorkspace(-1) }
            }
            Column {
                width: Math.max(1, parent.width - 84)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    width: parent.width
                    text: root.currentWorkspace ? root.displayContext(root.currentWorkspace)
                        : (root.halleyMode ? "Field" : root.contextNoun)
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                }
                Text {
                    width: parent.width
                    text: root.currentWindows.length + (root.currentWindows.length === 1 ? " window" : " windows") + " · double-click a window to enter"
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                    horizontalAlignment: Text.AlignHCenter
                }
            }
            Rectangle {
                width: 34; height: 30; radius: 9
                color: nextMouse.containsMouse ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.16) : root.theme.withAlpha(root.theme.text, 0.045)
                border.width: 1; border.color: root.theme.withAlpha(root.theme.border, 0.15)
                Text { anchors.centerIn: parent; text: "›"; color: root.theme.drawer.text; font.pixelSize: 20 }
                MouseArea { id: nextMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.moveWorkspace(1) }
            }
        }

        WorkspaceWell {
            id: workspaceWell
            width: parent.width
            height: Math.max(1, parent.height - 156)
            theme: root.theme
            compositor: root.compositor
            settings: root.settings
            workspace: root.currentWorkspace
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
            selectedWindowId: root.selectedWindowId
            interactive: true
            onSelectedWindowChangedByUser: id => root.selectedWindowId = id
            onActivateWindowRequested: id => root.focusWindow(id)
            onCloseWindowRequested: id => root.compositor.closeWindow(id)
            onFullscreenWindowRequested: id => root.compositor.toggleFullscreen(id)
            onFloatingWindowRequested: id => root.compositor.toggleFloating(id)
        }

        Row {
            width: parent.width
            height: 28
            spacing: 6
            visible: root.selectedWindowId >= 0 && root.outputWorkspaces.length > 1 && !!root.compositor
                && root.compositor.supportsMoveWindowToWorkspace !== false

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Move selected:"
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 8
            }
            Repeater {
                model: root.outputWorkspaces
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool current: root.currentWorkspace && Number(modelData.id) === Number(root.currentWorkspace.id)
                    width: 32; height: 25; radius: 8
                    opacity: current ? 0.38 : 1
                    color: moveMouse.containsMouse && !current
                        ? root.theme.withAlpha(root.theme.wallpaperCenterFrame, 0.18)
                        : root.theme.withAlpha(root.theme.text, 0.045)
                    border.width: 1
                    border.color: root.theme.withAlpha(root.theme.border, 0.12)
                    Text {
                        anchors.centerIn: parent
                        text: root.compositor.workspaceLabel(modelData, root.settings)
                        color: root.theme.drawer.text
                        font.family: root.theme.drawer.labelFont
                        font.pixelSize: 8
                    }
                    MouseArea {
                        id: moveMouse
                        anchors.fill: parent
                        enabled: !parent.current
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.compositor.moveWindowToWorkspace(root.selectedWindowId, modelData, false)
                    }
                }
            }
        }
    }


}
