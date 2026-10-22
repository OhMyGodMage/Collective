import QtQuick
import Quickshell
import "../components"

// Collective context rail. It represents compositor-native context identity and
// focus state, not miniature window layouts. Every compositor backend normalizes
// its native context identity here; Halley uniquely exposes Field + Cluster slots.
Item {
    id: root

    property var barTheme
    property var compositor
    property string screenName: ""

    function sourceWorkspaces() {
        if (!root.compositor || !root.compositor.workspaces)
            return []
        const source = root.compositor.workspaces
        if (Array.isArray(source))
            return source
        if (source.values && Array.isArray(source.values))
            return source.values
        if (source.count !== undefined && source.get) {
            const result = []
            for (let i = 0; i < source.count; ++i)
                result.push(source.get(i))
            return result
        }
        return []
    }

    objectName: "workspaceRail"
    function romanNumeral(value) {
        let number = Number(value)
        if (!Number.isFinite(number) || number <= 0)
            return ""
        number = Math.floor(number)
        const numerals = [
            [1000, "M"], [900, "CM"], [500, "D"], [400, "CD"],
            [100, "C"], [90, "XC"], [50, "L"], [40, "XL"],
            [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]
        ]
        let result = ""
        for (let i = 0; i < numerals.length; ++i) {
            const pair = numerals[i]
            while (number >= pair[0]) {
                result += pair[1]
                number -= pair[0]
            }
        }
        return result
    }

    function romanizedDisplayToken(token, fallbackIndex) {
        const value = String(token || "").trim()
        if (value.length === 0)
            return fallbackIndex > 0 ? root.romanNumeral(fallbackIndex) : "•"
        if (/^\d+$/.test(value)) {
            const roman = root.romanNumeral(Number(value))
            return roman.length > 0 ? roman : value
        }
        return value
    }

    function displayLabel(workspace) {
        const name = String(workspace && workspace.name || "")
        const key = name.toLowerCase()
        const index = workspaceIndex(workspace)
        if (root.compositor && root.compositor.compositorName === "Halley") {
            if (String(workspace && workspace.context_kind || "") === "field")
                return "F"
            return index > 0 ? root.romanNumeral(index) : "C"
        }
        const settings = root.barTheme ? root.barTheme.settings : null
        const icons = settings && settings.workspaceIcons ? settings.workspaceIcons : {}
        const labels = settings && settings.workspaceLabels ? settings.workspaceLabels : {main: "1"}
        if (Object.prototype.hasOwnProperty.call(icons, key) && icons[key])
            return String(icons[key])
        if (Object.prototype.hasOwnProperty.call(labels, key) && labels[key])
            return root.romanizedDisplayToken(labels[key], index)
        return root.romanizedDisplayToken(name, index)
    }

    function windowCountForWorkspace(workspace) {
        if (!workspace || !root.compositor || !Array.isArray(root.compositor.windows))
            return 0
        if (workspace.window_count !== undefined)
            return Number(workspace.window_count)
        const id = Number(workspace.id)
        return root.compositor.windows.filter(win => win && Number(win.workspace_id) === id).length
    }

    function workspaceTooltip(workspace) {
        if (!workspace)
            return ""
        const name = String(workspace.name || "")
        const index = root.workspaceIndex(workspace)
        const count = root.windowCountForWorkspace(workspace)
        const halley = root.compositor && root.compositor.compositorName === "Halley"
        const kind = String(workspace.context_kind || "")
        const identity = name.length > 0 ? name : (halley ? "Context " + index : "Workspace " + index)
        const type = halley ? (kind === "field" ? "Field" : "Cluster " + index) + " · " : ""
        const status = workspace.is_urgent ? " · urgent" : workspace.is_focused ? " · current" : ""
        return type + identity + " · " + count + " window" + (count === 1 ? "" : "s") + status
    }

    function workspaceIndex(workspace) {
        if (!workspace)
            return 0
        if (workspace.idx !== undefined)
            return Number(workspace.idx)
        if (workspace.index !== undefined)
            return Number(workspace.index)
        return 0
    }

    readonly property var workspaces: {
        const source = root.sourceWorkspaces()
        const result = []
        for (let i = 0; i < source.length; ++i) {
            const workspace = source[i]
            if (!workspace)
                continue
            if (root.screenName.length > 0 && workspace.output && workspace.output !== root.screenName)
                continue
            result.push(workspace)
        }
        result.sort((a, b) => root.workspaceIndex(a) - root.workspaceIndex(b))
        return result
    }

    implicitHeight: root.barTheme.moduleHeight
    implicitWidth: rail.implicitWidth + 12

    Rectangle {
        anchors.fill: parent
        radius: root.barTheme.radius
        color: moduleHover.hovered
            ? root.barTheme.withAlpha(root.barTheme.moduleBgHover, 0.46)
            : root.barTheme.withAlpha(root.barTheme.text, 0.025)
        border.width: 1
        border.color: moduleHover.hovered
            ? root.barTheme.withAlpha(root.barTheme.border, 0.18)
            : root.barTheme.withAlpha(root.barTheme.border, 0.10)
        Behavior on color { ColorAnimation { duration: root.barTheme.motion.fast } }
        Behavior on border.color { ColorAnimation { duration: root.barTheme.motion.fast } }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: Math.max(0, rail.width - 8)
        height: 1
        color: root.barTheme.withAlpha(root.barTheme.border, 0.08)
    }

    Row {
        id: rail
        anchors.centerIn: parent
        spacing: 5

        Repeater {
            model: root.workspaces

            delegate: Item {
                id: workspaceItem
                required property var modelData

                readonly property int indexValue: root.workspaceIndex(modelData)
                readonly property bool focused: !!modelData.is_focused
                readonly property bool activeWorkspace: !!modelData.is_active
                readonly property bool urgentWorkspace: !!modelData.is_urgent
                readonly property bool expanded: focused || workspaceMouse.containsMouse
                readonly property string workspaceLabel: root.displayLabel(modelData)
                readonly property real lensWidth: Math.min(58, Math.max(18, workspaceLabelText.implicitWidth + 12))

                width: expanded ? lensWidth + 2 : 8
                height: 18

                Behavior on width {
                    NumberAnimation {
                        duration: root.barTheme.quietMotion ? 0 : root.barTheme.motion.standard
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: workspaceItem.expanded ? workspaceItem.lensWidth : 6
                    height: workspaceItem.focused ? 11 : workspaceItem.expanded ? 10 : 6
                    radius: height / 2
                    color: workspaceItem.urgentWorkspace
                        ? root.barTheme.withAlpha(root.barTheme.urgent, 0.22)
                        : workspaceItem.focused
                            ? root.barTheme.withAlpha(root.barTheme.moduleBgHover, 0.92)
                            : workspaceItem.expanded
                                ? root.barTheme.withAlpha(root.barTheme.moduleBgHover, 0.62)
                                : workspaceItem.activeWorkspace
                                    ? root.barTheme.withAlpha(root.barTheme.text, 0.76)
                                    : root.barTheme.withAlpha(root.barTheme.text, 0.42)
                    border.width: workspaceItem.focused || workspaceItem.urgentWorkspace ? 1 : 0
                    border.color: workspaceItem.urgentWorkspace ? root.barTheme.urgent : root.barTheme.goldLight

                    Behavior on width { NumberAnimation { duration: root.barTheme.quietMotion ? 0 : root.barTheme.motion.standard; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: root.barTheme.quietMotion ? 0 : root.barTheme.motion.standard; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: root.barTheme.motion.fast } }
                    Behavior on border.color { ColorAnimation { duration: root.barTheme.motion.fast } }

                    Text {
                        id: workspaceLabelText
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - 6)
                        visible: workspaceItem.expanded
                        text: workspaceItem.workspaceLabel
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                        color: workspaceItem.urgentWorkspace ? root.barTheme.urgent
                            : workspaceItem.focused ? root.barTheme.text : root.barTheme.textMuted
                        font.family: root.barTheme.fontFamily
                        font.pixelSize: 8
                        font.bold: workspaceItem.focused
                    }
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: workspaceItem.focused ? Math.max(14, workspaceItem.lensWidth - 6) : 0
                    height: 2
                    radius: 1
                    color: workspaceItem.urgentWorkspace ? root.barTheme.urgent : root.barTheme.goldLight
                    opacity: workspaceItem.focused ? 0.95 : 0
                    Behavior on width { NumberAnimation { duration: root.barTheme.quietMotion ? 0 : root.barTheme.motion.standard; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: root.barTheme.motion.fast } }
                }

                HoverTip {
                    target: workspaceItem
                    theme: root.barTheme
                    text: root.workspaceTooltip(workspaceItem.modelData)
                    hovered: workspaceMouse.containsMouse
                }

                HoldIndicator {
                    id: stageHold
                    anchors.fill: parent
                    z: 120
                    theme: root.barTheme
                    onTriggered: if (root.barTheme) root.barTheme.openStage("diorama", "workspaces", ({workspaceId: Number(workspaceItem.modelData.id)}))
                }

                MouseArea {
                    id: workspaceMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: stageHold.begin()
                    onReleased: stageHold.release()
                    onCanceled: stageHold.cancel()
                    onPositionChanged: event => {
                        if (pressed && (event.x < 0 || event.y < 0 || event.x > width || event.y > height))
                            stageHold.cancel()
                    }
                    onClicked: {
                        if (!stageHold.consumed && root.compositor)
                            root.compositor.focusWorkspace(String(workspaceItem.modelData.output || root.screenName), workspaceItem.indexValue)
                    }
                    onWheel: wheel => {
                        stageHold.cancel()
                        if (root.compositor)
                            root.compositor.cycleWorkspace(wheel.angleDelta.y > 0 ? -1 : 1, root.screenName)
                    }
                }
            }
        }
    }

    HoverHandler {
        id: moduleHover
    }


    WorkspaceEnhancer {
        anchors.fill: parent
        host: root
        z: 80
    }
}
