import QtQuick

Rectangle {
    id: root

    property var theme
    property var compositor
    property var settings
    property var workspace: null
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool compact: false
    property bool interactive: true
    property var selectedWindowId: -1
    property real palettePosition: 0.5

    signal selectedWindowChangedByUser(var windowId)
    signal activateWindowRequested(var windowId)
    signal closeWindowRequested(var windowId)
    signal fullscreenWindowRequested(var windowId)
    signal floatingWindowRequested(var windowId)

    readonly property int workspaceId: root.workspace && root.workspace.id !== undefined
        ? Number(root.workspace.id) : -1
    readonly property var workspaceWindows: root.compositor && root.workspaceId >= 0
        ? root.compositor.windowsForWorkspace(root.workspaceId) : []
    readonly property string workspaceName: root.compositor && root.workspace
        ? root.compositor.workspaceLabel(root.workspace, root.settings) : "—"
    readonly property int padding: root.compact ? 9 : 18
    readonly property int headerHeight: root.compact ? 24 : 34
    readonly property real contentX: root.padding
    readonly property real contentY: root.headerHeight + root.padding
    readonly property real contentWidth: Math.max(1, root.width - root.padding * 2)
    readonly property real contentHeight: Math.max(1, root.height - root.headerHeight - root.padding * 2)
    readonly property color stageMaterial: root.theme.wallpaperMaterialAt(root.palettePosition)
    readonly property color stageFrame: root.theme.wallpaperFrameAt(root.palettePosition)

    radius: root.compact ? 12 : 20
    color: root.theme.withAlpha(root.stageMaterial, root.compact ? 0.70 : 0.86)
    border.width: root.workspace && root.workspace.is_focused ? 2 : 1
    border.color: root.workspace && root.workspace.is_focused
        ? root.theme.withAlpha(root.stageFrame, 0.74)
        : root.theme.withAlpha(root.stageFrame, 0.20)
    clip: true

    function windowSort(a, b) {
        const ap = a && a.layout ? a.layout.pos_in_scrolling_layout : null
        const bp = b && b.layout ? b.layout.pos_in_scrolling_layout : null
        if (ap && bp) {
            if (Number(ap[0]) !== Number(bp[0])) return Number(ap[0]) - Number(bp[0])
            return Number(ap[1]) - Number(bp[1])
        }
        if (ap) return -1
        if (bp) return 1
        return Number(a.id || 0) - Number(b.id || 0)
    }

    function tiledWindows() {
        return root.workspaceWindows.filter(win => win && !win.is_floating).slice().sort(root.windowSort)
    }

    function floatingWindows() {
        return root.workspaceWindows.filter(win => win && win.is_floating)
    }

    function columnKey(win, fallbackIndex) {
        const pos = win && win.layout ? win.layout.pos_in_scrolling_layout : null
        return pos && pos.length > 0 ? Number(pos[0]) : fallbackIndex + 1
    }

    function rowKey(win, fallbackIndex) {
        const pos = win && win.layout ? win.layout.pos_in_scrolling_layout : null
        return pos && pos.length > 1 ? Number(pos[1]) : fallbackIndex + 1
    }

    function tileSize(win) {
        const size = win && win.layout ? win.layout.tile_size : null
        if (size && size.length >= 2)
            return [Math.max(80, Number(size[0]) || 320), Math.max(80, Number(size[1]) || 240)]
        return [320, 240]
    }

    function tiledGeometry(win) {
        const windows = root.tiledWindows()
        const columns = []
        const columnMap = ({})
        for (let i = 0; i < windows.length; ++i) {
            const key = String(root.columnKey(windows[i], i))
            if (!columnMap[key]) {
                columnMap[key] = {key: key, width: 0, windows: []}
                columns.push(columnMap[key])
            }
            const size = root.tileSize(windows[i])
            columnMap[key].width = Math.max(columnMap[key].width, size[0])
            columnMap[key].windows.push(windows[i])
        }
        columns.sort((a, b) => Number(a.key) - Number(b.key))
        const gap = root.compact ? 5 : 10
        let totalWidth = Math.max(1, (columns.length - 1) * gap)
        for (const column of columns) totalWidth += column.width
        const scaleX = root.contentWidth / totalWidth
        const targetKey = String(root.columnKey(win, windows.indexOf(win)))
        let x = root.contentX
        for (const column of columns) {
            const colWidth = Math.max(root.compact ? 46 : 78, column.width * scaleX)
            if (column.key === targetKey) {
                const rows = column.windows.slice().sort((a, b) => root.rowKey(a, 0) - root.rowKey(b, 0))
                let totalHeight = Math.max(1, (rows.length - 1) * gap)
                for (const row of rows) totalHeight += root.tileSize(row)[1]
                const scaleY = root.contentHeight / totalHeight
                let y = root.contentY
                for (const row of rows) {
                    const rowHeight = Math.max(root.compact ? 36 : 64, root.tileSize(row)[1] * scaleY)
                    if (Number(row.id) === Number(win.id))
                        return {x: x, y: y, width: colWidth, height: Math.min(root.contentY + root.contentHeight - y, rowHeight)}
                    y += rowHeight + gap
                }
            }
            x += colWidth + gap
        }
        return {x: root.contentX, y: root.contentY, width: 100, height: 80}
    }

    function floatingGeometry(win, fallbackIndex) {
        const size = root.tileSize(win)
        const pos = win && win.layout ? win.layout.tile_pos_in_workspace_view : null
        const sw = Math.max(1, Number(root.screenWidth) || 1920)
        const sh = Math.max(1, Number(root.screenHeight) || 1080)
        const sx = root.contentWidth / sw
        const sy = root.contentHeight / sh
        let width = Math.max(root.compact ? 54 : 96, Math.min(root.contentWidth * 0.62, size[0] * sx))
        let height = Math.max(root.compact ? 40 : 70, Math.min(root.contentHeight * 0.62, size[1] * sy))
        let x = pos && pos.length >= 2 ? root.contentX + Number(pos[0]) * sx
            : root.contentX + root.contentWidth * 0.5 - width * 0.5 + fallbackIndex * 12
        let y = pos && pos.length >= 2 ? root.contentY + Number(pos[1]) * sy
            : root.contentY + root.contentHeight * 0.5 - height * 0.5 + fallbackIndex * 10
        x = Math.max(root.contentX, Math.min(root.contentX + root.contentWidth - width, x))
        y = Math.max(root.contentY, Math.min(root.contentY + root.contentHeight - height, y))
        return {x: x, y: y, width: width, height: height}
    }

    function halleyGeometry(win) {
        const windows = root.workspaceWindows
        if (!win || windows.length === 0)
            return {x: root.contentX, y: root.contentY, width: 100, height: 80}
        let minX = Number.POSITIVE_INFINITY
        let minY = Number.POSITIVE_INFINITY
        let maxX = Number.NEGATIVE_INFINITY
        let maxY = Number.NEGATIVE_INFINITY
        for (const item of windows) {
            if (!item) continue
            const x = Number(item.x || 0)
            const y = Number(item.y || 0)
            const w = Math.max(1, Number(item.width || 1))
            const h = Math.max(1, Number(item.height || 1))
            minX = Math.min(minX, x)
            minY = Math.min(minY, y)
            maxX = Math.max(maxX, x + w)
            maxY = Math.max(maxY, y + h)
        }
        const worldWidth = Math.max(1, maxX - minX)
        const worldHeight = Math.max(1, maxY - minY)
        const scale = Math.min(root.contentWidth / worldWidth, root.contentHeight / worldHeight)
        const usedWidth = worldWidth * scale
        const usedHeight = worldHeight * scale
        const offsetX = root.contentX + (root.contentWidth - usedWidth) / 2
        const offsetY = root.contentY + (root.contentHeight - usedHeight) / 2
        return {
            x: offsetX + (Number(win.x || 0) - minX) * scale,
            y: offsetY + (Number(win.y || 0) - minY) * scale,
            width: Math.max(root.compact ? 54 : 96, Number(win.width || 1) * scale),
            height: Math.max(root.compact ? 40 : 70, Number(win.height || 1) * scale)
        }
    }

    function geometryFor(win, index) {
        if (root.compositor && root.compositor.compositorName === "Halley")
            return root.halleyGeometry(win)
        return win && win.is_floating ? root.floatingGeometry(win, index) : root.tiledGeometry(win)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.headerHeight
        color: root.theme.withAlpha(root.theme.text, 0.025)

        Row {
            anchors.fill: parent
            anchors.leftMargin: root.padding
            anchors.rightMargin: root.padding
            spacing: 7

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.theme.drawer.icons.workspace
                color: root.workspace && root.workspace.is_focused ? root.stageFrame : root.theme.drawer.text
                font.family: root.theme.drawer.iconFont
                font.pixelSize: root.compact ? 10 : 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.workspaceName
                color: root.theme.drawer.text
                font.family: root.theme.drawer.labelFont
                font.pixelSize: root.compact ? 9 : 12
                font.weight: Font.DemiBold
            }
            Item { width: 1; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.workspaceWindows.length + (root.workspaceWindows.length === 1 ? " window" : " windows")
                color: root.theme.drawer.muted
                font.family: root.theme.drawer.labelFont
                font.pixelSize: root.compact ? 7 : 9
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.workspaceWindows.length === 0
        text: root.compositor && root.compositor.compositorName === "Halley" ? "No nodes in this context" : "Empty workspace"
        color: root.theme.drawer.muted
        font.family: root.theme.drawer.labelFont
        font.pixelSize: root.compact ? 9 : 13
    }

    Repeater {
        model: root.workspaceWindows
        delegate: WindowTile {
            required property var modelData
            required property int index
            readonly property var geometry: root.geometryFor(modelData, index)
            x: geometry.x
            y: geometry.y
            width: Math.max(1, geometry.width)
            height: Math.max(1, geometry.height)
            z: modelData && modelData.is_floating ? 3 : 2
            theme: root.theme
            windowData: modelData
            compact: root.compact
            interactive: root.interactive
            allowFullscreen: !root.compositor || root.compositor.supportsToggleFullscreen !== false
            allowFloating: !root.compositor || root.compositor.supportsToggleFloating !== false
            allowClose: !root.compositor || root.compositor.supportsCloseWindow !== false
            palettePosition: root.palettePosition
            selected: Number(modelData.id) === Number(root.selectedWindowId)
            onSelectedRequested: id => root.selectedWindowChangedByUser(id)
            onActivateRequested: id => root.activateWindowRequested(id)
            onCloseRequested: id => root.closeWindowRequested(id)
            onFullscreenRequested: id => root.fullscreenWindowRequested(id)
            onFloatingRequested: id => root.floatingWindowRequested(id)
        }
    }
}
