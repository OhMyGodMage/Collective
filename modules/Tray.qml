import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../components"

Row {
    id: root

    property var barTheme
    property var barWindow

    spacing: 10
    height: root.barTheme.moduleHeight

    Repeater {
        model: SystemTray.items

        delegate: Item {
            id: trayItem
            required property var modelData

            // Match Waybar's default tray behavior: passive StatusNotifier
            // items remain registered but are not shown.
            visible: trayItem.modelData.status !== Status.Passive
            width: visible ? 20 : 0
            height: root.barTheme.moduleHeight

            function checkedIconSource() {
                const src = trayItem.modelData.icon || ""
                const prefix = "image://icon/"

                if (src.startsWith(prefix)) {
                    let name = src.substring(prefix.length)
                    const query = name.indexOf("?")
                    if (query >= 0)
                        name = name.substring(0, query)
                    return Quickshell.iconPath(name, true)
                }

                return src
            }

            function fallbackGlyph() {
                const identity = ((trayItem.modelData.id || "") + " " +
                                  (trayItem.modelData.title || "")).toLowerCase()

                if (identity.indexOf("udiskie") >= 0 ||
                    identity.indexOf("drive-removable-media") >= 0)
                    return ""

                return ""
            }

            function displayMenu() {
                if (!trayItem.modelData.hasMenu || !root.barWindow)
                    return

                const point = root.barWindow.mapFromItem(
                    trayItem,
                    0,
                    trayItem.height + (root.barTheme.barHeight - root.barTheme.moduleHeight) / 2
                )

                trayItem.modelData.display(
                    root.barWindow,
                    Math.round(point.x),
                    Math.round(point.y)
                )
            }

            IconImage {
                id: icon
                anchors.centerIn: parent
                implicitSize: 17
                source: trayItem.checkedIconSource()
                visible: source.toString().length > 0 && status !== Image.Error
            }

            Text {
                anchors.centerIn: parent
                visible: !icon.visible
                text: trayItem.fallbackGlyph()
                color: root.barTheme.text
                font.family: root.barTheme.fontFamily
                font.pixelSize: 15
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor

                onClicked: event => {
                    if (event.button === Qt.RightButton) {
                        trayItem.displayMenu()
                    } else if (event.button === Qt.MiddleButton) {
                        trayItem.modelData.secondaryActivate()
                    } else if (trayItem.modelData.onlyMenu) {
                        trayItem.displayMenu()
                    } else {
                        trayItem.modelData.activate()
                    }
                }

                onWheel: wheel => {
                    if (wheel.angleDelta.y !== 0)
                        trayItem.modelData.scroll(wheel.angleDelta.y, false)
                }
            }

            HoverTip {
                target: trayItem
                theme: root.barTheme
                text: {
                    const title = trayItem.modelData.tooltipTitle ||
                                  trayItem.modelData.title ||
                                  trayItem.modelData.id
                    const description = trayItem.modelData.tooltipDescription || ""
                    return description.length > 0 ? title + "\n" + description : title
                }
                hovered: mouse.containsMouse
            }
        }
    }
}
