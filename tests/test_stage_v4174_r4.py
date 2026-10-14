from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANVAS = (ROOT / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
HERO = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
MANIFEST = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))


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
    raise AssertionError(f"unbalanced QML object: {object_id}")


def test_stage_border_is_screen_edge_aligned_and_square():
    frame = object_block(CANVAS, "stagePerimeterFrame")
    assert "anchors.fill: parent" in frame
    assert "anchors.margins: 0" in frame
    assert "radius: 0" in frame
    assert "border.width: 1" in frame


def test_stage_header_is_split_with_home_left_and_navigation_right_retaining_all_destinations():
    status = object_block(CANVAS, "header")
    navigation = object_block(CANVAS, "navigationHeader")
    assert "anchors.left: parent.left" in status
    assert "anchors.leftMargin: 12" in status
    assert "id: stageHomeButton" in status
    assert 'root.controller.showExperience("home")' in status
    assert "COLLECTIVE STAGE" in status
    assert "anchors.right: parent.right" in navigation
    assert "anchors.rightMargin: 12" in navigation
    assert "navRow.implicitWidth + 20" in navigation
    assert 'label: "Home"' not in navigation
    assert '{id: "home", icon: root.theme.drawer.icons.hub, label: "Home"' not in navigation
    for name in ("Diorama", "Game", "Music", "Timeline", "Recorder", "Observe"):
        assert f'label: "{name}"' in navigation
    assert 'sequence: "Tab"' in CANVAS and 'sequence: "Shift+Tab"' in CANVAS

def test_cinema_title_panel_width_tracks_title_and_is_bounded():
    top = object_block(HERO, "cinemaTopBar")
    assert "anchors.left: parent.left" in top and "anchors.leftMargin: 16" in top
    assert "cinemaTitleLabel.implicitWidth + 28" in top
    assert "Math.min(760" in top and "Math.max(220" in top
    assert "Behavior on width" in top
    assert "id: cinemaTitleLabel" in top


def test_cinema_pause_is_compact_and_volume_aligns_with_scene_selector():
    assert "primary: true\n                                width: 30\n                                height: 30" in HERO
    volume = object_block(HERO, "cinemaVolumeGroup")
    assert "transform: Translate { y: 3 }" in volume
    assert "id: cinemaSceneSwitcher" in HERO


def test_cinema_controls_reveal_only_in_control_zones():
    pointer = object_block(HERO, "cinemaPointer", "HoverHandler")
    assert "x >= cinemaTopBar.x && x <= cinemaTopBar.x + cinemaTopBar.width" in pointer
    assert "y >= 14 && y <= 54" in pointer
    assert "y >= parent.height - 102 && y <= parent.height - 14" in pointer
    assert "root.cinemaControlsVisible = true" in pointer
    assert "function onVideoExpandedChanged()" in HERO
    expanded_start = HERO.index("function onVideoExpandedChanged()")
    expanded_end = HERO.index("\n                }", expanded_start) + len("\n                }")
    assert "root.cinemaControlsVisible = false" in HERO[expanded_start:expanded_end]


def test_r4_manifest_contract_flags():
    features = MANIFEST.get("features", {})
    for key in ("stageEdgeToEdgeSquareFrame", "stageTopRightNavigationBar",
                "musicCinemaTitleSizedPanel", "musicCinemaCompactPauseButton",
                "musicCinemaEdgeHoverZones"):
        assert features.get(key) == 1, f"r4 feature missing: {key}"
