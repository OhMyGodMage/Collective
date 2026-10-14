import QtQuick

Rectangle {
    id: root
    property var theme
    property string iconText: ""
    property string title: ""
    property string valueText: ""
    property string detail: ""
    property real progress: -1
    property bool compact: false

    // Numeric mode interpolates sampled telemetry instead of snapping text.
    property bool numericMode: false
    property real numericValue: 0
    property int numericDecimals: 0
    property string numericSuffix: ""
    property real animatedValue: numericValue

    // Expanded details are intentionally optional. Gold marks this explicit
    // selected/expanded state; ordinary card decoration remains neutral.
    property string expandedDetail: ""
    readonly property bool expandable: expandedDetail.length > 0 && !compact
    property bool expanded: false
    readonly property bool hovered: cardMouse.containsMouse

    implicitHeight: compact ? 68 : (expanded && expandable ? 142 : 104)
    radius: theme.drawer.radius
    color: hovered && expandable ? theme.drawer.hover : theme.drawer.surface
    border.width: expanded && expandable ? 1 : 0
    border.color: theme.drawer.accent

    Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
    Behavior on implicitHeight {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
            easing.type: Easing.OutCubic
        }
    }
    Behavior on animatedValue {
        NumberAnimation {
            duration: root.theme && root.theme.motion ? root.theme.motion.standard : 180
            easing.type: Easing.OutCubic
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: root.compact ? 10 : 12
        spacing: root.compact ? 7 : 6

        Row {
            width: parent.width
            spacing: 6
            Text {
                text: root.iconText
                color: root.expanded && root.expandable ? root.theme.drawer.accent : root.theme.drawer.text
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 12
                Behavior on color { ColorAnimation { duration: root.theme.drawer.duration } }
            }
            Text {
                width: Math.max(0, parent.width - (root.expandable ? 40 : 22))
                text: root.title
                elide: Text.ElideRight
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: 11
            }
            Text {
                visible: root.expandable
                width: 18
                text: root.expanded ? root.theme.drawer.icons.chevronUp : root.theme.drawer.icons.chevronDown
                horizontalAlignment: Text.AlignRight
                color: root.expanded ? root.theme.drawer.accent : root.theme.drawer.muted
                font.family: root.theme.drawer.iconFont
                font.pixelSize: 10
            }
        }

        Text {
            width: parent.width
            text: root.numericMode
                ? Number(root.animatedValue).toFixed(root.numericDecimals) + root.numericSuffix
                : root.valueText
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: root.theme.drawer.text
            font.family: root.theme.drawer.labelFont
            font.pixelSize: root.compact ? 14 : 20
            font.weight: Font.DemiBold
        }

        Text {
            width: parent.width
            text: root.detail
            elide: Text.ElideRight
            visible: text.length > 0
            textFormat: Text.PlainText
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 11
        }

        MetricBar {
            width: parent.width
            height: 4
            theme: root.theme
            visible: root.progress >= 0
            value: root.progress
        }

        Text {
            width: parent.width
            visible: root.expandable && (root.expanded || opacity > 0)
            opacity: root.expanded ? 1 : 0
            text: root.expandedDetail
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            color: root.theme.drawer.muted
            font.family: root.theme.drawer.labelFont
            font.pixelSize: 10
            Behavior on opacity { NumberAnimation { duration: root.theme.drawer.duration } }
        }
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        enabled: root.expandable
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.expanded = !root.expanded
    }
}
