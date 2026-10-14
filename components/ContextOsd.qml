import QtQuick

// A compact transient OSD that visually originates from the module which
// caused the change. It is display-only: the ShellSurface input mask remains
// click-through underneath it. There is no idle/repeating animation.
Item {
    id: root

    property var theme
    property var bar
    property int barHeight: 34

    property real reveal: 0
    property real shellMorphOpacity: 1
    readonly property color semanticColor: !root.theme ? "#c1a36a"
        : root.bar && root.bar.osdSeverity === "urgent" ? root.theme.urgent
        : root.bar && root.bar.osdSeverity === "actionable" ? root.theme.goldLight : root.theme.text

    readonly property bool hasProgress: !!bar && isFinite(bar.osdValue) && bar.osdValue >= 0
    readonly property real progress: root.hasProgress ? Math.max(0, Math.min(1, bar.osdValue)) : 0
    readonly property real targetCenter: bar && bar.osdOriginX >= 0 ? bar.osdOriginX : width / 2

    width: Math.min(238, Math.max(180, parent ? parent.width - 24 : 238))
    height: root.bar && root.bar.osdDetail ? 74 : 54
    x: parent ? Math.max(10, Math.min(parent.width - width - 10, root.targetCenter - width / 2)) : 0
    y: root.barHeight + 5 - (1 - root.reveal) * 8
    opacity: root.reveal * root.shellMorphOpacity
    visible: root.opacity > 0.01

    Behavior on x {
        NumberAnimation {
            duration: root.theme && root.theme.quietMotion ? 0 : root.theme && root.theme.motion ? root.theme.motion.spatial : 320
            easing.type: Easing.OutQuart
        }
    }
    Behavior on y {
        NumberAnimation {
            duration: root.theme && root.theme.quietMotion ? 0 : root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.OutCubic
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: root.theme && root.theme.quietMotion ? 0 : root.theme && root.theme.motion ? root.theme.motion.effects : 140
            easing.type: Easing.OutCubic
        }
    }

    function present() {
        root.reveal = 1
        hideTimer.restart()
    }

    Connections {
        target: root.bar
        ignoreUnknownSignals: true
        function onOsdSerialChanged() { root.present() }
    }

    Timer {
        id: hideTimer
        interval: root.bar ? root.bar.osdDuration : 1350
        repeat: false
        onTriggered: root.reveal = 0
    }

    // Small semantic origin trace: the OSD appears to detach from the active
    // module instead of behaving like an unrelated center-screen popup.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: 28 * root.reveal
        height: 2
        radius: 1
        color: root.semanticColor
        opacity: 0.88
    }

    Rectangle {
        y: 4
        width: parent.width
        height: parent.height - 4
        radius: 12
        color: root.theme ? root.theme.withAlpha(root.theme.background, 0.96) : "#f5130714"
        border.width: 1
        border.color: root.theme ? root.theme.withAlpha(root.theme.border, 0.34) : "#57ffffff"

        Row {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: root.hasProgress ? 8 : 12
            spacing: 9

            Text {
                width: 20
                text: root.bar ? root.bar.osdIcon : ""
                color: root.semanticColor
                font.family: root.theme ? root.theme.fontFamily : "HeavyData Nerd Font"
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                width: Math.max(0, content.width - 29)
                text: root.bar ? root.bar.osdLabel : ""
                textFormat: Text.PlainText
                color: root.theme ? root.theme.text : "white"
                font.family: "sans-serif"
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        Text {
            x: 41; y: 32; width: parent.width - 53
            visible: !!root.bar && !!root.bar.osdDetail
            text: root.bar ? root.bar.osdDetail : ""
            textFormat: Text.PlainText; elide: Text.ElideRight
            color: root.theme ? root.theme.textMuted : "white"; font.pixelSize: 10
        }
        Rectangle {
            visible: root.hasProgress
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 8
            height: 3
            radius: 1.5
            color: root.theme ? root.theme.withAlpha(root.theme.border, 0.14) : "#24ffffff"

            Rectangle {
                width: parent.width * root.progress
                height: parent.height
                radius: parent.radius
                color: root.semanticColor
                Behavior on width {
                    NumberAnimation {
                        duration: root.theme && root.theme.quietMotion ? 0 : root.theme && root.theme.motion ? root.theme.motion.standard : 180
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
