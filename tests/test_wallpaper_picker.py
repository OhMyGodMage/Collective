from __future__ import annotations
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def test_manifest_marks_spatial_recursive_wallpaper_gallery():
    manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
    assert manifest["auditBaseline"] in {"4.17.3", "4.17.4"}
    features = manifest["features"]
    for key in (
        "centeredWallpaperPicker", "wallpaperPickerKeepsOpenAfterApply",
        "wallpaperPickerWallpaperAwareSurface", "wallpaperPickerCarousel",
        "wallpaperPickerContentAwareDiscovery", "searchOutsideClickDismissal",
        "wallpaperPickerClickToApply", "wallpaperPickerSelectionPersistsAfterApply",
        "wallpaperPickerMinimalChrome", "wallpaperPickerTransparentOrbit",
        "wallpaperPickerOrbitCarousel", "wallpaperPickerNoExplicitControls",
        "wallpaperPickerOrbitInputGuard", "wallpaperPickerWheelNavigation",
        "wallpaperPickerRapidClickResolution", "wallpaperPickerSquareFocusFrame",
        "wallpaperPickerBottomFrameClearance", "wallpaperPickerOpaqueEntrance",
        "wallpaperPickerReducedMotion", "wallpaperPickerResponsiveOrbit",
        "wallpaperPickerDepthCue", "wallpaperPickerFocusedAnimatedPreview",
        "wallpaperPickerStableEntrance", "wallpaperPickerSpatialDepth",
        "wallpaperPickerRecursiveMediaDiscovery", "wallpaperPickerVideoPosterPreviews",
    ):
        assert features.get(key) == 1, key
    assert features.get("wallpaperPickerRoundedFocusFrame") == 0


def test_spatial_geometry_and_visual_depth_contracts():
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    for marker in (
        "PanelWindow {", "WlrLayer.Overlay", "WlrKeyboardFocus.Exclusive",
        'id: overlayContent', 'id: outsideDismissArea', 'color: "transparent"',
        'id: carousel', 'id: cardSurface', 'id: depthShadow', 'id: contactShadow',
        'id: depthVeil', 'id: topEdgeLight', 'id: mediaBadge',
        "readonly property real bottomFrameClearance: 8",
        "frontCenterY: height - cardHeight / 2 - ringRadiusY - bottomFrameClearance",
        "Math.min(640, Math.max(260, Math.min(width * 0.335, height * 0.72)))",
        "distance === 0 ? 1.0", "distance === 1 ? 0.74", "distance === 2 ? 0.53",
        "distance === 3 ? 0.38", "distance === 4 ? 0.27 : 0.19",
        "Math.sin(theta)", "Math.cos(theta)", "z: 100 + depth * 18",
        "Image.PreserveAspectCrop", "radius: 0", "color: root.opaqueSurfaceColor",
    ):
        assert marker in picker, marker
    assert "id: focusHalo" not in picker
    assert "opacity: visualOpacity * carousel.entranceProgress" not in picker
    assert "radius: 14" not in picker


def test_opening_entrance_is_latched_once_per_visibility_cycle():
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    assert "property bool entranceStarted: false" in picker
    assert "property bool currentWallpaperReady: false" in picker
    assert "root.currentWallpaperReady && !carousel.galleryRevealed && !carousel.entranceStarted" in picker
    assert "carousel.entranceStarted = true" in picker
    assert picker.count("revealAnimation.restart();") == 1
    assert "carousel.entranceStarted = false;" in picker
    assert "carousel.motionEnabled = false;" in picker
    assert "duration: carousel.reducedMotion ? 1 : 280" in picker


def test_motion_input_and_reduced_motion_contracts():
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    for marker in (
        'readonly property bool reducedMotion: String(Quickshell.env("COLLECTIVE_REDUCED_MOTION") || "") === "1"',
        "function beginSelectionTransition()", "function handleWheel(angleDeltaY, pixelDeltaY)",
        "property real wheelAccumulator: 0", "PointerDevice.Mouse | PointerDevice.TouchPad",
        "function cardIndexAt(x, y)", "item.mapFromItem(carousel, x, y)", "function applyNearestAt(x, y)",
        "bestScore <= 1.45", "Qt.Key_Left", "Qt.Key_Right", "Qt.Key_Escape", "Qt.MetaModifier",
        "root.queuedWallpaperPath = requested", "const completedPath = root.applyingPath",
        "root.preferredSelectionPath = completedPath", "enabled: carousel.motionEnabled && !carousel.reducedMotion",
    ):
        assert marker in picker, marker
    assert "onWheel: wheel =>" in picker
    assert "opacity: visualOpacity" in picker


