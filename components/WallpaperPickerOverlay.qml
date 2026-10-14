import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Qt.labs.folderlistmodel
import QtMultimedia

// Collective's centered, wallpaper-aware carousel. The source FolderListModel
// retains normal extension-filtered images; the bounded Python index supplements
// it with content-verified extensionless images without renaming user files.
PanelWindow {
    id: root

    property var screenTarget
    property string screenName: ""
    property var controller
    property var theme

    property string currentWallpaper: ""
    property string applyingPath: ""
    property string statusText: ""
    property string indexError: ""
    property bool statusIsError: false
    property bool applying: false
    property bool indexing: false
    property bool extensionlessIndexReady: false
    property bool currentWallpaperReady: false
    property var extensionlessEntries: []
    property int selectedIndex: -1
    property string preferredSelectionPath: ""
    property string queuedWallpaperPath: ""
    property bool rebuildingImages: false
    property int rebuildGeneration: 0

    readonly property string homePath: Quickshell.env("HOME")
    readonly property url picturesUrl: Qt.resolvedUrl("file://" + root.homePath + "/Pictures/Wallpapers")
    readonly property string selectedWallpaperPath: root.selectedIndex >= 0 && root.selectedIndex < imageModel.count
        ? String(imageModel.get(root.selectedIndex).filePath || "") : ""
    readonly property color textColor: "#f4eff8"
    readonly property color mutedColor: "#c0b8ca"
    readonly property color surfaceColor: root.theme && root.theme.wallpaperMaterialAt
        ? root.theme.wallpaperMaterialAt(0.5)
        : (root.theme && root.theme.drawer ? root.theme.drawer.surface : "#1b1820")
    readonly property color opaqueSurfaceColor: Qt.rgba(
        0.10 * 0.78 + root.accentColor.r * 0.16 + root.surfaceColor.r * 0.06,
        0.085 * 0.78 + root.accentColor.g * 0.16 + root.surfaceColor.g * 0.06,
        0.12 * 0.78 + root.accentColor.b * 0.16 + root.surfaceColor.b * 0.06,
        1.0)
    readonly property color accentColor: root.theme && root.theme.wallpaperCenterFrame
        ? root.theme.wallpaperCenterFrame
        : (root.theme && root.theme.drawer ? root.theme.drawer.accent : "#c3a6e8")
    readonly property string fontFamily: root.theme && root.theme.drawer
        ? root.theme.drawer.labelFont : "sans-serif"

    screen: root.screenTarget
    anchors { top: true; left: true; right: true; bottom: true }
    visible: !!root.controller && root.controller.open
        && root.controller.targetScreenName === root.screenName
    exclusiveZone: 0
    aboveWindows: true
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        x: 0
        y: 0
        width: root.visible ? root.width : 0
        height: root.visible ? root.height : 0
    }

    function closePicker() {
        if (root.controller)
            root.controller.close()
    }

    function displayName(path) {
        const bits = String(path || "").split("/")
        return bits.length > 0 ? bits[bits.length - 1] : String(path || "")
    }

    function pathKey(value) {
        let result = String(value || "")
        if (result.startsWith("file://"))
            result = result.slice(7)
        if (result.startsWith("~"))
            result = root.homePath + result.slice(1)
        try { result = decodeURIComponent(result) } catch (error) {}
        return result
    }

    function samePath(left, right) {
        function clean(value) {
            let result = String(value || "")
            if (result.startsWith("file://"))
                result = result.slice(7)
            if (result.startsWith("~"))
                result = root.homePath + result.slice(1)
            try { result = decodeURIComponent(result) } catch (error) {}
            return result
        }
        return clean(left) !== "" && clean(left) === clean(right)
    }

    function refreshCurrentWallpaper() {
        if (!currentProcess.running)
            currentProcess.running = true
    }

    function refreshExtensionlessImages() {
        if (extensionlessProcess.running)
            return
        root.extensionlessIndexReady = false
        root.extensionlessEntries = []
        root.indexError = ""
        root.indexing = true
        extensionlessProcess.running = true
    }

    function naturalCompare(left, right) {
        const a = String(left.fileName || "").toLowerCase().match(/\d+|\D+/g) || []
        const b = String(right.fileName || "").toLowerCase().match(/\d+|\D+/g) || []
        const count = Math.min(a.length, b.length)
        for (let i = 0; i < count; ++i) {
            const an = /^\d+$/.test(a[i])
            const bn = /^\d+$/.test(b[i])
            if (an && bn) {
                if (Number(a[i]) !== Number(b[i]))
                    return Number(a[i]) - Number(b[i])
            } else if (a[i] !== b[i]) {
                return a[i] < b[i] ? -1 : 1
            }
        }
        return a.length - b.length
    }

    function rebuildImages() {
        if (folderModel.status !== FolderListModel.Ready || !root.extensionlessIndexReady)
            return

        const generation = ++root.rebuildGeneration
        root.rebuildingImages = true
        const previousPath = root.preferredSelectionPath.length > 0
            ? root.preferredSelectionPath : root.selectedWallpaperPath
        const entries = []
        const seen = ({})
        for (let i = 0; i < folderModel.count; ++i) {
            const path = String(folderModel.get(i, "filePath") || "")
            const key = root.pathKey(path)
            if (!path || !key || seen[key])
                continue
            seen[key] = true
            entries.push({
                fileName: String(folderModel.get(i, "fileName") || root.displayName(path)),
                filePath: path,
                fileUrl: String(folderModel.get(i, "fileUrl") || "file://" + path),
                originalUrl: String(folderModel.get(i, "fileUrl") || "file://" + path),
                mimeType: ""
            })
        }
        for (const row of root.extensionlessEntries) {
            const path = String(row.path || "")
            const key = root.pathKey(path)
            if (!path || !key || seen[key])
                continue
            seen[key] = true
            entries.push({
                fileName: String(row.name || root.displayName(path)),
                filePath: path,
                fileUrl: String(row.url || "file://" + path),
                originalUrl: String(row.source_url || row.url || "file://" + path),
                mimeType: String(row.mime || "")
            })
        }
        entries.sort((a, b) => root.naturalCompare(a, b))

        imageModel.clear()
        for (const entry of entries)
            imageModel.append(entry)

        let desiredIndex = -1
        if (previousPath.length > 0) {
            for (let i = 0; i < imageModel.count; ++i) {
                if (root.samePath(imageModel.get(i).filePath, previousPath)) {
                    desiredIndex = i
                    break
                }
            }
        }
        if (desiredIndex < 0 && root.currentWallpaper.length > 0) {
            for (let i = 0; i < imageModel.count; ++i) {
                if (root.samePath(imageModel.get(i).filePath, root.currentWallpaper)) {
                    desiredIndex = i
                    break
                }
            }
        }
        if (desiredIndex < 0 && imageModel.count > 0)
            desiredIndex = 0

        root.selectedIndex = desiredIndex
        root.preferredSelectionPath = desiredIndex >= 0
            ? String(imageModel.get(desiredIndex).filePath || "") : previousPath
        Qt.callLater(() => {
            // Discard stale callbacks when folder-model and indexer signals arrive
            // close together. Only the newest rebuild may reposition the carousel.
            if (generation !== root.rebuildGeneration)
                return

            // The user may select/apply another image after this rebuild starts but
            // before this callback runs. Resolve the newest preferred path now, not
            // only the path captured before the model was rebuilt.
            let restoreIndex = desiredIndex
            const requestedPath = String(root.preferredSelectionPath || "")
            if (requestedPath.length > 0) {
                for (let i = 0; i < imageModel.count; ++i) {
                    if (root.samePath(imageModel.get(i).filePath, requestedPath)) {
                        restoreIndex = i
                        break
                    }
                }
            }

            if (restoreIndex >= 0 && restoreIndex < imageModel.count) {
                root.selectedIndex = restoreIndex
                root.preferredSelectionPath = String(imageModel.get(restoreIndex).filePath || "")
                carousel.currentIndex = restoreIndex
                carousel.positionViewAtIndex(restoreIndex, ListView.Center)
            } else {
                root.selectedIndex = -1
                root.preferredSelectionPath = requestedPath.length > 0 ? requestedPath : previousPath
                carousel.currentIndex = -1
            }
            root.rebuildingImages = false
            if (root.visible && root.currentWallpaperReady && !carousel.galleryRevealed && !carousel.entranceStarted) {
                carousel.motionEnabled = false;
                carousel.entranceProgress = 0.0;
                carousel.entranceStarted = true;
                revealAnimation.restart();
            } else if (carousel.galleryRevealed) {
                carousel.motionEnabled = true;
            }
        })
    }

    function selectIndex(index) {
        if (imageModel.count <= 0)
            return;
        const next = (Number(index) + imageModel.count) % imageModel.count;
        if (next !== root.selectedIndex && carousel.galleryRevealed)
            carousel.beginSelectionTransition();
        root.selectedIndex = next;
        root.preferredSelectionPath = String(imageModel.get(next).filePath || "");
        root.statusText = "";
        root.statusIsError = false;
        if (carousel.currentIndex !== next)
            carousel.currentIndex = next;
        carousel.positionViewAtIndex(next, ListView.Center);
    }

    function selectPath(path) {
        const target = String(path || "")
        if (target.length === 0)
            return false
        for (let i = 0; i < imageModel.count; ++i) {
            const row = imageModel.get(i)
            if (root.samePath(String(row.filePath || ""), target)) {
                root.selectIndex(i)
                return true
            }
        }
        root.preferredSelectionPath = target
        return false
    }


    function moveSelection(delta) {
        if (imageModel.count <= 0)
            return;
        const base = root.selectedIndex >= 0 ? root.selectedIndex : 0;
        root.selectIndex(base + delta);
    }

    function applyWallpaper(path) {
        const requested = String(path || "");
        if (requested.length === 0)
            return;
        root.selectPath(requested);
        if (root.applying) {
            root.queuedWallpaperPath = requested;
            return;
        }
        root.applyingPath = requested;
        root.applying = true;
        root.statusText = "Applying wallpaper…";
        root.statusIsError = false;
        applyProcess.command = ["waypaper", "--wallpaper", root.applyingPath];
        applyProcess.running = true;
    }

    function applySelectedWallpaper() {
        if (root.selectedIndex < 0 || root.selectedIndex >= imageModel.count)
            return
        const row = imageModel.get(root.selectedIndex)
        root.applyWallpaper(String(row.filePath || ""))
    }

    onVisibleChanged: {
        if (root.visible) {
            revealAnimation.stop();
            root.currentWallpaperReady = false;
            carousel.galleryRevealed = false;
            carousel.entranceStarted = false;
            carousel.entranceProgress = 0.0;
            carousel.motionSettling = false;
            carousel.motionEnabled = false;
            settleTimer.stop();
            root.statusText = "";
            root.statusIsError = false;
            root.refreshCurrentWallpaper();
            root.refreshExtensionlessImages();
            Qt.callLater(() => overlayContent.forceActiveFocus());
        } else {
            revealAnimation.stop();
            settleTimer.stop();
            carousel.motionSettling = false;
            carousel.motionEnabled = false;
            carousel.galleryRevealed = false;
            carousel.entranceStarted = false;
            carousel.entranceProgress = 0.0;
        }
    }

    FolderListModel {
        id: folderModel
        folder: root.picturesUrl
        rootFolder: root.picturesUrl
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif", "*.tif", "*.tiff"]
        caseSensitive: false
        sortCaseSensitive: false
        showDirs: false
        showFiles: true
        showHidden: false
        showOnlyReadable: true
        showDotAndDotDot: false
    }

    ListModel { id: imageModel; dynamicRoles: true }

    Connections {
        target: folderModel
        function onCountChanged() { root.rebuildImages() }
        function onStatusChanged() { root.rebuildImages() }
    }

    Process {
        id: extensionlessProcess
        command: ["python3", root.homePath + "/.config/quickshell/collective/scripts/wallpaper-index.py", root.homePath + "/Pictures/Wallpapers"]
        running: false
        stdout: StdioCollector { id: extensionlessOutput }
        stderr: StdioCollector { id: extensionlessErrors }
        onExited: (exitCode, exitStatus) => {
            root.indexing = false
            root.extensionlessIndexReady = true
            if (exitCode !== 0) {
                root.indexError = String(extensionlessErrors.text || "")
                    .trim().replace(/\s+/g, " ").slice(0, 160)
                console.warn("Collective wallpaper picker: image index failed:", root.indexError)
                root.extensionlessEntries = []
            } else {
                try {
                    const payload = JSON.parse(extensionlessOutput.text)
                    root.extensionlessEntries = Array.isArray(payload.images) ? payload.images : []
                } catch (error) {
                    root.indexError = "Could not read image-index results"
                    root.extensionlessEntries = []
                    console.warn("Collective wallpaper picker: invalid image index:", String(error))
                }
            }
            root.rebuildImages()
        }
    }

    Process {
        id: currentProcess
        command: ["waypaper", "--list"]
        running: false
        stdout: StdioCollector { id: currentOutput }
        stderr: StdioCollector { id: currentErrors }
        onExited: (exitCode, exitStatus) => {
            root.currentWallpaperReady = true;
            if (exitCode !== 0) {
                if (root.currentWallpaper.length === 0) {
                    root.statusText = "Could not read Waypaper's current wallpaper state"
                    root.statusIsError = true
                }
                root.rebuildImages();
                return
            }
            try {
                const rows = JSON.parse(currentOutput.text)
                if (!Array.isArray(rows))
                    throw new Error("Expected a JSON array")
                const row = rows.find(item => String(item.monitor || item.output || "") === root.screenName)
                    || rows.find(item => String(item.monitor || item.output || "") === "All")
                    || rows[0]
                root.currentWallpaper = row ? String(row.wallpaper || row.path || "") : ""
                root.rebuildImages()
            } catch (error) {
                root.statusText = "Could not parse Waypaper's wallpaper state"
                root.statusIsError = true
                console.warn("Collective wallpaper picker:", String(error))
                root.rebuildImages();
            }
        }
    }

    Process {
        id: applyProcess
        command: ["waypaper", "--wallpaper", root.applyingPath]
        running: false
        onExited: (exitCode, exitStatus) => {
            const completedPath = root.applyingPath;
            const queuedPath = String(root.queuedWallpaperPath || "");
            const hasDifferentQueue = queuedPath.length > 0 && !root.samePath(queuedPath, completedPath);
            root.applying = false;
            root.queuedWallpaperPath = "";
            if (currentProcess.running)
                currentProcess.running = false;
            if (exitCode === 0) {
                root.currentWallpaper = completedPath;
                if (!hasDifferentQueue) {
                    root.preferredSelectionPath = completedPath;
                    root.selectPath(completedPath);
                }
                root.statusText = "";
                root.statusIsError = false;
            } else {
                const detail = String(applyErrors.text || "").trim();
                root.statusText = detail.length > 0
                    ? "Wallpaper change failed: " + detail.slice(0, 150)
                    : "Wallpaper change failed (exit " + String(exitCode) + ")";
                root.statusIsError = true;
                console.warn("Collective wallpaper picker:", root.statusText);
            }
            if (hasDifferentQueue)
                Qt.callLater(() => root.applyWallpaper(queuedPath));
        }
        stdout: StdioCollector { id: applyOutput }
        stderr: StdioCollector { id: applyErrors }
    }

    Item {
        id: overlayContent
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Left) {
                root.moveSelection(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                root.moveSelection(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                root.closePicker()
                event.accepted = true
            } else if (event.key === Qt.Key_M && (event.modifiers & Qt.MetaModifier) !== 0) {
                root.closePicker()
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.applySelectedWallpaper()
                event.accepted = true
            }
        }

        // Full-screen input shield: during animation, a click which lands in a
        // temporary gap is resolved against the nearest visible card or consumed.
        MouseArea {
            id: outsideDismissArea
            anchors.fill: parent
            z: 200
            acceptedButtons: Qt.LeftButton
            hoverEnabled: true
            cursorShape: carousel.cardIndexAt(mouseX, mouseY) >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => {
                const hitIndex = carousel.cardIndexAt(mouse.x, mouse.y)
                if (hitIndex >= 0) {
                    root.selectIndex(hitIndex)
                    root.applyWallpaper(String(imageModel.get(hitIndex).filePath || ""))
                } else if (carousel.motionSettling) {
                    carousel.applyNearestAt(mouse.x, mouse.y)
                } else {
                    root.closePicker()
                }
            }
        }

        WheelHandler {
            id: orbitWheelHandler
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: wheel => {
                const angleDelta = wheel.angleDelta.y;
                const pixelDelta = wheel.pixelDelta.y;
                carousel.handleWheel(angleDelta, pixelDelta);
                wheel.accepted = angleDelta !== 0 || pixelDelta !== 0;
            }
        }

        Item {
            id: carousel
            anchors.fill: parent
            property int currentIndex: -1
            property bool motionEnabled: false
            property bool motionSettling: false
            property real entranceProgress: 0.0
            property bool galleryRevealed: false
            property bool entranceStarted: false
            readonly property bool reducedMotion: String(Quickshell.env("COLLECTIVE_REDUCED_MOTION") || "") === "1"
            property real wheelAccumulator: 0
            readonly property real cardWidth: Math.min(640, Math.max(260, Math.min(width * 0.335, height * 0.72)))
            readonly property real cardHeight: cardWidth * 0.5625
            readonly property real ringRadiusX: Math.min(width * 0.53, 980)
            readonly property real ringRadiusY: Math.min(height * 0.29, 310)
            readonly property real bottomFrameClearance: 8
            readonly property real frontCenterY: height - cardHeight / 2 - ringRadiusY - bottomFrameClearance
            readonly property var orbitAngles: width < 1200 ? [0, 25, 48, 65, 77, 86] : [0, 28, 54, 71, 82, 89]

            Timer {
                id: settleTimer
                interval: 250
                repeat: false
                onTriggered: carousel.motionSettling = false
            }

            NumberAnimation {
                id: revealAnimation
                target: carousel
                property: "entranceProgress"
                from: 0.0
                to: 1.0
                duration: carousel.reducedMotion ? 1 : 280
                easing.type: Easing.OutCubic
                onStarted: {
                    carousel.motionSettling = true
                    settleTimer.stop()
                }
                onFinished: {
                    carousel.galleryRevealed = true
                    carousel.motionEnabled = true
                    if (!settleTimer.running)
                        carousel.motionSettling = false
                }
            }

            function beginSelectionTransition() {
                carousel.motionSettling = true
                settleTimer.restart()
            }

            function handleWheel(angleDeltaY, pixelDeltaY) {
                const angleDelta = Number(angleDeltaY || 0);
                if (angleDelta !== 0) {
                    const steps = Math.max(1, Math.min(3, Math.round(Math.abs(angleDelta) / 120)));
                    root.moveSelection((angleDelta > 0 ? -1 : 1) * steps);
                    return;
                }
                const pixelDelta = Number(pixelDeltaY || 0);
                if (pixelDelta === 0)
                    return;
                carousel.wheelAccumulator += pixelDelta;
                const threshold = 36;
                const steps = Math.min(3, Math.floor(Math.abs(carousel.wheelAccumulator) / threshold));
                if (steps > 0) {
                    const direction = carousel.wheelAccumulator > 0 ? -1 : 1;
                    root.moveSelection(direction * steps);
                    carousel.wheelAccumulator -= (carousel.wheelAccumulator > 0 ? 1 : -1) * steps * threshold;
                }
            }

            function cardIndexAt(x, y) {
                let hitIndex = -1
                let hitZ = Number.NEGATIVE_INFINITY
                for (let i = 0; i < imageModel.count; ++i) {
                    const item = orbitCards.itemAt(i)
                    if (!item || !item.visible)
                        continue
                    const local = item.mapFromItem(carousel, x, y)
                    if (local.x >= 0 && local.x <= item.width
                            && local.y >= 0 && local.y <= item.height
                            && item.z >= hitZ) {
                        hitIndex = i
                        hitZ = item.z
                    }
                }
                return hitIndex
            }

            function applyNearestAt(x, y) {
                if (imageModel.count <= 0)
                    return false
                const directIndex = carousel.cardIndexAt(x, y)
                if (directIndex >= 0) {
                    root.selectIndex(directIndex)
                    root.applyWallpaper(String(imageModel.get(directIndex).filePath || ""))
                    return true
                }
                let bestIndex = -1
                let bestScore = Number.POSITIVE_INFINITY
                for (let i = 0; i < imageModel.count; ++i) {
                    const item = orbitCards.itemAt(i)
                    if (!item || !item.visible)
                        continue
                    const halfWidth = item.width * item.visualScale / 2 + 22
                    const halfHeight = item.height * item.visualScale / 2 + 22
                    const dx = Math.abs(x - (item.x + item.width / 2)) / Math.max(1, halfWidth)
                    const dy = Math.abs(y - (item.y + item.height / 2)) / Math.max(1, halfHeight)
                    const score = dx * dx + dy * dy
                    if (score < bestScore) {
                        bestScore = score
                        bestIndex = i
                    }
                }
                // During movement, generous normalized margins prevent a near-card click
                // from falling through to the desktop. True outside clicks remain false.
                if (bestIndex >= 0 && bestScore <= 1.45) {
                    const row = imageModel.get(bestIndex)
                    root.selectIndex(bestIndex)
                    root.applyWallpaper(String(row.filePath || ""))
                    return true
                }
                return false
            }

            function positionViewAtIndex(index, mode) {
                // Compatibility shim for the persistent-index/rebuild code.
                // This carousel is positioned on a projected elliptical arc.
            }

            onCurrentIndexChanged: {
                if (!root.rebuildingImages
                    && currentIndex >= 0 && currentIndex < imageModel.count
                    && currentIndex !== root.selectedIndex) {
                    root.selectedIndex = currentIndex
                    root.preferredSelectionPath = String(imageModel.get(currentIndex).filePath || "")
                }
            }

            Repeater {
                id: orbitCards
                model: imageModel

                delegate: Item {
                    id: card
                    required property int index
                    required property string fileName
                    required property string filePath
                    required property string fileUrl
                    required property string originalUrl
                    required property string mimeType

                    width: carousel.cardWidth
                    height: carousel.cardHeight
                    readonly property int relativeSlot: {
                        const count = imageModel.count
                        if (count <= 1 || root.selectedIndex < 0)
                            return index
                        let delta = index - root.selectedIndex
                        const half = Math.floor(count / 2)
                        if (delta > half)
                            delta -= count
                        else if (delta < -half)
                            delta += count
                        return delta
                    }
                    readonly property int distance: Math.abs(relativeSlot)
                    readonly property real theta: {
                        const slot = Math.min(distance, carousel.orbitAngles.length - 1)
                        const degrees = carousel.orbitAngles[slot]
                        return (relativeSlot < 0 ? -degrees : degrees) * Math.PI / 180.0
                    }
                    readonly property real depth: Math.cos(theta)
                    readonly property real visualScale: distance === 0 ? 1.0
                        : distance === 1 ? 0.74
                        : distance === 2 ? 0.53
                        : distance === 3 ? 0.38
                        : distance === 4 ? 0.27 : 0.19
                    readonly property real visualOpacity: distance === 0 ? 1.0
                        : distance === 1 ? 0.998
                        : distance === 2 ? 0.995
                        : distance === 3 ? 0.992
                        : distance === 4 ? 0.989 : 0.985
                    readonly property bool isCurrent: root.samePath(filePath, root.currentWallpaper)
                    readonly property bool isAnimatedAsset: String(mimeType || "").toLowerCase() === "image/gif" || /\.gif$/i.test(String(filePath || fileName || ""))
                    readonly property bool isVideoAsset: String(mimeType || "").toLowerCase().startsWith("video/") || /\.(mp4|webm|mkv|mov|m4v|avi)$/i.test(String(filePath || fileName || ""))
                    readonly property string activeVideoSource: {
                        if (!root.visible || !carousel.galleryRevealed || carousel.motionSettling
                            || carousel.reducedMotion || card.index !== root.selectedIndex || !card.isVideoAsset)
                            return ""
                        return String(card.originalUrl || "")
                    }

                    x: carousel.width / 2 + Math.sin(theta) * carousel.ringRadiusX - width / 2
                    y: carousel.frontCenterY + Math.cos(theta) * carousel.ringRadiusY - height / 2
                        + (relativeSlot === 0 ? height * (1 - visualScale) / 2 : 0)
                        - (1 - carousel.entranceProgress) * (carousel.reducedMotion ? 0 : 14)
                    z: 100 + depth * 18
                    visible: distance <= 5 && imageModel.count > 0 && root.selectedIndex >= 0
                    opacity: visualOpacity
                    Behavior on x {
                        enabled: carousel.motionEnabled && !carousel.reducedMotion
                        NumberAnimation { duration: carousel.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                    }
                    Behavior on y {
                        enabled: carousel.motionEnabled && !carousel.reducedMotion
                        NumberAnimation { duration: carousel.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        enabled: carousel.galleryRevealed && carousel.motionEnabled
                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                    }
                    transform: [
                        Rotation {
                            origin.x: card.width / 2
                            origin.y: card.height / 2
                            axis { x: 0; y: 1; z: 0 }
                            angle: Math.max(-38, Math.min(38, card.relativeSlot * 6.5))
                            Behavior on angle {
                                enabled: carousel.motionEnabled && !carousel.reducedMotion
                                NumberAnimation { duration: carousel.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                            }
                        },
                        Scale {
                            origin.x: card.width / 2
                            origin.y: card.height / 2
                            xScale: card.visualScale * (0.985 + 0.015 * carousel.entranceProgress)
                            yScale: card.visualScale * (0.985 + 0.015 * carousel.entranceProgress)
                            Behavior on xScale {
                                enabled: carousel.motionEnabled && !carousel.reducedMotion
                                NumberAnimation { duration: carousel.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                            }
                            Behavior on yScale {
                                enabled: carousel.motionEnabled && !carousel.reducedMotion
                                NumberAnimation { duration: carousel.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                            }
                        }
                    ]


                    Rectangle {
                        id: depthShadow

                        x: 9 + card.distance * 2
                        y: 13 + card.distance * 2
                        width: card.width
                        height: card.height
                        color: "#000000"
                        opacity: card.distance === 0 ? 0.42
                            : card.distance === 1 ? 0.34
                            : card.distance === 2 ? 0.26
                            : card.distance === 3 ? 0.18 : 0.12
                        visible: card.distance <= 4
                        z: -3
                    }
                    Rectangle {
                        id: contactShadow

                        x: 3
                        y: 5
                        width: card.width
                        height: card.height
                        color: "#000000"
                        opacity: card.distance === 0 ? 0.34
                            : card.distance === 1 ? 0.29
                            : card.distance === 2 ? 0.22 : 0.14
                        visible: card.distance <= 3
                        z: -2
                    }
                    Rectangle {
                        id: cardSurface
                        anchors.fill: parent
                        radius: 0
                        antialiasing: true
                        color: root.opaqueSurfaceColor
                        border.width: card.index === root.selectedIndex ? 2 : (card.isCurrent ? 1.2 : 0.6)
                        border.color: card.index === root.selectedIndex
                            ? root.accentColor
                            : card.isCurrent
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.72)
                                : Qt.rgba(1, 1, 1, 0.24)
                        clip: true

                        Image {
                            id: preview
                            anchors.fill: parent
                            anchors.margins: card.index === root.selectedIndex ? 2 : 1
                            source: card.distance <= 5 ? card.fileUrl : ""
                            asynchronous: true
                            cache: true
                            sourceSize.width: 1600
                            sourceSize.height: 1000
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            visible: status === Image.Ready
                        }

AnimatedImage {
    id: animatedPreview

    anchors.fill: parent
    anchors.margins: 2
    source: root.visible && carousel.galleryRevealed && !carousel.motionSettling && card.index === root.selectedIndex && card.isAnimatedAsset ? card.fileUrl : ""
    asynchronous: true
    cache: false
    sourceSize.width: 960
    sourceSize.height: 540
    fillMode: Image.PreserveAspectCrop
    smooth: true
    playing: root.visible && carousel.galleryRevealed && !carousel.motionSettling && !carousel.reducedMotion && card.index === root.selectedIndex && card.isAnimatedAsset && status === AnimatedImage.Ready
    visible: card.index === root.selectedIndex && card.isAnimatedAsset && status === AnimatedImage.Ready
}

                        Component {
                            id: videoPreviewComponent
                            Item {
                                id: videoPreviewLayer
                                anchors.fill: parent
                                property bool frameReady: false
                                property bool previewFailed: false

                                MediaPlayer {
                                    id: cardVideoPlayer
                                    source: card.activeVideoSource
                                    autoPlay: source.toString().length > 0
                                    loops: MediaPlayer.Infinite
                                    activeAudioTrack: -1
                                    audioOutput: AudioOutput {
                                        muted: true
                                        volume: 0.0
                                    }
                                    videoOutput: focusedVideoOutput
                                    onSourceChanged: {
                                        videoPreviewLayer.frameReady = false
                                        videoPreviewLayer.previewFailed = false
                                    }
                                    onErrorOccurred: (error, errorString) => {
                                        videoPreviewLayer.frameReady = false
                                        videoPreviewLayer.previewFailed = true
                                        console.warn("Collective wallpaper picker: video preview failed for", card.filePath, errorString)
                                    }
                                }

                                VideoOutput {
                                    id: focusedVideoOutput
                                    anchors.fill: parent
                                    visible: videoPreviewLayer.frameReady
                                    fillMode: VideoOutput.PreserveAspectCrop
                                    endOfStreamPolicy: VideoOutput.ClearOutput
                                }

                                Connections {
                                    target: focusedVideoOutput.videoSink
                                    function onVideoFrameChanged(frame) {
                                        if (card.activeVideoSource.length > 0 && !videoPreviewLayer.previewFailed)
                                            videoPreviewLayer.frameReady = true
                                    }
                                }
                            }
                        }

                        Loader {
                            id: focusedVideoPreview
                            anchors.fill: parent
                            anchors.margins: 2
                            active: root.visible && carousel.galleryRevealed && !carousel.motionSettling
                                && !carousel.reducedMotion && card.index === root.selectedIndex && card.isVideoAsset
                            visible: active && item !== null && item.frameReady
                            sourceComponent: videoPreviewComponent
                        }

                        Rectangle {
                            id: depthVeil
                            anchors.fill: parent
                            anchors.margins: 2
                            color: "#11101b"
                            opacity: card.distance === 0 ? 0.0
                                : card.distance === 1 ? 0.035
                                : card.distance === 2 ? 0.10
                                : card.distance === 3 ? 0.19
                                : card.distance === 4 ? 0.29 : 0.38
                            visible: card.distance > 0
                        }

                        Rectangle {
                            id: topEdgeLight
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            anchors.topMargin: 2
                            height: 2
                            color: card.index === root.selectedIndex ? root.accentColor : "#ffffff"
                            opacity: card.index === root.selectedIndex ? 0.96
                                : card.distance === 1 ? 0.50
                                : card.distance === 2 ? 0.28 : 0.12
                            visible: card.distance <= 3
                        }

                        Rectangle {
                            id: mediaBadge
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.rightMargin: 12
                            anchors.topMargin: 12
                            width: card.isVideoAsset ? 58 : 42
                            height: 22
                            visible: card.isVideoAsset || card.isAnimatedAsset
                            color: "#e8111018"
                            border.width: 1
                            border.color: card.index === root.selectedIndex
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.88)
                                : Qt.rgba(1, 1, 1, 0.32)
                            Text {
                                anchors.fill: parent
                                color: root.textColor
                                text: card.isVideoAsset ? "VIDEO" : "GIF"
                                font.family: root.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 28
                            text: preview.status === Image.Error && !(card.isVideoAsset && card.index === root.selectedIndex && focusedVideoPreview.item !== null && focusedVideoPreview.item.frameReady) ? "Preview unavailable" : ""
                            color: root.mutedColor
                            font.family: root.fontFamily
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            visible: preview.status === Image.Error
                        }


                    }
                }
            }
        }

        Rectangle {
            id: statusToast
            z: 1000
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: Math.min(parent.width - 32, Math.max(190, statusTextLabel.implicitWidth + 32))
            height: 42
            radius: 13
            visible: root.applying || root.statusIsError || root.indexError.length > 0
            color: root.opaqueSurfaceColor
            border.width: 1
            border.color: root.statusIsError || root.indexError.length > 0
                ? ((root.theme && root.theme.drawer) ? root.theme.drawer.danger : "#ff9d9d")
                : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.44)
            Text {
                id: statusTextLabel
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                color: root.statusIsError || root.indexError.length > 0
                    ? ((root.theme && root.theme.drawer) ? root.theme.drawer.danger : "#ff9d9d")
                    : root.textColor
                font.family: root.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
                text: root.applying ? "Applying wallpaper…"
                    : root.statusText.length > 0 ? root.statusText
                    : "Some images could not be indexed"
            }
        }
    }
}
