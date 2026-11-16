from __future__ import annotations

import importlib.util
import sys
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_stage_controller_is_idle_only_state():
    source = read("services/StageController.qml")
    assert 'property bool visible: false' in source
    assert 'property string experience: "home"' in source
    assert 'function open(requestedOutput)' in source
    assert 'function close()' in source
    assert 'function showExperience(value)' in source
    assert 'function setMediaQuery(value)' in source
    assert 'Process {' not in source
    assert 'Timer {' not in source
    assert 'ScreencopyView' not in source


def test_stage_screen_lookup_uses_qml_list_safe_iteration():
    controller = read("services/StageController.qml")
    shell = read("shell.qml")
    assert 'const screens = Quickshell.screens' in controller
    assert 'for (let i = 0; i < screens.length; ++i)' in controller
    assert 'Quickshell.screens.some(' not in controller
    assert 'Quickshell.screens.some(' not in shell
    assert 'stageControllerObject.outputExists(stageControllerObject.outputName)' in shell


def test_stage_controller_binding_cannot_self_shadow():
    shell = read("shell.qml")
    assert 'StageController { id: stageControllerObject' in shell
    assert 'stageController: stageControllerObject' in shell
    assert 'stageController: stageController\n' not in shell
    assert 'StageController { id: stageController;' not in shell


def test_stage_is_a_separate_full_output_modal_surface():
    surface = read("components/ShellSurface.qml")
    stage = read("components/StageSurface.qml")
    shell = read("shell.qml")
    assert 'readonly property bool stageOwnsInput' in surface
    assert 'enabled: !root.stageOwnsInput' in surface
    assert '\n    opacity: root.shellMorphOpacity\n' not in surface
    assert surface.count('opacity: root.shellMorphOpacity') >= 5
    assert 'visible: !root.stageOwnsInput' not in surface
    assert 'StageCanvas {' not in surface
    assert 'property real stageTransitionProgress: 0' in surface
    assert 'readonly property real shellMorphOpacity' in surface
    assert '\n    opacity: root.shellMorphOpacity\n' not in surface
    assert surface.count('opacity: root.shellMorphOpacity') >= 5
    assert 'visible: !root.stageOwnsInput' not in surface
    assert 'id: stageLoader' not in surface
    assert 'topDrawer.closeHost()' in surface
    assert 'searchDrawer.closeDrawer()' in surface
    assert 'StageSurface {' in shell
    assert 'anchors { top: true; left: true; right: true; bottom: true }' in stage
    assert 'exclusiveZone:' not in stage
    assert 'WlrLayershell.layer: WlrLayer.Overlay' in stage
    assert 'exclusionMode: ExclusionMode.Ignore' in stage
    assert 'WlrKeyboardFocus.Exclusive' in stage
    assert 'active: root.keepStageLoaded' in stage
    assert 'id: stageLoader' in stage
    assert 'readonly property bool mediaOwnsOutput' in stage
    assert 'readonly property bool keepStageLoaded' in stage
    assert 'visible: root.keepStageLoaded' in stage
    assert 'opacity: root.stageOwnsInput ? 1 : 0' in stage
    assert 'StageCanvas {' in stage
    assert 'id: stageInputShield' in read("components/stage/StageCanvas.qml")


def test_stage_integration_entry_points_are_explicit():
    shell = read("shell.qml")
    bar = read("Bar.qml")
    hub = read("panels/HubPanel.qml")
    search = read("components/SearchDrawer.qml")
    lab = read("components/ConfigurationLab.qml")
    assert 'StageController { id: stageControllerObject' in shell
    assert 'target: "stage"' in shell
    assert 'function openStage(experience, origin, context)' in bar
    assert 'function openMusicSearch(query)' in bar
    assert 'Enter Collective Stage' not in hub
    assert 'open-stage' in search
    assert 'open-music-room' in search
    assert 'id: "stage"' in lab
    assert 'Start in Diorama' in lab


def test_release_audit_uses_audit_baseline_for_historical_source_contracts():
    audit = read("scripts/release-audit.py")
    assert 'audit_version = manifest_current.get("auditBaseline", release_version)' in audit
    for name in (
        "manifest_v4101", "manifest_v4102", "manifest_v4103",
        "manifest_v4104", "manifest_v4105", "manifest_v4106",
        "manifest_v4107", "manifest_v4108", "manifest_v4109",
        "manifest_v4110", "manifest_v4111", "manifest_v4120",
        "manifest_v4130", "manifest_v4140", "manifest_v4141",
        "manifest_v41635", "manifest_v41636",
    ):
        assert f'{name}.get("auditBaseline")' in audit
        assert f'{name}.get("version")' not in audit


def test_release_audit_drawer_geometry_guards_match_popout_host():
    audit = read("scripts/release-audit.py")
    popout = read("components/PopoutHost.qml")
    for fragment in [
        'kind === "theme" ? 400',
        'kind === "theme" ? 640',
        'kind === "media" ? 420',
        'kind === "media" ? 620',
        'kind === "window" ? 440',
        'kind === "window" ? 340',
        'kind === "audio" ? 640',
    ]:
        assert fragment in audit
        assert fragment in popout

    for fragment in [
        'readonly property real rawFinalPanelX: root.activeKind === "window"',
        'readonly property bool leftRailClamped: root.rawFinalPanelX <= root.sideMargin',
        'readonly property bool rightRailClamped: root.activeKind === "media"',
        'readonly property real finalPanelX: root.activeKind === "window"',
        ': root.activeKind === "hub" || root.leftRailClamped',
        '? root.edgeSafetyMargin',
        'readonly property real bodyX: root.activeKind === "window"',
        ': root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph',
    ]:
        assert fragment in audit
        assert fragment in popout


def test_release_audit_drawer_scroll_guards_match_drawer_page():
    audit = read("scripts/release-audit.py")
    drawer = read("components/DrawerPage.qml")
    for fragment in [
        "property bool scrollFadeEnabled",
        "property bool scrollIndicatorEnabled",
        "Flickable.VerticalFlick",
        "interactive: root.visible && contentHeight > height",
        "visible: root.scrollFadeEnabled && root.contentY > 0",
        "GradientStop",
        'color: "#ffffff"',
        "visible: root.visible && root.enabled && root.scrollIndicatorEnabled && root.interactive",
        "Behavior on y",
    ]:
        assert fragment in audit
        assert fragment in drawer
    assert 'if "ScrollBar." in drawer_page_scene:' in audit
    assert "ScrollBar." not in drawer


def test_stage_keyboard_routes_home_diorama_game_music_timeline_recorder_observatory_with_text_fallback():
    source = read("components/stage/StageCanvas.qml")
    for key, text, experience in [
        ("Qt.Key_H", 'keyText === "h"', 'showExperience("home")'),
        ("Qt.Key_D", 'keyText === "d"', 'showExperience("diorama")'),
        ("Qt.Key_G", 'keyText === "g"', 'showExperience("game")'),
        ("Qt.Key_M", 'keyText === "m"', 'showExperience("music")'),
        ("Qt.Key_T", 'keyText === "t"', 'showExperience("timeline")'),
        ("Qt.Key_R", 'keyText === "r"', 'showExperience("recorder")'),
        ("Qt.Key_O", 'keyText === "o"', 'showExperience("observatory")'),
    ]:
        assert key in source
        assert text in source
        assert experience in source
    assert 'String(event.text || "").toLowerCase()' in source
    assert 'root.controller.close()' in source
    assert 'root.controller.back()' not in source
    assert 'id: outsideDismissArea' not in source


def test_stage_super_space_closes_locally_under_exclusive_keyboard_focus():
    source = read("components/stage/StageCanvas.qml")
    # ApplicationShortcut is the focus-independent primary path; the key handler
    # remains as a compositor/exclusive-focus fallback.
    assert 'Shortcut {' in source
    assert 'sequence: "Meta+Space"' in source
    assert 'context: Qt.ApplicationShortcut' in source
    assert 'enabled: !!root.controller && root.controller.visible' in source
    assert 'autoRepeat: false' in source
    assert "event.key === Qt.Key_Space" in source
    assert "Qt.MetaModifier" in source
    assert "stageToggleModifier" in source
    assert "Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier" in source
    assert "root.controller.close()" in source
    assert "root.controller.toggle()" not in source


def test_music_room_no_longer_carries_workspace_diorama_dock():
    canvas = read("components/stage/StageCanvas.qml")
    home = read("components/stage/StageHome.qml")
    assert 'workspaceDockVisible' not in canvas
    assert 'id: workspaceDock' not in canvas
    assert 'Open Diorama' not in canvas
    assert 'WorkspaceWell {' in home
    assert 'Workspace Diorama' in home


def test_stage_uses_shared_wallpaper_context_instead_of_fixed_plum_surfaces():
    bar = read("Bar.qml")
    assert 'readonly property color wallpaperStatusFrame' in bar
    assert 'function wallpaperFrameAt(t)' in bar
    canvas = read("components/stage/StageCanvas.qml")
    portal = read("components/stage/StagePortal.qml")
    well = read("components/stage/WorkspaceWell.qml")
    tile = read("components/stage/WindowTile.qml")
    diorama = read("components/stage/DioramaView.qml")
    music = read("components/stage/music/MusicExperience.qml") + read("components/stage/music/MusicHero.qml")
    assert 'wallpaperMaterialAt' in canvas and 'wallpaperFrameAt' in canvas
    assert 'wallpaperMaterialAt' in portal and 'wallpaperFrameAt' in portal
    assert 'wallpaperMaterialAt' in well and 'wallpaperFrameAt' in well
    assert 'wallpaperMaterialAt' in tile and 'wallpaperFrameAt' in tile
    assert 'wallpaperMaterialAt' in diorama and 'wallpaperFrameAt' in diorama
    assert 'wallpaperMaterialAt' in music and 'wallpaperFrameAt' in music
    for source in [canvas, portal, well, tile, diorama]:
        assert 'theme.background' not in source


def test_supported_compositor_adapters_preserve_shared_stage_actions():
    facade = read("services/CompositorState.qml")
    hyprland = read("services/HyprlandState.qml")
    assert "HyprlandState {" in facade
    assert "HalleyState {" not in facade
    shared = read("services/SnapshotCompositorState.qml")
    assert "SnapshotCompositorState {" in hyprland
    assert "function workspacesForOutput(output)" in shared
    assert "root.workspacesForOutput(output)" in hyprland
    for retired in ["HalleyState {", "isHalley", "NiriState {", "ScrollState {", "TriadState {", "isNiri", "isScroll", "isTriad"]:
        assert retired not in facade


def test_workspace_well_uses_optional_normalized_layout_metadata():
    source = read("components/stage/WorkspaceWell.qml")
    assert 'pos_in_scrolling_layout' in source
    assert 'tile_pos_in_workspace_view' in source
    assert 'tile_size' in source
    assert 'is_floating' in source
    assert 'WindowTile {' in source
    assert 'ScreencopyView' not in source


def test_home_and_diorama_share_workspace_representation():
    home = read("components/stage/StageHome.qml")
    diorama = read("components/stage/DioramaView.qml")
    assert 'WorkspaceWell {' in home
    assert 'Move selected:' in home
    assert 'moveWindowToWorkspace' in home
    assert 'WorkspaceWell {' in diorama
    assert 'workspacesForOutput' in diorama
    assert 'focusWorkspace' in diorama


def test_music_room_is_mpris_real_controls_and_opt_in_search():
    source = read("components/stage/music/MusicExperience.qml") + read("components/stage/music/MusicHero.qml")
    helper = read("scripts/youtube-search.py")
    assert 'Mpris.players.values' in source
    assert 'togglePlaying()' in source
    assert '.previous()' in source
    assert '.next()' in source
    assert 'root.activePlayer.position =' in source
    assert 'MediaFingerprint {' in source
    assert 'youtube-search.py' in source
    assert 'Process {' in source
    assert 'running: root.visible && !root.stagePlaybackActive && root.playbackPlaying' in source
    assert 'if (searchProcess.running)' in source
    assert 'subprocess.run(' in helper
    assert 'shell=True' not in helper
    assert 'timeout=18' in helper
    assert '--flat-playlist' in helper
    assert '--dump-single-json' in helper
    assert 'yt-dlp is not installed' in helper


def test_v4101_collective_media_session_persists_across_stage_close_and_room_changes():
    controller = read("services/StageController.qml")
    stage_surface = read("components/StageSurface.qml")
    canvas = read("components/stage/StageCanvas.qml")
    music = read("components/stage/music/MusicExperience.qml")

    assert 'property bool mediaSessionActive: false' in controller
    assert 'function setMediaSessionActive(value, kind)' in controller
    assert 'property string lastVisitedExperience: ""' in controller
    assert 'root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"' in controller
    assert 'hasRememberedExperience ? root.lastVisitedExperience : root.startExperience()' in controller
    assert 'if (!root.mediaSessionActive && !hasRememberedExperience)' in controller
    assert 'root.experienceChangedByUser(nextExperience)' in controller
    assert 'root.mediaSessionActive && root.outputExists(root.outputName)' in controller

    assert 'readonly property bool mediaOwnsOutput' in stage_surface
    assert 'readonly property bool keepStageLoaded: root.stageOwnsInput || root.mediaOwnsOutput' in stage_surface
    assert 'active: root.keepStageLoaded' in stage_surface
    assert 'visible: root.keepStageLoaded' in stage_surface
    assert 'opacity: root.stageOwnsInput ? 1 : 0' in stage_surface

    assert 'id: musicLoader' in canvas
    assert 'root.controller.mediaSessionActive' in canvas
    assert 'visible: root.experience === "music"' in canvas
    assert ': root.experience === "music" ? musicComponent' not in canvas

    assert 'root.setMediaSessionActive(true, sessionKind === "takeover" ? "takeover" : "native")' in music
    assert 'root.setMediaSessionActive(false)' in music
    assert 'function releasePersistentSessionOnDestruction()' in music
    assert 'handleStageClosing' not in music
    assert 'function onClosing()' not in music
    assert 'closing Stage keeps audio playing' in music


def test_youtube_result_selection_exposes_actions_and_bounded_queue():
    source = read("components/stage/music/MusicExperience.qml") + read("components/stage/music/MusicHero.qml")
    helper = read("scripts/media-action.py")
    assert '{kind: "queue", label:' in source
    assert '{kind: "browser", label: "Browser"}' in source
    assert '{kind: "stage", label: "Play in Stage"}' in source
    assert 'kind: "queue"' in source
    assert 'readonly property int maxQueueItems: 24' in source
    assert 'root.queuedResults.length >= root.maxQueueItems' in source
    assert 'root.startStagePlayback(root.queuedResults' in source
    assert 'MAX_URLS = 24' in helper
    assert 'shutil.which("xdg-open")' in helper
    assert 'shutil.which("mpv")' in helper
    assert 'shell=True' not in helper
    assert 'os.system' not in helper


def test_media_drawer_hands_search_into_stage():
    source = read("panels/MediaPanel.qml")
    assert 'label: "Visual Music Room"' in source
    assert 'id: mediaYoutubeSearch' in source
    assert 'root.theme.openMusicSearch(text)' in source
    assert 'root.theme.openStage("music")' in source


def test_timeline_and_flight_recorder_share_one_bounded_event_driven_session_buffer():
    controller = read("services/StageController.qml")
    canvas = read("components/stage/StageCanvas.qml")
    timeline = read("components/stage/TimelineView.qml")
    recorder = read("components/stage/FlightRecorderView.qml")
    assert '"home", "diorama", "game", "music", "timeline", "recorder", "observatory"' in controller
    assert 'property int timelineLimit: 200' in controller
    assert 'readonly property var flightEvents: root.timelineEvents' in controller
    assert 'function recordEvent(' in controller
    assert 'function eventsForCategory(category)' in controller
    assert 'TimelineView {' in canvas
    assert 'FlightRecorderView {' in canvas
    assert 'event-driven' in timeline
    assert 'event-driven' in recorder
    for future in ['memory', 'companion']:
        assert f'"{future}"' not in controller


