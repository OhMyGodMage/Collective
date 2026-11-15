import QtQuick
import QtQuick.Controls

Flickable {
    id: root
    property var theme
    property bool scrollFadeEnabled: false
    property bool scrollIndicatorEnabled: false
    default property alias sections: body.data
    signal closeRequested()

    // Scene progress drives the shallow depth choreography used by DepthSection.
    // It runs only when a drawer becomes visible and then remains at rest.
    property real sceneProgress: visible ? 1 : 0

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

    // A restrained top fade lets content disappear naturally beneath the
    // drawer edge while scrolling. Use the same local material tone as the
    // shell rather than introducing a separate opaque panel color.
    Rectangle {
        parent: root
        z: 20
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 34
        visible: root.scrollFadeEnabled && root.contentY > 0.5
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.theme
                    ? root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.02), 0.96)
                    : "#f0130714"
            }
            GradientStop {
                position: 0.58
                color: root.theme
                    ? root.theme.withAlpha(root.theme.wallpaperMaterialAt(0.02), 0.68)
                    : "#ad130714"
            }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // Selected drawers replace the full-height scrollbar with a short white
    // position marker; all other drawers retain the native QtQuick scrollbar.
    Item {
        parent: root
        z: 21
        anchors.top: parent.top
        anchors.right: parent.right
        width: 4
        height: root.height
        visible: root.scrollIndicatorEnabled && root.interactive

        Rectangle {
            width: 2
            height: Math.max(24, Math.min(parent.height,
                parent.height * parent.height / Math.max(parent.height, root.contentHeight)))
            x: parent.width - width
            y: root.contentHeight > root.height
                ? (root.contentY / (root.contentHeight - root.height)) * (parent.height - height)
                : 0
            radius: width / 2
            color: "#ffffff"
            opacity: 0.88
        }
    }

    ScrollBar.vertical: ScrollBar {
        policy: root.scrollIndicatorEnabled ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
    }
}
