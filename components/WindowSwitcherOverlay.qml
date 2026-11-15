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
        anchors.bottom: workspaceRail.top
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

    Flickable {
        id: workspaceRail
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        anchors.leftMargin: 48
        anchors.rightMargin: 48
        height: 200
        contentWidth: workspaceRow.implicitWidth
        contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        opacity: root.revealProgress
        z: 20

        Row {
            id: workspaceRow
            height: parent.height
            spacing: 16

            Repeater {
                model: root.workspaces
                delegate: Rectangle {
                    id: workspaceCard
                    required property var modelData
                    readonly property var workspaceWindows: root.controller
                        ? root.controller.windowsForWorkspace(modelData.id) : []
                    width: 316
                    height: 178
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 12
                    readonly property real focusScale: modelData.is_focused ? 1.0 : 0.94
                    color: root.mix(root.surfaceColor, "#08070d", 0.12)
                    scale: workspaceCard.focusScale
                    transformOrigin: Item.Center
                    border.width: modelData.is_focused ? 3 : 1
                    border.color: modelData.is_focused
                        ? root.mix(root.accentColor, "#ffffff", 0.08)
                        : Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 7
                        radius: 8
                        clip: true
                        gradient: Gradient {
                            GradientStop { position: 0; color: root.mix(root.surfaceColor, root.accentColor, 0.18) }
                            GradientStop { position: 1; color: root.mix(root.surfaceColor, "#050409", 0.42) }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.width: 1
                            border.color: "#22ffffff"
                            radius: 10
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
                                width: Math.max(12, Math.min(parent.width - 12,
                                    Number(modelData.width || 0) / Math.max(1, root.width) * (parent.width - 12)))
                                height: Math.max(9, Math.min(parent.height - 12,
                                    Number(modelData.height || 0) / Math.max(1, root.height) * (parent.height - 12)))
                                clip: true

                                Rectangle {
                                    anchors.fill: parent
                                    color: workspaceWindowPreview.modelData.is_focused
                                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)
                                        : "#9b8fa8"
                                    border.width: 1
                                    border.color: "#bbffffff"
                                }

                                ScreencopyView {
                                    anchors.fill: parent
                                    captureSource: root.visible
                                        && workspaceCard.x + workspaceCard.width >= workspaceRail.contentX
                                        && workspaceCard.x <= workspaceRail.contentX + workspaceRail.width
                                        && workspaceWindowPreview.toplevel
                                        ? workspaceWindowPreview.toplevel.wayland : null
                                    live: false
                                    visible: hasContent
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 36
                        radius: 0
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#00000000" }
                            GradientStop { position: 1; color: "#d9000000" }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 14
                        anchors.bottomMargin: 10
                        text: String(workspaceCard.modelData.name
                            || workspaceCard.modelData.idx
                            || workspaceCard.modelData.index || "WS")
                        color: workspaceCard.modelData.is_focused ? root.accentColor : "#f5f0fa"
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.controller)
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