def test_youtube_normalization_is_bounded():
    path = ROOT / "scripts/youtube-search.py"
    spec = importlib.util.spec_from_file_location("collective_youtube_search", path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    scripts_dir = str(ROOT / "scripts")
    sys.path.insert(0, scripts_dir)
    try:
        spec.loader.exec_module(module)
    finally:
        sys.path.remove(scripts_dir)
    item = module.normalize({
        "id": "abc123",
        "title": "  Example   video  ",
        "channel": "Channel",
        "duration": 125.2,
        "thumbnails": [{"url": "https://img.example/thumb.jpg"}],
    })
    assert item is not None
    assert item["url"] == "https://www.youtube.com/watch?v=abc123"
    assert item["title"] == "Example video"
    assert item["duration"] == 125
    assert item["thumbnail"] == "https://img.example/thumb.jpg"


def test_timeline_connections_are_owned_properties_on_qtobject():
    controller = read("services/StageController.qml")
    assert "QtObject {" in controller
    for name in ["compositorTimelineConnections", "sceneTimelineConnections", "mediaTimelineConnections"]:
        assert f"property var {name}: Connections {{" in controller


def test_media_hold_uses_explicit_capsule_pointer_contract():
    capsule = read("components/Capsule.qml")
    media = read("modules/Media.qml")
    for signal in ["signal pressed()", "signal released()", "signal canceled()"]:
        assert signal in capsule
    assert "onPressed: mouseEvent =>" in capsule
    assert "onReleased: mouseEvent =>" in capsule
    assert "onCanceled: root.canceled()" in capsule
    assert "onPressed: stageHold.begin()" in media
    assert "onReleased: stageHold.release()" in media
    assert "onCanceled: stageHold.cancel()" in media


def test_hold_charge_is_progressive_gold_module_glow():
    hold = read("components/HoldIndicator.qml")
    hub = read("modules/CornerHub.qml")
    assert "property real visualRadius" in hold
    assert "theme.goldLight" in hold
    assert "anchors.margins: -3" in hold
    assert "Easing.Linear" in hold
    assert "visualRadius: 7" in hub


def test_search_empty_state_focus_and_pull_gesture_are_shell_native():
    search = read("components/SearchDrawer.qml")
    surface = read("components/ShellSurface.qml")
    assert "property int handleDragThreshold: 14" in search
    assert "closedInputHeight: handleEnabled ? frameThickness : 0" in search
    assert "TapHandler {" in search
    assert "DragHandler {" in search
    assert "target: null" in search
    assert "dragThreshold: 4" in search
    assert "activeTranslation.y" in search
    assert "delta <= -root.handleDragThreshold" in search
    assert 'root.results = root.localActionResults("").slice(0, root.maximumResults)' in search
    assert 'root.singleLine(searchField.text).length === 0' in search
    assert "id: focusDelay" in search
    assert "focus: root.open" in search
    assert "Keys.onBacktabPressed" in search
    assert "topDrawer.windowVisible || searchDrawer.open" in surface


def test_stage_home_selection_refresh_is_owned_by_lazy_view():
    home = read("components/stage/StageHome.qml")
    assert "id: selectionRefresh" in home
    assert "onTriggered: root.ensureSelection()" in home
    assert "onCurrentWorkspaceChanged: selectionRefresh.restart()" in home
    assert "onCurrentWindowsChanged: selectionRefresh.restart()" in home
    assert "Qt.callLater(root.ensureSelection)" not in home


def test_v451_search_slit_keeps_only_horizontal_seam_and_open_field_uses_magnifier():
    slit = read("components/SearchSlit.qml")
    search = read("components/SearchDrawer.qml")
    assert "Search Slit." in slit
    assert "id: slit" in slit
    assert "id: rail" not in slit
    assert "id: caret" not in slit
    assert "Behavior on energy" in slit
    assert "Timer {" not in slit
    assert search.count("SearchSlit {") == 1
    assert "id: searchMagnifier" in search
    assert 'anchors.left: searchMagnifier.right' in search
    assert "PortalMark {" not in search
    assert "OrbitalAperture {" not in search
    assert 'font.family: "monospace"' in search
    assert 'open-game-room' in search
    assert 'open-recorder' in search
    assert 'open-observatory' in search


def test_v430_stage_home_fuses_active_context_and_game_room_is_event_driven():
    home = read("components/stage/StageHome.qml")
    game = read("components/stage/GameRoom.qml")
    canvas = read("components/stage/StageCanvas.qml")
    assert "id: contextRibbon" in home
    assert 'id: gamePortal' in home
    assert 'function suggestedExperience()' not in home
    assert 'id: suggestionButton' not in home
    assert 'GameRoom {' in canvas
    assert 'Focused-session controls' in game
    assert 'root.theme.requestScene(target)' in game
    assert 'root.theme.toggleOutputMute()' in game
    assert 'root.theme.toggleInputMute()' in game
    assert 'function togglePlayback()' in game
    assert 'root.player.pause()' in game
    assert 'root.player.play()' in game
    assert 'Timer {' not in game
    assert 'Process {' not in game


def test_v430_copyable_session_evidence_and_diagnostic_report_use_quickshell_clipboard():
    controller = read("services/StageController.qml")
    timeline = read("components/stage/TimelineView.qml")
    recorder = read("components/stage/FlightRecorderView.qml")
    for fragment in [
        'readonly property string collectiveVersion: "4.10.8"',
        'function copyEvents(events, title, kind)',
        'function diagnosticText()',
        'function copyDiagnosticReport()',
        'Quickshell.clipboardText = text',
        'Quickshell.clipboardText = root.diagnosticText()',
        'Recent events:'
    ]:
        assert fragment in controller
    for source in [timeline, recorder]:
        assert 'Copy visible' in source
        assert 'Copy filtered' in source
        assert 'Copy session' in source
        assert 'Diagnostic' in source
        assert 'filterCategory' in source


def test_v430_flight_recorder_collects_shell_search_drawer_game_and_existing_context_events():
    controller = read("services/StageController.qml")
    surface = read("components/ShellSurface.qml")
    game = read("components/stage/GameRoom.qml")
    assert '"shell", "Flight recorder started"' in controller
    assert 'recordEvent("search"' in surface
    assert 'recordEvent("drawer"' in surface
    assert 'recordEvent("game"' in game
    for category in ['"workspace"', '"window"', '"focus"', '"scene"', '"media"', '"stage"']:
        assert category in controller


def test_v430_pyside_harness_isolates_native_wallpaper_service():
    harness = read("tests/test_ui.py")
    assert "TEST_ROOT = WORK / \"collective-source\"" in harness
    assert "shutil.copytree(ROOT, TEST_ROOT, symlinks=True)" in harness
    assert '(TEST_ROOT / "services" / "WallpaperPalette.qml").write_text' in harness
    assert "readonly property bool enabled: false" in harness
    assert "ColorQuantizer" not in harness.split("module('Quickshell', {", 1)[1].split("})", 1)[0]
    assert "real native types" in harness

def test_v430_pyside_harness_uses_qobject_pipewire_models_and_current_semantic_expectations():
    harness = read("tests/test_ui.py")
    assert "property QtObject nodes: QtObject { property var values: [] }" in harness
    assert "property QtObject linkGroups: QtObject { property var values: [] }" in harness
    assert "Pipewire.nodes.values=[outputNode,inputNode,alternateOutput,alternateInput,videoNode,applicationStream]" in harness
    assert "QMetaObject.invokeMethod(item, 'click')" in harness
    assert "idx:7})'),'I')" in harness
    assert "idx:3})'),'III')" in harness


def test_v451_stage_uses_rigid_frame_panels_portal_origins_and_observatory():
    game = read("components/stage/GameRoom.qml")
    canvas = read("components/stage/StageCanvas.qml")
    surface = read("components/ShellSurface.qml")
    home = read("components/stage/StageHome.qml")
    observatory = read("components/stage/RuleObservatory.qml")
    assert 'Qt.Key_R' in canvas
    assert 'keyText === "r"' in canvas
    assert 'Qt.Key_O' in canvas
    assert 'keyText === "o"' in canvas
    assert 'Qt.Key_F' not in canvas
    for fragment in [
        'id: convergenceFrame', 'function fillRailPanels(ctx, fillStyle)', 'function aperturePath(ctx, inset)',
        'visible: !root.quietMotion && root.transitionProgress > 0.001 && root.transitionProgress < 0.999',
        'function drawLockTicks(ctx)', 'readonly property real frameGrip',
        'readonly property real shellHandoffProgress', 'readonly property real convergenceOpacity',
        'opacity: root.convergenceOpacity', 'readonly property real apertureRadius', 'ctx.quadraticCurveTo',
        'readonly property real apertureLeft', 'readonly property real apertureTop',
        'same rounded language as Collective\'s normal desktop enclosure', 'The desktop recedes while the rigid enclosure is moving',
        'function originForExperience(name)', 'root.experienceOrigin = root.originForExperience(experience)',
        'origin.x: sceneContent.width * root.experienceOrigin.x',
        'function beginOpen()', 'function beginClose()', 'id: experienceSequence'
    ]:
        assert fragment in canvas
    assert 'bezierCurveTo' not in canvas
    assert 'Four tension nodes' not in canvas
    assert 'globalCompositeOperation = "destination-out"' not in canvas
    stage_surface = read("components/StageSurface.qml")
    for fragment in ['property bool stageTransitionOpening', 'property bool stageTransitionClosing',
                     'id: stageCloseRelease', 'stageLoader.item.beginClose()',
                     'root.stageTransitionOpening || root.stageTransitionClosing',
                     'readonly property real transitionProgress: stageLoader.item']:
        assert fragment in stage_surface
    assert 'StageCanvas {' not in surface
    assert 'id: observatoryPortal' in home
    assert 'O Observe' not in home
    assert 'Open Music Room' not in home
    assert 'id: suggestionButton' not in home
    assert 'R Recorder' not in home
    assert 'Rule Observatory' in observatory
    assert 'Copy Evidence Pack' in observatory
    assert 'Timer {' not in observatory
    assert 'Process {' not in observatory
    assert 'function togglePlayback()' in game
    assert 'root.player.pause()' in game
    assert 'root.player.play()' in game
    assert 'root.playbackActionAvailable' in game
    for redundant in ['Open Music Room', 'Open Diorama', 'Open Flight Recorder']:
        assert redundant not in game


def test_v450_recorder_coalesces_bursts_and_exports_evidence_pack():
    controller = read("services/StageController.qml")
    timeline = read("components/stage/TimelineView.qml")
    recorder = read("components/stage/FlightRecorderView.qml")
    shell = read("shell.qml")
    for fragment in [
        'readonly property string collectiveVersion: "4.10.8"',
        'property int coalesceWindowMs: 2600',
        'function coalesceWindowFor(category)',
        'count: Math.max(1, Number(previous.count || 1)) + 1',
        'function observationCount(events)',
        'function evidencePackText()',
        'function copyEvidencePack()',
        'Quickshell.clipboardText = root.evidencePackText()',
        'Recent coalesced events:'
    ]:
        assert fragment in controller
    for source in [timeline, recorder]:
        assert 'Evidence' in source
        assert 'copyEvidencePack()' in source
        assert 'modelData.count' in source
    assert 'function observatory()' in shell




def test_v460_search_primary_activation_uses_elephant_action_contract():
    source = (ROOT / "components/SearchDrawer.qml").read_text()
    assert 'value.action || value.id' in source
    assert 'isDefault: value.default === true' in source
    assert 'actions.find(action => action && action.isDefault === true)' in source
    assert 'provider === "desktopapplications") return "start"' in source
    assert 'provider === "files") return "open"' in source
    assert 'provider === "runner") return "run"' in source
    assert 'id: activationProcess' in source
    assert 'root.activate(resultRow.modelData)' in source
    assert 'root.activateCurrent()' in source


def test_v460_notification_bridge_is_event_driven_and_preserves_swaync_authority():
    bridge = (ROOT / "services/NotificationBridge.qml").read_text()
    shell = (ROOT / "shell.qml").read_text()
    controller = (ROOT / "services/StageController.qml").read_text()
    observatory = (ROOT / "components/stage/RuleObservatory.qml").read_text()
    assert '["swaync-client", "-swb"]' in bridge
    assert 'stdout: SplitParser' in bridge
    assert 'NotificationServer' not in bridge
    assert 'property Process swayncSubscription: Process {' in bridge
    assert 'property Timer restartSubscription: Timer {' in bridge
    assert '\n    Process {\n' not in bridge
    assert '\n    Timer {\n' not in bridge
    assert 'interval: 2500' in bridge and 'if (!swayncSubscription.running)' in bridge
    assert 'notificationSource: notificationBridge' in shell
    assert 'NotificationBridge {' in shell
    assert 'readonly property int notificationCount' in controller
    assert '"notification"' in controller
    assert 'Notification queue:' in controller
    assert 'ATTENTION / NOTIFICATIONS' in observatory
    assert 'notifications queued' in observatory


def test_v460_search_exposes_notification_attention_actions():
    source = (ROOT / "components/SearchDrawer.qml").read_text()
    assert 'open-notifications' in source
    assert 'toggle-dnd' in source
    assert '["swaync-client", "-t", "-sw"]' in source
    assert '["swaync-client", "-d", "-sw"]' in source



def test_v470_observatory_explains_rules_and_exports_focused_evidence():
    controller = read("services/StageController.qml")
    observatory = read("components/stage/RuleObservatory.qml")
    for fragment in [
        'readonly property string collectiveVersion: "4.10.8"',
        'function eventsForCategories(categories, limit)',
        'function evidenceCategories(scope)',
        'function focusedEvidenceText(scope)',
        'function copyFocusedEvidence(scope)',
        'Collective Focused Evidence',
        'function openNotifications()',
        'function toggleNotificationDnd()'
    ]:
        assert fragment in controller
    for fragment in [
        'property string selectedRule: "attention"',
        'function ruleChain(key)',
        'function traceCategories(key)',
        'CURRENT RULE CHAIN',
        'RECENT RULE TRACE',
        'Copy Selected Evidence',
        'MOST RELEVANT CHANGE',
        'Open Notifications',
        'Toggle DND'
    ]:
        assert fragment in observatory
    assert 'Timer {' not in observatory
    assert 'Process {' not in observatory


def test_v470_observatory_actions_use_existing_event_driven_services():
    controller = read("services/StageController.qml")
    observatory = read("components/stage/RuleObservatory.qml")
    assert '["swaync-client", "-t", "-sw"]' in controller
    assert '["swaync-client", "-d", "-sw"]' in controller
    assert 'root.theme.requestScene(action.slice(6))' in observatory
    assert 'root.controller.showExperience("recorder")' in observatory
    assert 'root.controller.copyEvents(root.controller.timelineEvents' in observatory


def test_v480_full_output_stage_and_compositor_facade_contract():
    shell = read("shell.qml")
    surface = read("components/ShellSurface.qml")
    stage = read("components/StageSurface.qml")
    facade = read("services/CompositorState.qml")

    assert 'CompositorState { id: compositorState }' in shell
    assert 'StageSurface {' in shell
    assert 'stageOverlayActive: stageSurface.stageOwnsInput' in shell
    assert 'StageCanvas {' not in surface
    assert 'anchors { top: true; left: true; right: true; bottom: true }' in stage
    assert 'exclusiveZone:' not in stage
    assert 'WlrLayershell.layer: WlrLayer.Overlay' in stage
    assert 'exclusionMode: ExclusionMode.Ignore' in stage
    assert 'width: root.stageOwnsInput ? root.width : 0' in stage
    assert 'height: root.stageOwnsInput ? root.height : 0' in stage

    assert 'readonly property bool isHyprland' in facade
    assert 'HyprlandState {' in facade
    assert 'function cycleWorkspace(delta, output)' in facade
    assert 'function closeWindow(id)' in facade



def test_hyprland_only_workspace_presentation_and_actions():
    facade = read("services/CompositorState.qml")
    workspaces = read("modules/Workspaces.qml")
    window_panel = read("panels/WindowPanel.qml")
    home = read("components/stage/StageHome.qml")
    diorama = read("components/stage/DioramaView.qml")
    assert "HyprlandState {" in facade
    assert "HalleyState {" not in facade
    assert "root.compositor.focusWorkspace" in workspaces
    assert "root.compositor.cycleWorkspace" in workspaces
    assert "supportsToggleWindowState" in window_panel
    assert "supportsMoveWindowToWorkspace" in window_panel
    assert "Workspace Diorama" in home
    assert "No workspaces are available on this output." in diorama
    for source in [facade, workspaces, window_panel, home, diorama]:
        assert "halleyctl" not in source.lower()
        assert "Field Diorama" not in source


def test_context_osd_preserves_reveal_during_stage_morph():
    root = Path(__file__).resolve().parents[1]
    surface = (root / "components/ShellSurface.qml").read_text()
    osd = (root / "components/ContextOsd.qml").read_text()
    assert 'shellMorphOpacity: root.shellMorphOpacity' in surface
    assert 'opacity: root.shellMorphOpacity' not in surface.split('ContextOsd {', 1)[1].split('}', 1)[0]
    assert 'property real shellMorphOpacity: 1' in osd
    assert 'opacity: root.reveal * root.shellMorphOpacity' in osd


def test_v4102_renderer_recreation_does_not_reload_active_media():
    source = read("plugin/src/Media/mpvvideoitem.cpp")
    manifest = json.loads(read("collective-release.json"))
    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["rendererResumeWithoutReload"] == 1
    block = source.split("void MpvVideoItem::handleReady()", 1)[1].split("void MpvVideoItem::handleFileStarted()", 1)[0]
    assert block.count("loadCurrentSource();") == 1
    assert "m_rendererReady = !m_rendererReady;" in block


def test_v4103_renderer_restores_video_track_and_stage_volume():
    source = read("plugin/src/Media/mpvvideoitem.cpp")
    header = read("plugin/src/Media/mpvvideoitem.hpp")
    music = read("components/stage/music/MusicExperience.qml")
    hero = read("components/stage/music/MusicHero.qml")
    manifest = json.loads(read("collective-release.json"))
    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["rendererTrackRestoreWithoutReload"] == 1
    assert manifest["features"]["nativeStageVolume"] == 1
    block = source.split("void MpvVideoItem::handleReady()", 1)[1].split("void MpvVideoItem::handleFileStarted()", 1)[0]
    assert 'setProperty(QStringLiteral("vid"), QStringLiteral("auto"));' in block
    assert "requestUpdateFromRenderer();" in block
    assert block.count("loadCurrentSource();") == 1
    assert 'Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)' in header
    assert 'observeProperty(QStringLiteral("volume"), MPV_FORMAT_DOUBLE, 108);' in source
    assert 'readonly property bool playbackVolumeAvailable' in music
    assert 'visible: root.playbackVolumeAvailable' in music
    assert 'onMoved: root.setPlaybackVolume(value)' in music
    assert 'readonly property alias volume: videoPlayer.volume' in hero


def test_v4104_retained_media_keeps_stage_render_window_mapped_but_input_inert():
    stage = read("components/StageSurface.qml")
    manifest = json.loads(read("collective-release.json"))
    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["mappedMediaRenderSurface"] == 1
    assert 'readonly property bool keepStageLoaded: root.stageOwnsInput || root.mediaOwnsOutput' in stage
    assert 'visible: root.keepStageLoaded' in stage
    assert 'opacity: root.stageOwnsInput ? 1 : 0' in stage
    assert 'width: root.stageOwnsInput ? root.width : 0' in stage
    assert 'height: root.stageOwnsInput ? root.height : 0' in stage
    assert 'WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None' in stage
    assert 'visible: root.stageOwnsInput' not in stage


def test_v4105_stage_tab_navigation_and_space_toggle_are_focus_independent():
    controller = read("services/StageController.qml")
    canvas = read("components/stage/StageCanvas.qml")
    music = read("components/stage/music/MusicExperience.qml")
    manifest = json.loads(read("collective-release.json"))
    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["stageKeyboardMediaToggle"] == 1
    assert manifest["features"]["stageTabNavigation"] == 1
    assert 'signal mediaToggleRequested()' in controller
    assert 'function cycleExperience(step)' in controller
    assert 'const next = (start + delta + count) % count' in controller
    assert 'function requestMediaToggle()' in controller
    assert 'root.experience !== "music"' in controller
    assert 'root.mediaToggleRequested()' in controller
    for fragment in [
        'sequence: "Tab"', 'sequence: "Shift+Tab"', 'sequence: "Space"',
        'context: Qt.ApplicationShortcut',
        'root.controller.cycleExperience(1)', 'root.controller.cycleExperience(-1)',
        'root.controller.requestMediaToggle()', 'root.experience === "music"',
        '!root.musicTextEntryActive', 'event.key === Qt.Key_Backtab',
    ]:
        assert fragment in canvas
    assert 'readonly property bool textEntryActive: searchField.activeFocus' in music
    assert 'function onMediaToggleRequested()' in music
    assert 'if (root.stagePlaybackActive)' in music
    assert 'root.togglePlayback()' in music

def test_v4106_music_scoped_space_aspect_preserving_fill_and_page_full_video():
    controller = read("services/StageController.qml")
    canvas = read("components/stage/StageCanvas.qml")
    music = read("components/stage/music/MusicExperience.qml")
    hero = read("components/stage/music/MusicHero.qml")
    header = read("plugin/src/Media/mpvvideoitem.hpp")
    cpp = read("plugin/src/Media/mpvvideoitem.cpp")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["musicScopedSpaceToggle"] == 1
    assert manifest["features"]["aspectPreservingVideoFill"] == 1
    assert manifest["features"]["inPageVideoFullscreen"] == 1

    assert 'root.experience !== "music"' in controller
    assert 'root.experience === "music"' in canvas
    assert 'sequence: "Space"' in canvas

    assert 'property bool videoFrameFill: true' in music
    assert 'property bool videoExpanded: false' in music
    assert 'function toggleVideoExpanded()' in music
    assert 'visible: !root.videoExpanded' in music
    assert 'width: root.videoExpanded && root.stagePlaybackActive' in music
    assert 'height: Math.max(1, parent.height - (musicHeader.visible ? 72 : 0))' in music

    assert 'cropToFill: root.room.videoExpanded' in hero
    assert all(f'{{key: "{scene}", label: "{scene.upper()}"}}' in hero for scene in ("cinema", "live", "study"))
    assert 'onClicked: root.room.setViewingScene(modelData.key)' in hero
    assert 'property var chapterMarkers: []' in hero
    assert 'videoPlayer.getProperty("chapter-list")' in hero
    assert 'root.room.saveCurrentMoment()' in hero
    assert 'visible: !root.room.videoExpanded' in hero

    assert 'Q_PROPERTY(bool cropToFill READ cropToFill WRITE setCropToFill NOTIFY cropToFillChanged)' in header
    assert 'bool m_cropToFill{false}' in header
    assert 'setProperty(QStringLiteral("keepaspect"), true);' in cpp
    assert 'setProperty(QStringLiteral("panscan"), m_cropToFill ? 1.0 : 0.0);' in cpp
    assert 'setProperty(QStringLiteral("keepaspect"), false)' not in cpp



def test_v4107_youtube_resolver_po_tokens_and_secondary_fallback():
    hero = read("components/stage/music/MusicHero.qml")
    music = read("components/stage/music/MusicExperience.qml")
    resolver = read("scripts/ytdlp-resolver.py")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["youtubePoTokenResolver"] == 1
    assert manifest["features"]["youtubeSecondaryAuthFallback"] == 1
    assert manifest["features"]["serializedYoutubeResolution"] == 1

    assert "import Quickshell" in hero
    assert "function configureYoutubeResolver()" in hero
    assert 'videoPlayer.setProperty("script-opts", "ytdl_hook-ytdl_path=" + resolver)' in hero
    assert "onBackendReadyChanged" in hero

    assert 'root.actionStatus = "Resolving YouTube source…"' in music
    assert "root.actionBusy = true" in music
    assert "root.actionBusy = false" in music

    assert "def login_required(stderr: str)" in resolver
    assert "fcntl.flock(lock.fileno(), fcntl.LOCK_EX)" in resolver
    assert '"--plugin-dirs", provider_root' in resolver
    assert '"--cookies-from-browser", f"{browser}:{profile}"' in resolver
    assert "anonymous_blocked_until" in resolver
    assert "youtubepot-bgutilscript:server_home=" in resolver
    assert "shell=True" not in resolver
    assert "os.system" not in resolver


def test_v4108_aspect_matched_video_and_youtube_context_foundation():
    music = read("components/stage/music/MusicExperience.qml")
    hero = read("components/stage/music/MusicHero.qml")
    header = read("plugin/src/Media/mpvvideoitem.hpp")
    cpp = read("plugin/src/Media/mpvvideoitem.cpp")
    context = read("scripts/youtube-context.py")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["aspectMatchedVideoFrame"] == 1
    assert manifest["features"]["separatedVideoPresentationControls"] == 1
    assert manifest["features"]["youtubeAccountContext"] == 1
    assert manifest["features"]["youtubeContextLocalLearning"] == 1

    assert 'property bool videoFrameFill: true' in music
    assert 'function personalizeResults(results)' in music or 'function youtubeSessionContext()' in music
    assert 'function runYoutubeContext(action)' in music
    assert 'function recordYoutubeContext(kind, result, value)' in music
    assert 'YOUTUBE CONTEXT ·' in music

    assert 'readonly property alias videoAspect: videoPlayer.videoAspect' in hero
    assert 'readonly property real sourceAspect' in hero
    assert 'readonly property real aspectWidth' in hero
    assert 'readonly property real aspectHeight' in hero
    assert 'cropToFill: root.room.videoExpanded' in hero
    assert 'anchors.left: parent.left' in hero
    assert 'anchors.right: parent.right' in hero

    assert 'Q_PROPERTY(double videoAspect READ videoAspect NOTIFY videoAspectChanged)' in header
    assert 'double m_videoAspect{16.0 / 9.0}' in header
    assert 'video-params/aspect' in cpp
    assert 'Q_EMIT videoAspectChanged()' in cpp

    assert 'https://www.googleapis.com/auth/youtube.readonly' in context
    assert 'def authorize(' in context
    assert 'def sync_account()' in context
    assert 'def record(kind: str' in context
    assert 'shell=True' not in context
    assert 'os.system' not in context


def test_v4109_persistent_youtube_oauth_worker_contract():
    music = read("components/stage/music/MusicExperience.qml")
    context = read("scripts/youtube-context.py")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["persistentYoutubeOAuthWorker"] == 1
    assert manifest["features"]["youtubeOAuthStatusPolling"] == 1

    for fragment in [
        'youtubeAuthInProgress', 'id: youtubeAuthPoll', 'id: youtubeAuthStatusProcess',
        'requested === "authorize" ? "authorize-start" : requested',
        'Qt.callLater(root.runYoutubeAuthStatus)', 'root.parseYoutubeAuthStatus(raw)',
    ]:
        assert fragment in music

    for fragment in [
        'AUTH_STATE_PATH = DATA_ROOT / "auth-state.json"',
        'AUTH_LOCK_PATH = DATA_ROOT / "auth-state.lock"',
        'def start_authorization()', 'def authorization_worker(launch_id: str)',
        'def auth_status()', 'start_new_session=True', 'close_fds=True',
        'Authorization worker stopped before the browser flow completed',
    ]:
        assert fragment in context
    assert 'shell=True' not in context
    assert 'os.system' not in context


def test_v4110_bounded_account_sync_and_truthful_counts():
    music = read("components/stage/music/MusicExperience.qml")
    context = read("scripts/youtube-context.py")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["boundedYoutubeAccountSync"] == 1
    assert manifest["features"]["youtubeApiTotalCounts"] == 1
    assert manifest["features"]["youtubePartialSyncPreservation"] == 1

    for fragment in [
        'youtubeContextCounts', 'youtubeContextSyncStatus', 'function youtubeCountLabel(',
        'function youtubeSyncSuffix()', 'partial sync', 'cached',
    ]:
        assert fragment in music

    for fragment in [
        'SYNC_PAGE_SIZE = 50', 'SUBSCRIPTIONS_CAP = 500', 'PLAYLISTS_CAP = 200',
        'LIKED_VIDEOS_CAP = 500', 'def paged_bounded(', 'totalResults',
        'def fetch_source(', '"preserved_previous": True', '"schema": 2',
        '"status": "ok" if complete else "partial"', 'def normalized_count(',
    ]:
        assert fragment in context

    assert 'shell=True' not in context
    assert 'os.system' not in context


def test_v4111_youtube_pagination_consistency_metadata():
    music = read("components/stage/music/MusicExperience.qml")
    context = read("scripts/youtube-context.py")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    assert manifest["features"]["youtubePaginationConsistency"] == 1
    for fragment in [
        'count_consistent', 'reported_gap', 'termination', 'truncated_by_cap',
        'returned · API reports',
    ]:
        assert fragment in music or fragment in context
    assert 'termination = "cap" if truncated_by_cap else "exhausted" if exhausted else "page_limit"' in context
    assert "API reported {page.get(\'api_total\')} results but pagination returned" in context
    assert 'shell=True' not in context
    assert 'os.system' not in context


def test_v4120_deterministic_bounded_youtube_personalization():
    music = read("components/stage/music/MusicExperience.qml")
    search = read("scripts/youtube-search.py")
    manifest = json.loads(read("collective-release.json"))
    spec = importlib.util.spec_from_file_location("collective_youtube_ranker", ROOT / "scripts/youtube_ranker.py")
    ranker = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(ranker)

    assert manifest["auditBaseline"] in {"4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    for feature in ["boundedYoutubePersonalization", "youtubeExplainableRanking", "youtubeSessionAffinity",
                    "youtubeDeterministicRanker", "youtubeSourceRankGuard"]:
        assert manifest["features"][feature] == 1
    for fragment in ['property var searchRanking: ({})', 'function youtubeSessionContext()',
                     'function resultRankingHint(result)', 'source relevance anchored · personalized locally']:
        assert fragment in music
    assert 'from youtube_ranker import rank_results' in search

    results = [
        {"id": f"v{i}", "title": f"generic result {i}", "channel": f"Channel {i}", "url": f"https://example/{i}"}
        for i in range(1, 9)
    ]
    account = {
        "subscriptions": [{"title": "Channel 8"}],
        "liked_videos": [{"video_id": "v8", "channel": "Channel 8"} for _ in range(20)],
    }
    local = {
        "channels": {"Channel 8": {"plays": 100, "queues": 20, "last": 2_000_000_000}},
        "videos": {"v8": {"plays": 100, "queues": 20, "last": 2_000_000_000}},
        "searches": [],
    }
    ranked, meta = ranker.rank_results("generic", results, account, local, {}, now=2_000_000_000)
    assert meta["personalization_cap"] == 22.0
    assert meta["max_upward_displacement"] == 2
    assert meta["max_downward_displacement"] == 2
    for item in ranked:
        detail = item["_collective"]
        assert abs(detail["rank_delta"]) <= 2
        assert detail["personalization_score"] <= 22.0
        assert isinstance(detail["reasons"], list)
    rank8 = next(item["_collective"]["rank"] for item in ranked if item["id"] == "v8")
    assert rank8 >= 6

    unpersonalized, _ = ranker.rank_results("generic", results, {}, {"searches": []}, {}, now=2_000_000_000)
    assert [item["id"] for item in unpersonalized] == [item["id"] for item in results]



def test_v4130_music_room_session_overhaul_and_reason_accuracy():
    music = read("components/stage/music/MusicExperience.qml")
    manifest = json.loads(read("collective-release.json"))
    spec = importlib.util.spec_from_file_location("collective_youtube_ranker_v413", ROOT / "scripts/youtube_ranker.py")
    ranker = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(ranker)

    assert manifest["auditBaseline"] in {"4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    for feature in ["youtubeLocalReasonAccuracy", "musicRoomSessionPulse", "musicRecentSearchRecall",
                    "musicQueuePlayNext", "musicContextDashboard"]:
        assert manifest["features"][feature] == 1

    for fragment in [
        'function recentSearchTerms()', 'function recallSearch(value)', 'function sessionPulseItems()',
        'function queueDurationSeconds()', 'function queueSummaryText()', 'function youtubeContextDetail()',
        'function queueNextResult(result)', 'text: "REVISIT"', '{kind: "next", label: "Play next"}',
        'rank movement capped at ±2',
    ]:
        assert fragment in music

    result = {"id": "queued-only", "title": "Queued", "channel": "Queue Channel"}
    local = {
        "videos": {"queued-only": {"plays": 0, "queues": 1, "last": 2_000_000_000}},
        "channels": {"Queue Channel": {"plays": 0, "queues": 1, "last": 2_000_000_000}},
        "searches": [],
    }
    score, reasons = ranker.local_layer(result, local, 2_000_000_000)
    assert score > 0
    assert "queued video" in reasons
    assert "queued channel" in reasons
    assert "played video" not in reasons
    assert "played channel" not in reasons


def test_v4140_music_visual_overhaul_and_adaptive_artwork():
    music = read("components/stage/music/MusicExperience.qml")
    hero = read("components/stage/music/MusicHero.qml")
    manifest = json.loads(read("collective-release.json"))

    assert manifest["auditBaseline"] in {"4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}
    for feature in ["adaptiveMediaArtworkFrame", "musicImmersiveHero",
                    "musicCinematicResultCards", "musicVisualMotionPolish",
                    "adaptiveArtwork", "immersiveMusicRoom",
                    "musicDesktopTransparencyPreserved"]:
        assert manifest["features"][feature] == 1
    assert manifest["features"]["musicAmbientBackdrop"] == 0

    for fragment in [
        'text: "COLLECTIVE / MUSIC"', 'id: modeRail', 'color: root.stageMaterial(0.5, 0.88)',
        'parent.width * 0.58', 'height: selectedResult ? 138 : 94', 'width: 138; height: 78',
    ]:
        assert fragment in music
    assert 'id: musicAmbientArtwork' not in music

    for fragment in [
        'readonly property real artworkSourceAspect', 'readonly property real artworkWidth',
        'readonly property real artworkHeight', 'fillMode: Image.PreserveAspectFit',
        'Behavior on width { NumberAnimation', 'Behavior on height { NumberAnimation',
    ]:
        assert fragment in hero
    assert 'fillMode: Image.PreserveAspectCrop\n                visible: root.effectiveHeroMode === "art"' not in hero


def test_v4141_cross_compositor_stage_screenshot_bridge_preserves_modal_focus():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] not in {"4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        return
    assert manifest["features"]["stageScreenshotBridge"] == 1
    stage = read("components/stage/StageCanvas.qml")
    helper = read("scripts/stage-screenshot.py")
    surface = read("components/StageSurface.qml")
    assert 'import Quickshell.Io' in stage
    assert 'id: stageScreenshotShortcut' in stage
    assert 'sequence: "Print"' in stage
    assert 'context: Qt.ApplicationShortcut' in stage
    assert 'stageScreenshotSupported' in stage
    assert 'root.compositor.supportsScreenshotBridge === true' in stage
    assert 'Quickshell.shellDir + "/scripts/stage-screenshot.py"' in stage
    assert 'def normalize_backend(' in helper
    assert 'def capture_region(' in helper
    assert '"grim-slurp-region"' in helper
    assert 'shell=True' not in helper
    assert 'os.system' not in helper
    assert 'WlrKeyboardFocus.Exclusive' in surface


def test_v4152_targeted_compact_modules_and_nexus_crest():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.2":
        return
    features = manifest["features"]
    assert features["collectiveNexusSigil"] == 1
    assert features["collectiveVectorSigil"] == 0
    assert features["targetedCompactModuleWidths"] == 1
    assert features["workspaceRailCompactPadding"] == 1

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    assert "label.implicitWidth + root.horizontalPadding * 2" in capsule
    assert "parent.width - root.horizontalPadding * 2" in capsule

    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source

    workspaces = read("modules/Workspaces.qml")
    assert "implicitWidth: rail.implicitWidth + 12" in workspaces

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.2 Collective Nexus Crest", "id: collectiveNexus",
        "Collective Nexus Mark", "Four independent facets", "Shared center core",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveSigil", "Outer angular C rail",
        "Inner rail gives the mark depth", "id: penguinMark",
    ]:
        assert retired not in hub


def test_v4153_circuit_constellation_crest_preserves_compact_modules():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.3":
        return
    features = manifest["features"]
    assert features["collectiveCircuitConstellationSigil"] == 1
    assert features["hubIdentityCircuitNodes"] == 1
    assert features["collectiveNexusSigil"] == 0
    assert features["targetedCompactModuleWidths"] == 1
    assert features["workspaceRailCompactPadding"] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.3 Collective Circuit Constellation Crest",
        "id: collectiveCircuit",
        "Collective Circuit Constellation",
        "Four routed traces",
        "Off-centre shared processor/core",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveNexus", "Collective Nexus Mark",
        "Four independent facets", "Shared center core",
        "id: collectiveSigil", "id: penguinMark",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4154_synthetic_bloom_crest_preserves_compact_modules():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.4":
        return
    features = manifest["features"]
    assert features["collectiveSyntheticBloomSigil"] == 1
    assert features["hubIdentityTechBloom"] == 1
    assert features["hubIdentityCircuitNodes"] == 1
    assert features["collectiveCircuitConstellationSigil"] == 0
    assert features["collectiveNexusSigil"] == 0
    assert features["targetedCompactModuleWidths"] == 1
    assert features["workspaceRailCompactPadding"] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.4 Collective Synthetic Bloom Crest",
        "id: collectiveBloom",
        "Collective Synthetic Bloom",
        "Two-tier petal field",
        "Faceted seed/core",
        "petalPoints(",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveCircuit", "Collective Circuit Constellation",
        "Four routed traces", "Off-centre shared processor/core",
        "id: collectiveNexus", "Collective Nexus Mark",
        "id: collectiveSigil", "id: penguinMark",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4155_cyber_bloom_button_preserves_compact_modules():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.5":
        return
    features = manifest["features"]
    assert features["collectiveCyberBloomButton"] == 1
    assert features["hubFlowerIsButton"] == 1
    assert features["hubIdentityPetalCircuit"] == 1
    assert features["collectiveSyntheticBloomSigil"] == 0
    assert features["facetedCrestHub"] == 0
    assert features["targetedCompactModuleWidths"] == 1
    assert features["workspaceRailCompactPadding"] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.5 Collective Cyber Bloom Button",
        "id: collectiveCyberBloom",
        "Collective Cyber Bloom",
        "Five petals avoid",
        "Processor-seed core",
        "Square contact pads",
        "no visible chassis",
    ]:
        assert fragment in hub
    for retired in [
        "id: prismPlate", "id: collectiveBloom", "Collective Synthetic Bloom",
        "id: collectiveCircuit", "Collective Circuit Constellation",
        "id: collectiveNexus", "Collective Nexus Mark",
        "id: collectiveSigil", "id: penguinMark",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4156_overhang_cyber_bloom_preserves_compact_modules():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.6":
        return
    features = manifest["features"]
    assert features["collectiveOverhangCyberBloom"] == 1
    assert features["hubBloomPrimarySecondaryPetals"] == 1
    assert features["hubBloomScreenOverhang"] == 1
    assert features["hubFlowerIsButton"] == 1
    assert features["hubIdentityPetalCircuit"] == 1
    assert features["collectiveCyberBloomButton"] == 0
    assert features["targetedCompactModuleWidths"] == 1
    assert features["workspaceRailCompactPadding"] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.6 Collective Overhang Cyber Bloom Button",
        "id: collectiveOverhangBloom",
        "Screen-space overhang",
        "Five primary petals",
        "Five secondary petals",
        "Circuit buses remain explicit",
        "Processor-seed core",
        "width: 38",
        "height: 38",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveCyberBloom", "Collective Cyber Bloom",
        "id: prismPlate", "id: collectiveBloom", "Collective Synthetic Bloom",
        "id: collectiveCircuit", "Collective Circuit Constellation",
        "id: collectiveNexus", "Collective Nexus Mark",
        "id: collectiveSigil", "id: penguinMark",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")

def test_v4157_mechanical_iris_bloom_refines_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.7":
        return
    features = manifest["features"]
    assert features["collectiveMechanicalIrisBloom"] == 1
    assert features["hubBloomMechanicalCollar"] == 1
    assert features["hubBloomSecondaryPetalGrowth"] == 1
    assert features["collectiveOverhangCyberBloom"] == 1
    assert features["hubBloomPrimarySecondaryPetals"] == 1
    assert features["hubBloomScreenOverhang"] == 1
    assert features["hubFlowerIsButton"] == 1
    assert features["targetedCompactModuleWidths"] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.7 Collective Mechanical Iris Bloom Button",
        "id: collectiveMechanicalIrisBloom",
        "const secondaryLengths = [12.8, 12.4, 12.1, 12.2, 12.5]",
        "Restrained hinge seam",
        "Mechanical iris collar",
        "Five small mechanical fasteners",
        "routed bus rather than",
        "Processor-seed core remains familiar",
        "width: 38",
        "height: 38",
    ]:
        assert fragment in hub

    # Preserve the broad accepted v4.15.6 primary-petal silhouette.
    assert "const primaryLengths = [16.2, 15.2, 14.8, 14.8, 15.2]" in hub
    assert "petalPlate(ctx, cx, cy, a, 4.2, 9.0, outerR, 1.25, 3.55, 2.15, 2.35)" in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4158_mechanical_aperture_bloom_expands_readability_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.8":
        return
    features = manifest["features"]
    for key in [
        "collectiveMechanicalIrisBloom", "hubBloomMechanicalCollar",
        "hubBloomSecondaryPetalGrowth", "collectiveMechanicalApertureBloom",
        "hubBloomExpandedVisualField", "hubBloomSecondaryPetalGrowthV2",
        "hubBloomFiveBladeAperture", "collectiveOverhangCyberBloom",
        "hubBloomPrimarySecondaryPetals", "hubBloomScreenOverhang",
        "hubFlowerIsButton", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.8 Collective Mechanical Aperture Bloom Button",
        "id: collectiveMechanicalApertureBloom",
        "const primaryLengths = [17.4, 16.4, 16.0, 16.0, 16.4]",
        "const secondaryLengths = [14.4, 14.0, 13.8, 13.9, 14.1]",
        "Five-blade aperture", "Five overlapping shutter blades",
        "Faceted seed at the aperture center",
        "width: 42", "height: 42", "x: -3", "y: -1",
    ]:
        assert fragment in hub

    # Preserve the accepted broad petal language rather than turning it into blades.
    assert "petalPlate(ctx, cx, cy, a, 4.2, 9.0, outerR, 1.25, 3.55, 2.15, 2.35)" in hub
    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4159_circuit_diamond_bloom_improves_readability_without_shell_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.9":
        return
    features = manifest["features"]
    for key in [
        "collectiveCircuitDiamondBloom", "hubBloomExpandedVisualFieldV2",
        "hubBloomSecondaryPetalGrowthV3", "hubBloomPcbBranchTraces",
        "hubBloomDiamondCore", "hubBloomRightShift",
        "collectiveOverhangCyberBloom", "hubBloomPrimarySecondaryPetals",
        "hubBloomScreenOverhang", "hubFlowerIsButton",
        "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    assert features["collectiveMechanicalApertureBloom"] == 0
    assert features["hubBloomFiveBladeAperture"] == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.9 Collective Circuit-Diamond Bloom Button",
        "id: collectiveCircuitDiamondBloom",
        "width: 44", "height: 44", "x: -1", "y: -2",
        "const primaryLengths = [18.2, 17.3, 16.9, 16.9, 17.3]",
        "const secondaryLengths = [16.0, 15.7, 15.5, 15.6, 15.8]",
        "Secondary PCB branch", "Primary PCB tree",
        "Mechanical diamond socket", "Four plated corner jaws",
        "central seed is an unmistakable elongated diamond",
        "Split the seed like a tiny processor/crystal package",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveMechanicalApertureBloom",
        "Five-blade aperture", "Five overlapping shutter blades",
        "Mechanical iris collar",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v41510_neon_lotus_reactor_bloom_strengthens_secondary_petals_and_center_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.10":
        return
    features = manifest["features"]
    for key in [
        "hubBloomCurvedPetalMass", "hubBloomLayeredSecondaryPetals",
        "hubBloomSparseEmbeddedTraces", "hubBloomAsymmetricDetailing",
        "hubBloomRightShift", "collectiveOverhangCyberBloom",
        "hubBloomPrimarySecondaryPetals", "hubBloomScreenOverhang",
        "hubFlowerIsButton", "targetedCompactModuleWidths",
        "collectiveNeonLotusBloom", "hubBloomExpandedSecondaryPetalsV4",
        "hubBloomSegmentedNeonBuses", "hubBloomReactorDiamondSocket",
        "hubBloomMicroNodeLattice",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveCircuitDiamondBloom", "hubBloomPcbBranchTraces",
        "hubBloomDiamondCore", "collectiveMechanicalApertureBloom",
        "hubBloomFiveBladeAperture", "collectiveSyntheticOrchidBloom",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.10 Collective Neon Lotus Reactor Bloom Button",
        "id: collectiveNeonLotusBloom",
        "width: 45", "height: 45", "x: 0", "y: -2",
        "Cybernetic petal mass", "Deliberately imperfect five-fold flower",
        "Layered interstitial petals", "segmented neon bus inlays",
        "const primaryLengths = [18.6, 18.0, 17.2, 17.55, 18.1]",
        "const secondaryLengths = [15.8, 15.4, 15.0, 15.45, 15.7]",
        "Reactor-diamond socket", "Micro-node lattice",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveCircuitDiamondBloom", "Primary PCB tree",
        "Secondary PCB branch", "Mechanical diamond socket",
        "Five-blade aperture", "Mechanical iris collar",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v41512_organic_edge_ten_spoke_lotus_adds_selective_curvature_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.15.12":
        return
    features = manifest["features"]
    for key in [
        "collectiveNeonLotusBloom", "hubBloomCurvedPetalMass",
        "hubBloomLayeredSecondaryPetals", "hubBloomSegmentedNeonBuses",
        "hubBloomReactorDiamondSocket", "hubBloomRightShift",
        "hubFlowerIsButton", "targetedCompactModuleWidths",
        "collectiveTiltedTenSpokeLotus", "hubBloomExpandedSecondaryPetalsV5",
        "hubBloomCornerTuck", "hubBloomTenSpokeCore",
        "hubBloomExtendedCenterSpokes", "hubBloomVisibleCircuitGlyphs",
        "hubBloomRotatedComposition", "collectiveOrganicEdgeTenSpokeLotus",
        "hubBloomSelectivePetalCurvature", "hubBloomOrganicEdgeVariation",
    ]:
        assert features[key] == 1

    assert features["hubBloomMicroNodeLattice"] == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.15.12 Collective Organic-Edge Ten-Spoke Neon Lotus Button",
        "id: collectiveNeonLotusBloom",
        "width: 45", "height: 45", "x: 0", "y: -1",
        "const bloomRotation = 0.10",
        "const primaryLengths = [16.75, 16.90, 17.25, 17.55, 16.85]",
        "const secondaryLengths = [16.20, 16.05, 15.85, 16.10, 16.25]",
        "const primaryCurves = [0.00, 0.46, -0.34, 0.00, 0.30]",
        "const secondaryCurves = [0.22, 0.00, -0.20, 0.16, 0.00]",
        "const bend = curveBias || 0",
        "All five secondary petals are explicitly restored",
        "Two larger segment bars make the petal circuitry legible",
        "Ten-spoke miniature bloom replaces the old dot/inner diamond",
        "spoke tips intentionally project a little beyond",
        "const spokeCount = 10",
    ]:
        assert fragment in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4161_prismatic_iris_crest_resets_identity_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.1":
        return
    features = manifest["features"]
    for key in [
        "collectivePrismaticIrisCrest", "hubCrestIsButton",
        "hubIrisFiveArmorFins", "hubIrisFiveShutterVanes",
        "hubIrisFilledMechanicalMass", "hubIrisSparseSignalSlits",
        "hubIrisFacetedReactorSocket", "hubIrisFiveApertureTeeth",
        "hubIrisCornerBiasedSilhouette", "hubIrisAsymmetricArmor",
        "hubIrisScreenOverhang", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveNeonLotusBloom", "collectiveTiltedTenSpokeLotus",
        "collectiveOrganicEdgeTenSpokeLotus", "collectiveCircuitDiamondBloom",
        "collectiveMechanicalApertureBloom",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.1 Collective Prismatic Iris Crest Button",
        "id: collectivePrismaticIrisCrest",
        "width: 45", "height: 45", "x: 0", "y: -1",
        "Filled mechanical fin", "Swept inner vane",
        "Sparse signal slits", "Faceted reactor socket",
        "Five bright aperture teeth", "Compact faceted crystal/core",
        "const rotation = 0.15",
        "const outerLengths = [14.25, 13.55, 16.40, 15.65, 13.65]",
        "const outerSweeps = [0.35, -0.42, 0.58, -0.38, 0.26]",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveNeonLotusBloom", "Ten-spoke miniature bloom",
        "id: collectiveCornerRelayCrest", "Primary PCB tree",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4162_rift_shard_sigil_breaks_radial_identity_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.2":
        return
    features = manifest["features"]
    for key in [
        "collectiveRiftShardSigil", "hubCrestIsButton",
        "hubRiftThreeInterlockingShards", "hubRiftFilledMechanicalMass",
        "hubRiftNegativeSpaceNotches", "hubRiftCrossShardSignalPath",
        "hubRiftOffCenterFractureCore", "hubRiftAsymmetricCornerFit",
        "hubRiftScreenOverhang", "hubRiftSparsePcbJunctions",
        "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectivePrismaticIrisCrest", "hubIrisFiveArmorFins",
        "hubIrisFiveShutterVanes", "hubIrisFilledMechanicalMass",
        "hubIrisSparseSignalSlits", "hubIrisFacetedReactorSocket",
        "hubIrisFiveApertureTeeth", "hubIrisCornerBiasedSilhouette",
        "hubIrisAsymmetricArmor", "hubIrisScreenOverhang",
        "collectiveNeonLotusBloom", "collectiveTiltedTenSpokeLotus",
        "collectiveOrganicEdgeTenSpokeLotus",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.2 Collective Rift Shard Sigil Button",
        "id: collectiveRiftShardSigil",
        "width: 45", "height: 45", "x: 0", "y: -1",
        "Three unequal filled shards", "Carved dark notches",
        "Cross-shard fracture route", "Off-centre fracture core",
        "Luminous fracture insert", "Two offset frame brackets",
        "const anchorShard", "const relayShard", "const dropShard",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectivePrismaticIrisCrest", "Filled mechanical fin",
        "Swept inner vane", "Five bright aperture teeth",
        "id: collectiveNeonLotusBloom", "Ten-spoke miniature bloom",
        "id: collectiveCornerRelayCrest",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4163_circuit_knot_uses_one_connected_silhouette_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.3":
        return
    features = manifest["features"]
    for key in [
        "collectiveCircuitKnotCrest", "hubCrestIsButton",
        "hubKnotSingleConnectedRibbon", "hubKnotCarvedNegativeSpace",
        "hubKnotBrokenSignalSeam", "hubKnotOffCenterFractureGem",
        "hubKnotOverUnderBridge", "hubKnotSparseContactStuds",
        "hubKnotCornerFit", "hubKnotScreenOverhang",
        "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectivePrismaticIrisCrest", "hubIrisFiveArmorFins",
        "hubIrisFiveShutterVanes", "hubIrisFilledMechanicalMass",
        "hubIrisSparseSignalSlits", "hubIrisFacetedReactorSocket",
        "hubIrisFiveApertureTeeth", "hubIrisCornerBiasedSilhouette",
        "hubIrisAsymmetricArmor", "hubIrisScreenOverhang",
        "collectiveRiftShardSigil", "hubRiftThreeInterlockingShards",
        "hubRiftFilledMechanicalMass", "hubRiftNegativeSpaceNotches",
        "hubRiftCrossShardSignalPath", "hubRiftOffCenterFractureCore",
        "hubRiftAsymmetricCornerFit", "hubRiftScreenOverhang",
        "hubRiftSparsePcbJunctions",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.3 Collective Circuit Knot Crest Button",
        "id: collectiveCircuitKnotCrest",
        "width: 45", "height: 45", "x: 0", "y: -1",
        "Single connected folded ribbon", "One carved negative-space aperture",
        "Over-under bridge plate", "Broken signal seam",
        "Off-centre fracture gem", "Sparse contact studs",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectivePrismaticIrisCrest", "Filled mechanical fin",
        "Swept inner vane", "id: collectiveRiftShardSigil",
        "Three unequal filled shards", "id: collectiveNeonLotusBloom",
    ]:
        assert retired not in hub

    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
        source = read("modules/" + rel)
        assert "horizontalPadding: 5" in source
        assert "minimumWidth: 24" in source
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4164_axiom_monolith_is_single_mass_and_terminal_safe_without_geometry_drift():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.4":
        return
    features = manifest["features"]
    for key in [
        "collectiveAxiomMonolithCrest", "hubCrestIsButton",
        "hubMonolithSingleFilledMass", "hubMonolithAsymmetricCornerSilhouette",
        "hubMonolithMachinedFaultChannel", "hubMonolithIntegratedSignalFacet",
        "hubMonolithTerminalClearance", "hubMonolithScreenSafeBounds",
        "hubMonolithDesktopOverhang", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveCircuitKnotCrest", "hubKnotSingleConnectedRibbon",
        "hubKnotCarvedNegativeSpace", "hubKnotBrokenSignalSeam",
        "hubKnotOffCenterFractureGem", "hubKnotOverUnderBridge",
        "hubKnotSparseContactStuds", "hubKnotCornerFit", "hubKnotScreenOverhang",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
        "collectiveNeonLotusBloom", "collectiveTiltedTenSpokeLotus",
        "collectiveOrganicEdgeTenSpokeLotus",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.4 Collective Axiom Monolith Crest Button",
        "id: collectiveAxiomMonolithCrest",
        "width: 36", "height: 44", "x: 0", "y: -1",
        "visualRightEdge: 33", "Single filled monolithic body",
        "Machined fault channel", "Integrated signal facet",
        "Terminal-safe visual envelope",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveCircuitKnotCrest", "Single connected folded ribbon",
        "Over-under bridge plate", "Broken signal seam",
        "id: collectivePrismaticIrisCrest", "id: collectiveRiftShardSigil",
        "id: collectiveNeonLotusBloom",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar
    terminal = read("modules/Terminal.qml")
    assert "horizontalPadding: 5" in terminal
    assert "minimumWidth: 24" in terminal
    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")


def test_v4165_axiom_relic_uses_one_machined_body_real_aperture_and_terminal_safe_envelope():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.5":
        return
    features = manifest["features"]
    for key in [
        "collectiveAxiomRelicCrest", "hubCrestIsButton",
        "hubRelicSingleMachinedBody", "hubRelicFacetedMaterialPlanes",
        "hubRelicCarvedAperture", "hubRelicEmbeddedReactorSpine",
        "hubRelicCornerWeightedSilhouette", "hubRelicPartialRim",
        "hubRelicTerminalClearance", "hubRelicScreenSafeBounds",
        "hubRelicDesktopKeel", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveAxiomMonolithCrest", "hubMonolithSingleFilledMass",
        "hubMonolithAsymmetricCornerSilhouette", "hubMonolithMachinedFaultChannel",
        "hubMonolithIntegratedSignalFacet", "hubMonolithTerminalClearance",
        "hubMonolithScreenSafeBounds", "hubMonolithDesktopOverhang",
        "collectiveCircuitKnotCrest", "hubKnotSingleConnectedRibbon",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
        "collectiveNeonLotusBloom", "collectiveTiltedTenSpokeLotus",
        "collectiveOrganicEdgeTenSpokeLotus",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.5 Collective Axiom Relic Crest Button",
        "id: collectiveAxiomRelicCrest",
        "width: 36", "height: 46", "x: 0", "y: -1",
        "visualRightEdge: 32", "Single corner-weighted machined body",
        "Broad material planes", "True carved aperture",
        "One embedded reactor spine", "Partial rim highlight only",
        'ctx.globalCompositeOperation = "destination-out"',
        'ctx.globalCompositeOperation = "source-over"',
        "Terminal-safe envelope",
    ]:
        assert fragment in hub
    for retired in [
        "id: collectiveAxiomMonolithCrest", "Machined fault channel",
        "Integrated signal facet", "id: collectiveCircuitKnotCrest",
        "Single connected folded ribbon", "Over-under bridge plate",
        "Broken signal seam", "id: collectivePrismaticIrisCrest",
        "id: collectiveRiftShardSigil", "id: collectiveNeonLotusBloom",
    ]:
        assert retired not in hub

    # The painted envelope stays strictly left of the declared 32px contract.
    # Body max x=30.1, shadow offset=0.62 and rim half-width<=0.61 => <31.34.
    assert "[30.1 + x, 9.6 + y]" in hub
    assert "relicPath(ctx, 0.62, 0.74)" in hub
    assert "lineWidth = active ? 1.22" in hub

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar
    terminal = read("modules/Terminal.qml")
    assert "horizontalPadding: 5" in terminal
    assert "minimumWidth: 24" in terminal
    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4166_shielded_corner_reactor_uses_fixed_identity_material_and_live_palette_invalidation():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.6":
        return
    features = manifest["features"]
    for key in [
        "collectiveCornerReactorCrest", "hubCrestIsButton",
        "hubReactorSingleShieldedHousing", "hubReactorRecessedCoreChamber",
        "hubReactorContainedCoreGlow", "hubReactorFixedIdentityMaterial",
        "hubReactorLivePaletteAccent", "hubReactorPaletteInvalidationFix",
        "hubReactorCornerAnchoredSilhouette", "hubReactorTerminalClearance",
        "hubReactorScreenSafeBounds", "hubReactorDesktopSupportFin",
        "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveAxiomRelicCrest", "hubRelicSingleMachinedBody",
        "hubRelicFacetedMaterialPlanes", "hubRelicCarvedAperture",
        "hubRelicEmbeddedReactorSpine", "hubRelicCornerWeightedSilhouette",
        "hubRelicPartialRim", "hubRelicTerminalClearance",
        "hubRelicScreenSafeBounds", "hubRelicDesktopKeel",
        "collectiveAxiomMonolithCrest", "collectiveCircuitKnotCrest",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
    ]:
        assert features[key] == 0

    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.7 Collective Frame-Integrated Microfusion Junction Button",
        "id: collectiveMicrofusionJunctionCrest",
        "width: 36", "height: 46", "x: 0", "y: -1",
        "visualRightEdge: 31.4", "Stable chassis materials",
        "Frame-fed crown/beam", "One recessed microfusion chamber",
        "One contained energy column",
        "Top intake bus",
        'readonly property color chassisGraphite: "#141119"',
        'readonly property color conductorColor: root.shellAlert',
        "onWallpaperHubFrameChanged",
        "direct palette invalidation keeps the live shell frame and Hub in sync",
        "visualRadius: 7",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" not in hub
    assert "ctx.globalCompositeOperation = \"destination-out\"" not in hub
    for retired in [
        "id: collectiveCornerReactorCrest", "id: collectiveAxiomRelicCrest", "True carved aperture",
        "One embedded reactor spine", "id: collectiveAxiomMonolithCrest",
        "id: collectiveCircuitKnotCrest", "id: collectivePrismaticIrisCrest",
    ]:
        assert retired not in hub

    # Painted envelope: chassis max x=30.7, shadow offset=.56, and bus strokes remain within the 31.4 contract.
    assert "30.7 + x" in hub
    assert "chassisPath(ctx, 0.56, 0.72)" in hub
    assert "lineWidth = active ? 2.0" in hub

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar
    terminal = read("modules/Terminal.qml")
    assert "horizontalPadding: 5" in terminal
    assert "minimumWidth: 24" in terminal
    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4167_microfusion_junction_uses_frame_fed_reactive_core():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.7":
        return
    features = manifest["features"]
    for key in [
        "collectiveMicrofusionJunctionCrest", "hubCrestIsButton",
        "hubFusionSingleIntegratedChassis", "hubFusionFrameFedTopBus",
        "hubFusionFrameFedRiserBus", "hubFusionRecessedContainmentChamber",
        "hubFusionContainedEnergyColumn", "hubFusionReactiveConductorPalette",
        "hubFusionFixedChassisMaterial", "hubFusionCornerJunctionSilhouette",
        "hubFusionTerminalClearance", "hubFusionScreenSafeBounds",
        "hubFusionDesktopSupportColumn", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveCornerReactorCrest", "hubReactorSingleShieldedHousing",
        "hubReactorRecessedCoreChamber", "hubReactorContainedCoreGlow",
        "hubReactorFixedIdentityMaterial", "hubReactorLivePaletteAccent",
        "hubReactorPaletteInvalidationFix", "hubReactorCornerAnchoredSilhouette",
        "hubReactorTerminalClearance", "hubReactorScreenSafeBounds",
        "hubReactorDesktopSupportFin", "collectiveAxiomRelicCrest",
        "collectiveAxiomMonolithCrest", "collectiveCircuitKnotCrest",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
    ]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.7 Collective Frame-Integrated Microfusion Junction Button",
        "id: collectiveMicrofusionJunctionCrest",
        "width: 36", "height: 46", "x: 0", "y: -1",
        "visualRightEdge: 31.4", "Stable chassis materials",
        "Frame-fed crown/beam", "One recessed microfusion chamber",
        "One contained energy column", "Top intake bus",
        "Left riser bus", "Containment yokes",
        'readonly property color chassisGraphite: "#141119"',
        'readonly property color conductorColor: root.shellAlert',
        "onWallpaperHubFrameChanged",
        "direct palette invalidation keeps the live shell frame and Hub in sync",
        "visualRadius: 7",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" not in hub
    assert 'ctx.globalCompositeOperation = "destination-out"' not in hub
    for retired in [
        "id: collectiveCornerReactorCrest", "id: collectiveAxiomRelicCrest",
        "True carved aperture", "One embedded reactor spine",
        "id: collectiveAxiomMonolithCrest", "id: collectiveCircuitKnotCrest",
        "id: collectivePrismaticIrisCrest",
    ]:
        assert retired not in hub

    # Painted envelope: chassis max x=30.7, shadow offset=.56; no visible bus
    # extends beyond the declared 31.4px contract.
    assert "30.7 + x" in hub
    assert "chassisPath(ctx, 0.56, 0.72)" in hub
    assert "lineWidth = active ? 2.0" in hub

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar
    terminal = read("modules/Terminal.qml")
    assert "horizontalPadding: 5" in terminal
    assert "minimumWidth: 24" in terminal
    capsule = read("components/Capsule.qml")
    assert "property real horizontalPadding: 8" in capsule
    assert "property real minimumWidth: 28" in capsule
    assert "implicitWidth: rail.implicitWidth + 12" in read("modules/Workspaces.qml")



def test_v4168_corner_reactor_vessel_reads_as_reactor_hardware():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.8":
        return
    features = manifest["features"]
    for key in [
        "collectiveCornerReactorVesselCrest", "hubCrestIsButton",
        "hubVesselSinglePressureBody", "hubVesselBroadThermalCore",
        "hubVesselDualContainmentArcs", "hubVesselTopInjectorHardware",
        "hubVesselFrameIntegratedConduits", "hubVesselReactivePlasmaPalette",
        "hubVesselFixedChassisMaterial", "hubVesselTerminalClearance",
        "hubVesselScreenSafeBounds", "hubVesselExtendedDesktopOverhang",
        "hubVesselServiceNeck", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
        "collectiveCornerReactorCrest", "collectiveAxiomRelicCrest",
        "collectiveAxiomMonolithCrest", "collectiveCircuitKnotCrest",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
    ]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.8 Collective Corner Reactor Vessel Button",
        "id: collectiveCornerReactorVesselCrest",
        "One pressure-vessel body", "Broad thermal core",
        "Dual containment arcs", "Top injector rods",
        "Top feed pipe", "Left coolant riser",
        "width: 36", "height: 52", "x: 0", "y: -2",
        "visualRightEdge: 31.2", "visualRadius: 7",
        'readonly property color vesselShell: "#151119"',
        'readonly property color plasmaColor: root.shellAlert',
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" not in hub
    for retired in [
        "id: collectiveMicrofusionJunctionCrest", "id: collectiveCornerReactorCrest",
        "id: collectiveAxiomRelicCrest", "id: collectiveAxiomMonolithCrest",
        "id: collectiveCircuitKnotCrest", "id: collectivePrismaticIrisCrest",
    ]:
        assert retired not in hub

    assert "30.6 + x" in hub
    assert "vesselPath(ctx, 0.66, 0.82)" in hub
    assert "lineWidth = active ? 2.2" in hub

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar



def test_v4169_tri_containment_reactor_and_hub_drawer_attachment():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.9":
        return
    features = manifest["features"]
    for key in [
        "collectiveTriContainmentReactor", "hubCrestIsButton",
        "hubTriReactorCompactBackplate", "hubTriReactorTrefoilContainment",
        "hubTriReactorCentralPlasmaCore", "hubTriReactorFrameFedConduits",
        "hubTriReactorReactiveMagneticChannels", "hubTriReactorMachinedVaneCaps",
        "hubTriReactorTerminalClearance", "hubTriReactorScreenSafeBounds",
        "hubDrawerLeftRailAttached", "targetedCompactModuleWidths",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveCornerReactorVesselCrest", "hubVesselSinglePressureBody",
        "hubVesselBroadThermalCore", "hubVesselDualContainmentArcs",
        "hubVesselTopInjectorHardware", "hubVesselFrameIntegratedConduits",
        "hubVesselReactivePlasmaPalette", "hubVesselFixedChassisMaterial",
        "hubVesselTerminalClearance", "hubVesselScreenSafeBounds",
        "hubVesselExtendedDesktopOverhang", "hubVesselServiceNeck",
        "collectiveMicrofusionJunctionCrest", "collectiveCornerReactorCrest",
        "collectiveAxiomRelicCrest", "collectiveAxiomMonolithCrest",
    ]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.9 Collective Tri-Containment Reactor Button",
        "id: collectiveTriContainmentReactor",
        "three-sector magnetic reactor", "nuclear trefoil",
        "Three swept containment vanes", "Central reactor core",
        "Frame-fed power conduit", "Frame-fed coolant/plasma return",
        "width: 36", "height: 40", "x: 0", "y: -1",
        "visualRightEdge: 31.1", "visualRadius: 7",
        'readonly property color reactorBackplate: "#131018"',
        'readonly property color plasmaColor: root.shellAlert',
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" not in hub
    for retired in [
        "id: collectiveCornerReactorVesselCrest", "id: collectiveMicrofusionJunctionCrest",
        "id: collectiveCornerReactorCrest", "id: collectiveAxiomRelicCrest",
    ]:
        assert retired not in hub

    popout = read("components/PopoutHost.qml")
    for fragment in [
        'readonly property real finalPanelX: root.activeKind === "hub"',
        '? root.edgeSafetyMargin',
        'fully-open body at the same edge-safe x used by the collapsed seed',
    ]:
        assert fragment in popout
    # The Hub no longer morphs from x≈6 to x=18 and detach from the frame.
    assert 'readonly property real bodyX: root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph' in popout

    bar = read("Bar.qml")
    for fragment in [
        "cornerHubSlotWidth: 28", "cornerHubButtonSize: 30",
        "cornerHubX: 1", "cornerHubY: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap",
    ]:
        assert fragment in bar



def test_v41610_reactor_crown_expands_and_adds_character():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.10":
        return
    features = manifest["features"]
    for key in [
        "collectiveTriContainmentReactor", "hubCrestIsButton",
        "hubTriReactorCompactBackplate", "hubTriReactorTrefoilContainment",
        "hubTriReactorCentralPlasmaCore", "hubTriReactorFrameFedConduits",
        "hubTriReactorReactiveMagneticChannels", "hubTriReactorMachinedVaneCaps",
        "hubTriReactorTerminalClearance", "hubTriReactorScreenSafeBounds",
        "hubDrawerLeftRailAttached", "targetedCompactModuleWidths",
        "hubTriReactorExpandedCrown", "hubTriReactorEdgeAnchor",
        "hubTriReactorTerminalServiceBridge", "hubTriReactorAsymmetricVanes",
        "hubTriReactorSplitOuterCollar", "hubTriReactorLayeredCore",
        "hubTriReactorNegativeSpaceFill", "hubTriReactorServiceLightDetail",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.10 Collective Reactor Crown Button",
        "id: collectiveReactorCrown",
        "Refines the accepted tri-containment reactor",
        "trefoil/nuclear language",
        "Three containment vanes", "Layered plasma core",
        "Top power feed", "Left return manifold",
        "Left edge anchor", "Terminal-facing service bridge",
        "Split outer collar", "Articulated, asymmetric vane heads",
        "Character detail: a tiny split service light",
        "width: 39", "height: 42", "x: -1", "y: -1",
        "visualRightEdge: 34.4", "visualRadius: 7",
        'readonly property color reactorBackplate: "#120f17"',
        'readonly property color plasmaColor: root.shellAlert',
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" not in hub
    # Composition now reaches toward both screen edge and Terminal without changing layout.
    assert "ctx.moveTo(1.1 + x, 5.0 + y)" in hub
    assert "ctx.lineTo(34.0 + x, 10.2 + y)" in hub
    assert "backplatePath(ctx, 0.52, 0.62)" in hub

    popout = read("components/PopoutHost.qml")
    for fragment in [
        'readonly property real finalPanelX: root.activeKind === "hub"',
        '? root.edgeSafetyMargin',
        'fully-open body at the same edge-safe x used by the collapsed seed',
    ]:
        assert fragment in popout


def test_v41611_adaptive_reactor_crown_tightens_geometry_and_uses_wallpaper_materials():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.11":
        return
    features = manifest["features"]
    for key in [
        "collectiveAdaptiveReactorCrown", "collectiveTriContainmentReactor",
        "hubCrestIsButton", "hubDrawerLeftRailAttached",
        "hubTriReactorCompactBackplate", "hubTriReactorTrefoilContainment",
        "hubTriReactorCentralPlasmaCore", "hubTriReactorFrameFedConduits",
        "hubTriReactorReactiveMagneticChannels", "hubTriReactorMachinedVaneCaps",
        "hubTriReactorTerminalClearance", "hubTriReactorScreenSafeBounds",
        "hubTriReactorExpandedCrown", "hubTriReactorEdgeAnchor",
        "hubTriReactorAsymmetricVanes", "hubTriReactorSplitOuterCollar",
        "hubTriReactorLayeredCore", "hubTriReactorNegativeSpaceFill",
        "hubTriReactorServiceLightDetail", "hubTriReactorIntegratedUpperManifold",
        "hubTriReactorPaletteBodyMaterial", "hubTriReactorPaletteHighlightMaterial",
        "hubTriReactorReducedTopGap", "hubTriReactorReducedTerminalGap",
        "hubTriReactorLowerServiceBridge",
    ]:
        assert features[key] == 1
    assert features.get("hubTriReactorTerminalServiceBridge", 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.11 Collective Adaptive Reactor Crown Button",
        "id: collectiveAdaptiveReactorCrown",
        "integrated upper manifold",
        "wallpaper's darker material tone",
        "highlights and plasma hardware follow the lighter frame tone",
        "Screen-edge anchor / collar root",
        "Terminal-side lower service bridge",
        "Split outer collar",
        "Sculpted vane heads",
        "Character detail: small service-status cuts in the upper manifold",
        "Top power bus now integrates into the manifold",
        "Left return manifold",
        "width: 40", "height: 41", "x: -1", "y: -2",
        "visualRightEdge: 36.1", "visualRadius: 7",
        'readonly property color reactorBodyTone: root.shellAlert',
        'readonly property color reactorHighlightTone: root.shellAlert',
        'readonly property color plasmaColor: root.shellAlert',
        "onWallpaperHubMaterialChanged", "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "root.barTheme.wallpaperHubMaterial" in hub
    assert "root.barTheme.wallpaperHubFrame" in hub
    assert "Terminal-facing service bridge" not in hub
    assert "id: collectiveReactorCrown" not in hub
    # Composition is pulled materially closer to the top edge and Terminal.
    assert "ctx.lineTo(36.1 + x, 6.8 + y)" in hub
    assert "ctx.moveTo(22.9, 6.2)" in hub
    assert "ctx.moveTo(24.6, 20.8)" in hub
    assert "backplatePath(ctx, 0.50, 0.56)" in hub

    popout = read("components/PopoutHost.qml")
    for fragment in [
        'readonly property real finalPanelX: root.activeKind === "hub"',
        '? root.edgeSafetyMargin',
        'fully-open body at the same edge-safe x used by the collapsed seed',
    ]:
        assert fragment in popout



def test_v41612_crown_integrated_core_connects_top_and_deepens_center():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.12":
        return
    features = manifest["features"]
    for key in [
        "collectiveCrownIntegratedCore", "collectiveAdaptiveReactorCrown",
        "collectiveTriContainmentReactor", "hubCrestIsButton",
        "hubDrawerLeftRailAttached", "hubTriReactorPaletteBodyMaterial",
        "hubTriReactorPaletteHighlightMaterial", "hubTriReactorTopFrameAnchor",
        "hubTriReactorCrownSeam", "hubTriReactorSegmentedCoreRing",
        "hubTriReactorInjectorSpokes", "hubTriReactorHexCoreChamber",
        "hubTriReactorReducedTopGap", "hubTriReactorReducedTerminalGap",
    ]:
        assert features[key] == 1
    assert features.get("hubTriReactorTerminalServiceBridge", 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.12 Collective Crown-Integrated Core Button",
        "id: collectiveAdaptiveReactorCrown",
        "Top-frame crown anchor", "frame-color crown seam",
        "segmented containment ring", "Three short injector spokes",
        "Distinctive hexagonal inner chamber", "Tiny central plasma point",
        "width: 40", "height: 41", "x: -1", "y: -2",
        "visualRightEdge: 36.1",
        'readonly property color reactorBodyTone: root.shellAlert',
        'readonly property color reactorHighlightTone: root.shellAlert',
        "onWallpaperHubMaterialChanged", "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "ctx.moveTo(9.0, 0.0)" in hub
    assert "ctx.lineTo(22.4, 0.0)" in hub
    assert "drawArc(ctx, -76, 14, 3.55" in hub
    assert "for (const deg of [-90, 30, 150])" in hub
    assert "hexCorePath(ctx, 2.55)" in hub
    assert "hexCorePath(ctx, 0.92)" in hub
    assert "root.barTheme.wallpaperHubMaterial" in hub
    assert "root.barTheme.wallpaperHubFrame" in hub

    popout = read("components/PopoutHost.qml")
    for fragment in [
        'readonly property real finalPanelX: root.activeKind === "hub"',
        '? root.edgeSafetyMargin',
        'fully-open body at the same edge-safe x used by the collapsed seed',
    ]:
        assert fragment in popout



def test_v41613_continuous_crown_core_covers_corner_and_breaks_center_symmetry():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.13":
        return
    features = manifest["features"]
    for key in [
        "collectiveContinuousCrownCore", "collectiveCrownIntegratedCore",
        "collectiveAdaptiveReactorCrown", "collectiveTriContainmentReactor",
        "hubTriReactorFullTopCrown", "hubTriReactorTopCornerOcclusion",
        "hubTriReactorTerminalTopContinuity", "hubTriReactorAsymmetricCore",
        "hubTriReactorSkewCoreChamber", "hubTriReactorOffsetPlasmaSeed",
        "hubTriReactorUnequalInjectorSpokes", "hubDrawerLeftRailAttached",
        "hubTriReactorPaletteBodyMaterial", "hubTriReactorPaletteHighlightMaterial",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.13 Collective Continuous Crown Core Button",
        "Continuous top crown manifold",
        "Frame-color crown seam follows the entire top integration",
        "underlying shell-frame corner instead of hovering below it",
        "right crown is no longer a separate ledge",
        "Unequal containment sectors",
        "Three injector spokes use different angles and depths",
        "Skewed inner chamber",
        "Eccentric plasma seed",
        "ctx.moveTo(0.0, 0.8)",
        "ctx.lineTo(36.2, 0.8)",
        "const cx = coreX + 0.36",
        "const cy = coreY - 0.18",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.46",
        "onWallpaperHubMaterialChanged",
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "hexCorePath" not in hub
    assert "Top-frame crown anchor" not in hub
    # Keep the same accepted layout/Terminal envelope while visually covering the top corner.
    assert "visualRightEdge: 36.1" in hub
    bar = read("Bar.qml")
    assert "cornerHubSlotWidth: 28" in bar
    assert "cornerHubButtonSize: 30" in bar
    popout = read("components/PopoutHost.qml")
    assert 'readonly property real finalPanelX: root.activeKind === "hub"' in popout


def test_v41614_continuous_crown_edge_refinement_closes_top_and_cleans_edge_highlights():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.14":
        return
    features = manifest["features"]
    for key in [
        "collectiveContinuousCrownEdgeRefinement", "collectiveContinuousCrownCore",
        "collectiveCrownIntegratedCore", "collectiveAdaptiveReactorCrown",
        "hubTriReactorFullTopCrown", "hubTriReactorTopCornerOcclusion",
        "hubTriReactorTerminalTopContinuity", "hubTriReactorAsymmetricCore",
        "hubTriReactorSkewCoreChamber", "hubTriReactorOffsetPlasmaSeed",
        "hubTriReactorUnequalInjectorSpokes", "hubDrawerLeftRailAttached",
        "hubTriReactorPaletteBodyMaterial", "hubTriReactorPaletteHighlightMaterial",
        "hubTriReactorRightTopClosure", "hubTriReactorBottomEdgeHighlight",
        "hubTriReactorCornerSeamCleanup",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.14 Collective Continuous Crown Edge Refinement Button",
        "true full-width top",
        "far-right Terminal side with no remaining hanging ledge",
        "far-right crown service cap now reaches the top edge too",
        "clean top seam; the corner no longer doubles with a lower split",
        "without splitting the top-left corner into two stacked seams",
        "Bottom-edge highlight now hugs the true lower edge",
        "ctx.moveTo(24.0, 0.8)",
        "ctx.lineTo(35.8, 0.8)",
        "ctx.moveTo(33.1, 24.2)",
        "ctx.lineTo(30.6, 25.2)",
        "ctx.moveTo(5.2, 4.1)",
        "onWallpaperHubMaterialChanged",
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "right crown is no longer a separate ledge" not in hub
    bar = read("Bar.qml")
    assert "cornerHubSlotWidth: 28" in bar
    assert "cornerHubButtonSize: 30" in bar
    popout = read("components/PopoutHost.qml")
    assert 'readonly property real finalPanelX: root.activeKind === "hub"' in popout


def test_v41614_continuous_crown_edge_refinement_closes_remaining_gaps():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.14":
        return
    features = manifest["features"]
    for key in [
        "collectiveContinuousCrownEdgeRefinement", "collectiveContinuousCrownCore",
        "hubTriReactorRightTopClosure", "hubTriReactorBottomEdgeHighlight",
        "hubTriReactorCornerSeamCleanup", "hubTriReactorAsymmetricCore",
        "hubDrawerLeftRailAttached", "hubTriReactorPaletteBodyMaterial",
        "hubTriReactorPaletteHighlightMaterial",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.14 Collective Continuous Crown Edge Refinement Button",
        "full-width top",
        "far-right crown service cap now reaches the top edge too",
        "clean top seam; the corner no longer doubles with a lower split",
        "without splitting the top-left corner into two stacked seams",
        "Bottom-edge highlight now hugs the true lower edge",
        "ctx.lineTo(36.2, 8.1)",
        "ctx.moveTo(24.0, 0.8)",
        "ctx.moveTo(35.9, 3.4)",
        "ctx.moveTo(33.1, 24.2)",
        "onWallpaperHubMaterialChanged",
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    assert "v4.16.13 Collective Continuous Crown Core Button" not in hub



def test_v41615_crown_highlight_continuity_rejoins_top_and_sculpted_seams():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.15":
        return
    features = manifest["features"]
    for key in [
        "collectiveCrownHighlightContinuity", "hubTriReactorCrownHighlightJunction",
        "collectiveContinuousCrownEdgeRefinement", "collectiveContinuousCrownCore",
        "hubTriReactorRightTopClosure", "hubTriReactorBottomEdgeHighlight",
        "hubTriReactorCornerSeamCleanup", "hubTriReactorAsymmetricCore",
        "hubDrawerLeftRailAttached", "hubTriReactorPaletteBodyMaterial",
        "hubTriReactorPaletteHighlightMaterial",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.15 Collective Crown Highlight Continuity Button",
        "one deliberate junction away from the physical corner",
        "restores continuity with the other highlights",
        "restores continuity with the other highlights without bringing", "back the old doubled top-left split",
        "ctx.moveTo(7.6, 2.0)",
        "ctx.lineTo(8.2, 3.4)",
        "Bottom-edge highlight now hugs the true lower edge",
        "far-right crown service cap now reaches the top edge too",
        "onWallpaperHubMaterialChanged",
        "onWallpaperHubFrameChanged",
    ]:
        assert fragment in hub
    # Preserve v4.16.14 geometry exactly; this is a highlight-topology pass.
    for fragment in [
        "width: 40", "height: 41", "x: -1", "y: -2",
        "visualRightEdge: 36.1",
        "ctx.moveTo(24.0, 0.8)",
        "ctx.moveTo(33.1, 24.2)",
    ]:
        assert fragment in hub
    assert "ctx.moveTo(5.2, 4.1)" not in hub


def test_v41620_frame_wrapped_crown_uses_native_sdf_topology():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.20":
        return
    features = manifest["features"]
    for key in [
        "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
        "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
        "hubTopHighlightReadableInset", "collectiveCrownCornerOrigin",
        "hubDrawerLeftRailAttached", "stageScreenshotBridge",
        "adaptiveArtwork", "musicDesktopTransparencyPreserved",
    ]:
        assert features[key] == 1

    hub = read("modules/CornerHub.qml")
    bar = read("Bar.qml")
    surface = read("components/ShellSurface.qml")
    living = read("components/LivingFrame.qml")

    for fragment in [
        "v4.16.20 Collective Frame-Wrapped Crown Button",
        "Structural frame-wrap contract",
        "frameWrapUpperX: -1.0", "frameWrapLowerWidth: 27.5",
        "ctx.quadraticCurveTo(3.92, 3.56, 0.92, 2.72)",
        "ctx.quadraticCurveTo(36.16, 6.34, 35.62, 7.08)",
    ]:
        assert fragment in hub

    for fragment in [
        "cornerHubWrapUpperX", "cornerHubWrapUpperRadius",
        "cornerHubWrapLowerX", "cornerHubWrapLowerRadius",
    ]:
        assert fragment in bar

    for fragment in [
        "id: outlineHubWrapUpper", "id: outlineHubWrapLower",
        "id: hubWrapUpper", "id: hubWrapLower",
        "group: root.outlineEnabled ? outlineBlobGroup : null",
        "group: blobGroup",
        "frame's structural Hub dock extends below the normal",
    ]:
        assert fragment in surface

    assert "id: hubFrameTracer" not in living
    assert "frameTraceTone" not in hub


def test_v41621_exact_protrusion_frame_does_not_expand_shell_geometry():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.21":
        return
    features = manifest["features"]
    for key in [
        "collectiveExactProtrusionFrame", "hubFrameExactBackplateContour",
        "hubFrameNoDesktopOcclusion", "hubFrameSdfEnvelopeRetired",
        "hubTopHighlightReadableInset", "collectiveCrownCornerOrigin",
        "hubDrawerLeftRailAttached", "stageScreenshotBridge",
        "adaptiveArtwork", "musicDesktopTransparencyPreserved",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
        "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
    ]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    bar = read("Bar.qml")
    surface = read("components/ShellSurface.qml")

    for fragment in [
        "v4.16.21 Collective Exact Protrusion Frame Button",
        "Exact shell-frame continuation",
        "ctx.moveTo(8.5500, 33.1010)",
        "ctx.lineTo(25.8412, 29.1411)",
        "root.barTheme.frameOutlineWidth",
        "root.barTheme.frameOutlineOpacity",
    ]:
        assert fragment in hub
    for fragment in [
        "frameOutlineEnabled", "frameOutlineWidth", "frameOutlineOpacity",
    ]:
        assert fragment in bar
    for fragment in [
        "cornerHubWrapUpperX", "cornerHubWrapLowerRadius",
    ]:
        assert fragment not in bar
    for fragment in [
        "id: outlineHubWrapUpper", "id: outlineHubWrapLower",
        "id: hubWrapUpper", "id: hubWrapLower",
        "frame's structural Hub dock extends below the normal",
    ]:
        assert fragment not in surface
    for fragment in ["frameWrapUpperX", "frameWrapLowerWidth"]:
        assert fragment not in hub


def test_v41622_highlight_bounded_crown_trims_tail_and_matches_frame_palette():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.22":
        return
    features = manifest["features"]
    for key in [
        "collectiveHighlightBoundedCrown", "hubBodyHighlightBounded",
        "hubBodyLowerTailRetired", "hubBodyTerminalSideTrim",
        "hubHighlightWhiteLanguage", "hubCoreGoldAccent",
        "hubFrameBottomHighlightContour", "hubFrameWallpaperMatched",
        "hubFrameNoDesktopOcclusion", "hubFrameSdfEnvelopeRetired",
        "hubTopHighlightReadableInset", "hubDrawerLeftRailAttached",
        "stageScreenshotBridge", "adaptiveArtwork",
        "musicDesktopTransparencyPreserved",
    ]:
        assert features[key] == 1
    for key in [
        "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
        "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
        "collectiveExactProtrusionFrame", "hubFrameExactBackplateContour",
    ]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.22 Collective Highlight-Bounded Crown Button",
        "Secondary/highlight language is deliberately neutral-white",
        "readonly property color coreAccentTone",
        "visualRightEdge: 35.9",
        "ctx.quadraticCurveTo(30.1 + x, 25.0 + y, 25.3 + x, 24.1 + y)",
        "The old lower-left return manifold is retired",
        "The separate lower coolant bridge is retired",
        "Strengthened lower-right edge highlight",
        "Highlight-bounded shell-frame continuation",
        "ctx.moveTo(6.72, 24.35)",
        "ctx.quadraticCurveTo(23.72, 30.10, 27.55, 25.12)",
        "root.barTheme.wallpaperHubFrame, root.barTheme.frameOutlineOpacity",
        "root.coreAccentTone, active ? 1.0 : 0.94",
        "root.coreAccentTone, 0.98",
    ]:
        assert fragment in hub

    for retired in [
        "ctx.moveTo(8.5500, 33.1010)", "ctx.lineTo(25.8412, 29.1411)",
        "ctx.moveTo(0.5, 29.0)", "Terminal-facing lower coolant/plasma bridge",
        "root.barTheme.border, root.barTheme.frameOutlineOpacity",
    ]:
        assert retired not in hub


def test_v41623_shell_fitted_crown_retires_frame_continuation_and_adds_left_hook():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.23":
        return
    features = manifest["features"]
    for key in [
        "collectiveShellFittedCrown", "hubVisualScaleInset",
        "hubBottomLeftReturnHook", "hubNativeFrameEnclosure",
        "hubFrameContinuationRetired", "hubHighlightWhiteLanguage",
        "hubCoreGoldAccent", "hubBodyHighlightBounded",
        "hubDrawerLeftRailAttached", "stageScreenshotBridge",
        "adaptiveArtwork", "musicDesktopTransparencyPreserved",
    ]:
        assert features[key] == 1
    for key in ["hubFrameBottomHighlightContour", "hubFrameWallpaperMatched"]:
        assert features.get(key, 0) == 0

    hub = read("modules/CornerHub.qml")
    for fragment in [
        "v4.16.23 Collective Shell-Fitted Crown Button",
        "readonly property real visualScale: 0.92",
        "scale: visualScale",
        "transformOrigin: Item.TopLeft",
        "Compact lower-left return hook",
        "ctx.moveTo(8.10, 23.55)",
        "ctx.quadraticCurveTo(1.35, 24.22, 0.25, 23.20)",
        "White lower-right edge highlight",
        "No bespoke frame continuation",
    ]:
        assert fragment in hub
    for retired in [
        "Highlight-bounded shell-frame continuation",
        "ctx.moveTo(6.72, 24.35)",
        "ctx.quadraticCurveTo(23.72, 30.10, 27.55, 25.12)",
        "root.barTheme.frameOutlineWidth",
        "root.barTheme.frameOutlineOpacity",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    for retired in [
        "frameOutlineEnabled", "readonly property real frameOutlineWidth",
        "readonly property real frameOutlineOpacity",
    ]:
        assert retired not in bar


def test_v41624_frame_clear_crown_micro_inset_and_extended_return():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.24":
        return
    features = manifest["features"]
    for key in [
        "collectiveFrameClearCrown", "hubVisualScaleInsetV2",
        "hubBottomLeftReturnHookExtended",
    ]:
        assert features.get(key) == 1
    hub = (ROOT / "modules/CornerHub.qml").read_text()
    for marker in [
        "v4.16.24 Collective Frame-Clear Crown Button",
        "readonly property real visualScale: 0.89",
        "Extended lower-left return hook",
        "ctx.moveTo(8.42, 23.42)",
        "ctx.quadraticCurveTo(1.08, 24.20, 0.08, 22.92)",
        "ctx.lineTo(0.08, 22.08)",
    ]:
        assert marker in hub
    assert "readonly property real visualScale: 0.92" not in hub
    assert "ctx.moveTo(8.10, 23.55)" not in hub


def test_v41625_twin_return_crown_final_clearance_and_counter_curve():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.25":
        return
    features = manifest["features"]
    for key in [
        "collectiveTwinReturnCrown", "hubVisualScaleInsetV3",
        "hubBottomLeftCounterReturn", "hubBottomLeftPrimaryReturnBold",
    ]:
        assert features.get(key) == 1
    hub = (ROOT / "modules/CornerHub.qml").read_text()
    for marker in [
        "v4.16.25 Collective Twin-Return Crown Button",
        "readonly property real visualScale: 0.86",
        "Twin lower-left return",
        "ctx.moveTo(8.42, 23.42)",
        "ctx.quadraticCurveTo(0.92, 24.28, 0.08, 22.82)",
        "ctx.lineTo(0.08, 21.88)",
        "Counter-return mirrors the gesture in the opposite direction",
        "ctx.moveTo(7.66, 22.44)",
        "ctx.quadraticCurveTo(1.24, 21.10, 0.08, 20.02)",
        "ctx.lineTo(0.08, 19.42)",
    ]:
        assert marker in hub
    for retired in [
        "readonly property real visualScale: 0.89",
        "Extended lower-left return hook",
        "ctx.quadraticCurveTo(1.08, 24.20, 0.08, 22.92)",
    ]:
        assert retired not in hub


def test_v41626_triple_return_active_core_and_tighter_left_cluster():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.26":
        return
    features = manifest["features"]
    for key in [
        "collectiveTripleReturnActiveCoreCrown", "hubVisualScaleInsetV4",
        "hubBottomLeftDownwardReturn", "hubActiveGoldStateRestored",
        "hubCoreContrastInversion", "hubLeftModuleGapTightened",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.26 Collective Triple-Return Active-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "root.originSelected",
        "readonly property color coreSeedTone",
        "Downward return branches from the primary sweep",
        "ctx.moveTo(6.92, 24.02)",
        "ctx.quadraticCurveTo(1.48, 26.92, 0.10, 27.78)",
        "ctx.lineTo(0.10, 28.34)",
        "High-contrast inner chamber",
        "skewCorePath(ctx, 2.72)",
        "skewCorePath(ctx, 1.84)",
        "skewCorePath(ctx, 1.16)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.52",
        "Opposite-tone eccentric seed",
    ]:
        assert marker in hub
    for retired in [
        "readonly property real visualScale: 0.86",
        "ctx.moveTo(10.55, 6.88)",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: 1" in bar
    assert "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap" in bar
    assert "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.moduleGap" not in bar


def test_v41627_steep_return_and_clean_core():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.27":
        return
    features = manifest["features"]
    for key in [
        "collectiveSteepReturnCleanCoreCrown",
        "hubBottomLeftDownwardReturnSteepened",
        "hubCoreDecluttered", "hubCoreTwoSectorLayout",
        "hubCoreTwoInjectorLayout",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.27 Collective Steep-Return Clean-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "Steeper downward return",
        "ctx.quadraticCurveTo(6.18, 26.15, 4.14, 27.28)",
        "ctx.quadraticCurveTo(2.18, 28.36, 0.10, 29.58)",
        "ctx.lineTo(0.10, 30.18)",
        "Clean asymmetric core",
        "Two unequal sectors keep the engineered asymmetry",
        "Two short injectors preserve directional character",
        "skewCorePath(ctx, 2.46)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.46",
    ]:
        assert marker in hub
    for retired in [
        "ctx.quadraticCurveTo(5.50, 25.52, 3.24, 26.30)",
        "ctx.quadraticCurveTo(1.48, 26.92, 0.10, 27.78)",
        "skewCorePath(ctx, 2.72)",
        "skewCorePath(ctx, 1.84)",
        "skewCorePath(ctx, 1.16)",
        "[24, 4.18, 2.74]",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: 1" in bar


def test_v41628_natural_return_white_core_and_zero_gap():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.28":
        return
    features = manifest["features"]
    for key in [
        "collectiveNaturalReturnWhiteCoreCrown",
        "hubBottomLeftDownwardReturnSmoothed", "hubCoreWhiteCenter",
        "hubHighlightStrokeBoldened", "hubLeftModuleGapZero",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.28 Collective Natural-Return White-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "Natural steep return",
        "ctx.quadraticCurveTo(5.66, 24.86, 4.98, 26.26)",
        "ctx.quadraticCurveTo(4.10, 28.02, 2.34, 28.98)",
        "ctx.quadraticCurveTo(1.02, 29.70, -0.10, 30.26)",
        "ctx.lineTo(-0.10, 30.82)",
        "Single asymmetric white core facet",
        "skewCorePath(ctx, 2.62)",
        "ctx.arc(coreX + 0.58, coreY - 0.34, 0.42",
        "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
        "ctx.lineWidth = active ? 1.48 : root.hovered ? 1.30 : 1.14",
    ]:
        assert marker in hub
    for retired in [
        "ctx.quadraticCurveTo(6.18, 26.15, 4.14, 27.28)",
        "ctx.quadraticCurveTo(2.18, 28.36, 0.10, 29.58)",
        "ctx.lineTo(0.10, 30.18)",
        "skewCorePath(ctx, 2.46)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.46",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: 0" in bar
    assert "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap" in bar
    assert "readonly property int cornerHubModuleGap: 1" not in bar

def test_v41629_sculpted_active_core_and_weight_hierarchy():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.29":
        return
    features = manifest["features"]
    for key in [
        "collectiveSculptedActiveCoreCrown", "hubCoreActiveGold",
        "hubCoreCompactFacet", "hubCoreDarkIncision",
        "hubHighlightWeightHierarchy", "hubPrimaryReturnBoldV2",
        "hubGoldSeedRetired",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.29 Collective Sculpted Active-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "whole selected language—including the core",
        "Sculpted active core",
        "skewCorePath(ctx, 2.02)",
        "dark diagonal incision",
        "ctx.quadraticCurveTo(coreX - 0.06, coreY + 0.10, coreX + 0.90, coreY - 0.54)",
        "drawArc(ctx, 188, 298, 11.4, 2.82, rimHot)",
        "ctx.lineWidth = active ? 1.92 : root.hovered ? 1.70 : 1.52",
        "ctx.lineWidth = active ? 1.92 : root.hovered ? 1.70 : 1.50",
        "ctx.lineWidth = active ? 1.78 : root.hovered ? 1.56 : 1.38",
    ]:
        assert marker in hub
    for retired in [
        "readonly property color coreSeedTone",
        "ctx.arc(coreX + 0.58, coreY - 0.34, 0.42",
        "skewCorePath(ctx, 2.62)",
        "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
        "ctx.lineWidth = active ? 1.48 : root.hovered ? 1.30 : 1.14",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: 0" in bar



def test_v41630_edge_run_bold_highlight_hierarchy():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.30":
        return
    features = manifest["features"]
    for key in [
        "collectiveEdgeRunBoldCrown", "hubBottomLeftEdgeRunExtended",
        "hubHighlightAnchorBoldV2", "hubTopCrownBoldV2",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.30 Collective Edge-Run Bold Crown Button",
        "readonly property real visualScale: 0.83",
        "Bold edge-run return",
        "ctx.quadraticCurveTo(1.02, 29.70, -0.12, 30.30)",
        "ctx.lineTo(-0.12, 34.00)",
        "ctx.lineWidth = active ? 1.52 : root.hovered ? 1.32 : 1.14",
        "ctx.lineWidth = active ? 2.06 : root.hovered ? 1.82 : 1.62",
        "ctx.lineWidth = active ? 2.12 : root.hovered ? 1.88 : 1.66",
        "ctx.lineWidth = active ? 2.24 : root.hovered ? 2.00 : 1.76",
        "drawArc(ctx, 188, 298, 11.4, 3.06, rimHot)",
        "ctx.lineWidth = active ? 1.94 : root.hovered ? 1.70 : 1.50",
        "Sculpted active core",
        "skewCorePath(ctx, 2.02)",
    ]:
        assert marker in hub
    for retired in [
        "ctx.lineTo(-0.10, 30.82)",
        "ctx.lineWidth = active ? 1.16 : root.hovered ? 1.02 : 0.90",
        "drawArc(ctx, 188, 298, 11.4, 2.82, rimHot)",
    ]:
        assert retired not in hub

def test_v41631_flow_balanced_crown_and_curved_edge_run():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.31":
        return
    features = manifest["features"]
    for key in [
        "collectiveFlowBalancedCrown", "hubBottomLeftEdgeRunCurved",
        "hubHighlightWeightBalancedV3", "collectiveEdgeRunBoldCrown",
        "hubBottomLeftEdgeRunExtended",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.31 Collective Flow-Balanced Crown Button",
        "Flow-balanced edge return",
        "ctx.quadraticCurveTo(1.44, 29.76, 0.62, 31.02)",
        "ctx.quadraticCurveTo(0.10, 31.86, -0.06, 32.74)",
        "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
        "ctx.lineWidth = active ? 1.42 : root.hovered ? 1.24 : 1.08",
        "drawArc(ctx, 188, 298, 11.4, 2.96, rimHot)",
        "ctx.lineWidth = active ? 2.00 : root.hovered ? 1.78 : 1.58",
        "ctx.lineWidth = active ? 2.04 : root.hovered ? 1.82 : 1.60",
        "ctx.lineWidth = active ? 2.18 : root.hovered ? 1.94 : 1.72",
        "ctx.lineWidth = active ? 1.86 : root.hovered ? 1.64 : 1.46",
        "Sculpted active core",
        "skewCorePath(ctx, 2.02)",
    ]:
        assert marker in hub
    for retired in [
        "ctx.lineTo(-0.12, 34.00)",
        "ctx.lineWidth = active ? 2.06 : root.hovered ? 1.82 : 1.62",
        "ctx.lineWidth = active ? 2.12 : root.hovered ? 1.88 : 1.66",
        "ctx.lineWidth = active ? 1.52 : root.hovered ? 1.32 : 1.14",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: 0" in bar



def test_v41632_tapered_edge_flow_and_optical_tuck():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.32":
        return
    features = manifest["features"]
    for key in [
        "collectiveTaperedEdgeFlowCrown", "hubBottomLeftEdgeRunTapered",
        "hubBottomLeftEdgeRunTerminalFade", "hubLeftModuleOpticalTuck",
        "collectiveFlowBalancedCrown", "hubHighlightWeightBalancedV3",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.32 Collective Tapered Edge-Flow Crown Button",
        "Tapered edge-flow return",
        "ctx.bezierCurveTo(5.54, 24.88, 4.44, 27.16, 2.54, 28.94)",
        "ctx.bezierCurveTo(1.30, 30.10, 0.54, 30.92, 0.06, 31.76)",
        "ctx.bezierCurveTo(-0.18, 32.20, -0.34, 32.62, -0.46, 33.10)",
        "Terminal taper",
        "ctx.bezierCurveTo(0.16, 31.58, -0.22, 32.42, -0.50, 33.22)",
        "ctx.lineWidth = active ? 1.36 : root.hovered ? 1.20 : 1.04",
        "ctx.lineWidth = active ? 0.74 : root.hovered ? 0.64 : 0.54",
        "Sculpted active core", "skewCorePath(ctx, 2.02)",
    ]:
        assert marker in hub
    for retired in [
        "ctx.quadraticCurveTo(0.10, 31.86, -0.06, 32.74)",
        "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: -1" in bar
    assert "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap" in bar
    assert "readonly property int cornerHubModuleGap: 0" not in bar


def test_v41633_progressive_taper_crown():
    manifest = json.loads((ROOT / "collective-release.json").read_text())
    if manifest["version"] != "4.16.33":
        return
    features = manifest["features"]
    for key in [
        "collectiveProgressiveTaperCrown", "hubBottomLeftProgressiveWidthTaper",
        "hubBottomLeftThreeStageFade", "collectiveTaperedEdgeFlowCrown",
        "hubBottomLeftEdgeRunTapered", "hubBottomLeftEdgeRunTerminalFade",
    ]:
        assert features.get(key) == 1

    hub = read("modules/CornerHub.qml")
    for marker in [
        "v4.16.33 Collective Progressive-Taper Crown Button",
        "Progressive tapered edge-flow",
        "ctx.bezierCurveTo(5.70, 24.76, 4.72, 26.60, 3.22, 28.10)",
        "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
        "Mid taper: overlap the primary segment",
        "ctx.bezierCurveTo(2.54, 28.72, 1.62, 29.72, 0.72, 30.80)",
        "ctx.lineWidth = active ? 1.10 : root.hovered ? 0.96 : 0.82",
        "Terminal feather",
        "ctx.bezierCurveTo(0.34, 31.28, -0.14, 31.94, -0.48, 32.58)",
        "ctx.lineWidth = active ? 0.62 : root.hovered ? 0.54 : 0.44",
        "Sculpted active core", "skewCorePath(ctx, 2.02)",
    ]:
        assert marker in hub
    for retired in [
        "ctx.bezierCurveTo(5.54, 24.88, 4.44, 27.16, 2.54, 28.94)",
        "ctx.lineWidth = active ? 1.36 : root.hovered ? 1.20 : 1.04",
        "ctx.lineWidth = active ? 0.74 : root.hovered ? 0.64 : 0.54",
    ]:
        assert retired not in hub

    bar = read("Bar.qml")
    assert "readonly property int cornerHubModuleGap: -1" in bar



def test_v41634_modal_shell_screenshot_bridge_all_compositors():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] != "4.16.34":
        return
    features = manifest["features"]
    for key in [
        "modalShellScreenshotBridge", "modalShellScreenshotFocusHandoff",
        "modalShellScreenshotNiriNative", "modalShellScreenshotAllCompositors",
    ]:
        assert features.get(key) == 1

    shell = read("components/ShellSurface.qml")
    for fragment in [
        'id: modalScreenshotShortcut', 'sequence: "Print"',
        'context: Qt.ApplicationShortcut', 'root.modalShellOwnsKeyboard',
        'root.screenshotBridgeActive = true', 'interval: 45',
        'id: modalScreenshotProcess', '&& !root.screenshotBridgeActive',
        'topDrawer.focusActivePanel()', 'searchDrawer.restoreFocus()',
        'root.compositor.supportsScreenshotBridge === true',
    ]:
        assert fragment in shell

    search = read("components/SearchDrawer.qml")
    assert 'function restoreFocus()' in search
    assert 'searchField.forceActiveFocus()' in search

    stage = read("components/stage/StageCanvas.qml")
    assert 'root.compositor.supportsScreenshotBridge === true' in stage

    helper = read("scripts/stage-screenshot.py")
    assert 'SUPPORTED = {"hyprland"}' in helper
    assert '"engine": "grim-slurp-region"' in helper
    assert "def capture_niri()" not in helper
    assert "niri-native-ui" not in helper
    assert "shell=True" not in helper
    assert "os.system" not in helper



def test_v41635_frame_attached_module_drawers():
    manifest = json.loads(read("collective-release.json"))
    if manifest["version"] not in {"4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        return
    features = manifest["features"]
    for key in [
        "collectiveFrameAttachedDrawers", "drawerSideRailAttachment",
        "drawerInteriorPlacementPreserved", "drawerLegacySideMarginGapRetired",
    ]:
        assert features.get(key) == 1

    popout = read("components/PopoutHost.qml")
    for fragment in [
        "v4.16.35: drawers that would previously clamp to the legacy 18px side",
        "readonly property real rawFinalPanelX: root.originCenter - root.desiredWidth / 2",
        "readonly property bool leftRailClamped: root.rawFinalPanelX <= root.sideMargin",
        "readonly property bool rightRailClamped: root.rawFinalPanelX >= root.width - root.desiredWidth - root.sideMargin",
        'readonly property real finalPanelX: root.activeKind === "hub" || root.leftRailClamped',
        "? root.edgeSafetyMargin",
        "? root.width - root.desiredWidth - root.edgeSafetyMargin",
        ": root.rawFinalPanelX",
    ]:
        assert fragment in popout

    legacy = 'readonly property real finalPanelX: root.activeKind === "hub"\n        ? root.edgeSafetyMargin\n        : Math.max(root.sideMargin,'
    assert legacy not in popout

    frame_thickness = 8
    edge_safety = frame_thickness - 2
    drawer_side_margin = 18
    assert edge_safety == 6
    assert drawer_side_margin - edge_safety == 12


def test_release_audit_settings_defaults_match_settings_qml():
    audit = read("scripts/release-audit.py")
    settings = read("services/Settings.qml")
    for fragment in [
        'property string accentColor: "#f2c96d"',
        'property string accentStrongColor: "#bd8d36"',
        'property string sceneMode: "normal"',
        'property bool focusModeEnabled: false',
        'property bool focusRestoreDnd: false',
    ]:
        assert fragment in settings
        assert fragment in audit
    for fragment in [
        'root.accentColor = "#f2c96d"',
        'root.accentStrongColor = "#bd8d36"',
        'root.sceneMode = "normal"',
        'root.focusModeEnabled = false',
        'root.focusRestoreDnd = false',
    ]:
        assert fragment in settings
    for fragment in [
        'appearance.get("accent", "").lower() != "#f2c96d"',
        'appearance.get("accentStrong", "").lower() != "#bd8d36"',
    ]:
        assert fragment in audit
    for retired in ['"#c1a36a"', '"#a88a55"']:
        assert retired not in audit


def test_release_audit_retained_baseline_contracts_match_current_sources():
    audit = read("scripts/release-audit.py")
    youtube = read("scripts/youtube-context.py")
    popout = read("components/PopoutHost.qml")
    picker = read("components/WallpaperPickerOverlay.qml")

    for fragment in [
        "def fetch_source(",
        "def normalized_count(",
        "reported_gap",
        "truncated_by_cap",
        "count_consistent",
        "termination = \"cap\" if truncated_by_cap else \"exhausted\" if exhausted else \"page_limit\"",
    ]:
        assert fragment in youtube
        assert fragment in audit

    for fragment in [
        'readonly property real rawFinalPanelX: root.activeKind === "window"',
        "readonly property bool leftRailClamped: root.rawFinalPanelX <= root.sideMargin",
        'readonly property bool rightRailClamped: root.activeKind === "media"',
        'readonly property real finalPanelX: root.activeKind === "window"',
        ': root.activeKind === "hub" || root.leftRailClamped',
        "? root.edgeSafetyMargin",
        "? root.width - root.desiredWidth - root.edgeSafetyMargin",
        ": root.rawFinalPanelX",
        'readonly property real bodyX: root.activeKind === "window"',
        ": root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph",
        "readonly property bool edgeAttached: root.finalPanelX <= root.sideMargin + root.edgeSafetyMargin",
    ]:
        assert fragment in popout
        assert fragment in audit
    assert "readonly property real rawFinalPanelX: root.originCenter - root.desiredWidth / 2" not in audit
    assert "v4.16.35: drawers that would previously clamp to the legacy 18px side" not in audit

    for fragment in [
        "root.theme.wallpaperCenterFrame",
        "root.theme.wallpaperMaterialAt(0.5)",
        "root.accentColor.r * 0.16 + root.surfaceColor.r * 0.06",
        "root.accentColor.g * 0.16 + root.surfaceColor.g * 0.06",
        "root.accentColor.b * 0.16 + root.surfaceColor.b * 0.06",
        "root.preferredSelectionPath = completedPath",
    ]:
        assert fragment in picker
        assert fragment in audit
    assert 'manifest_v41636.get("auditBaseline") in {"4.17.3", "4.17.4"}' in audit


def test_release_audit_window_controls_match_current_routing():
    audit = read("scripts/release-audit.py")
    window = read("modules/WindowTitle.qml")
    bar = read("Bar.qml")
    popout = read("components/PopoutHost.qml")
    for fragment in [
        'onClicked: if (!stageHold.consumed && root.barTheme) root.barTheme.openWindow()',
        "property var popoutHost",
    ]:
        assert fragment in window
        assert fragment in audit
    for fragment in [
        'function openWindow() { if (popoutHost) popoutHost.toggle("window", centerModules) }',
        "WindowTitle {",
    ]:
        assert fragment in bar
        assert fragment in audit
    assert bar.count("WindowTitle {") == 1
    for fragment in ["WindowPanel {", 'visible: root.activeKind === "window"']:
        assert fragment in popout
        assert fragment in audit
    assert 'toggle("window", root)' not in audit


def test_release_audit_connectivity_guards_match_current_routing():
    audit = read("scripts/release-audit.py")
    popout = read("components/PopoutHost.qml")
    hub = read("panels/HubPanel.qml")
    bar = read("Bar.qml")
    assert 'kind === "connectivity" ? 390' in audit
    assert 'kind === "connectivity" ? 390' in popout
    assert 'root.theme.quickSettings ? root.theme.quickSettings.connectionType' in audit
    assert 'root.theme.quickSettings ? root.theme.quickSettings.connectionType' in hub
    assert 'root.theme.quickSettings ? root.theme.quickSettings.networkIcon' in hub
    assert "Connectivity {" in bar
    assert 'kind === "connectivity" ? 432' not in audit
    assert "root.theme.openConnectivity()" not in audit
