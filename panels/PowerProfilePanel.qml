import QtQuick
import "../components"

DrawerPage {
    id: root
    property var stats

    DrawerHeader {
        width: parent.width
        theme: root.theme
        iconText: theme.drawer.icons.balanced
        title: "Power profile"
        subtitle: "Choose how your system uses power"
        onCloseClicked: root.closeRequested()
    }

    DepthSection {
        sceneProgress: root.sceneProgress
        depthIndex: 0
        width: parent.width
        theme: root.theme
        label: "Performance mode"
        summary: "Current · " + root.theme.drawer.profileLabel(root.stats ? root.stats.powerProfile : "")

        Row {
            width: parent.width
            spacing: root.theme.drawer.smallGap
            Repeater {
                model: [
                    {key: "power-saver", label: "Power saver", icon: root.theme.drawer.icons.saver},
                    {key: "balanced", label: "Balanced", icon: root.theme.drawer.icons.balanced},
                    {key: "performance", label: "Performance", icon: root.theme.drawer.icons.performance}
                ]
                delegate: ActionTile {
                    required property var modelData
                    objectName: "profile-" + modelData.key
                    width: (parent.width - 2 * root.theme.drawer.smallGap) / 3
                    height: 82
                    theme: root.theme
                    text: modelData.label
                    iconText: modelData.icon
                    checked: !!root.stats && root.stats.powerProfile === modelData.key
                    enabled: !root.theme.profileBusy && !!root.stats && root.stats.powerProfile !== "unknown"
                    onClicked: root.theme.setPowerProfile(modelData.key)
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.theme.profileError || (root.theme.profileBusy ? "Applying profile…"
                : "Gold marks the active system policy; select another profile to switch.")
            color: root.theme.profileError ? root.theme.drawer.danger : root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 10
        }
    }
}
