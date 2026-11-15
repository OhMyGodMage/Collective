import QtQuick
import QtQuick.Controls

Flickable {
    id: root
    property var theme
    property bool scrollFadeEnabled: false
    property bool scrollIndicatorEnabled: true
    default property alias sections: body.data
    signal closeRequested()

    // Scene progress drives the shallow depth choreography used by DepthSection.
    // It runs only when a drawer becomes visible and then remains at rest.
    property real sceneProgress: visible ? 1 : 0
    property real textFadeHeight: 42
    property var textOpacityBase: new Map()

    // Fade only Text descendants as they pass beneath the top clipping edge;
    // no panel-wide gradient or opaque overlay is painted over the content.
    function updateTextOpacity(item) {
        if (!item)
            return
        if (item instanceof Text) {
            if (!root.textOpacityBase.has(item))
                root.textOpacityBase.set(item, item.opacity)
            const point = item.mapToItem(root, 0, 0)
            // Fade around the text's visual centre rather than its top edge.
            // This gives short labels, headings and control captions the same
            // gradual transition instead of dropping to zero at the clip edge.
            const centerY = point.y + item.height / 2
            const progress = Math.max(0, Math.min(1,
                (centerY + root.textFadeHeight / 2) / Math.max(1, root.textFadeHeight)))
            const factor = root.scrollFadeEnabled
                ? progress * progress * (3 - 2 * progress)
                : 1
            item.opacity = root.textOpacityBase.get(item) * factor
        }
        const children = item.children
        for (let i = 0; i < children.length; ++i)
            root.updateTextOpacity(children[i])
        // Controls such as ToolButton and ComboBox render their labels through
        // contentItem rather than as direct visual children.
        if (item.contentItem && item.contentItem !== item)
            root.updateTextOpacity(item.contentItem)
    }

    function refreshTextOpacity() {
        root.updateTextOpacity(body)
    }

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
    onContentYChanged: root.refreshTextOpacity()
    onSceneProgressChanged: root.refreshTextOpacity()
    onWidthChanged: Qt.callLater(() => root.refreshTextOpacity())
    onContentHeightChanged: Qt.callLater(() => root.refreshTextOpacity())
    onScrollFadeEnabledChanged: Qt.callLater(() => root.refreshTextOpacity())
    Component.onCompleted: Qt.callLater(() => root.refreshTextOpacity())

    onVisibleChanged: {
        contentY = 0
        Qt.callLater(() => root.refreshTextOpacity())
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

    // Shared, edge-mounted scroll position for every drawer. The viewport is
    // inset by the drawer's content padding, so compensate that inset here to
    // place the thumb beside the material edge rather than over the text.
    Item {
        parent: root
        z: 21
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: -(root.theme && root.theme.drawer
            ? Math.max(0, root.theme.drawer.padding - 2) : 14)
        y: 12
        width: 2
        height: Math.max(0, root.height - 24)
        visible: root.scrollIndicatorEnabled && root.interactive

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 1
            height: parent.height
            radius: 1
            color: "#ffffff"
            opacity: 0.12
        }

        Rectangle {
            width: 2
            height: Math.max(16, Math.min(32,
                parent.height * parent.height / Math.max(parent.height, root.contentHeight)))
            x: 0
            y: root.contentHeight > root.height
                ? (root.contentY / (root.contentHeight - root.height)) * (parent.height - height)
                : 0
            radius: 1
            color: "#ffffff"
            opacity: 0.72
        }
    }

    ScrollBar.vertical: ScrollBar {
        policy: root.scrollIndicatorEnabled ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
    }
}
