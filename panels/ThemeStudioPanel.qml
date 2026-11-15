import QtQuick
import QtQuick.Controls
import "../components"

DrawerPage {
    id: root

    readonly property var palette: root.theme ? root.theme.wallpaperPalette : null
    readonly property bool wallpaperMode: !!root.palette
        && root.palette.enabled && root.palette.gradientMode !== 0

    scrollFadeEnabled: true
    scrollIndicatorEnabled: true

    function selectDefaultTheme() {
        const settings = root.theme ? root.theme.settings : null
        if (settings) {
            const owner = settings.globalSettingsOwner || settings
            const appearance = {
                material: "#130714",
                materialHover: "#28102b",
                text: "#ffffff",
                border: "#28102b",
                accent: "#f2c96d",
                accentStrong: "#bd8d36",
                urgent: "#b84d68"
            }
            owner.materialColor = appearance.material
            owner.materialHoverColor = appearance.materialHover
            owner.textColor = appearance.text
            owner.borderColor = appearance.border
            owner.accentColor = appearance.accent
            owner.accentStrongColor = appearance.accentStrong
            owner.urgentColor = appearance.urgent
            settings.borderColor = appearance.border
            settings.writeGlobalSettings("appearance", appearance)
            settings.writeMonitorSettings("appearance", {border: appearance.border})
        }
        if (root.palette)
            root.palette.setEnabled(false)
    }

    function selectWallpaperAware() {
        if (root.palette)
            root.palette.setEnabled(true)
    }

    Row {
        width: parent.width
        height: 44
        spacing: 8

        DrawerHeader {
            width: parent.width - 38
            theme: root.theme
            iconText: ""
            title: "Theme Studio"
            subtitle: "Shape Collective's appearance"
        }

    }

    DepthSection {
        width: parent.width
        theme: root.theme
        label: "Wallpaper color balance"
        summary: "RGB offsets"

        Text {
            width: parent.width
            text: root.wallpaperMode
                ? "Adjust the extracted colors without disconnecting them from the wallpaper. Changes are saved automatically."
                : "Your wallpaper adjustments are preserved and will return when Wallpaper Aware is enabled."
            wrapMode: Text.WordWrap
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 11
        }

        RgbAdjustmentGroup {
            width: parent.width
            theme: root.theme
            palette: root.palette
            group: "frame"
            title: "Frame"
        }

        RgbAdjustmentGroup {
            width: parent.width
            theme: root.theme
            palette: root.palette
            group: "material"
            title: "Material"
        }

        RgbAdjustmentGroup {
            width: parent.width
            theme: root.theme
            palette: root.palette
            group: "accent"
            title: "Accent"
        }
    }

    DepthSection {
        width: parent.width
        theme: root.theme
        label: "Wallpaper influence"
        summary: "Intensity"

        Row {
            width: parent.width
            spacing: 8

            Text {
                width: 58
                text: "Frame"
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
            }

            Slider {
                id: frameStrengthSlider
                width: Math.max(80, parent.width - 112)
                from: 0
                to: 1
                stepSize: 0.01
                enabled: root.wallpaperMode && !root.palette.configWriting
                Binding {
                    target: frameStrengthSlider
                    property: "value"
                    value: root.palette ? root.palette.frameStrength : 1
                    when: !frameStrengthSlider.pressed
                }
                onMoved: if (root.palette) root.palette.setStrength("frame", value, false)
                onPressedChanged: if (!pressed && root.palette) root.palette.setStrength("frame", value, true)
            }

            Text {
                width: 38
                text: Math.round(frameStrengthSlider.value * 100) + "%"
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
            }
        }

        Row {
            width: parent.width
            spacing: 8

            Text {
                width: 58
                text: "Material"
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
            }

            Slider {
                id: materialStrengthSlider
                width: Math.max(80, parent.width - 112)
                from: 0
                to: 1
                stepSize: 0.01
                enabled: root.wallpaperMode && !root.palette.configWriting
                Binding {
                    target: materialStrengthSlider
                    property: "value"
                    value: root.palette ? root.palette.materialStrength : 0.88
                    when: !materialStrengthSlider.pressed
                }
                onMoved: if (root.palette) root.palette.setStrength("material", value, false)
                onPressedChanged: if (!pressed && root.palette) root.palette.setStrength("material", value, true)
            }

            Text {
                width: 38
                text: Math.round(materialStrengthSlider.value * 100) + "%"
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    DepthSection {
        width: parent.width
        theme: root.theme
        label: "Theme mode"
        summary: root.wallpaperMode ? "Wallpaper aware" : "Default palette"

        Row {
            width: parent.width
            spacing: root.theme.drawer.smallGap

            ActionTile {
                width: (parent.width - 2 * parent.spacing - 42) / 2
                height: 48
                theme: root.theme
                horizontal: true
                text: "Default Theme"
                iconText: "󰏘"
                checked: !root.wallpaperMode
                enabled: (!root.palette || !root.palette.configWriting)
                    && (!root.theme.settings || !root.theme.settings.settingsWriting)
                onClicked: root.selectDefaultTheme()
            }

            ActionTile {
                width: (parent.width - 2 * parent.spacing - 42) / 2
                height: 48
                theme: root.theme
                horizontal: true
                text: "Wallpaper Aware"
                iconText: "󰸉"
                checked: root.wallpaperMode
                enabled: !!root.palette && !root.palette.configWriting
                onClicked: root.selectWallpaperAware()
            }

            ToolButton {
                width: 42
                height: 42
                anchors.verticalCenter: parent.verticalCenter
                enabled: !!root.palette && root.wallpaperMode && !root.palette.configWriting
                hoverEnabled: true
                Accessible.name: "Reset wallpaper color adjustments"
                ToolTip.visible: hovered
                ToolTip.text: "Reset wallpaper adjustments"
                background: Rectangle {
                    radius: root.theme.drawer.radius
                    color: parent.down ? root.theme.drawer.selected
                        : parent.hovered ? root.theme.drawer.hover : root.theme.drawer.surface
                    border.width: 1
                    border.color: parent.hovered ? root.theme.drawer.accent : root.theme.drawer.outline
                }
                contentItem: Text {
                    text: "↻"
                    color: parent.parent.enabled ? root.theme.drawer.accent : root.theme.drawer.muted
                    font.pixelSize: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: if (root.palette) root.palette.resetAdjustments()
            }
        }
    }

    
    Text {
        width: parent.width
        visible: !!root.palette && root.palette.configWriting
        text: "Saving theme settings…"
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 10
        horizontalAlignment: Text.AlignHCenter
    }

}