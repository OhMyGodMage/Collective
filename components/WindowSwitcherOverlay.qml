import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// Collective window overview: a focused hero card with receding, recent-window
// companions. Window capture is intentionally not used here: Quickshell 0.3.2
// toplevel capture is currently unreliable on Hyprland 0.57.x.
PanelWindow {
    id: root

    property var screenTarget
    property string screenName: ""
    property var controller: null
    property var theme: null

    readonly property var windows: root.controller ? root.controller.orderedWindows : []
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
    property real revealProgress: 0
    readonly property real cardWidth: Math.min(760, Math.max(390, root.width * 0.46))
    readonly property real cardHeight: Math.min(470, Math.max(300, root.height * 0.47))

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
            if (event.key === Qt.Key_Tab) {
                root.controller.cycle((event.modifiers & Qt.ShiftModifier) !== 0 ? -1 : 1)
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
            GradientStop { position: 0.52; color: "#f00d0b16" }
            GradientStop { position: 1.0; color: "#f507060c" }
        }

        Rectangle {
            width: root.width * 0.62
            height: root.height * 0.62
            x: root.width * 0.19
            y: root.height * 0.08
            radius: width / 2
            color: root.accentColor
            opacity: 0.035
        }
    }

    MouseArea {
        anchors.fill: parent
        z: -5
        onClicked: root.closeOverview()
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Math.max(34, root.width * 0.055)
        anchors.rightMargin: Math.max(34, root.width * 0.055)
        anchors.topMargin: Math.max(28, root.height * 0.055)
        spacing: 7
        z: 5
        opacity: root.revealProgress

        Text {
            text: "COLLECTIVE  /  WINDOW CONTROL"
            color: root.accentColor
            font.family: root.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 2.2
        }
        Row {
            width: parent.width
            spacing: 12
            Text {
                text: "Choose your focus"
                color: root.textColor
                font.family: root.fontFamily
                font.pixelSize: 25
                font.weight: Font.DemiBold
            }
            Item { width: 1; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.windows.length + (root.windows.length === 1 ? " WINDOW" : " WINDOWS")
                color: root.mutedColor
                font.family: root.fontFamily
                font.pixelSize: 10
                font.letterSpacing: 1.4
            }
        }
    }

    Repeater {
        model: root.windows

        delegate: Item {
            id: card
            required property var modelData
            required property int index

            readonly property int slot: root.controller
                ? root.controller.relativeSlot(modelData.id) : index
            readonly property int depth: Math.abs(slot)
            readonly property bool selected: depth === 0
            readonly property string appId: String(modelData.app_id || "")
            readonly property string title: String(modelData.title || appId || "Untitled window")
            readonly property string workspaceName: {
                const found = root.workspaces.find(ws => ws && Number(ws.id) === Number(modelData.workspace_id))
                return found ? String(found.name || found.idx || found.index || "Workspace") : "Workspace"
            }
            width: root.cardWidth
            height: root.cardHeight
            x: root.width / 2 - width / 2 + slot * width * 0.58
            y: root.height * 0.45 - height / 2 + depth * 24 + (1 - root.revealProgress) * 22
            scale: selected ? 1 : depth === 1 ? 0.88 : depth === 2 ? 0.76 : 0.66
            opacity: (selected ? 1 : depth === 1 ? 0.78 : depth === 2 ? 0.48 : 0.22) * root.revealProgress
            visible: depth <= 3
            z: 100 - depth
            Behavior on x { NumberAnimation { duration: root.reducedMotion ? 1 : 300; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: root.reducedMotion ? 1 : 300; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: root.reducedMotion ? 1 : 320; easing.type: Easing.OutBack } }
            Behavior on opacity { NumberAnimation { duration: root.reducedMotion ? 1 : 240; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -15
                radius: 34
                color: root.accentColor
                opacity: card.selected ? 0.13 : 0.025
            }

            Rectangle {
                anchors.fill: parent
                radius: 23
                clip: true
                border.width: card.selected ? 2 : 1
                border.color: card.selected
                    ? root.mix(root.accentColor, "#ffffff", 0.28)
                    : Qt.rgba(1, 1, 1, 0.14)
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: root.mix(root.surfaceColor, root.accentColor, card.selected ? 0.19 : 0.08)
                    }
                    GradientStop {
                        position: 0.56
                        color: root.mix(root.surfaceColor, "#08070d", 0.14)
                    }
                    GradientStop {
                        position: 1
                        color: root.mix(root.surfaceColor, "#050409", 0.36)
                    }
                }

                Rectangle {
                    width: parent.width * 0.74
                    height: parent.width * 0.74
                    x: parent.width * 0.42
                    y: -parent.width * 0.30
                    radius: width / 2
                    color: root.accentColor
                    opacity: card.selected ? 0.075 : 0.035
                }

                Rectangle {
                    x: 0
                    y: 0
                    width: parent.width
                    height: 4
                    color: card.selected ? root.accentColor : Qt.rgba(1, 1, 1, 0.16)
                }

                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 10

                    IconImage {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: 23
                        source: Quickshell.iconPath(card.appId || "application-x-executable", true)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.appId || "APPLICATION"
                        color: root.mutedColor
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                        elide: Text.ElideRight
                        width: Math.max(40, parent.width - 190)
                    }
                    Item { width: 1; height: 1 }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 104
                        height: 27
                        radius: 13
                        color: card.selected ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18)
                            : Qt.rgba(1, 1, 1, 0.055)
                        border.width: 1
                        border.color: card.selected ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.42)
                            : Qt.rgba(1, 1, 1, 0.12)
                        Text {
                            anchors.centerIn: parent
                            text: card.selected ? "FOCUS TARGET" : "RECENT WINDOW"
                            color: card.selected ? root.accentColor : root.mutedColor
                            font.family: root.fontFamily
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 34
                    anchors.rightMargin: 34
                    spacing: 13

                    Rectangle {
                        width: 104
                        height: 104
                        radius: 30
                        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, card.selected ? 0.15 : 0.08)
                        border.width: 1
                        border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, card.selected ? 0.42 : 0.20)
                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 58
                            source: Quickshell.iconPath(card.appId || "application-x-executable", true)
                        }
                    }

                    Text {
                        width: parent.width
                        text: card.title
                        color: root.textColor
                        font.family: root.fontFamily
                        font.pixelSize: card.selected ? 31 : 25
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                    }
                    Text {
                        width: parent.width
                        text: "WORKSPACE  /  " + card.workspaceName
                        color: root.accentColor
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.4
                        elide: Text.ElideRight
                    }
                }

                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 24
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.modelData.is_fullscreen ? "FULLSCREEN"
                            : card.modelData.is_floating ? "FLOATING" : "TILED"
                        color: root.mutedColor
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        font.letterSpacing: 1.1
                    }
                    Item { width: 1; height: 1 }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "WINDOW  " + ("0" + String(card.index + 1)).slice(-2)
                        color: root.mutedColor
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        font.letterSpacing: 1.1
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (root.controller) root.controller.selectWindow(card.modelData.id)
                onClicked: if (root.controller) root.controller.activateWindow(card.modelData.id)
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

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 78
        spacing: 9
        opacity: root.revealProgress
        z: 20

        Repeater {
            model: root.workspaces
            delegate: Rectangle {
                required property var modelData
                width: 94
                height: 47
                radius: 13
                color: modelData.is_focused
                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.19)
                    : Qt.rgba(1, 1, 1, 0.055)
                border.width: modelData.is_focused ? 1.5 : 1
                border.color: modelData.is_focused
                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.72)
                    : Qt.rgba(1, 1, 1, 0.13)

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(modelData.name || modelData.idx || modelData.index || "WS")
                        color: modelData.is_focused ? root.accentColor : root.textColor
                        font.family: root.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(modelData.window_count || 0) + " WINDOWS"
                        color: root.mutedColor
                        font.family: root.fontFamily
                        font.pixelSize: 7
                        font.letterSpacing: 0.8
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.controller) root.controller.activateWorkspace(modelData)
                }
            }
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        spacing: 22
        opacity: root.revealProgress
        z: 20

        Repeater {
            model: [
                {key: "TAB", label: "NEXT"},
                {key: "SHIFT  +  TAB", label: "PREVIOUS"},
                {key: "ENTER", label: "ACTIVATE"},
                {key: "ESC", label: "CLOSE"}
            ]
            delegate: Row {
                required property var modelData
                spacing: 6
                Text {
                    text: modelData.key
                    color: root.textColor
                    font.family: root.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
                Text {
                    text: modelData.label
                    color: root.mutedColor
                    font.family: root.fontFamily
                    font.pixelSize: 9
                    font.letterSpacing: 0.7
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
        duration: root.reducedMotion ? 1 : 340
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
