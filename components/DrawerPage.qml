import QtQuick
import QtQuick.Controls

Flickable {
    id: root
    property var theme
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

    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
}
