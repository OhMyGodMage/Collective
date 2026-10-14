from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANVAS = (ROOT / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
CONTROLLER = (ROOT / "services/StageController.qml").read_text(encoding="utf-8")
HOME = (ROOT / "components/stage/StageHome.qml").read_text(encoding="utf-8")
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


def function_block(source: str, start: str, end: str) -> str:
    a = source.index(start)
    b = source.index(end, a + len(start))
    return source[a:b]


def test_stage_status_and_navigation_are_split_across_top_edge():
    status = object_block(CANVAS, "header")
    nav = object_block(CANVAS, "navigationHeader")
    assert "anchors.left: parent.left" in status and "anchors.leftMargin: 12" in status
    assert "id: stageHomeButton" in status
    assert 'root.controller.showExperience("home")' in status
    assert "COLLECTIVE STAGE" in status and "root.screenName" in status
    assert "scene · " in status and '" session"' in status
    assert "anchors.right: parent.right" in nav and "anchors.rightMargin: 12" in nav
    assert "navRow.implicitWidth + 20" in nav
    assert 'label: "Home"' not in navigation
    assert '{id: "home", icon: root.theme.drawer.icons.hub, label: "Home"' not in navigation
    for page in ("Diorama", "Game", "Music", "Timeline", "Recorder", "Observe"):
        assert f'label: "{page}"' in navigation


def test_home_shortcut_legend_is_removed_without_removing_shortcuts():
    assert "H Home  ·  D Diorama  ·  G Game  ·  M Music" not in HOME
    assert 'sequence: "Tab"' in CANVAS and 'sequence: "Shift+Tab"' in CANVAS
    # Existing Stage controller routing remains the target of page shortcuts.
    assert 'keyText === "d"' in CANVAS
    # The Home-legend transform does not alter the existing shell-level close binding.


def test_last_page_is_remembered_but_media_takeover_only_overrides_display():
    assert 'property string lastVisitedExperience: ""' in CONTROLLER
    opener = function_block(CONTROLLER, "function open(requestedOutput)", "function close()")
    assert 'const hasRememberedExperience = root.lastVisitedExperience !== ""' in opener
    assert 'root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"' in opener
    assert 'hasRememberedExperience ? root.lastVisitedExperience : root.startExperience()' in opener
    assert 'if (!root.mediaSessionActive && !hasRememberedExperience)' in opener
    assert 'root.lastVisitedExperience = nextExperience' in opener
    assert opener.index('if (!root.mediaSessionActive && !hasRememberedExperience)') < opener.index('root.lastVisitedExperience = nextExperience')
    show = function_block(CONTROLLER, "function showExperience(value)", "function cycleExperience(step)")
    assert show.count('root.lastVisitedExperience = next') == 2
    assert show.index('root.lastVisitedExperience = next') < show.index('root.experience = next')
    assert 'root.mediaSessionActive' not in show


def test_cinema_title_is_left_aligned_and_controls_share_one_size():
    top = object_block(HERO, "cinemaTopBar")
    assert "anchors.left: parent.left" in top and "anchors.leftMargin: 16" in top
    assert "anchors.horizontalCenter: parent.horizontalCenter" not in top
    assert "cinemaTitleLabel.implicitWidth + 28" in top
    assert "Math.min(760" in top and "Math.max(220" in top
    controls = object_block(HERO, "cinemaMainControls", "Row")
    assert controls.count("Collective.MediaControlButton {") == 3
    assert controls.count("width: 30") == 3
    # The enclosing Row also has height: 30, followed by 30px on each button.
    assert controls.count("height: 30") == 4
    pointer = object_block(HERO, "cinemaPointer", "HoverHandler")
    assert "x >= cinemaTopBar.x && x <= cinemaTopBar.x + cinemaTopBar.width" in pointer
    assert "y >= parent.height - 102 && y <= parent.height - 14" in pointer


def test_r5_manifest_contract_flags():
    features = MANIFEST.get("features", {})
    for key in (
        "stageStatusHeaderTopLeft", "stageNavigationHeaderTopRight", "stageHomeButtonInHeader",
        "stageHomeShortcutLegendHidden", "stageRemembersLastExperience",
        "stageMediaTakeoverPreservesLastExperience", "musicCinemaTitleTopLeft",
        "musicCinemaControlsUniform30px",
    ):
        assert features.get(key) == 1, f"r5 feature missing: {key}"
