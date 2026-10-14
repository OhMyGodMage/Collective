import QtQuick

Rectangle {
    id: root

    property var theme
    property string iconText: ""
    property string title: ""
    property string subtitle: ""
    property bool selected: false
    property bool emphasized: false
    property bool available: true
    property string badge: ""
    property real palettePosition: 0.5

    signal activated()

    readonly property color stageMaterial: root.theme.wallpaperMaterialAt(root.palettePosition)
    readonly property color stageFrame: root.theme.wallpaperFrameAt(root.palettePosition)

    implicitWidth: 176
    implicitHeight: 76
    radius: 14
    color: root.selected
        ? root.theme.withAlpha(root.stageFrame, 0.14)
        : portalMouse.containsMouse
            ? root.theme.withAlpha(root.theme.wallpaperMixColor(root.stageMaterial, root.stageFrame, 0.12), 0.96)
            : root.theme.withAlpha(root.stageMaterial, 0.84)
    border.width: 1
    border.color: root.selected || root.emphasized
        ? root.theme.withAlpha(root.stageFrame, 0.72)
        : root.theme.withAlpha(root.stageFrame, 0.20)
    opacity: root.available ? 1 : 0.42
    scale: portalMouse.pressed ? 0.985 : portalMouse.containsMouse ? 1.012 : 1

    Behavior on color { ColorAnimation { duration: root.theme.motion.fast } }
    Behavior on border.color { ColorAnimation { duration: root.theme.motion.fast } }
    Behavior on scale { NumberAnimation { duration: root.theme.motion.fast; easing.type: Easing.OutCubic } }

    Row {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        Rectangle {
            width: 38
            height: 38
            radius: 12
            anchors.verticalCenter: parent.verticalCenter
            color: root.selected || root.emphasized
                ? root.theme.withAlpha(root.stageFrame, 0.13)
                : root.theme.withAlpha(root.theme.text, 0.045)
            border.width: 1
            border.color: root.theme.withAlpha(root.stageFrame, 0.18)

            Text {
                anchors.centerIn: parent
                text: root.iconText
                color: root.selected || root.emphasized ? root.stageFrame : root.theme.text
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 17
            }
        }

        Column {
            width: Math.max(1, parent.width - 48)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Row {
                width: parent.width
                spacing: 6
                Text {
                    width: Math.max(1, parent.width - (badgeText.visible ? badgeText.width + 6 : 0))
                    text: root.title
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    id: badgeText
                    visible: root.badge.length > 0
                    text: root.badge
                    color: root.stageFrame
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
            }
            Text {
                width: parent.width
                text: root.subtitle
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: portalMouse
        anchors.fill: parent
        enabled: root.available
        hoverEnabled: true
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.activated()
    }
}
