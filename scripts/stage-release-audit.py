#!/usr/bin/env python3
"""Static integrity audit for Collective v4.14.0 Stage candidates."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from versioning import is_valid_version

REQUIRED = {
    "shell.qml": ["StageController { id: stageControllerObject", 'target: "stage"', "stageController: stageControllerObject", "StageSurface {", "CompositorState { id: compositorState }"],
    "Bar.qml": ["function openStage(experience, origin, context)", "function openMusicSearch(query)", "function wallpaperFrameAt(t)", "wallpaperStatusFrame"],
    "components/ShellSurface.qml": ["stageOwnsInput", "enabled: !root.stageOwnsInput", "topDrawer.closeHost()"],
    "components/StageSurface.qml": ["StageCanvas {", "active: root.keepStageLoaded", "mediaOwnsOutput", "WlrLayershell.layer: WlrLayer.Overlay", "exclusionMode: ExclusionMode.Ignore"],
    "services/StageController.qml": ["function open(requestedOutput)", "function close()", "function back()", "property bool mediaSessionActive", "property string lastVisitedExperience", "property string lastNonMusicExperience", "property int explicitExperienceRevision", "property int mediaTakeoverStartRevision", "root.lastVisitedExperience = root.mediaTakeoverReturnExperience", "root.explicitExperienceRevision === root.mediaTakeoverStartRevision", "root.lastVisitedExperience = next", "function setMediaSessionActive(value, kind)", "function cycleExperience(step)", "function requestMediaToggle()", "signal mediaToggleRequested()"],
    "services/CompositorState.qml": ["HyprlandState {", "function focusWindow(id)", "function cycleWorkspace(delta, output)"],
    "components/stage/StageCanvas.qml": ["Visual Music Room", 'keyText === "d"', "wallpaperMaterialAt", "wallpaperFrameAt", "id: musicLoader", 'sequence: "Meta+Space"', 'sequence: "Tab"', 'sequence: "Shift+Tab"', 'sequence: "Space"'],
    "components/stage/StageHome.qml": ["WorkspaceWell {", "Workspace Diorama"],
    "components/stage/WorkspaceWell.qml": ["pos_in_scrolling_layout", "tile_pos_in_workspace_view", "wallpaperMaterialAt"],
    "components/stage/DioramaView.qml": ["workspacesForOutput", "WorkspaceWell {", "wallpaperFrameAt"],
    "components/stage/MusicRoom.qml": ["import \"music\" as Music", "Music.MusicExperience"],
    "components/stage/music/MusicExperience.qml": ["Mpris.players.values", "youtube-search.py", "media-action.py", "queuedResults", "Play in Stage", "takeOverActivePlayer", "stageQueueLinked", "stableIdentity.url", "textEntryActive", "onMediaToggleRequested"],
    "components/stage/music/MusicHero.qml": ["import Quickshell", "import Collective.Media as NativeMedia", "NativeMedia.MpvVideoItem", "AUTO", "VIDEO", "ART", "Stage owns playback", "configureYoutubeResolver", "ytdl_hook-ytdl_path"],
    "components/StableMediaIdentity.qml": ["property string url", 'root.player.metadata["xesam:url"]', "candidateUrl"],
    "scripts/youtube-search.py": ["timeout=18", "--flat-playlist"],
    "scripts/media-action.py": ["MAX_URLS = 24", 'shutil.which("xdg-open")', 'shutil.which("mpv")'],
    "scripts/ytdlp-resolver.py": ["LOGIN_MARKERS", "anonymous_blocked_until", "--cookies-from-browser", "youtubepot-bgutilscript:server_home", "fcntl.flock"],
}


def fail(message: str) -> None:
    raise RuntimeError(message)


def balanced_qml(path: Path) -> None:
    """Check delimiter balance while ignoring comments and quoted strings.

    This is a conservative pre-audit, not a replacement for qmlformat/qmllint.
    The installer runs qmlformat too when it exists on the target machine.
    """
    text = path.read_text(encoding="utf-8")
    pairs = {"}": "{", "]": "[", ")": "("}
    stack: list[tuple[str, int]] = []
    i = 0
    quote: str | None = None
    escaped = False
    line = 1
    while i < len(text):
        ch = text[i]
        nxt = text[i + 1] if i + 1 < len(text) else ""
        if ch == "\n":
            line += 1
        if quote is not None:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = None
            i += 1
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            i += 1
            continue
        if ch == "/" and nxt == "/":
            end = text.find("\n", i + 2)
            if end < 0:
                break
            i = end
            continue
        if ch == "/" and nxt == "*":
            end = text.find("*/", i + 2)
            if end < 0:
                fail(f"{path}: unclosed block comment")
            line += text[i:end + 2].count("\n")
            i = end + 2
            continue
        if ch in "{[(":
            stack.append((ch, line))
        elif ch in "}])":
            if not stack or stack[-1][0] != pairs[ch]:
                fail(f"{path}:{line}: mismatched delimiter {ch}")
            stack.pop()
        i += 1
    if quote is not None:
        fail(f"{path}: unclosed quoted string")
    if stack:
        opener, opener_line = stack[-1]
        fail(f"{path}:{opener_line}: unclosed delimiter {opener}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("root", nargs="?", default=Path(__file__).resolve().parents[1])
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()

    manifest_path = root / "collective-release.json"
    if not manifest_path.is_file():
        fail("missing collective-release.json")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    release_version = manifest.get("version", "")
    audit_version = manifest.get("auditBaseline", release_version)
    if not is_valid_version(release_version) or not is_valid_version(audit_version):
        fail("release version or auditBaseline is not valid SemVer")
    if audit_version not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        fail("release manifest version is not in the supported Collective Stage audit set")
    if manifest.get("stage", {}).get("kind") != "qml-domain":
        fail("release manifest no longer describes Stage as a pure-QML domain")
    if manifest.get("nativeModules", {}).get("media") != "Collective.Media":
        fail("release manifest lost Collective.Media native capability module")
    for feature in ["embeddedVideo", "browserTakeover", "managedMpvQueue", "stableMprisUrl",
                    "persistentStageMedia", "focusIndependentStageClose",
                    "rendererResumeWithoutReload", "rendererTrackRestoreWithoutReload",
                    "nativeStageVolume", "mappedMediaRenderSurface",
                    "stageKeyboardMediaToggle", "stageTabNavigation",
                    "musicScopedSpaceToggle", "aspectPreservingVideoFill",
                    "inPageVideoFullscreen", "youtubePoTokenResolver",
                    "youtubeSecondaryAuthFallback", "serializedYoutubeResolution",
                    "persistentYoutubeOAuthWorker", "youtubeOAuthStatusPolling"]:
        if manifest.get("features", {}).get(feature) != 1:
            fail(f"release manifest feature missing: {feature}")

    for relative, fragments in REQUIRED.items():
        path = root / relative
        if not path.is_file():
            fail(f"missing required Stage file: {relative}")
        text = path.read_text(encoding="utf-8")
        for fragment in fragments:
            if fragment not in text:
                fail(f"{relative}: required marker missing: {fragment}")

    qml_files = sorted(root.rglob("*.qml"))
    if not qml_files:
        fail("candidate contains no QML files")
    invalid_typed_void = re.compile(r"\bfunction\s+[A-Za-z_][A-Za-z0-9_]*\s*\([^)]*\)\s*:\s*void\b")
    for path in qml_files:
        balanced_qml(path)
        source = path.read_text(encoding="utf-8")
        if invalid_typed_void.search(source):
            fail(f"{path}: unsupported QML function return annotation ': void'")

    for path in sorted(root.rglob("*.py")):
        if ".pytest_cache" in path.parts or "__pycache__" in path.parts:
            continue
        source = path.read_text(encoding="utf-8")
        compile(source, str(path), "exec")

    for path in sorted(root.rglob("*.json")):
        if ".pytest_cache" in path.parts:
            continue
        json.loads(path.read_text(encoding="utf-8"))

    controller = (root / "services/StageController.qml").read_text(encoding="utf-8")
    if "Process {" in controller or "Timer {" in controller or "ScreencopyView" in controller:
        fail("StageController must remain idle-only state")
    if "Quickshell.screens.some(" in controller:
        fail("StageController must not call JavaScript Array methods on Quickshell.screens")

    shell = (root / "shell.qml").read_text(encoding="utf-8")
    if "Quickshell.screens.some(" in shell:
        fail("shell.qml must use StageController output lookup for the Quickshell screen list")
    if "stageController: stageController\n" in shell or "StageController { id: stageController;" in shell:
        fail("shell.qml reintroduced the confirmed StageController QML scope-shadowing bug")

    surface = (root / "components/ShellSurface.qml").read_text(encoding="utf-8")
    stage_surface = (root / "components/StageSurface.qml").read_text(encoding="utf-8")
    context_osd = (root / "components/ContextOsd.qml").read_text(encoding="utf-8")
    for marker in ["topDrawer.closeHost()", "searchDrawer.closeDrawer()", "enabled: !root.stageOwnsInput", "readonly property real shellMorphOpacity"]:
        if marker not in surface:
            fail(f"ShellSurface Stage-isolation marker missing: {marker}")
    if "visible: !root.stageOwnsInput" in surface:
        fail("ShellSurface must stay mapped through Stage transitions; visibility toggling reintroduces the close snap")
    if "property real stageTransitionProgress" not in surface or "readonly property real shellMorphOpacity" not in surface:
        fail("ShellSurface is missing Stage transition state")
    if "\n    opacity: root.shellMorphOpacity\n" in surface:
        fail("ShellSurface assigns unsupported opacity to PanelWindow")
    if surface.count("opacity: root.shellMorphOpacity") < 5:
        fail("ShellSurface is missing the Stage progress-driven morph handoff")
    if "shellMorphOpacity: root.shellMorphOpacity" not in surface:
        fail("ShellSurface must pass Stage morph state into ContextOsd without replacing its opacity binding")
    for marker in ["property real shellMorphOpacity: 1", "opacity: root.reveal * root.shellMorphOpacity"]:
        if marker not in context_osd:
            fail(f"ContextOsd Stage-morph marker missing: {marker}")
    if "StageCanvas {" in surface or "id: stageLoader" in surface:
        fail("Stage must not remain embedded in ShellSurface")
    for marker in [
        "anchors { top: true; left: true; right: true; bottom: true }",
        "WlrLayershell.layer: WlrLayer.Overlay",
        "exclusionMode: ExclusionMode.Ignore",
        "WlrKeyboardFocus.Exclusive",
        "active: root.keepStageLoaded",
        "readonly property real transitionProgress: stageLoader.item",
        "StageCanvas {",
    ]:
        if marker not in stage_surface:
            fail(f"full-output Stage lifecycle marker missing: {marker}")

    if "exclusiveZone:" in stage_surface:
        fail("full-output Stage must not set exclusiveZone; assigning it restores Normal exclusion behavior")

    canvas = (root / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
    if "workspaceDockVisible" in canvas or "id: workspaceDock" in canvas or "Open Diorama" in canvas:
        fail("Music Room must not carry the redundant workspace/Diorama dock")
    if 'String(event.text || "").toLowerCase()' not in canvas:
        fail("Stage keyboard routing lost its key-text fallback")
    for marker in [
        "event.key === Qt.Key_Space",
        "Qt.MetaModifier",
        "stageToggleModifier",
        'sequence: "Meta+Space"',
        "context: Qt.ApplicationShortcut",
        "enabled: !!root.controller && root.controller.visible",
        "root.controller.close()",
    ]:
        if marker not in canvas:
            fail(f"Stage Super+Space close routing missing: {marker}")
    for marker in [
        "readonly property real shellHandoffProgress",
        "readonly property real convergenceOpacity",
        "opacity: root.convergenceOpacity",
        "readonly property real apertureRadius",
        "ctx.quadraticCurveTo",
        "same rounded language as Collective's normal desktop enclosure",
        "id: stagePerimeterFrame",
        "anchors.margins: 0",
        "radius: 0",
        "id: stageHomeButton",
        "id: navigationHeader",
        "id: stageStatusTitle",
        "id: stageStatusSubtitle",
        "Math.max(stageStatusTitle.implicitWidth, stageStatusSubtitle.implicitWidth) + 60",
        "parent.width - navigationHeader.width - 36",
        "navRow.implicitWidth + 20",
    ]:
        if marker not in canvas:
            fail(f"Stage continuous-morph marker missing: {marker}")
    if "Fixed chamfer caps" in canvas or "apertureChamfer" in canvas:
        fail("Stage transition retained the superseded chamfered corner path")

    for marker in [
        "readonly property bool mediaOwnsOutput",
        "readonly property bool keepStageLoaded",
        "active: root.keepStageLoaded",
        "visible: root.keepStageLoaded",
        "opacity: root.stageOwnsInput ? 1 : 0",
    ]:
        if marker not in stage_surface:
            fail(f"persistent Stage media surface marker missing: {marker}")
    for marker in [
        "id: musicLoader",
        'active: root.experience === "music"',
        "root.controller.mediaSessionActive",
        'visible: root.experience === "music"',
    ]:
        if marker not in canvas:
            fail(f"persistent Music loader marker missing: {marker}")
    if ': root.experience === "music" ? musicComponent' in canvas:
        fail("Music must not remain owned by the replaceable primary Stage loader")

    # Collective v4.10.8 keyboard contract.
    for marker in [
        'sequence: "Tab"', 'sequence: "Shift+Tab"', 'sequence: "Space"',
        'root.controller.cycleExperience(1)', 'root.controller.cycleExperience(-1)',
        'root.controller.requestMediaToggle()', 'root.controller.mediaSessionActive',
        'root.experience === "music"', '!root.musicTextEntryActive',
    ]:
        if marker not in canvas:
            fail(f"Stage keyboard-navigation marker missing: {marker}")
    for marker in ['function cycleExperience(step)', 'function requestMediaToggle()', 'signal mediaToggleRequested()',
                   'root.experience !== "music"']:
        if marker not in controller:
            fail(f"StageController keyboard contract missing: {marker}")
    music_keyboard = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
    for marker in ['readonly property bool textEntryActive', 'function onMediaToggleRequested()', 'root.togglePlayback()']:
        if marker not in music_keyboard:
            fail(f"Music keyboard contract missing: {marker}")

    # Collective v4.10.9 persistent OAuth-worker contract.
    if manifest.get("version") in {"4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        music_oauth = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
        context_oauth = (root / "scripts/youtube-context.py").read_text(encoding="utf-8")
        for marker in [
            'youtubeAuthInProgress', 'id: youtubeAuthPoll', 'id: youtubeAuthStatusProcess',
            'requested === "authorize" ? "authorize-start" : requested',
            'Qt.callLater(root.runYoutubeAuthStatus)',
        ]:
            if marker not in music_oauth:
                fail(f"Music persistent OAuth marker missing: {marker}")
        for marker in [
            'AUTH_STATE_PATH = DATA_ROOT / "auth-state.json"', 'def start_authorization()',
            '"authorize-worker"', 'start_new_session=True', 'def auth_status()',
            'Authorization worker stopped before the browser flow completed',
        ]:
            if marker not in context_oauth:
                fail(f"YouTube persistent OAuth helper marker missing: {marker}")
        if "shell=True" in context_oauth or "os.system" in context_oauth:
            fail("YouTube persistent OAuth helper gained shell execution")


    # Collective v4.11.0 bounded account-sync + truthful count contract.
    if manifest.get("version") in {"4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        for feature in ["boundedYoutubeAccountSync", "youtubeApiTotalCounts", "youtubePartialSyncPreservation"]:
            if manifest.get("features", {}).get(feature) != 1:
                fail(f"release manifest v4.11 feature missing: {feature}")
        music_sync = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
        context_sync = (root / "scripts/youtube-context.py").read_text(encoding="utf-8")
        for marker in [
            'youtubeContextCounts', 'youtubeContextSyncStatus', 'function youtubeCountLabel(',
            'function youtubeSyncSuffix()', 'partial sync', 'cached',
        ]:
            if marker not in music_sync:
                fail(f"Music v4.11 sync/count marker missing: {marker}")
        for marker in [
            'SUBSCRIPTIONS_CAP = 500', 'PLAYLISTS_CAP = 200', 'LIKED_VIDEOS_CAP = 500',
            'def paged_bounded(', '"api_total"', '"preserved_previous"',
            '"schema": 2', '"status": "ok" if complete else "partial"',
            'def normalized_count(',
        ]:
            if marker not in context_sync:
                fail(f"YouTube v4.11 bounded-sync marker missing: {marker}")


    # Collective v4.12.0 deterministic bounded personalization contract.
    if manifest.get("version") in {"4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        for feature in [
            "boundedYoutubePersonalization", "youtubeExplainableRanking", "youtubeSessionAffinity",
            "youtubeDeterministicRanker", "youtubeSourceRankGuard",
        ]:
            if manifest.get("features", {}).get(feature) != 1:
                fail(f"release manifest v4.12 feature missing: {feature}")
        music_rank = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
        search_rank = (root / "scripts/youtube-search.py").read_text(encoding="utf-8")
        ranker = (root / "scripts/youtube_ranker.py").read_text(encoding="utf-8")
        for marker in [
            'property var searchRanking: ({})', 'function youtubeSessionContext()',
            'function resultRankingHint(result)', '"--session-context", root.youtubeSessionContext()',
            'source relevance anchored · personalized locally', 'resultRankingHint(result)',
        ]:
            if marker not in music_rank:
                fail(f"Music v4.12 ranking marker missing: {marker}")
        for marker in [
            'from youtube_ranker import rank_results', 'ACCOUNT_PATH = DATA_ROOT / "account-context.json"',
            'LOCAL_PATH = DATA_ROOT / "local-context.json"', '"ranking": ranking',
        ]:
            if marker not in search_rank:
                fail(f"YouTube v4.12 search/ranker marker missing: {marker}")
        for marker in [
            'PERSONALIZATION_CAP = 22.0', 'MAX_UPWARD_DISPLACEMENT = 2',
            'MAX_DOWNWARD_DISPLACEMENT = 2', 'def lexical_layer(', 'def account_layer(',
            'def local_layer(', 'def session_layer(', 'def recent_search_layer(',
            'def bounded_order(', 'def rank_results(', '"rank_delta"', '"reasons"',
        ]:
            if marker not in ranker:
                fail(f"YouTube v4.12 deterministic ranker marker missing: {marker}")
        if "shell=True" in ranker or "os.system" in ranker:
            fail("YouTube v4.12 ranker gained shell execution")

    # Collective v4.13.0 Music Room session/discovery overhaul.
    if manifest.get("version") in {"4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        for feature in [
            "youtubeLocalReasonAccuracy", "musicRoomSessionPulse", "musicRecentSearchRecall",
            "musicQueuePlayNext", "musicContextDashboard",
        ]:
            if manifest.get("features", {}).get(feature) != 1:
                fail(f"release manifest v4.13 feature missing: {feature}")
        music_v413 = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
        ranker_v413 = (root / "scripts/youtube_ranker.py").read_text(encoding="utf-8")
        for marker in [
            'function recentSearchTerms()', 'function recallSearch(value)', 'function sessionPulseItems()',
            'function queueDurationSeconds()', 'function queueSummaryText()', 'function youtubeContextDetail()',
            'function queueNextResult(result)', 'text: "REVISIT"', '{kind: "next", label: "Play next"}',
            'rank movement capped at ±2',
        ]:
            if marker not in music_v413:
                fail(f"Music v4.13 session/discovery marker missing: {marker}")
        for marker in ['RANKING_VERSION = 2', 'reasons.append("queued video")', 'reasons.append("queued channel")']:
            if marker not in ranker_v413:
                fail(f"YouTube v4.13 reason-accuracy marker missing: {marker}")


    # Collective v4.14.0 adaptive-art Music contract. r2 preserves desktop visibility.
    if manifest.get("version") in {"4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        for feature in [
            "adaptiveMediaArtworkFrame", "musicImmersiveHero", "musicCinematicResultCards",
            "musicVisualMotionPolish", "adaptiveArtwork", "immersiveMusicRoom",
            "musicDesktopTransparencyPreserved",
        ]:
            if manifest.get("features", {}).get(feature) != 1:
                fail(f"release manifest v4.14 feature missing: {feature}")
        if manifest.get("features", {}).get("musicAmbientBackdrop") != 0:
            fail("release manifest v4.14 ambient backdrop must be disabled")
        music_v414 = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
        hero_v414 = (root / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
        for marker in [
            'text: "COLLECTIVE / MUSIC"', 'id: modeRail', 'color: root.stageMaterial(0.5, 0.88)',
            'parent.width * 0.58', 'height: selectedResult ? 138 : 94', 'width: 138; height: 78',
        ]:
            if marker not in music_v414:
                fail(f"Music v4.14 visual marker missing: {marker}")
        if 'id: musicAmbientArtwork' in music_v414:
            fail("Music v4.14 must preserve desktop visibility instead of a full-room artwork backdrop")
        for marker in [
            'readonly property real artworkSourceAspect', 'readonly property real artworkWidth',
            'readonly property real artworkHeight', 'fillMode: Image.PreserveAspectFit',
            'Behavior on width { NumberAnimation', 'Behavior on height { NumberAnimation',
        ]:
            if marker not in hero_v414:
                fail(f"Music v4.14 adaptive-art marker missing: {marker}")

    # Large Stage structural surfaces must follow the same wallpaper palette as
    # the shell. Small deliberate music-action accents may still use Collective gold.
    for relative in [
        "components/stage/StageCanvas.qml",
        "components/stage/StagePortal.qml",
        "components/stage/WorkspaceWell.qml",
        "components/stage/WindowTile.qml",
        "components/stage/DioramaView.qml",
    ]:
        source = (root / relative).read_text(encoding="utf-8")
        if "theme.background" in source:
            fail(f"{relative}: fixed historical material leaked back into Stage")

    music_entry = (root / "components/stage/MusicRoom.qml").read_text(encoding="utf-8")
    music = (root / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
    hero = (root / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
    if "Mpris.players.values" in music_entry or "Process {" in music_entry:
        fail("MusicRoom.qml must remain a thin compatibility entrypoint")
    for marker in [
        '{kind: "queue", label:',
        '{kind: "browser", label: "Browser"}',
        '{kind: "stage", label: "Play in Stage"}',
        'readonly property int maxQueueItems: 24',
        'Quickshell.shellDir + "/scripts/media-action.py"',
        'function takeOverActivePlayer()',
        'function returnToSource(raisePlayer)',
        'function setMediaSessionActive(value, kind)',
        'root.setMediaSessionActive(true, sessionKind === "takeover" ? "takeover" : "native")',
        'root.setMediaSessionActive(false)',
        'function releasePersistentSessionOnDestruction()',
        'running: root.visible && !root.stagePlaybackActive && root.playbackPlaying',
        'root.startStagePlayback(root.queuedResults',
        'readonly property bool playbackVolumeAvailable',
        'function setPlaybackVolume(value)',
        'visible: root.playbackVolumeAvailable',
        'property bool videoFrameFill: true',
        'property bool videoExpanded: false',
        'function toggleVideoExpanded()',
        'visible: !root.videoExpanded',
    ]:
        if marker not in music:
            fail(f"Music Room action marker missing: {marker}")
    for marker in [
        "NativeMedia.MpvVideoItem",
        'readonly property string effectiveHeroMode',
        'root.room.heroMode = modelData.key',
        'root.room.seekPlayback(value)',
        'readonly property alias volume: videoPlayer.volume',
        'function setVolume(value)',
        'cropToFill: root.room.videoExpanded',
        'id: cinemaTitleLabel',
        'cinemaTitleLabel.implicitWidth + 28',
        'anchors.left: parent.left',
        'anchors.leftMargin: 16',
        'width: 30',
        'height: 30',
        'x >= cinemaTopBar.x && x <= cinemaTopBar.x + cinemaTopBar.width',
        'transform: Translate { y: 3 }',
        'parent.height - 102',
        'id: cinemaVolumeSlider',
        'id: cinemaSceneSwitcher',
        '{key: "cinema", label: "CINEMA"}',
        '{key: "live", label: "LIVE"}',
        'onClicked: root.room.setViewingScene(modelData.key)',
    ]:
        if marker not in hero:
            fail(f"Music hero embedded-video marker missing: {marker}")
    if 'root.runMediaAction("mpv"' in music or 'Play mpv' in music:
        fail("Music Room still launches external mpv instead of Collective.Media")
    if "handleStageClosing" in music or "function onClosing()" in music:
        fail("Stage close still tears down or hands back persistent embedded playback")
    if 'Quickshell.execDetached(["xdg-open"' in music:
        fail("Music Room must select a result before launching it")

    media_header = (root / "plugin/src/Media/mpvvideoitem.hpp").read_text(encoding="utf-8")
    media_cpp = (root / "plugin/src/Media/mpvvideoitem.cpp").read_text(encoding="utf-8")
    for marker in ["loadPlaylist", "appendSource", "playlistIndex", "playlistCount", "loadFailed",
                   "Q_PROPERTY(double volume", "Q_PROPERTY(double videoAspect",
                   "Q_PROPERTY(bool cropToFill", "m_cropToFill{false}", "m_rendererSuspended"]:
        if marker not in media_header:
            fail(f"Collective.Media queue contract missing: {marker}")
    for marker in ["playlist-play-index", "playlist-remove", "playlist-move", "idle-active", "hwdec",
                   "QStringLiteral(\"vid\")", "MPV_FORMAT_DOUBLE, 108",
                   'QStringLiteral("keepaspect")', 'QStringLiteral("panscan")', 'video-params/aspect']:
        if marker not in media_cpp:
            fail(f"Collective.Media implementation marker missing: {marker}")

    resolver = (root / "scripts/ytdlp-resolver.py").read_text(encoding="utf-8")
    for marker in [
        "def login_required(stderr: str)",
        "fcntl.flock(lock.fileno(), fcntl.LOCK_EX)",
        '"--plugin-dirs", provider_root',
        '"--cookies-from-browser", f"{browser}:{profile}"',
        '"anonymous_blocked_until"',
    ]:
        if marker not in resolver:
            fail(f"YouTube resolver contract missing: {marker}")
    if "shell=True" in resolver or "os.system" in resolver:
        fail("YouTube resolver gained shell execution")

    context_helper = (root / "scripts/youtube-context.py").read_text(encoding="utf-8")
    for marker in [
        'SCOPE = "https://www.googleapis.com/auth/youtube.readonly"',
        'def authorize(', 'def sync_account()', 'def record(kind: str',
        'code_challenge_method', '127.0.0.1',
    ]:
        if marker not in context_helper:
            fail(f"YouTube account-context contract missing: {marker}")

    if manifest.get("version") in {"4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        if manifest.get("features", {}).get("youtubePaginationConsistency") != 1:
            fail("v4.11.1 pagination-consistency feature marker missing")
        for marker in [
            'count_consistent', 'reported_gap', 'termination', 'truncated_by_cap',
            'returned · API reports',
        ]:
            if marker not in music and marker not in context_helper:
                fail(f"v4.11.1 pagination consistency marker missing: {marker}")

    if "shell=True" in context_helper or "os.system" in context_helper:
        fail("YouTube account-context helper gained shell execution")

    for helper_name in ["youtube-search.py", "youtube_ranker.py", "media-action.py"]:
        helper = (root / "scripts" / helper_name).read_text(encoding="utf-8")
        if "shell=True" in helper or "os.system" in helper:
            fail(f"{helper_name} gained shell execution")


    # Collective v4.14.1 keeps Stage modal while restoring Print across the
    # active compositor set through one Collective-owned dispatcher.
    if manifest.get("version") in {"4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.13", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        if manifest.get("features", {}).get("stageScreenshotBridge") != 1:
            fail("release manifest v4.14.1 cross-compositor screenshot bridge feature missing")
        stage_canvas = (root / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
        screenshot_helper = (root / "scripts/stage-screenshot.py").read_text(encoding="utf-8")
        for fragment in [
            'import Quickshell.Io', 'id: stageScreenshotShortcut', 'sequence: "Print"',
            'stageScreenshotSupported', 'root.compositor.supportsScreenshotBridge === true',
            'Quickshell.shellDir + "/scripts/stage-screenshot.py"',
        ]:
            if fragment not in stage_canvas:
                fail(f"Stage v4.14.1 screenshot bridge marker missing: {fragment}")
        for fragment in [
            'SUPPORTED = {"hyprland"}', 'def normalize_backend(', 'def capture_region(',
            '"grim-slurp-region"',
            'subprocess.run([grim, "-g", geometry, str(destination)]',
        ]:
            if fragment not in screenshot_helper:
                fail(f"Stage v4.14.1 screenshot dispatcher marker missing: {fragment}")
        if "shell=True" in screenshot_helper or "os.system" in screenshot_helper:
            fail("Stage screenshot dispatcher gained shell execution")
    
    if manifest.get("version") == "4.16.34":
        shell = (root / "components/ShellSurface.qml").read_text(encoding="utf-8")
        helper = (root / "scripts/stage-screenshot.py").read_text(encoding="utf-8")
        for fragment in [
            'id: modalScreenshotShortcut', 'sequence: "Print"',
            'root.screenshotBridgeActive = true', 'id: modalScreenshotProcess',
            'topDrawer.focusActivePanel()', 'searchDrawer.restoreFocus()',
        ]:
            if fragment not in shell:
                fail(f"Stage v4.16.34 modal screenshot bridge marker missing: {fragment}")
        for fragment in ['SUPPORTED = {"hyprland"}', '"engine": "grim-slurp-region"']:
            if fragment not in helper:
                fail(f"Stage supported screenshot marker missing: {fragment}")
        if "capture_niri" in helper or "niri-native-ui" in helper:
            fail("retired Niri screenshot route remains")


    if manifest.get("version") in {"4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
        shell = (root / "components/ShellSurface.qml").read_text(encoding="utf-8")
        popout = (root / "components/PopoutHost.qml").read_text(encoding="utf-8")
        for fragment in [
            'id: modalScreenshotShortcut', 'sequence: "Print"',
            'topDrawer.focusActivePanel()', 'searchDrawer.restoreFocus()',
        ]:
            if fragment not in shell:
                fail(f"Stage v4.16.35 screenshot preservation marker missing: {fragment}")
        for fragment in [
            "readonly property bool leftRailClamped",
            "readonly property bool rightRailClamped",
            "root.width - root.desiredWidth - root.edgeSafetyMargin",
        ]:
            if fragment not in popout:
                fail(f"Stage v4.16.35 drawer attachment marker missing: {fragment}")

    if manifest.get("version") in {"4.16.36", "4.17.3", "4.17.4"}:
        picker = root / "components/WallpaperPickerOverlay.qml"
        if not picker.is_file():
            fail("v4.16.36 WallpaperPickerOverlay.qml is missing")
        picker_text = picker.read_text(encoding="utf-8")
        for marker in [
            "WlrLayer.Overlay", "WlrKeyboardFocus.Exclusive",
            "anchors.centerIn: parent", "import Qt.labs.folderlistmodel",
            "asynchronous: true", "waypaper", "Keys.onPressed", "Qt.MetaModifier",
        ]:
            if marker not in picker_text:
                fail(f"v4.16.36 wallpaper-picker marker missing: {marker}")
        if manifest.get("features", {}).get("centeredWallpaperPicker") != 1:
            fail("centered wallpaper picker manifest flag missing")
        if manifest.get("version") == "4.17.3":
            if manifest.get("features", {}).get("wallpaperPickerWallpaperAwareSurface") != 1:
                fail("wallpaper-aware picker surface manifest flag missing")
            for fragment in [
                "root.theme.wallpaperCenterFrame",
                "root.theme.wallpaperMaterialAt(0.5)",
                "root.accentColor.r * 0.16 + root.surfaceColor.r * 0.06",
                "root.accentColor.g * 0.16 + root.surfaceColor.g * 0.06",
                "root.accentColor.b * 0.16 + root.surfaceColor.b * 0.06",
                "root.preferredSelectionPath = completedPath",
            ]:
                if fragment not in picker_text:
                    fail("v4.17.2 wallpaper-aware picker marker missing: " + fragment)
        shell = (root / "shell.qml").read_text(encoding="utf-8")
        if 'target: "wallpaper-picker"' not in shell or "WallpaperPickerOverlay {" not in shell:
            fail("v4.16.36 shell IPC/overlay registration missing")

    print(f"Stage audit OK: {len(qml_files)} QML files; full-output lifecycle, compositor facade, wallpaper, key-routing and embedded-media, takeover and bounded-queue contracts present")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"Stage audit failed: {exc}", file=sys.stderr)
        raise SystemExit(1)
