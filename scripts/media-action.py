#!/usr/bin/env python3
"""Bounded launch helper for Collective Stage media actions."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from urllib.parse import urlparse

MAX_URLS = 24


def emit(payload: dict[str, object], code: int = 0) -> int:
    print(json.dumps(payload, separators=(",", ":")))
    return code


def normalize_url(value: str) -> str | None:
    text = str(value or "").strip()
    if len(text) > 2048:
        return None
    try:
        parsed = urlparse(text)
    except ValueError:
        return None
    if parsed.scheme != "https":
        return None
    host = (parsed.hostname or "").lower()
    if host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com"):
        return text
    return None


def detached(command: list[str]) -> None:
    subprocess.Popen(
        command,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        close_fds=True,
    )


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        return emit({"ok": False, "error": "usage: media-action.py browser|mpv URL [URL ...]"}, 2)

    action = argv[1]
    raw_urls = argv[2:2 + MAX_URLS]
    urls: list[str] = []
    for raw in raw_urls:
        normalized = normalize_url(raw)
        if normalized is None:
            return emit({"ok": False, "error": "refused non-YouTube or invalid URL"}, 2)
        urls.append(normalized)

    if not urls:
        return emit({"ok": False, "error": "no media URL supplied"}, 2)

    if action == "browser":
        if len(urls) != 1:
            return emit({"ok": False, "error": "browser action accepts exactly one URL"}, 2)
        opener = shutil.which("xdg-open")
        if not opener:
            return emit({"ok": False, "error": "xdg-open is not installed"}, 1)
        detached([opener, urls[0]])
        return emit({"ok": True, "message": "Opened in your default browser"})

    if action == "mpv":
        player = shutil.which("mpv")
        if not player:
            return emit({"ok": False, "error": "mpv is not installed"}, 1)
        detached([player, "--force-window=yes", "--", *urls])
        if len(urls) == 1:
            return emit({"ok": True, "message": "Playing in mpv"})
        return emit({"ok": True, "message": f"Started mpv queue · {len(urls)} items"})

    return emit({"ok": False, "error": f"unsupported media action: {action}"}, 2)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
