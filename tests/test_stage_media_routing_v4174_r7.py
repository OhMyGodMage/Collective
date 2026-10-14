from __future__ import annotations

import json
import re
from pathlib import Path

from PySide6.QtQml import QJSEngine

ROOT = Path(__file__).resolve().parents[1]
CONTROLLER = (ROOT / "services/StageController.qml").read_text(encoding="utf-8")
VALID = ["home", "diorama", "game", "music", "timeline", "recorder", "observatory"]


def function_source(name: str) -> str:
    match = re.search(rf"\bfunction\s+{re.escape(name)}\s*\([^)]*\)\s*\{{", CONTROLLER)
    assert match, f"missing production function {name}()"
    opening = CONTROLLER.find("{", match.start())
    depth = 0
    quote = None
    escaped = False
    line_comment = False
    block_comment = False
    i = opening
    while i < len(CONTROLLER):
        ch = CONTROLLER[i]
        nxt = CONTROLLER[i + 1] if i + 1 < len(CONTROLLER) else ""
        if line_comment:
            if ch == "\n":
                line_comment = False
        elif block_comment:
            if ch == "*" and nxt == "/":
                block_comment = False
                i += 1
        elif quote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = None
        elif ch == "/" and nxt == "/":
            line_comment = True
            i += 1
        elif ch == "/" and nxt == "*":
            block_comment = True
            i += 1
        elif ch in ('"', "'", "`"):
            quote = ch
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return CONTROLLER[match.start():i + 1]
        i += 1
    raise AssertionError(f"unbalanced production function {name}()")


def state(**overrides):
    base = {
        "settings": None,
        "visible": False,
        "outputName": "DP-1",
        "experience": "music",
        "lastVisitedExperience": "music",
        "lastNonMusicExperience": "game",
        "explicitExperienceRevision": 7,
        "mediaTakeoverStartRevision": 7,
        "mediaTakeoverReturnExperience": "game",
        "mediaTakeoverReturnPending": True,
        "originKind": "shell",
        "mediaSessionActive": True,
        "mediaSessionKind": "takeover",
        "serial": 0,
        "validExperiences": VALID,
    }
    base.update(overrides)
    return base


def run_controller_function(name: str, initial_state: dict, call: str) -> dict:
    engine = QJSEngine()
    root_json = json.dumps(initial_state)
    harness = f'''var root = {root_json};
root.startExperience = function() {{ return "home"; }};
root.outputExists = function(name) {{ return ["DP-1", "HDMI-A-1"].indexOf(String(name || "")) >= 0; }};
root.focusedOutput = function() {{ return "DP-1"; }};
root.opening = function() {{}};
root.experienceChangedByUser = function() {{}};
root.recordEvent = function() {{ return true; }};
{function_source(name)}
{call}
'''
    result = engine.evaluate(harness)
    assert not result.isError(), result.toString()
    return json.loads(result.toString())


def open_route(**overrides):
    result = run_controller_function(
        "open",
        state(**overrides),
        '''var opened = open("DP-1");
JSON.stringify({opened: opened, experience: root.experience, lastVisitedExperience: root.lastVisitedExperience,
                visible: root.visible, outputName: root.outputName, serial: root.serial});''',
    )
    assert result["opened"] is True
    assert result["visible"] is True
    return result


def test_external_takeover_reopens_pre_takeover_page_without_navigation():
    result = open_route()
    assert result["experience"] == "game"
    assert result["lastVisitedExperience"] == "music"  # automatic return route is not an explicit choice


def test_explicit_non_music_navigation_during_takeover_wins_on_reopen():
    result = open_route(lastVisitedExperience="observatory", explicitExperienceRevision=8)
    assert result["experience"] == "observatory"


def test_explicit_music_navigation_during_takeover_also_wins_on_reopen():
    result = open_route(lastVisitedExperience="music", explicitExperienceRevision=8)
    assert result["experience"] == "music"


def test_native_stage_playback_still_reopens_music():
    result = open_route(mediaSessionKind="native", lastVisitedExperience="game", explicitExperienceRevision=8)
    assert result["experience"] == "music"


