from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")

def test_audio_application_and_capture_controls():
    audio = read("panels/AudioPanel.qml")
    assert 'label: "Applications"' in audio
    assert 'label: "Microphone use"' in audio
    assert 'StreamControlRow {' in audio
    assert 'PwLinkState.Active' in audio
    assert 'function refreshPipewireGraph()' in audio
    assert 'Qt.callLater(() => root.refreshPipewireGraph())' in audio
    assert 'target: Pipewire.nodes' in audio
    assert 'target: Pipewire.linkGroups' in audio
    assert '.concat(root.streamNodes)' in audio
    assert 'PwObjectTracker { objects: root.linkGroups }' in audio
    assert 'function isPlaybackStream(node)' in audio
    assert 'property var streamNodes: []' in audio
    assert 'PwNodeType.toString(node.type)' in audio
    assert 'audiooutstream' in audio.lower()
    assert 'audioinstream' in audio.lower()
    assert 'stream/output/audio' in audio.lower()
    assert 'return !node.isSink' in audio
    assert 'target: Pipewire' in audio
    assert 'function onReadyChanged()' in audio
    assert 'No application playback streams detected' in audio
    assert 'interval:' not in audio

def test_window_drawer_is_event_backed_and_has_bounded_actions():
    panel = read("panels/WindowPanel.qml")
    assert 'supportsToggleFullscreen' in panel
    assert 'supportsToggleFloating' in panel
    assert 'supportsMoveWindowToWorkspace' in panel
    assert 'supportsCloseWindow' in panel
    assert 'root.compositor.closeWindow(root.windowId)' in panel
    assert 'root.compositor.toggleWindowState(root.windowId)' in panel
    assert 'Quickshell.execDetached(["niri"' not in panel
    assert 'Timer {' not in panel
    assert 'Array.isArray(root.compositor.windows)' in panel

def test_scene_controller_owns_scene_persistence_and_dnd():
    scene = read("services/SceneController.qml")
    hub = read("panels/HubPanel.qml")
    assert 'onSettingsWriteFinished' in scene
    assert 'settings.writeGlobalSettings("interface"' in scene
    assert 'swaync-client' in scene
    assert 'function setScene(mode)' in hub
    assert 'Process {' not in hub
    assert 'dndProbe' not in hub
    assert 'focusDnd' not in hub

def test_lab_preview_is_bounded_and_inert_guardian_is_clear():
    lab = read("components/ConfigurationLab.qml")
    assert 'Preview 20s' in lab
    assert 'interval: 1000' in lab
    assert 'previewSeconds = 20' in lab
    assert 'Gaming Guardian · future' in lab
    assert 'attentionPreview' in lab

def test_search_actions_and_media_pin_are_explicit():
    search = read("components/SearchDrawer.qml")
    media = read("panels/MediaPanel.qml")
    assert 'function localActionResults(query)' in search
    assert 'provider: "collective"' in search
    assert 'gaming scene' in search.lower()
    assert 'toggle microphone mute' in search.lower()
    assert 'property bool playerPinned: false' in media
    assert 'Pin source' in media

def test_workspace_identity_stays_abstract():
    workspaces = read("modules/Workspaces.qml")
    assert 'workspaceTooltip' in workspaces
    assert 'windowCountForWorkspace' in workspaces
    assert 'active_window_id' not in workspaces
    assert 'workspace_id' in workspaces
    assert 'BlobRect' not in workspaces

def test_keyboard_escape_and_activity_history():
    drawer = read("components/DrawerPage.qml")
    hub = read("panels/HubPanel.qml")
    bus = read("services/AttentionBus.js")
    assert 'Keys.onEscapePressed' in drawer
    assert 'forceActiveFocus' in drawer
    assert 'Recent shell activity' in hub
    assert 'activitySerial' in hub
    assert '_history.length > 32' in bus

def test_native_renderer_sources_are_unchanged_from_v36_contract():
    shell = read("components/ShellSurface.qml")
    assert 'import Caelestia.Blobs' in shell
    assert 'id: blobGroup' in shell


def test_top_drawers_can_take_keyboard_focus():
    surface = read("components/ShellSurface.qml")
    drawer = read("components/DrawerPage.qml")
    assert 'topDrawer.windowVisible' in surface
    assert 'WlrKeyboardFocus.Exclusive' in surface
    assert 'searchDrawer.open' in surface
    assert 'WlrKeyboardFocus.None' in surface
    assert 'forceActiveFocus()' in drawer
    assert 'Keys.onEscapePressed' in drawer
    host = read("components/PopoutHost.qml")
    assert 'function focusActivePanel()' in host
    assert 'Qt.callLater(() => root.focusActivePanel())' in host


def test_enter_and_return_activate_shared_drawer_controls():
    shared = [
        "components/ActionTile.qml",
        "components/QuickToggle.qml",
        "components/MediaControlButton.qml",
        "components/MediaSourceCard.qml",
        "components/ActivityRow.qml",
        "components/AudioControlRow.qml",
        "components/StreamControlRow.qml",
        "components/DrawerHeader.qml",
    ]
    for rel in shared:
        source = read(rel)
        assert "Keys.onReturnPressed" in source, rel
        assert "Keys.onEnterPressed" in source, rel
        assert ".click()" in source, rel


def test_application_streams_show_dedicated_percentage():
    stream = read("components/StreamControlRow.qml")
    assert "id: levelText" in stream
    assert 'text: root.muted ? "Muted" : Math.round(root.value * 100) + "%"' in stream
    assert "anchors.right: levelText.left" in stream
    assert 'text: root.mediaName.length > 0 ? root.mediaName : "Playback stream"' in stream



