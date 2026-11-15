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
    readonly property int cardColumns: Math.max(1, Math.floor((root.width - 96) / 330))
    readonly property real cardWidth: Math.max(270, Math.min(440,
        (root.width - 96 - (root.cardColumns - 1) * 18) / root.cardColumns))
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
                    event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) !== 0 ? -1 : 1)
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
        anchors.bottomMargin: 16
        clip: true
        contentWidth: width
        contentHeight: cardsGrid.height
        boundsBehavior: Flickable.StopAtBounds
        opacity: root.revealProgress

        Item {
            id: cardsGrid
            width: cardsViewport.width
            height: Math.ceil(root.windows.length / root.cardColumns) * 282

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
                    width: root.cardWidth
                    height: 264
                    x: spatialIndex < 0 ? 0
                        : (spatialIndex % root.cardColumns) * (root.cardWidth + 18)
                    y: spatialIndex < 0 ? 0
                        : Math.floor(spatialIndex / root.cardColumns) * 282
                    visible: spatialIndex >= 0
                    z: selected ? 2 : 1
                    scale: selected ? 1.015 : 1
                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        clip: true
                        color: root.mix(root.surfaceColor, "#08070d", 0.18)
                        border.width: card.selected ? 2 : 1
                        border.color: card.selected
                            ? root.mix(root.accentColor, "#ffffff", 0.16)
                            : Qt.rgba(1, 1, 1, 0.12)

                        Item {
                            anchors.fill: parent
                            anchors.margins: 1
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
                                height: 76
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "#00000000" }
                                    GradientStop { position: 1; color: "#d9000000" }
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 15
                                anchors.rightMargin: 15
                                anchors.bottomMargin: 13
                                text: card.title
                                color: "#f5f0fa"
                                font.family: root.fontFamily
                                font.pixelSize: 13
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
        height: 84
        contentWidth: workspaceRow.implicitWidth
        contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        opacity: root.revealProgress
        z: 20

        Row {
            id: workspaceRow
            height: parent.height
            spacing: 12

            Repeater {
                model: root.workspaces
                delegate: Rectangle {
                    id: workspaceCard
                    required property var modelData
                    readonly property var workspaceWindows: root.controller
                        ? root.controller.windowsForWorkspace(modelData.id) : []
                    width: 174
                    height: 78
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 14
                    color: modelData.is_focused
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.17)
                        : Qt.rgba(1, 1, 1, 0.055)
                    border.width: modelData.is_focused ? 1.5 : 1
                    border.color: modelData.is_focused
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.72)
                        : Qt.rgba(1, 1, 1, 0.13)

                    Item {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 11
                        width: 113
                        height: 54

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: "#55000000"
                            border.width: 1
                            border.color: "#22ffffff"
                        }

                        Repeater {
                            model: workspaceCard.workspaceWindows
                            delegate: Rectangle {
                                required property var modelData
                                x: Math.max(3, Math.min(101,
                                    3 + Number(modelData.x || 0) / Math.max(1, root.width) * 104))
                                y: Math.max(3, Math.min(42,
                                    3 + Number(modelData.y || 0) / Math.max(1, root.height) * 46))
                                width: Math.max(7, Math.min(105,
                                    Number(modelData.width || 0) / Math.max(1, root.width) * 104))
                                height: Math.max(5, Math.min(48,
                                    Number(modelData.height || 0) / Math.max(1, root.height) * 46))
                                radius: 2
                                color: modelData.is_focused
                                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.8)
                                    : "#a8a0b2"
                                border.width: 1
                                border.color: "#99ffffff"
                            }
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 132
                        anchors.rightMargin: 7
                        spacing: 4
                        Text {
                            width: parent.width
                            text: String(workspaceCard.modelData.name
                                || workspaceCard.modelData.idx
                                || workspaceCard.modelData.index || "WS")
                            color: workspaceCard.modelData.is_focused ? root.accentColor : root.textColor
                            font.family: root.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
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
