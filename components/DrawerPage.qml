import QtQuick
import QtQuick.Controls

Flickable {
    id: root
    property var theme
    property bool scrollFadeEnabled: true
    property bool scrollIndicatorEnabled: true
    default property alias sections: body.data
    signal closeRequested()

    // Scene progress drives the shallow depth choreography used by DepthSection.
    // The top-edge fade is applied to the complete drawer content, not just Text.
    property real sceneProgress: visible ? 1 : 0
    property real textFadeHeight: 72

    contentWidth: width
    contentHeight: body.implicitHeight
    implicitHeight: contentHeight
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    clip: true
    focus: visible && enabled
    Keys.onEscapePressed: event => {
        root.closeRequested()
        event.accepted = true
    }
    onVisibleChanged: {
        contentY = 0
        if (visible) {
            sceneProgress = 0
            sceneStart.restart()
            Qt.callLater(() => root.forceActiveFocus())
        } else {
            sceneStart.stop()
            sceneProgress = 0
        }
    }

    Timer {
        id: sceneStart
        interval: 18
        repeat: false
        onTriggered: root.sceneProgress = 1
    }

    Behavior on sceneProgress {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.emphasized : 260
            easing.type: Easing.OutCubic
        }
    }

    Column {
        id: body
        width: root.width
        spacing: root.theme.drawer.gap
    }

    // Fade the complete content at the viewport's upper edge. Using the
    // drawer material as the gradient source masks text, cards and controls
    // together, avoiding the hard cutoff left by per-label opacity changes.
    Rectangle {
        parent: root
        z: 20
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.textFadeHeight
        visible: root.scrollFadeEnabled && root.contentY > 0
        opacity: Math.min(1, root.contentY / 18)
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.theme ? root.theme.popupBg : "#130714"
            }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // A single white position marker replaces the conventional scrollbar.
    // Its position follows the scroll range and eases between wheel events.
    Item {
        // DrawerPage is inset by the panel's content padding. Place the marker
        // in the unclipped content host so it sits at the material's outer edge.
        // bodyClip still clips it to the actual drawer silhouette.
        parent: root.parent
        z: 21
        x: root.x + root.width + 12
        width: 3
        height: 18
        y: root.y + 12 + (root.contentHeight > root.height
            ? (root.contentY / (root.contentHeight - root.height))
                * Math.max(0, root.height - 24 - height)
            : 0)
        visible: root.scrollIndicatorEnabled && root.interactive

        Behavior on y {
            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "#ffffff"
            opacity: 0.9
        }
    }

    ScrollBar.vertical: ScrollBar {
        policy: root.scrollIndicatorEnabled ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
    }
}
