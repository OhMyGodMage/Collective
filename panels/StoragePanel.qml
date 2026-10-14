import QtQuick
import "../components"

DrawerPage {
    id: root
    property var stats
    readonly property bool available: !!stats && stats.storageTotalBytes > 0
    property real animatedPercent: root.available ? root.stats.storagePercent : 0

    Behavior on animatedPercent {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
            easing.type: Easing.OutCubic
        }
    }

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: theme.drawer.icons.storage
        title: "Root storage"
        subtitle: root.available ? "Filesystem  /" : "Waiting for storage data"
        onCloseClicked: root.closeRequested()
    }

    // The percentage is the primary state. Capacity figures sit one depth level
    // below it so the drawer can be understood before individual numbers are read.
    Rectangle {
        width: parent.width
        height: 92
        radius: root.theme.drawer.radius
        color: root.theme.drawer.surface

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.top: parent.top
            anchors.topMargin: 12
            spacing: 10
            Text {
                text: root.available ? Math.round(root.animatedPercent) + "%" : "—"
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 37
                font.weight: Font.DemiBold
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    text: "used"
                    color: root.theme.drawer.text
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "of root filesystem"
                    color: root.theme.drawer.muted
                    font.family: root.theme.drawer.labelFont
                    font.pixelSize: 10
                }
            }
        }

        StatusPill {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: parent.top
            anchors.topMargin: 13
            theme: root.theme
            iconText: root.theme.drawer.icons.storage
            text: "/"
            important: root.available && root.animatedPercent >= 90
            accentColor: root.available && root.animatedPercent >= 90
                ? root.theme.drawer.danger : root.theme.drawer.accent
        }

        MetricBar {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 13
            height: 6
            theme: root.theme
            value: root.available ? root.stats.storagePercent / 100 : 0
            fillColor: value >= 0.9 ? theme.drawer.danger : theme.drawer.accent
        }
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        label: "Capacity"
        summary: root.available ? root.stats.storageFree + " available" : "Waiting for data"

        Row {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: [
                    {label: "Used", icon: root.theme.drawer.icons.used, value: root.available ? root.stats.storageUsed : "—"},
                    {label: "Free", icon: root.theme.drawer.icons.free, value: root.available ? root.stats.storageFree : "—"},
                    {label: "Total", icon: root.theme.drawer.icons.total, value: root.available ? root.stats.storageTotal : "—"}
                ]
                delegate: StatCard {
                    required property var modelData
                    width: (parent.width - 2 * root.theme.drawer.smallGap) / 3
                    theme: root.theme
                    compact: true
                    iconText: modelData.icon
                    title: modelData.label
                    valueText: modelData.value
                }
            }
        }
    }
}
