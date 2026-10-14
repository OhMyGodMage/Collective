import QtQuick
import QtQuick.Controls
import Quickshell
import "../components"

DrawerPage {
    id: root
    property int viewMonth: currentClock.date.getMonth()
    property int viewYear: currentClock.date.getFullYear()

    SystemClock { id: currentClock; precision: SystemClock.Minutes }

    function previousMonth() {
        if (viewMonth === 0) { viewMonth = 11; viewYear-- } else viewMonth--
    }
    function nextMonth() {
        if (viewMonth === 11) { viewMonth = 0; viewYear++ } else viewMonth++
    }
    function resetToday() {
        viewMonth = currentClock.date.getMonth()
        viewYear = currentClock.date.getFullYear()
    }

    DrawerHeader {
        width: parent.width; theme: root.theme
        iconText: theme.drawer.icons.calendar
        title: "Calendar"
        subtitle: Qt.formatDate(currentClock.date, "dddd, MMMM d")
        onCloseClicked: root.closeRequested()
    }

    Row {
        width: parent.width; height: 30

        ActionTile {
            width: 34; height: 28; theme: root.theme; horizontal: true
            iconText: ""; text: ""
            onClicked: root.previousMonth()
        }

        Item {
            width: parent.width - 68; height: 28
            Text {
                anchors.fill: parent
                text: Qt.locale().monthName(root.viewMonth, Locale.LongFormat) + " " + root.viewYear
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 15; font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.resetToday()
            }
        }

        ActionTile {
            width: 34; height: 28; theme: root.theme; horizontal: true
            iconText: ""; text: ""
            onClicked: root.nextMonth()
        }
    }

    DayOfWeekRow {
        width: parent.width; height: 24; locale: Qt.locale()
        delegate: Text {
            required property var model
            text: model.shortName
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    MonthGrid {
        id: grid
        width: parent.width; height: 214
        month: root.viewMonth; year: root.viewYear
        locale: Qt.locale(); spacing: 0

        delegate: Item {
            required property var model
            Rectangle {
                anchors.centerIn: parent
                width: 30; height: 30; radius: 8
                color: model.today ? root.theme.drawer.selected
                    : dayMouse.containsMouse && model.month === grid.month
                        ? root.theme.drawer.hover : "transparent"
                border.width: model.today ? 1 : 0
                border.color: root.theme.drawer.accent
            }
            Text {
                anchors.centerIn: parent
                text: model.day
                color: model.month === grid.month ? root.theme.drawer.text : root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont; font.pixelSize: 12
            }
            MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true }
        }
    }

    Text {
        width: parent.width
        text: "Click the month to return to today"
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: 10
        horizontalAlignment: Text.AlignHCenter
    }
}
