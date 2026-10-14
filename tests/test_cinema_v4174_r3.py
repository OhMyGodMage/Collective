from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HERO = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
MUSIC = (ROOT / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
MANIFEST = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
HERO_FLAT = " ".join(HERO.split())


def object_block(source: str, object_id: str, object_type: str = "Rectangle") -> str:
    marker = f"id: {object_id}"
    assert source.count(marker) == 1, f"expected one {marker} marker"
    pos = source.index(marker)
    start = source.rfind(object_type + " {", 0, pos)
    assert start >= 0
    opening = source.index("{", start)
    depth = 0
    in_string = None
    escape = False
    i = opening
    while i < len(source):
        ch = source[i]
        nxt = source[i + 1] if i + 1 < len(source) else ""
        if in_string:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == in_string:
                in_string = None
        elif ch in ('"', "'"):
            in_string = ch
        elif ch == "/" and nxt == "/":
            j = source.find("\n", i)
            i = len(source) if j < 0 else j
        elif ch == "/" and nxt == "*":
            j = source.find("*/", i + 2)
            assert j >= 0
            i = j + 1
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return source[start:i + 1]
        i += 1
    raise AssertionError(f"unbalanced QML block for {object_id}")


def test_cinema_uses_aspect_preserving_crop_fill_only_in_expanded_scene():
    assert "cropToFill: root.room.videoExpanded" in HERO
    assert "setProperty(QStringLiteral(\"keepaspect\"), true)" in (
        ROOT / "plugin/src/Media/mpvvideoitem.cpp"
    ).read_text(encoding="utf-8")
    assert 'root.room.videoExpanded ? "transparent"' in HERO
    assert "readonly property real aspectWidth: root.room.videoExpanded" in HERO_FLAT
    assert "readonly property real aspectHeight: root.room.videoExpanded" in HERO_FLAT


def test_cinema_panels_are_compact_glass_and_remain_transient():
    top = object_block(HERO, "cinemaTopBar")
    bottom = object_block(HERO, "cinemaBottomBar")
    assert "height: 40" in top and "radius: 12" in top
    assert "stageMaterial(0.23, 0.68)" in top and "border.width: 1" in top
    assert "height: 88" in bottom and "radius: 14" in bottom
    assert "stageMaterial(0.23, 0.72)" in bottom and "border.width: 1" in bottom
    for marker in ("id: cinemaPointer", "id: cinemaControlsIdle", "interval: 2400",
                   "id: cinemaControlsOverlay", "Behavior on opacity",
                   "root.cinemaControlsVisible ? 1 : 0",
                   "cinemaTopHover.hovered || cinemaBottomHover.hovered"):
        assert marker in HERO, f"transient panel behavior missing: {marker}"


def test_cinema_volume_controls_only_the_embedded_video_player():
    bottom = object_block(HERO, "cinemaBottomBar")
    assert "id: cinemaVolumeSlider" in bottom
    assert "value: Math.max(0, Math.min(100, Number(root.volume || 0) * 100))" in bottom
    assert "onMoved: root.setVolume(value / 100.0)" in bottom
    assert 'text: Math.round(Math.max(0, Math.min(1, Number(root.volume || 0))) * 100) + "%"' in bottom
    assert "Pipewire" not in bottom and "audioSink.audio.volume" not in bottom


def test_cinema_scene_switcher_replaces_exit_and_tracks_active_scene():
    bottom = object_block(HERO, "cinemaBottomBar")
    for marker in ('{key: "cinema", label: "CINEMA"}',
                   '{key: "live", label: "LIVE"}',
                   '{key: "study", label: "STUDY"}',
                   "root.room.viewingScene === modelData.key",
                   "onClicked: root.room.setViewingScene(modelData.key)"):
        assert marker in bottom, f"scene selector contract missing: {marker}"
    assert "EXIT CINEMA" not in HERO
    assert "cinemaExitButton" not in HERO


def test_cinema_removes_save_action_but_keeps_saved_moment_navigation():
    bottom = object_block(HERO, "cinemaBottomBar")
    assert "+ SAVE MOMENT" not in bottom
    assert "saveCurrentMoment()" not in bottom
    assert "root.room.momentsForCurrentMedia()" in bottom
    assert "root.room.seekSavedMoment(modelData)" in bottom
    assert "function saveCurrentMoment()" in MUSIC
    # Study retains the established save action outside the Cinema overlay.
    assert 'visible: !root.room.videoExpanded && root.room.viewingScene === "study"' in HERO


def test_live_stream_controls_remain_capability_gated():
    bottom = object_block(HERO, "cinemaBottomBar")
    bottom_flat = " ".join(bottom.split())
    assert 'text: root.room.timelineAvailable ? root.room.timeText(root.room.displayPosition) : "LIVE"' in bottom_flat
    assert 'text: root.room.timelineAvailable ? root.room.timeText(root.room.playbackLength) : "SEEK UNAVAILABLE"' in bottom_flat
    assert "enabled: root.room.absoluteSeekAvailable" in bottom
    assert "root.room.seekPlayback(value)" in bottom


def test_manifest_flags_new_cinema_controls_and_keeps_frame_previews_disabled():
    features = MANIFEST.get("features", {})
    for key in ("musicViewingScenes", "musicFrameglassTimeline", "musicChapterLandmarks",
                "musicSavedMoments", "musicCinemaExpandedViewport", "musicCinemaEdgeControls",
                "musicCinemaCropToFill", "musicCinemaGlassControls",
                "musicCinemaVolumeControl", "musicCinemaCompactControls"):
        assert features.get(key) == 1, f"manifest feature missing: {key}"
    assert features.get("musicFrameglassFramePreviews") == 0
