import QtQuick
import QtQuick.Controls

Column {
    id: root

    property var theme
    property var palette
    property string group: "frame"
    property string title: "Frame"

    width: parent ? parent.width : implicitWidth
    spacing: 5

    function swatchColors() {
        if (!root.palette)
            return ["transparent", "transparent", "transparent"]
        if (root.group === "frame")
            return [root.palette.hubColor, root.palette.centerColor, root.palette.statusColor]
        if (root.group === "material")
            return [root.palette.materialHubColor, root.palette.materialCenterColor, root.palette.materialStatusColor]
        return [root.palette.wallpaperPrimary, root.palette.wallpaperSecondary, root.palette.wallpaperMuted]
    }

    Row {
        width: parent.width
        spacing: 8

        Text {
            text: root.title
            color: root.theme.drawer.text
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 12
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
        }

        Item { width: Math.max(0, parent.width - 150); height: 1 }

        Repeater {
            model: root.swatchColors()
            delegate: Rectangle {
                required property var modelData
                width: 12
                height: 12
                radius: 6
                color: modelData
                border.width: 1
                border.color: root.theme.drawer.outline
            }
        }
    }

    Repeater {
        model: ["r", "g", "b"]

        delegate: Row {
            id: channelRow
            required property string modelData
            property string channel: modelData

            width: root.width
            height: 22
            spacing: 8

            Text {
                width: 12
                text: parent.channel.toUpperCase()
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                font.weight: Font.DemiBold
                verticalAlignment: Text.AlignVCenter
            }

            Slider {
                id: adjustmentSlider
                width: Math.max(80, parent.width - 72)
                height: 22
                from: -96
                to: 96
                stepSize: 1
                snapMode: Slider.SnapAlways
                enabled: !!root.palette && root.palette.enabled && !root.palette.configWriting

                Binding {
                    target: adjustmentSlider
                    property: "value"
                    value: root.palette ? root.palette.adjustmentValue(root.group, channelRow.channel) : 0
                    when: !adjustmentSlider.pressed
                }

                onMoved: {
                    if (root.palette)
                        root.palette.setAdjustment(root.group, parent.channel, value, false)
                }
                onPressedChanged: {
                    if (!pressed && root.palette)
                        root.palette.setAdjustment(root.group, parent.channel, value, true)
                }

                background: Rectangle {
                    x: adjustmentSlider.leftPadding
                    y: adjustmentSlider.topPadding + adjustmentSlider.availableHeight / 2 - height / 2
                    width: adjustmentSlider.availableWidth
                    height: 3
                    radius: 2
                    color: root.theme.drawer.track

                    Rectangle {
                        width: adjustmentSlider.visualPosition * parent.width
                        height: parent.height
                        radius: parent.radius
                        color: root.theme.drawer.accent
                    }
                }

                handle: Rectangle {
                    x: adjustmentSlider.leftPadding
                        + adjustmentSlider.visualPosition * (adjustmentSlider.availableWidth - width)
                    y: adjustmentSlider.topPadding + adjustmentSlider.availableHeight / 2 - height / 2
                    width: 11
                    height: 11
                    radius: 6
                    color: adjustmentSlider.enabled ? root.theme.drawer.text : root.theme.drawer.muted
                    border.width: 1
                    border.color: root.theme.drawer.accent
                }
            }

            Text {
                width: 38
                text: (adjustmentSlider.value > 0 ? "+" : "") + Math.round(adjustmentSlider.value)
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 10
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