def test_focused_gif_only_animated_and_video_paths_remain_original():
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    indexer = (ROOT / "scripts/wallpaper-index.py").read_text(encoding="utf-8")
    for marker in (
        "readonly property bool isAnimatedAsset:", "readonly property bool isVideoAsset:",
        "AnimatedImage {", "id: animatedPreview", "card.index === root.selectedIndex",
        "card.isAnimatedAsset", "id: mediaBadge", "filePath: path",
    ):
        assert marker in picker or marker in indexer, marker
    assert "def scan_media(" in indexer
    assert "def create_video_poster(" in indexer
    assert '"path": str(absolute)' in indexer
    assert '"url": preview_url' in indexer


def test_recursive_index_and_r7_shell_contracts_are_preserved():
    surface = (ROOT / "components/ShellSurface.qml").read_text(encoding="utf-8")
    search = (ROOT / "components/SearchDrawer.qml").read_text(encoding="utf-8")
    helper = (ROOT / "scripts/wallpaper-index.py").read_text(encoding="utf-8")
    shell = (ROOT / "shell.qml").read_text(encoding="utf-8")
    assert "readonly property bool shellOutsideClickModal: topDrawer.windowVisible || searchDrawer.windowVisible" in surface
    assert "id: searchOutsideDismiss" in surface and "searchDrawer.closeDrawer()" in surface
    assert "function closeDrawer()" in search and "function restoreFocus()" in search
    assert 'target: "wallpaper-picker"' in shell
    assert "def sniff_mime(header: bytes)" in helper and "def scan_extensionless(directory: Path)" in helper
    assert "def scan_media(" in helper and "os.walk(" in helper
    assert "handle.read(64)" in helper and "WALLPAPER INDEX SIGNATURE TESTS OK" in helper


def test_r9_video_players_are_card_local_and_poster_waits_for_decoded_frame():
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    assert "id: videoPreviewComponent" in picker
    assert "id: focusedVideoPreview" in picker
    assert "active: root.visible && carousel.galleryRevealed && !carousel.motionSettling" in picker
    assert "id: cardVideoPlayer" in picker
    assert "videoOutput: focusedVideoOutput" in picker
    assert "target: focusedVideoOutput.videoSink" in picker
    assert "function onVideoFrameChanged(frame)" in picker
    assert "videoPreviewLayer.frameReady = true" in picker
    assert "visible: active && item !== null && item.frameReady" in picker
    assert "visible: status === Image.Ready" in picker
    assert "focusedVideoPlayer.hasVideo" not in picker
    assert "carousel.selectedVideoOutput" not in picker
    assert "activeAudioTrack: -1" in picker and "muted: true" in picker
    assert "loops: MediaPlayer.Infinite" in picker


def test_r9_outer_orbit_angles_remain_monotonic_and_overlap_small_cards():
    import math
    picker = (ROOT / "components/WallpaperPickerOverlay.qml").read_text(encoding="utf-8")
    assert "readonly property var orbitAngles:" in picker
    assert "[0, 25, 48, 65, 77, 86]" in picker
    assert "[0, 28, 54, 71, 82, 89]" in picker
    assert "return (relativeSlot < 0 ? -degrees : degrees)" in picker
    assert "angleStep" not in picker
    for angles, radius, width, scales in (
        ([0, 25, 48, 65, 77, 86], 530, 335, [1.0, 0.74, 0.53, 0.38, 0.27, 0.19]),
        ([0, 28, 54, 71, 82, 89], 980, 640, [1.0, 0.74, 0.53, 0.38, 0.27, 0.19]),
    ):
        x = [radius * math.sin(math.radians(a)) for a in angles]
        assert all(a < b for a, b in zip(x, x[1:])), (angles, x)
        # Adjacent outer cards should overlap geometrically rather than detach.
        for slot in range(2, 5):
            center_gap = x[slot + 1] - x[slot]
            combined_half_width = width * (scales[slot] + scales[slot + 1]) / 2
            assert center_gap < combined_half_width, (angles, slot, center_gap, combined_half_width)