def test_living_frame_v3718_removes_rejected_top_occluder():
    frame = read("components/LivingFrame.qml")
    assert "id: topFocusOccluder" not in frame




def test_shell_surface_current_square_frame_geometry():
    surface = read("components/ShellSurface.qml")
    assert "readonly property int innerRadius: 0" in surface
    assert "readonly property real visualBarInset: 2" in surface
    assert "readonly property real visualInnerRadius: 0" in surface
    assert "readonly property real outlineInnerRadius: 0" in surface
    assert "readonly property real visualFrameThickness: root.frameThickness" in surface
    assert "settings.frameThickness - 6" in surface
    assert "root.barHeight - root.visualBarInset" in surface
    assert "borderLeft: root.visualFrameThickness - anchors.margins" in surface
    assert "borderTop: root.visualFrameThickness - anchors.margins" in surface
    assert "borderLeft: root.visualFrameThickness + root.outlineWidth - anchors.margins" in surface
    assert "borderTop: root.visualFrameThickness + root.outlineWidth - anchors.margins" in surface
    assert "radius: root.outlineInnerRadius" in surface
    assert "radius: root.visualInnerRadius" in surface
    assert "root.shellOutsideClickModal ? 0 : root.frameThickness" in surface
    assert "root.shellOutsideClickModal ? 0 : root.barHeight" in surface
    assert "stageOverlayActive" in surface and "stageOwnsInput" in surface
    for obsolete in (
        "niriWindowInnerRadius", "niriBorderWidth",
        "niriBorderOuterRadius", "visualNiriCornerOffset",
        "visualTopTrim", "visualSideTrim", "visualBottomTrim",
        "visualCornerExpansion", "visualEdgeTrim", "visualFrameTrim",
    ):
        assert obsolete not in surface


def test_corner_hub_current_compact_anchor_geometry():
    bar = read("Bar.qml")
    hub = read("modules/CornerHub.qml")
    surface = read("components/ShellSurface.qml")
    assert "readonly property int cornerHubSlotWidth: 28" in bar
    assert "readonly property int cornerHubButtonSize: 30" in bar
    assert "readonly property int cornerHubX: 1" in bar
    assert "readonly property int cornerHubY: 0" in bar
    assert "implicitWidth: root.barTheme ? root.barTheme.cornerHubButtonSize : 30" in hub
    assert 'Accessible.name: "Collective Hub"' in hub
    assert "id: cornerHub" in bar and "width: root.cornerHubButtonSize" in bar
    assert "height: Math.max(root.barHeight, bar.cornerHubY + bar.cornerHubButtonSize)" in surface
    assert "width: bar.cornerHubButtonSize" in surface


def test_v3812_media_record_and_hub_active_cleanup():
    media = read("modules/Media.qml")
    tokens = read("components/DrawerTokens.qml")
    living = read("components/LivingFrame.qml")
    workspaces = read("modules/Workspaces.qml")
    assert "id: recordIcon" in media
    assert "const outer = 6.1" in media
    assert "Two offset groove arcs" in media
    assert 'media: ""' in tokens
    assert 'readonly property bool hubOriginActive: root.activeKind === "hub"' in living
    assert "root.drawerOpen && !root.hubOriginActive" in living
    assert "function romanNumeral(value)" in workspaces


def test_corner_hub_v3812_keeps_current_frame_model():
    surface = read("components/ShellSurface.qml")
    assert "readonly property int innerRadius: 0" in surface
    assert "readonly property real visualBarInset: 2" in surface
    assert "readonly property real visualFrameThickness: root.frameThickness" in surface
    assert "radius: root.outlineInnerRadius" in surface


def test_current_shared_material_shared_outline_drawer_topology():
    surface = read("components/ShellSurface.qml")
    host = read("components/PopoutHost.qml")

    # r2 uses one shared outline SDF for the enclosure, drawer, Search, and zones.
    for fragment in [
        "id: outlineBlobGroup",
        "cornerFill: true",
        "id: outlineEnvelope",
        "id: outlineTopBlob",
        "group: root.outlineEnabled && topDrawer.windowVisible",
        "? outlineBlobGroup : null",
        "id: outlineSearchBlob",
        "id: leftZoneOutline",
        "id: centerZoneOutline",
        "id: rightZoneOutline",
    ]:
        assert fragment in surface

    for obsolete in [
        "topDrawerOutlineStable",
        "settledTopDrawerOutlineGroup",
        "settledTopDrawerOutline",
        "id: topDrawerBlobGroup",
        "id: settledTopDrawerRimClip",
        "id: settledTopDrawerSideBottomRim",
    ]:
        assert obsolete not in surface

    # Edge-attached drawers keep deformation bounded inside the frame budget;
    # the older unbounded deformExtra geometry is intentionally retired.
    for fragment in [
        "readonly property real edgeSafetyMargin",
        "readonly property real requestedDeformHalf",
        "readonly property bool edgeAttached",
        "readonly property real safeDeformHalf",
        "readonly property real surfaceX: root.bodyX - root.safeDeformHalf",
        "readonly property real surfaceWidth: root.bodyWidth + root.safeDeformHalf * 2",
    ]:
        assert fragment in host

    for obsolete in [
        "readonly property real deformExtra: root.desiredWidth * 0.20 * root.deformPhase",
        "readonly property real surfaceX: root.bodyX - root.deformExtra / 2",
        "readonly property real surfaceWidth: root.bodyWidth + root.deformExtra",
    ]:
        assert obsolete not in host
