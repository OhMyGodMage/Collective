from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HERO = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
MUSIC = (ROOT / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
MANIFEST = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
HERO_FLAT = " ".join(HERO.split())


def test_cinema_reclaims_outer_and_inner_layout_space():
    assert "anchors.margins: root.videoExpanded ? 0 : 18" in MUSIC
    assert "spacing: root.videoExpanded ? 0 : 12" in MUSIC
    assert "height: root.room.videoExpanded ? 0 : 28" in HERO
    assert "visible: !root.room.videoExpanded" in HERO
    assert "readonly property real aspectWidth: root.room.videoExpanded ? parent.width" in HERO_FLAT
    assert "readonly property real aspectHeight: root.room.videoExpanded ? parent.height" in HERO_FLAT
    assert 'root.room.videoExpanded ? "transparent"' in HERO
    assert "cropToFill: root.room.videoExpanded" in HERO


def test_cinema_controls_are_transient_and_revealed_by_pointer_motion():
    assert "id: cinemaPointer" in HERO
    assert "onPointChanged:" in HERO
    assert "id: cinemaControlsIdle" in HERO
    assert "interval: 2400" in HERO
    assert "id: cinemaControlsOverlay" in HERO
    assert "Behavior on opacity" in HERO
    assert "root.cinemaControlsVisible ? 1 : 0" in HERO
    assert "cinemaTopHover.hovered || cinemaBottomHover.hovered" in HERO
    assert 'onClicked: root.room.setViewingScene(modelData.key)' in HERO


def test_cinema_controls_use_existing_playback_seek_and_saved_moment_apis():
    for marker in (
        "root.room.previousPlayback()",
        "root.room.togglePlayback()",
        "root.room.nextPlayback()",
        "root.room.seekPlayback(value)",
        "root.room.saveCurrentMoment()",
        "root.room.seekSavedMoment(modelData)",
        "model: root.chapterMarkers",
        "model: root.room.momentsForCurrentMedia()",
        "enabled: root.room.absoluteSeekAvailable",
    ):
        assert marker in HERO, f"Cinema control contract missing: {marker}"
    assert 'function onVideoExpandedChanged()' in HERO


def test_manifest_declares_cinema_viewport_and_edge_controls_without_frame_previews():
    features = MANIFEST.get("features", {})
    assert features.get("musicViewingScenes") == 1
    assert features.get("musicFrameglassTimeline") == 1
    assert features.get("musicChapterLandmarks") == 1
    assert features.get("musicSavedMoments") == 1
    assert features.get("musicFrameglassFramePreviews") == 0
    assert features.get("musicCinemaExpandedViewport") == 1
    assert features.get("musicCinemaEdgeControls") == 1
