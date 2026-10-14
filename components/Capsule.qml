import QtQuick

Item {
    id: root

    property var theme
    property var drawerHost
    property string drawerKind: ""
    property string text: ""
    property string tooltipText: ""
    property bool active: false
    property bool urgent: false
    property bool dim: false
    property bool motionActive: false
    property bool outlined: true
    property real maximumWidth: 10000
    property real horizontalPadding: 8
    property real minimumWidth: 28

    property color activeBackground: theme ? theme.moduleBgHover : "transparent"
    property color activeBorder: theme ? theme.borderStrong : "white"
    property color activeText: theme ? theme.text : "white"
    property color normalText: theme ? theme.text : "white"

    readonly property bool originSelected: !!root.drawerHost && root.drawerHost.windowVisible
        && root.drawerKind.length > 0 && root.drawerHost.activeKind === root.drawerKind
    readonly property bool peerReceded: !!root.drawerHost && root.drawerHost.windowVisible
        && root.drawerKind.length > 0 && root.drawerHost.activeKind !== root.drawerKind
    readonly property real originMorph: root.originSelected ? root.drawerHost.morph : 0

    // Public pointer lifecycle for modules that layer semantic long-press actions
    // over the standard Capsule click behavior. Keeping the MouseArea private
    // preserves one interaction owner while still exposing cancel-safe hooks.
    signal pressed()
    signal released()
    signal canceled()
    signal clicked()
    signal middleClicked()
    signal wheelUp()
    signal wheelDown()

    implicitWidth: Math.min(root.maximumWidth, Math.max(root.minimumWidth, label.implicitWidth + root.horizontalPadding * 2))
    implicitHeight: theme ? theme.moduleHeight : 24

    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260
            easing.type: Easing.OutCubic
        }
    }

    // Opening choreography: the clicked module compresses at morph=0, then
    // resolves slightly forward as the drawer grows from its exact origin.
    // Other drawer-capable peers recede without becoming disabled.
    scale: mouse.pressed ? 0.965
        : root.originSelected ? 0.965 + 0.075 * root.originMorph
        : root.peerReceded ? 0.985
        : root.motionActive ? 1.025
        : mouse.containsMouse ? 1.01 : 1
    opacity: root.peerReceded ? 0.70 : 1

    Behavior on opacity {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.OutCubic
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.fast : 110
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: backgroundRect
        anchors.fill: parent
        radius: root.theme ? root.theme.radius : 7

        color: root.urgent
            ? root.theme.urgentSoft
            : root.active
                ? root.activeBackground
                : mouse.containsMouse
                    ? root.theme.moduleBgHover
                    : root.theme.moduleBg

        border.width: root.outlined ? 1 : 0
        border.color: root.urgent
            ? root.theme.urgent
            : root.active
                ? root.activeBorder
                : mouse.containsMouse
                    ? root.theme.accentLight
                    : root.theme.border

        Behavior on color {
            ColorAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
            }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        width: Math.max(0, parent.width - root.horizontalPadding * 2)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.text
        color: root.dim
            ? root.theme.textDim
            : root.active
                ? root.activeText
                : root.normalText
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.fontSize
        verticalAlignment: Text.AlignVCenter

        Behavior on color {
            ColorAnimation {
                duration: root.theme && root.theme.motion ? root.theme.motion.fast : 120
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onPressed: mouseEvent => {
            if (mouseEvent.button === Qt.LeftButton)
                root.pressed()
        }

        onReleased: mouseEvent => {
            if (mouseEvent.button === Qt.LeftButton)
                root.released()
        }

        onCanceled: root.canceled()

        onClicked: mouseEvent => {
            if (mouseEvent.button === Qt.MiddleButton)
                root.middleClicked()
            else
                root.clicked()
        }

        onWheel: wheel => {
            if (wheel.angleDelta.y > 0)
                root.wheelUp()
            else if (wheel.angleDelta.y < 0)
                root.wheelDown()
        }
    }

    HoverTip {
        target: root
        theme: root.theme
        text: root.tooltipText
        hovered: mouse.containsMouse && root.tooltipText.length > 0
    }
}
