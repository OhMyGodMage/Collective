import QtQuick

// A lightweight hierarchy primitive: it creates information depth through
// typography, spacing and optional context rather than another heavy card.
Column {
    id: root
    property var theme
    property string label: ""
    property string iconText: ""
    property string summary: ""
    property bool dividerVisible: false
    property bool labelVisible: label.length > 0
    property real sceneProgress: 1
    property int depthIndex: 0
    default property alias content: contentColumn.data

    readonly property real sceneDelay: Math.min(0.32, Math.max(0, root.depthIndex) * 0.075)
    readonly property real revealProgress: Math.max(0, Math.min(1,
        (root.sceneProgress - root.sceneDelay) / Math.max(0.01, 1 - root.sceneDelay)))

    opacity: root.revealProgress
    transform: Translate { y: (1 - root.revealProgress) * (7 + Math.min(5, root.depthIndex * 1.5)) }

    width: parent ? parent.width : implicitWidth
    spacing: root.theme ? root.theme.drawer.smallGap : 8

    Item {
        width: parent.width
        height: root.labelVisible ? 18 : 0
        visible: root.labelVisible

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            Text {
                visible: root.iconText.length > 0
                text: root.iconText
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 10
            }
            Text {
                text: root.label.toUpperCase()
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.35
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width * 0.48)
            visible: root.summary.length > 0
            text: root.summary
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 10
        }
    }

    Rectangle {
        width: parent.width
        height: root.dividerVisible ? 1 : 0
        visible: root.dividerVisible
        color: root.theme.drawer.outline
        opacity: 0.65
    }

    Column {
        id: contentColumn
        width: parent.width
        spacing: root.theme ? root.theme.drawer.smallGap : 8
    }
}
