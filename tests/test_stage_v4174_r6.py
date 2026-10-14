from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANVAS = (ROOT / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
CONTROLLER = (ROOT / "services/StageController.qml").read_text(encoding="utf-8")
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


def test_stage_status_header_tracks_content_and_reserves_navigation_space():
    status = object_block(CANVAS, "header")
    nav = object_block(CANVAS, "navigationHeader")
    assert "id: stageStatusTitle" in status and "id: stageStatusSubtitle" in status
    assert "stageStatusTitle.implicitWidth" in status and "stageStatusSubtitle.implicitWidth" in status
    assert "Math.max(stageStatusTitle.implicitWidth, stageStatusSubtitle.implicitWidth) + 60" in status
    assert "Math.max(180" in status and "Math.min(640" in status
    assert "parent.width - navigationHeader.width - 36" in status
    assert "elide: Text.ElideRight" in status
    assert "anchors.left: parent.left" in status
    assert "anchors.right: parent.right" in nav and "navRow.implicitWidth + 20" in nav
    assert 'root.controller.showExperience("home")' in status


def test_explicit_page_choice_is_revisioned_and_updates_non_music_return_page():
    assert 'property string lastNonMusicExperience: ""' in CONTROLLER
    assert "property int explicitExperienceRevision: 0" in CONTROLLER
    show = function_block(CONTROLLER, "function showExperience(value)", "function cycleExperience(step)")
    assert "root.explicitExperienceRevision += 1" in show
    assert "if (next !== \"music\")" in show
    assert "root.lastNonMusicExperience = next" in show
    assert show.count("root.lastVisitedExperience = next") == 2
    # Page selection itself remains independent of media state; explicit navigation wins.
    assert "root.mediaSessionActive" not in show


def test_media_takeover_captures_return_page_and_restores_only_without_new_navigation():
    setter = function_block(CONTROLLER, "function setMediaSessionActive(value, kind)", "function showExperience(value)")
    opener = function_block(CONTROLLER, "function open(requestedOutput)", "function close()")
    for marker in (
        "root.mediaTakeoverStartRevision = root.explicitExperienceRevision",
        "root.mediaTakeoverReturnExperience = returnExperience",
        "root.mediaTakeoverReturnPending = true",
        "root.explicitExperienceRevision === root.mediaTakeoverStartRevision",
        'root.lastVisitedExperience === "music"',
        "root.lastVisitedExperience = root.mediaTakeoverReturnExperience",
        "root.mediaTakeoverReturnPending = false",
        'root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"',
    ):
        if marker in ("root.mediaSessionActive && root.mediaSessionKind === \"native\" ? \"music\"",):
            assert marker in opener
        else:
            assert marker in setter, f"takeover return-state contract missing: {marker}"
    assert 'if (root.mediaSessionActive && root.mediaSessionKind === nextKind)' in setter
    assert 'root.mediaTakeoverStartRevision = -1' in setter


def test_manifest_exposes_r6_adaptive_header_and_media_return_contracts():
    features = MANIFEST.get("features", {})
    for key in (
        "stageStatusHeaderTopLeft", "stageNavigationHeaderTopRight", "stageRemembersLastExperience",
        "stageMediaTakeoverPreservesLastExperience", "stageStatusHeaderAdaptiveWidth",
        "stageMediaTakeoverReturnPageRestored", "musicCinemaTitleTopLeft", "musicCinemaControlsUniform30px",
    ):
        assert features.get(key) == 1, f"r6 manifest feature missing: {key}"
