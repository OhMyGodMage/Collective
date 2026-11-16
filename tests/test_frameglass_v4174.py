from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]
MUSIC = (ROOT / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
HERO = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
SETTINGS = (ROOT / "services/Settings.qml").read_text(encoding="utf-8")
MANIFEST = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))


def test_scene_controls_are_present_and_replaced_old_controls():
    for scene in ("cinema", "live", "study"):
        assert f'{{key: "{scene}", label: "{scene.upper()}"}}' in HERO
    assert 'text: root.room.videoFrameFill ? "FILL" : "FIT"' not in HERO
    assert 'text: root.room.videoExpanded ? "RESTORE" : "FULL"' not in HERO


def test_scene_switch_is_presentation_only():
    match = re.search(r"function setViewingScene\(value\)\s*\{(?P<body>.*?)\n    \}", MUSIC, re.S)
    assert match, "setViewingScene() missing"
    body = match.group("body")
    for forbidden in ("loadPlaylist", "stopPlayback", "startStagePlayback", "stopStagePlayback", "seekPlayback"):
        assert forbidden not in body
    assert "applyViewingScene" in body
    assert "persistMusicSettings" in body


def test_chapter_markers_fail_soft_and_are_not_polled_per_position_tick():
    assert 'videoPlayer.getProperty("chapter-list")' in HERO
    assert "catch (error)" in HERO
    assert "function onPositionChanged" not in HERO
    assert "root.chapterMarkers = []" in HERO


def test_saved_moments_use_existing_settings_writer_and_are_bounded():
    assert 'writeGlobalSettings("music", values)' in MUSIC
    assert "root.savedMoments = [moment].concat(existing).slice(0, 200)" in MUSIC
    assert "function sanitizeMusicMoments(values)" in SETTINGS
    assert "root.sanitizeMusicMoments(data.music.savedMoments)" in SETTINGS


def test_manifest_declares_scenes_chapters_and_frame_preview_gate():
    assert MANIFEST["auditBaseline"] == "4.17.4"
    features = MANIFEST["features"]
    assert features["musicViewingScenes"] == 1
    assert features["musicFrameglassTimeline"] == 1
    assert features["musicChapterLandmarks"] == 1
    assert features["musicSavedMoments"] == 1
    assert features["musicFrameglassFramePreviews"] == 0
