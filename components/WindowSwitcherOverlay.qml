import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

// Spatial, workspace-aware overview. Window previews are one-shot captures;
// capture sources are detached whenever the overlay is hidden.
PanelWindow {
    id: root

    property var screenTarget
    property string screenName: ""
    property var controller: null
    property var theme: null

    readonly property var windows: root.controller ? root.controller.spatialWindows : []
    readonly property var workspaces: root.controller ? root.controller.workspaces : []
    readonly property color accentColor: root.theme && root.theme.wallpaperCenterFrame
        ? root.theme.wallpaperCenterFrame : "#c9a7ff"
    readonly property color surfaceColor: root.theme && root.theme.wallpaperMaterialAt
        ? root.theme.wallpaperMaterialAt(0.5) : "#17131e"
    readonly property color textColor: root.theme && root.theme.drawer
        ? root.theme.drawer.text : "#f7f2ff"
    readonly property color mutedColor: root.theme && root.theme.drawer
        ? root.theme.drawer.muted : "#b9afc5"
    readonly property string fontFamily: root.theme && root.theme.drawer
        ? root.theme.drawer.labelFont : "sans-serif"
    readonly property bool reducedMotion: String(Quickshell.env("COLLECTIVE_REDUCED_MOTION") || "") === "1"
        || !!(root.theme && root.theme.quietMotion)
    readonly property real cardHeightBase: 236
    property real revealProgress: 0

    screen: root.screenTarget
    anchors { top: true; left: true; right: true; bottom: true }
    visible: !!root.controller && root.controller.open
        && root.controller.targetScreenName === root.screenName
    exclusiveZone: 0
    aboveWindows: true
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        x: 0
        y: 0
        width: root.visible ? root.width : 0
        height: root.visible ? root.height : 0
    }

    function mix(a, b, amount) {
        const t = Math.max(0, Math.min(1, amount))
        return Qt.rgba(a.r + (b.r - a.r) * t,
                       a.g + (b.g - a.g) * t,
                       a.b + (b.b - a.b) * t, 1)
    }

    function addressKey(value) {
        return String(value || "").toLowerCase().replace(/^0x/, "")
    }

    // Hyprland.toplevels is an UntypedObjectModel, not a JavaScript array.
    // Resolve entries through its model API instead of Array.find().
    function toplevelForAddress(address) {
        const key = root.addressKey(address)
        const model = Hyprland.toplevels
        for (let index = 0; index < model.count; ++index) {
            const item = model.get(index)
            if (item && root.addressKey(item.address) === key)
                return item
        }
        return null
    }

    function closeOverview() {
        if (root.controller)
            root.controller.close()
    }

    Item {
        id: keyboardTarget
        anchors.fill: parent
        focus: root.visible

        Keys.onPressed: event => {
            if (!root.controller)
                return
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                root.controller.cycle(
                    event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) !== 0 ? 1 : -1)
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                root.controller.moveSelection("left")
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                root.controller.moveSelection("right")
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                root.controller.moveSelection("up")
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                root.controller.moveSelection("down")
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                root.closeOverview()
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.controller.activateSelected()
                event.accepted = true
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        z: -10
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#ee090910" }
            GradientStop { position: 0.55; color: "#f00d0b16" }
            GradientStop { position: 1.0; color: "#f507060c" }
        }
        Rectangle {
            width: root.width * 0.62
            height: root.height * 0.62
            x: root.width * 0.19
            y: root.height * 0.05
            radius: width / 2
            color: root.accentColor
            opacity: 0.045
        }
    }

    MouseArea {
        anchors.fill: parent
        z: -5
        onClicked: root.closeOverview()
    }

    Flickable {
        id: cardsViewport
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: workspaceCarousel.top
        anchors.leftMargin: 48
        anchors.rightMargin: 48
        anchors.topMargin: 28
        anchors.bottomMargin: 18
        clip: true
        contentWidth: width
        contentHeight: cardsGrid.height
        boundsBehavior: Flickable.StopAtBounds
        opacity: root.revealProgress

        Item {
            id: cardsGrid
            width: cardsViewport.width
            height: cardsFlow.implicitHeight

            Flow {
                id: cardsFlow
                width: cardsGrid.width
                spacing: 18
                flow: Flow.LeftToRight

                Repeater {
                model: Hyprland.toplevels

                delegate: Item {
                    id: card
                    required property var modelData
                    readonly property var windowData: {
                        const key = root.addressKey(modelData.address)
                        return root.windows.find(win => root.addressKey(win.address) === key) || null
                    }
                    readonly property bool selected: !!windowData && root.controller
                        && Number(root.controller.selectedWindowId) === Number(windowData.id)
                    readonly property string appId: windowData ? String(windowData.app_id || "") : ""
                    readonly property string title: windowData
                        ? String(windowData.title || appId || "Untitled window") : ""
                    readonly property int spatialIndex: windowData
                        ? root.windows.findIndex(win => Number(win.id) === Number(windowData.id)) : -1
                    readonly property real aspectRatio: windowData
                        ? Math.max(0.75, Math.min(2.0,
                            Number(windowData.width || 16) / Math.max(1, Number(windowData.height || 9))))
                        : 1.5
                    width: Math.max(190, Math.min(440, root.cardHeightBase * aspectRatio))
                    height: width / aspectRatio
                    visible: spatialIndex >= 0
                    z: selected ? 2 : 1
                    Rectangle {
                        anchors.fill: parent
                        radius: 0
                        clip: true
                        color: root.mix(root.surfaceColor, "#08070d", 0.18)
                        border.width: card.selected ? 3 : 1
                        border.color: card.selected
                            ? root.mix(root.accentColor, "#ffffff", 0.08)
                            : Qt.rgba(1, 1, 1, 0.16)

                        Item {
                            anchors.fill: parent
                            anchors.margins: card.selected ? 3 : 1
                            clip: true

                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    GradientStop { position: 0; color: root.mix(root.surfaceColor, root.accentColor, 0.14) }
                                    GradientStop { position: 1; color: root.mix(root.surfaceColor, "#050409", 0.38) }
                                }
                            }

                            ScreencopyView {
                                id: windowCapture
                                anchors.fill: parent
                                captureSource: root.visible && card.windowData
                                    && card.y + card.height >= cardsViewport.contentY
                                    && card.y <= cardsViewport.contentY + cardsViewport.height
                                    ? card.modelData.wayland : null
                                live: false
                                visible: hasContent
                            }

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 44
                                visible: !windowCapture.hasContent
                                source: Quickshell.iconPath(card.appId || "application-x-executable", true)
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 52
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "#00000000" }
                                    GradientStop { position: 1; color: "#d9000000" }
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                anchors.bottomMargin: 9
                                text: card.title
                                color: "#f5f0fa"
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (root.controller && card.windowData)
                            root.controller.selectWindow(card.windowData.id)
                        onClicked: if (root.controller && card.windowData)
                            root.controller.activateWindow(card.windowData.id)
                    }
                }
                }
            }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        visible: root.windows.length === 0
        opacity: root.revealProgress
        z: 10
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No open windows"
            color: root.textColor
            font.family: root.fontFamily
            font.pixelSize: 25
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Your workspaces are still available below."
            color: root.mutedColor
            font.family: root.fontFamily
            font.pixelSize: 12
        }
    }

    Item {
        id: workspaceCarousel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        height: 370
        z: 20

        property int previewOffset: 0
        property int hoverDirection: 0
        readonly property int currentIndex: {
            const count = root.workspaces.length
            if (count <= 0)
                return 0
            const focused = root.workspaces.findIndex(workspace =>
                workspace && (workspace.is_focused || workspace.is_active))
            const base = focused >= 0 ? focused : 0
            return Math.max(0, Math.min(count - 1, base + previewOffset))
        }
        readonly property real cardWidth: Math.min(620, Math.max(340, width * 0.36))
        readonly property real cardHeight: cardWidth * 0.5625
        readonly property real ringRadiusX: Math.min(width * 0.53, 980)
        readonly property real ringRadiusY: Math.min(height * 0.29, 112)
        readonly property real frontCenterY: height - cardHeight / 2 - ringRadiusY - 8
        readonly property var orbitAngles: width < 1200
            ? [0, 25, 48, 65, 77, 86] : [0, 28, 54, 71, 82, 89]

        // Hover the outer portions of the workspace previews to scroll the
        // carousel. A center dead zone keeps the focused preview easy to click.
        Timer {
            interval: 520
            repeat: true
            running: workspaceCarousel.hoverDirection !== 0 && root.workspaces.length > 1
            onTriggered: {
                const count = root.workspaces.length
                const focused = root.workspaces.findIndex(workspace =>
                    workspace && (workspace.is_focused || workspace.is_active))
                const base = focused >= 0 ? focused : 0
                const minimumOffset = -base
                const maximumOffset = count - 1 - base
                const nextOffset = Math.max(minimumOffset, Math.min(maximumOffset,
                    workspaceCarousel.previewOffset + workspaceCarousel.hoverDirection))
                if (nextOffset === workspaceCarousel.previewOffset)
                    workspaceCarousel.hoverDirection = 0
                else
                    workspaceCarousel.previewOffset = nextOffset
            }
        }

        HoverHandler {
            onPointChanged: {
                const edge = workspaceCarousel.width * 0.35
                const x = point.position.x
                workspaceCarousel.hoverDirection = x <= edge ? -1
                    : x >= workspaceCarousel.width - edge ? 1 : 0
            }
            onHoveredChanged: {
                if (!hovered)
                    workspaceCarousel.hoverDirection = 0
            }
        }

        Repeater {
            model: root.workspaces

            delegate: Item {
                id: workspaceCard
                required property int index
                required property var modelData

                readonly property int relativeSlot: {
                    const count = root.workspaces.length
                    if (count <= 1)
                        return 0
                    let delta = index - workspaceCarousel.currentIndex
                    const half = Math.floor(count / 2)
                    if (delta > half)
                        delta -= count
                    else if (delta < -half)
                        delta += count
                    return delta
                }
                readonly property int distance: Math.abs(relativeSlot)
                readonly property real theta: {
                    const slot = Math.min(distance, workspaceCarousel.orbitAngles.length - 1)
                    const degrees = workspaceCarousel.orbitAngles[slot]
                    return (relativeSlot < 0 ? -degrees : degrees) * Math.PI / 180.0
                }
                readonly property real depth: Math.cos(theta)
                readonly property real visualScale: distance === 0 ? 1.0
                    : distance === 1 ? 0.78
                    : distance === 2 ? 0.57
                    : distance === 3 ? 0.41
                    : distance === 4 ? 0.29 : 0.20
                readonly property var workspaceWindows: root.controller
                    ? root.controller.windowsForWorkspace(modelData.id) : []

                width: workspaceCarousel.cardWidth
                height: workspaceCarousel.cardHeight
                x: workspaceCarousel.width / 2 + Math.sin(theta) * workspaceCarousel.ringRadiusX - width / 2
                y: workspaceCarousel.frontCenterY + Math.cos(theta) * workspaceCarousel.ringRadiusY - height / 2
                z: 100 + depth * 18
                visible: distance <= 5
                opacity: distance === 0 ? 1.0 : distance === 1 ? 0.98
                    : distance === 2 ? 0.94 : distance === 3 ? 0.88 : 0.78

                Behavior on x {
                    enabled: !root.reducedMotion
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on y {
                    enabled: !root.reducedMotion
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: !root.reducedMotion
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                transform: [
                    Rotation {
                        origin.x: workspaceCard.width / 2
                        origin.y: workspaceCard.height / 2
                        axis { x: 0; y: 1; z: 0 }
                        angle: Math.max(-38, Math.min(38, workspaceCard.relativeSlot * 6.5))
                        Behavior on angle {
                            enabled: !root.reducedMotion
                            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                        }
                    },
                    Scale {
                        origin.x: workspaceCard.width / 2
                        origin.y: workspaceCard.height / 2
                        xScale: workspaceCard.visualScale
                        yScale: workspaceCard.visualScale
                        Behavior on xScale {
                            enabled: !root.reducedMotion
                            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                        }
                        Behavior on yScale {
                            enabled: !root.reducedMotion
                            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                        }
                    }
                ]

                Rectangle {
                    width: parent.width
                    height: parent.height
                    color: "#000000"
                    opacity: workspaceCard.distance === 0 ? 0.42 : 0.28
                    x: 8
                    y: 12
                    z: -2
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    clip: true
                    color: root.mix(root.surfaceColor, "#08070d", 0.18)
                    border.width: workspaceCard.distance === 0 ? 0.5 : 0.25
                    border.color: workspaceCard.distance === 0
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)
                        : Qt.rgba(1, 1, 1, 0.035)

                    Rectangle {
                        anchors.fill: parent
                        color: "#11101a"
                        gradient: Gradient {
                            GradientStop { position: 0; color: root.mix(root.surfaceColor, root.accentColor, 0.14) }
                            GradientStop { position: 1; color: root.mix(root.surfaceColor, "#050409", 0.42) }
                        }
                    }

                    Repeater {
                        model: workspaceCard.workspaceWindows

                        delegate: Item {
                            id: workspaceWindowPreview
                            required property var modelData
                            readonly property var toplevel: root.toplevelForAddress(modelData.address)

                            x: 6 + Math.max(0, Math.min(1,
                                Number(modelData.x || 0) / Math.max(1, root.width))) * (parent.width - 12)
                            y: 6 + Math.max(0, Math.min(1,
                                Number(modelData.y || 0) / Math.max(1, root.height))) * (parent.height - 12)
                            width: Math.max(28, Math.min(parent.width - x - 6,
                                Number(modelData.width || 0) / Math.max(1, root.width) * (parent.width - 12)))
                            height: Math.max(22, Math.min(parent.height - y - 6,
                                Number(modelData.height || 0) / Math.max(1, root.height) * (parent.height - 12)))
                            z: modelData.is_focused ? 2 : 1
                            clip: true

                            Rectangle {
                                anchors.fill: parent
                                color: "#17141f"
                            }

                            ScreencopyView {
                                id: workspaceWindowCapture
                                anchors.centerIn: parent
                                readonly property real sourceAspect: hasContent && sourceSize.height > 0
                                    ? sourceSize.width / sourceSize.height
                                    : Math.max(0.2, Number(modelData.width || 1) / Math.max(1, Number(modelData.height || 1)))
                                width: Math.min(parent.width, parent.height * sourceAspect)
                                height: Math.min(parent.height, parent.width / sourceAspect)
                                captureSource: root.visible && workspaceCard.distance <= 2
                                    && workspaceWindowPreview.toplevel
                                    ? workspaceWindowPreview.toplevel.wayland : null
                                live: false
                                visible: hasContent
                            }

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: Math.min(36, Math.max(18, parent.width * 0.22))
                                source: Quickshell.iconPath(String(modelData.app_id || "application-x-executable"), true)
                                visible: !workspaceWindowCapture.hasContent
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.width: modelData.is_focused ? 1.5 : 1
                                border.color: modelData.is_focused
                                    ? root.accentColor : Qt.rgba(1, 1, 1, 0.36)
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 46
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#00000000" }
                            GradientStop { position: 1; color: "#df000000" }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 16
                        anchors.bottomMargin: 12
                        text: String(workspaceCard.modelData.name
                            || workspaceCard.modelData.idx
                            || workspaceCard.modelData.index || "Workspace")
                        color: workspaceCard.distance === 0 ? root.accentColor : "#f5f0fa"
                        font.family: root.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1.5
                        color: root.accentColor
                        opacity: workspaceCard.distance === 0 ? 0.65 : 0
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const count = root.workspaces.length
                        const focused = root.workspaces.findIndex(workspace =>
                            workspace && (workspace.is_focused || workspace.is_active))
                        const base = focused >= 0 ? focused : 0
                        workspaceCarousel.previewOffset = count > 0
                            ? workspaceCard.index - base : 0
                        if (root.controller)
                            root.controller.activateWorkspace(workspaceCard.modelData)
                    }
                }
            }
        }
    }

    NumberAnimation {
        id: entranceAnimation
        target: root
        property: "revealProgress"
        from: 0
        to: 1
        duration: root.reducedMotion ? 1 : 300
        easing.type: Easing.OutCubic
    }

    onVisibleChanged: {
        if (root.visible) {
            root.revealProgress = 0
            Qt.callLater(() => {
                keyboardTarget.forceActiveFocus()
                entranceAnimation.restart()
            })
        } else {
            entranceAnimation.stop()
            root.revealProgress = 0
        }
    }
}
