import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: root

    property var screenTarget
    property var compositor
    property var settings
    property var theme
    property string screenName: ""
    property bool suppressed: false

    property var catalogue: []
    property bool catalogueReady: false
    property bool groupsOpen: false
    property string selectedCategory: "All"
    property bool pointerInside: false
    property bool dragging: false
    property int lastDragTarget: -1
    property real pointerX: -10000
    property real pointerY: -10000
    readonly property bool pointerOverDock: root.pointerInside
        && root.pointerY >= root.dockY
        && root.pointerY <= root.dockY + root.dockHeight
    property real baseIconSize: 38
    readonly property real basePitch: Math.max(24, Math.min(52,
        (root.width - 120) / Math.max(1, root.visibleApps.length) - 13))
    property real dockHeight: 64
    // Align the dock's bottom edge with the former shadow's bottom edge.
    property real dockY: root.height - 16 - root.dockHeight
    // Local pin state lets rapid drag-reorder updates coalesce into one atomic
    // settings write instead of racing the Settings service's single-write gate.
    property var pinnedIds: []

    readonly property bool autoHidden: hideTimerTriggered
    property bool hideTimerTriggered: false
    // 20px total glass inset + the 40px app-menu target + the icon pitches.
    // Keep the shell's right edge tight to the menu instead of reserving an
    // additional empty tail after it.
    readonly property real dockWidth: Math.max(108, Math.min(root.width - 32,
        60 + root.visibleApps.length * root.basePitch))
    readonly property real dockX: (root.width - root.dockWidth) / 2
    readonly property real popoutWidth: Math.min(root.width - 32, Math.max(340, Math.min(620, root.catalogue.length * 52)))
    readonly property real popoutX: (root.width - root.popoutWidth) / 2
    readonly property var appCategories: {
        const values = ["All"]
        for (const app of root.catalogue) {
            const category = app && Array.isArray(app.categories) ? String(app.categories[0] || "") : ""
            if (category && values.indexOf(category) < 0 && values.length < 8)
                values.push(category)
        }
        return values
    }
    readonly property var groupedCatalogue: root.selectedCategory === "All"
        ? root.catalogue
        : root.catalogue.filter(app => Array.isArray(app.categories) && app.categories.indexOf(root.selectedCategory) >= 0)
    // Build identity indexes only when catalogue data changes, rather than
    // scanning every desktop entry for each window during visibleApps updates.
    readonly property var catalogueById: {
        const result = Object.create(null)
        for (const app of root.catalogue) {
            if (app && app.id !== undefined)
                result[String(app.id)] = app
        }
        return result
    }
    readonly property var catalogueByIdentity: {
        const result = Object.create(null)
        for (const app of root.catalogue) {
            if (!app || !Array.isArray(app.aliases))
                continue
            for (const alias of app.aliases) {
                const identity = root.normalizeIdentity(alias)
                if (identity && result[identity] === undefined)
                    result[identity] = app
            }
        }
        return result
    }
    readonly property var windowsOnScreen: {
        if (!root.compositor || !Array.isArray(root.compositor.windows))
            return []
        return root.compositor.windows.filter(win => win
            && (!root.screenName || !win.output || String(win.output) === root.screenName))
    }
    // Group the current output's windows once. App lookup and group retrieval
    // below are then constant-time during dock model construction.
    readonly property var windowsByIdentity: {
        const result = Object.create(null)
        for (const win of root.windowsOnScreen) {
            const identity = root.normalizeIdentity(win.app_id)
            if (!identity)
                continue
            if (!result[identity])
                result[identity] = []
            result[identity].push(win)
        }
        return result
    }
    readonly property var windowsByAppId: {
        const result = Object.create(null)
        for (const win of root.windowsOnScreen) {
            const app = root.catalogueByIdentity[root.normalizeIdentity(win.app_id)]
            if (!app)
                continue
            if (!result[app.id])
                result[app.id] = []
            result[app.id].push(win)
        }
        return result
    }
    readonly property var visibleApps: {
        const result = []
        const used = {}
        const pins = Array.isArray(root.pinnedIds) ? root.pinnedIds : []
        for (let i = 0; i < pins.length; ++i) {
            const app = root.catalogueById[String(pins[i])]
            if (!app)
                continue
            const matches = root.windowsForApp(app)
            result.push(Object.assign({}, app, {windows: matches, pinned: true}))
            used[app.id] = true
        }
        for (const win of root.windowsOnScreen) {
            const app = root.appForWindow(win)
            if (app && !used[app.id]) {
                result.push(Object.assign({}, app, {windows: root.windowsForApp(app), pinned: false}))
                used[app.id] = true
            } else if (!app) {
                const raw = String(win.app_id || "application-x-executable")
                const id = "window:" + raw.toLowerCase()
                if (!used[id]) {
                    result.push({
                        id: id, name: raw, icon: raw, aliases: [raw.toLowerCase()],
                        windows: root.windowsForAppId(raw), pinned: false, transient: true
                    })
                    used[id] = true
                }
            }
        }
        return result
    }
    readonly property color glassTint: theme && typeof theme.wallpaperMaterialAt === "function"
        ? theme.wallpaperMaterialAt(0.5) : (settings ? settings.materialColor : "#241d2b")
    readonly property color glassEdge: theme && typeof theme.wallpaperFrameAt === "function"
        ? theme.wallpaperFrameAt(0.5) : (settings ? settings.borderColor : "#ffffff")
    readonly property color glassAccent: theme ? theme.goldLight : (settings ? settings.accentColor : "#c1a36a")
    readonly property color foreground: theme ? theme.text : (settings ? settings.textColor : "#ffffff")
    readonly property int motionFast: theme && theme.motion ? theme.motion.fast : 110
    readonly property int motionSpatial: theme && theme.motion ? theme.motion.spatial : 320

    screen: screenTarget
    anchors { left: true; right: true; bottom: true }
    implicitHeight: 420
    exclusiveZone: 0
    color: "transparent"
    visible: !!root.compositor && root.compositor.isHyprland && !root.suppressed
    focusable: false
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    // The reveal hitbox follows the dock's horizontal footprint and extends
    // from its resting position to the screen edge below it. This remains
    // stable while the dock animates out of view.
    mask: Region {
        x: root.dockX
        y: root.dockY
        width: root.dockWidth
        height: Math.max(0, root.height - root.dockY)

        Region {
            x: root.popoutX
            y: 18
            width: root.groupsOpen && !root.autoHidden ? root.popoutWidth : 0
            height: root.groupsOpen && !root.autoHidden ? 280 : 0
            intersection: Intersection.Combine
        }
    }

    function normalizeIdentity(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[^a-z0-9]/g, "")
    }

    function appForWindow(win) {
        if (!win)
            return null
        const identity = root.normalizeIdentity(win.app_id || "")
        return identity ? (root.catalogueByIdentity[identity] || null) : null
    }

    function windowsForApp(app) {
        if (!app)
            return []
        return root.windowsByAppId[app.id] || []
    }

    function windowsForAppId(appId) {
        const identity = root.normalizeIdentity(appId)
        return identity ? (root.windowsByIdentity[identity] || []) : []
    }

    function activateApp(app) {
        if (!app)
            return
        const matches = app.windows && app.windows.length > 0 ? app.windows : root.windowsForApp(app)
        if (matches.length > 0) {
            const focused = matches.find(win => win.is_focused) || matches[0]
            root.compositor.focusWindow(focused.id)
        } else if (!app.transient) {
            Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/dock-apps.py", "launch", app.id])
        }
        root.groupsOpen = false
        root.reveal()
    }

    function savePins(next) {
        root.pinnedIds = next.slice(0, 48)
        pinSaveTimer.restart()
        return true
    }

    function flushPins() {
        if (!root.settings || typeof root.settings.writeGlobalSettings !== "function")
            return
        if (root.settings.settingsWriting) {
            pinSaveTimer.restart()
            return
        }
        root.settings.writeGlobalSettings("dock", {pinned: root.pinnedIds.slice(0, 48)})
    }

    function togglePin(app) {
        if (!app || app.transient)
            return
        const next = (Array.isArray(root.pinnedIds) ? root.pinnedIds : []).slice()
        const index = next.indexOf(app.id)
        if (index >= 0)
            next.splice(index, 1)
        else if (next.length < 48)
            next.push(app.id)
        root.savePins(next)
    }

    function movePin(sourceId, targetId) {
        const next = (Array.isArray(root.pinnedIds) ? root.pinnedIds : []).slice()
        const from = next.indexOf(sourceId)
        const to = next.indexOf(targetId)
        if (from < 0 || to < 0 || from === to)
            return
        next.splice(from, 1)
        next.splice(to, 0, sourceId)
        root.savePins(next)
    }

    function reveal() {
        root.hideTimerTriggered = false
        hideTimer.restart()
    }

    function beginIdleHide() {
        if (!root.pointerInside && !root.groupsOpen && !root.dragging) {
            root.hideTimerTriggered = true
        }
    }

    Connections {
        target: root.settings
        function onDockPinnedAppsChanged() {
            if (!root.dragging && root.settings && Array.isArray(root.settings.dockPinnedApps))
                root.pinnedIds = root.settings.dockPinnedApps.slice()
        }
    }

    Timer {
        id: pinSaveTimer
        interval: 140
        repeat: false
        onTriggered: root.flushPins()
    }

    Process {
        id: catalogueProcess
        stdout: StdioCollector { id: catalogueOutput }
        stderr: StdioCollector { id: catalogueErrors }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                console.warn("collective-dock: catalogue discovery failed:", catalogueErrors.text)
                root.catalogue = []
            } else {
                try {
                    const parsed = JSON.parse(catalogueOutput.text)
                    root.catalogue = Array.isArray(parsed) ? parsed : []
                } catch (error) {
                    root.catalogue = []
                    console.warn("collective-dock: invalid catalogue output:", error)
                }
            }
            root.catalogueReady = true
        }
    }

    Timer {
        id: hideTimer
        interval: 320
        repeat: false
        onTriggered: root.beginIdleHide()
    }

    Component.onCompleted: {
        // Assign the namespace after construction. Quickshell 0.3.2 has a
        // reported IPC-registration regression when this is set inline.
        if (this.WlrLayershell !== null)
            this.WlrLayershell.namespace = "collective-dock"

        if (root.settings && Array.isArray(root.settings.dockPinnedApps))
            root.pinnedIds = root.settings.dockPinnedApps.slice()
        catalogueProcess.exec(["python3", Quickshell.shellDir + "/scripts/dock-apps.py", "catalog"])
        root.reveal()
    }

    onSuppressedChanged: {
        if (root.suppressed) {
            root.groupsOpen = false
            root.hideTimerTriggered = true
        } else {
            root.reveal()
        }
    }

    Item {
        id: dockContent
        anchors.fill: parent
        opacity: root.autoHidden ? 0 : 1
        y: root.autoHidden ? 80 : 0

        Behavior on y {
            NumberAnimation { duration: root.motionSpatial; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            NumberAnimation { duration: root.motionFast; easing.type: Easing.OutCubic }
        }

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                root.pointerInside = hovered
                if (hovered) {
                    root.pointerX = point.position.x
                    root.pointerY = point.position.y + dockContent.y
                    root.reveal()
                } else if (!root.groupsOpen) {
                    hideTimer.restart()
                }
            }
            onPointChanged: {
                root.pointerX = point.position.x
                // dockContent translates while hidden; restore panel-local Y
                // before comparing against the dock's fixed geometry.
                root.pointerY = point.position.y + dockContent.y
                root.reveal()
            }
        }

        // Specular layers preserve the wallpaper-derived glass material without
        // a detached shadow or a second silhouette beneath the dock.

        Rectangle {
            id: glass
            x: root.dockX
            y: root.dockY
            width: root.dockWidth
            height: root.dockHeight
            radius: 22
            Behavior on x { NumberAnimation { duration: root.motionSpatial; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: root.motionSpatial; easing.type: Easing.OutCubic } }
            color: Qt.rgba(root.glassTint.r, root.glassTint.g, root.glassTint.b, 0.76)
            border.width: 1
            border.color: Qt.rgba(root.glassEdge.r, root.glassEdge.g, root.glassEdge.b, 0.42)

            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.20) }
                GradientStop { position: 0.22; color: Qt.rgba(root.glassTint.r, root.glassTint.g, root.glassTint.b, 0.77) }
                GradientStop { position: 1.0; color: Qt.rgba(root.glassTint.r * 0.52, root.glassTint.g * 0.52, root.glassTint.b * 0.52, 0.92) }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: parent.radius - 1
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(root.glassAccent.r, root.glassAccent.g, root.glassAccent.b, 0.16)
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: parent.radius - 1
                color: "transparent"
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.11) }
                    GradientStop { position: 0.46; color: Qt.rgba(1, 1, 1, 0.015) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.08) }
                }
            }
        }

        Row {
            id: dockRow
            x: root.dockX + 10
            y: root.dockY + 4
            height: root.dockHeight - 8
            spacing: 0
            Behavior on x { NumberAnimation { duration: root.motionSpatial; easing.type: Easing.OutCubic } }

            Repeater {
                id: appRepeater
                model: root.visibleApps

                delegate: Item {
                    id: appDelegate
                    required property int index
                    required property var modelData
                    // Use the unexpanded pitch center: reading width here feeds the hover-driven width binding back into itself.
                    property real distance: Math.abs((dockRow.x + appDelegate.x + root.basePitch / 2) - root.pointerX)
                    property real influence: root.pointerOverDock
                        ? Math.exp(-Math.pow(distance / Math.max(16, root.basePitch * 0.62), 2)) : 0
                    property real iconScale: 1 + 0.62 * influence
                    readonly property bool directlyHovered: root.pointerOverDock
                        && distance <= root.basePitch / 2
                    // Keep the dock's footprint fixed; magnification scales
                    // the icon inside its slot without pushing the app menu away.
                    width: root.basePitch
                    height: dockRow.height

                    Item {
                        id: iconSlot
                        width: 46
                        height: 52
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        scale: appDelegate.iconScale
                        transformOrigin: Item.Bottom

                        Behavior on scale {
                            NumberAnimation { duration: root.motionFast; easing.type: Easing.OutCubic }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: root.baseIconSize
                            source: Quickshell.iconPath(modelData.icon || "application-x-executable", true)
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: -4
                            width: 4
                            height: 4
                            radius: 2
                            color: modelData.windows && modelData.windows.some(win => win.is_focused)
                                ? root.glassAccent : root.foreground
                            opacity: modelData.windows && modelData.windows.length > 0 ? 0.88 : 0
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: "transparent"
                            border.width: modelData.windows && modelData.windows.some(win => win.is_focused) ? 1.5 : 0
                            border.color: Qt.rgba(root.glassAccent.r, root.glassAccent.g, root.glassAccent.b, 0.72)
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -10
                        width: Math.max(58, appDelegate.width + 12)
                        text: modelData.name
                        color: root.foreground
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        visible: appDelegate.directlyHovered
                        opacity: appDelegate.directlyHovered ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation { duration: root.motionFast; easing.type: Easing.OutCubic }
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: root.activateApp(modelData)
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: root.togglePin(modelData)
                    }

                    DragHandler {
                        id: pinDrag
                        target: null
                        acceptedButtons: Qt.LeftButton
                        dragThreshold: 8
                        onActiveChanged: {
                            root.dragging = active
                            root.lastDragTarget = -1
                            if (!active) {
                                pinSaveTimer.restart()
                                root.reveal()
                            }
                        }
                        onActiveTranslationChanged: {
                            if (!active || !modelData.pinned)
                                return
                            const localX = appDelegate.mapToItem(dockRow, centroid.position.x, centroid.position.y).x
                            for (let i = 0; i < appRepeater.count; ++i) {
                                const target = appRepeater.itemAt(i)
                                if (!target || !target.modelData.pinned || target.modelData.id === modelData.id)
                                    continue
                                if (localX >= target.x && localX <= target.x + target.width && root.lastDragTarget !== i) {
                                    root.lastDragTarget = i
                                    root.movePin(modelData.id, target.modelData.id)
                                    break
                                }
                            }
                        }
                    }
                }
            }
            Item {
                id: appMenuButton
                width: 40
                height: dockRow.height
                // Match app-icon magnification without changing the dock's layout.
                property real distance: Math.abs((dockRow.x + x + width / 2) - root.pointerX)
                property real influence: root.pointerOverDock
                    ? Math.exp(-Math.pow(distance / Math.max(16, root.basePitch * 0.62), 2)) : 0
                property real iconScale: 1 + 0.62 * influence

                Grid {
                    anchors.centerIn: parent
                    scale: appMenuButton.iconScale
                    transformOrigin: Item.Bottom
                    Behavior on scale {
                        NumberAnimation { duration: root.motionFast; easing.type: Easing.OutCubic }
                    }
                    columns: 3
                    spacing: 3
                    Repeater {
                        model: 9
                        delegate: Rectangle {
                            width: 3
                            height: 3
                            radius: 1.5
                            color: root.foreground
                            opacity: 0.88
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 38
                    color: Qt.rgba(root.glassEdge.r, root.glassEdge.g, root.glassEdge.b, 0.22)
                }

                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        root.groupsOpen = !root.groupsOpen
                        if (root.groupsOpen) {
                            root.selectedCategory = "All"
                            root.reveal()
                        } else {
                            hideTimer.restart()
                        }
                    }
                }
            }



        }

        // The expandable application shelf is a compact grid, independent of
        // the pin row. Right-click an item to pin/unpin it for future sessions.
        Rectangle {
            id: appShelf
            x: root.popoutX
            y: root.groupsOpen ? 18 : 26
            width: root.popoutWidth
            height: 280
            radius: 24
            visible: root.groupsOpen || opacity > 0.01
            color: Qt.rgba(root.glassTint.r, root.glassTint.g, root.glassTint.b, 0.94)
            border.width: 1
            border.color: Qt.rgba(root.glassEdge.r, root.glassEdge.g, root.glassEdge.b, 0.40)
            clip: true

            Behavior on y { NumberAnimation { duration: root.motionSpatial; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: root.motionFast } }
            opacity: root.groupsOpen ? 1 : 0

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 2
                height: 1
                color: Qt.rgba(1, 1, 1, 0.48)
            }

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                Row {
                    width: parent.width
                    height: 24
                    Text {
                        id: headerTitle
                        text: "APPLICATIONS"
                        color: root.foreground
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Item {
                        width: Math.max(0, parent.width - headerTitle.implicitWidth - headerCount.implicitWidth)
                        height: 1
                    }
                    Text {
                        id: headerCount
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.groupedCatalogue.length + " shown · " + root.catalogue.length + " installed"
                        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
                        font.pixelSize: 9
                    }
                }

                Row {
                    width: parent.width
                    height: 24
                    spacing: 6
                    Repeater {
                        model: root.appCategories
                        delegate: Rectangle {
                            required property string modelData
                            width: categoryLabel.implicitWidth + 16
                            height: 22
                            radius: 11
                            color: root.selectedCategory === modelData
                                ? Qt.rgba(root.glassAccent.r, root.glassAccent.g, root.glassAccent.b, 0.24)
                                : Qt.rgba(1, 1, 1, 0.06)
                            border.width: root.selectedCategory === modelData ? 1 : 0
                            border.color: Qt.rgba(root.glassAccent.r, root.glassAccent.g, root.glassAccent.b, 0.48)
                            Text {
                                id: categoryLabel
                                anchors.centerIn: parent
                                text: modelData
                                color: root.foreground
                                font.pixelSize: 9
                            }
                            TapHandler { onTapped: root.selectedCategory = modelData }
                        }
                    }
                }

                Text {
                    anchors.centerIn: appGrid
                    visible: root.catalogueReady && root.groupedCatalogue.length === 0
                    text: root.catalogue.length === 0
                        ? "No desktop applications discovered"
                        : "No applications in this category"
                    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.62)
                    font.pixelSize: 10
                }

                GridView {
                    id: appGrid
                    width: parent.width
                    height: parent.height - 68
                    cellWidth: 76
                    cellHeight: 76
                    clip: true
                    model: root.groupedCatalogue

                    delegate: Item {
                        required property var modelData
                        width: appGrid.cellWidth
                        height: appGrid.cellHeight

                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 6
                            anchors.rightMargin: 7
                            width: 14
                            height: 14
                            radius: 7
                            visible: root.pinnedIds.indexOf(modelData.id) >= 0
                            color: Qt.rgba(root.glassAccent.r, root.glassAccent.g, root.glassAccent.b, 0.92)
                            Text {
                                anchors.centerIn: parent
                                text: "•"
                                color: root.glassTint
                                font.pixelSize: 11
                                font.weight: Font.Bold
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: 12
                            color: appHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        }

                        Column {
                            anchors.fill: parent
                            spacing: 3
                            IconImage {
                                anchors.horizontalCenter: parent.horizontalCenter
                                implicitSize: 34
                                source: Quickshell.iconPath(modelData.icon || "application-x-executable", true)
                            }
                            Text {
                                width: parent.width
                                text: modelData.name
                                color: root.foreground
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                            }
                        }

                        HoverHandler { id: appHover }
                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: root.activateApp(modelData)
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: root.togglePin(modelData)
                        }
                    }
                }
            }
        }
    }

}