def test_inactive_stage_reopens_last_explicit_page():
    result = open_route(mediaSessionActive=False, mediaSessionKind="none",
                        mediaTakeoverReturnPending=False, lastVisitedExperience="timeline")
    assert result["experience"] == "timeline"


def test_takeover_activation_captures_return_page_and_navigation_revision():
    result = run_controller_function(
        "setMediaSessionActive",
        state(mediaSessionActive=False, mediaSessionKind="none", mediaTakeoverReturnPending=False,
              mediaTakeoverReturnExperience="", mediaTakeoverStartRevision=-1,
              lastNonMusicExperience="diorama", explicitExperienceRevision=11),
        '''var changed = setMediaSessionActive(true, "takeover");
JSON.stringify({changed: changed, active: root.mediaSessionActive, kind: root.mediaSessionKind,
                returnPage: root.mediaTakeoverReturnExperience, startRevision: root.mediaTakeoverStartRevision,
                pending: root.mediaTakeoverReturnPending});''',
    )
    assert result == {"changed": True, "active": True, "kind": "takeover",
                      "returnPage": "diorama", "startRevision": 11, "pending": True}


def test_takeover_release_restores_page_when_no_explicit_navigation_occurred():
    result = run_controller_function(
        "setMediaSessionActive",
        state(lastVisitedExperience="music", lastNonMusicExperience="game"),
        '''setMediaSessionActive(false);
JSON.stringify({active: root.mediaSessionActive, kind: root.mediaSessionKind,
                lastVisitedExperience: root.lastVisitedExperience, pending: root.mediaTakeoverReturnPending,
                returnPage: root.mediaTakeoverReturnExperience, startRevision: root.mediaTakeoverStartRevision});''',
    )
    assert result["active"] is False
    assert result["kind"] == "none"
    assert result["lastVisitedExperience"] == "game"
    assert result["pending"] is False
    assert result["returnPage"] == ""
    assert result["startRevision"] == -1


def test_explicit_music_choice_is_not_overwritten_when_takeover_ends():
    result = run_controller_function(
        "setMediaSessionActive",
        state(lastVisitedExperience="music", explicitExperienceRevision=8),
        '''setMediaSessionActive(false);
JSON.stringify({lastVisitedExperience: root.lastVisitedExperience, kind: root.mediaSessionKind});''',
    )
    assert result["lastVisitedExperience"] == "music"
    assert result["kind"] == "none"


def test_explicit_non_music_choice_is_not_overwritten_when_takeover_ends():
    result = run_controller_function(
        "setMediaSessionActive",
        state(lastVisitedExperience="observatory", explicitExperienceRevision=8),
        '''setMediaSessionActive(false);
JSON.stringify({lastVisitedExperience: root.lastVisitedExperience, kind: root.mediaSessionKind});''',
    )
    assert result["lastVisitedExperience"] == "observatory"
    assert result["kind"] == "none"


def test_native_play_request_supersedes_an_existing_takeover_origin():
    result = run_controller_function(
        "setMediaSessionActive",
        state(mediaSessionActive=True, mediaSessionKind="takeover", mediaTakeoverReturnPending=True),
        '''setMediaSessionActive(true, "native");
JSON.stringify({active: root.mediaSessionActive, kind: root.mediaSessionKind,
                pending: root.mediaTakeoverReturnPending, returnPage: root.mediaTakeoverReturnExperience,
                startRevision: root.mediaTakeoverStartRevision});''',
    )
    assert result["active"] is True
    assert result["kind"] == "native"
    assert result["pending"] is False
    assert result["returnPage"] == ""
    assert result["startRevision"] == -1



def test_music_session_origin_reaches_stage_controller():
    music = (ROOT / "components/stage/music/MusicExperience.qml").read_text(encoding="utf-8")
    wrapper = re.search(
        r"\bfunction\s+setMediaSessionActive\(value, kind\)\s*\{(?P<body>[^}]*)\}",
        music,
        re.S,
    )
    assert wrapper, "MusicExperience wrapper must accept session kind"
    assert "root.controller.setMediaSessionActive(value, kind)" in wrapper.group("body"), (
        "MusicExperience must forward session kind to StageController"
    )
    assert 'root.setMediaSessionActive(true, sessionKind === "takeover" ? "takeover" : "native")' in music
