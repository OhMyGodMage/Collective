#!/usr/bin/env python3
"""Bounded YouTube search adapter for Collective Stage.

The helper never downloads media. It delegates discovery to an installed yt-dlp,
normalizes a small result set, then applies deterministic local reranking using
non-secret account/history snapshots plus bounded session context from QML.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from typing import Any

from youtube_ranker import rank_results

HOME = Path.home()
DATA_ROOT = Path(os.environ.get("COLLECTIVE_YOUTUBE_CONTEXT_ROOT", HOME / ".local" / "share" / "collective" / "youtube"))
ACCOUNT_PATH = DATA_ROOT / "account-context.json"
LOCAL_PATH = DATA_ROOT / "local-context.json"


def clean_text(value: Any, limit: int) -> str:
    return " ".join(str(value or "").split())[:limit]


def read_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def parse_session(value: str) -> dict[str, Any]:
    if not value:
        return {}
    try:
        payload = json.loads(value[:4096])
    except json.JSONDecodeError:
        return {}
    if not isinstance(payload, dict):
        return {}
    current = payload.get("current") if isinstance(payload.get("current"), dict) else {}
    queued = payload.get("queued") if isinstance(payload.get("queued"), list) else []
    clean_current = {
        "id": clean_text(current.get("id"), 64),
        "channel": clean_text(current.get("channel"), 160),
    }
    clean_queued = []
    for item in queued[:12]:
        if not isinstance(item, dict):
            continue
        clean_queued.append({
            "id": clean_text(item.get("id"), 64),
            "channel": clean_text(item.get("channel"), 160),
        })
    return {"current": clean_current, "queued": clean_queued}


def thumbnail(entry: dict[str, Any]) -> str:
    direct = entry.get("thumbnail")
    if isinstance(direct, str) and direct.startswith(("https://", "http://")):
        return direct
    candidates = entry.get("thumbnails")
    if isinstance(candidates, list):
        for item in reversed(candidates):
            if isinstance(item, dict):
                url = item.get("url")
                if isinstance(url, str) and url.startswith(("https://", "http://")):
                    return url
    return ""


def normalize(entry: Any) -> dict[str, Any] | None:
    if not isinstance(entry, dict):
        return None
    video_id = clean_text(entry.get("id"), 32)
    url = entry.get("webpage_url") or entry.get("url") or ""
    if video_id and (not isinstance(url, str) or not url.startswith(("https://", "http://"))):
        url = f"https://www.youtube.com/watch?v={video_id}"
    if not isinstance(url, str) or not url.startswith(("https://", "http://")):
        return None
    duration = entry.get("duration")
    try:
        duration_value = max(0, int(float(duration))) if duration is not None else 0
    except (TypeError, ValueError):
        duration_value = 0
    return {
        "id": video_id,
        "title": clean_text(entry.get("title") or "YouTube video", 180),
        "channel": clean_text(
            entry.get("channel") or entry.get("uploader") or entry.get("channel_id") or "YouTube",
            100,
        ),
        "duration": duration_value,
        "thumbnail": thumbnail(entry),
        "url": url,
    }


def search(query: str, limit: int, session: dict[str, Any]) -> dict[str, Any]:
    executable = shutil.which("yt-dlp")
    if executable is None:
        return {
            "ok": False,
            "available": False,
            "error": "yt-dlp is not installed",
            "ranking": {},
            "results": [],
        }

    command = [
        executable,
        "--dump-single-json",
        "--flat-playlist",
        "--playlist-end",
        str(limit),
        "--no-warnings",
        "--ignore-config",
        f"ytsearch{limit}:{query}",
    ]
    try:
        completed = subprocess.run(
            command,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=18,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return {"ok": False, "available": True, "error": "YouTube search timed out", "ranking": {}, "results": []}
    except OSError as exc:
        return {"ok": False, "available": True, "error": clean_text(exc, 160), "ranking": {}, "results": []}

    if completed.returncode != 0:
        detail = clean_text(completed.stderr or completed.stdout, 220)
        return {
            "ok": False,
            "available": True,
            "error": detail or "yt-dlp search failed",
            "ranking": {},
            "results": [],
        }

    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        return {"ok": False, "available": True, "error": "yt-dlp returned invalid JSON", "ranking": {}, "results": []}

    entries = payload.get("entries") if isinstance(payload, dict) else None
    if not isinstance(entries, list):
        entries = []
    results: list[dict[str, Any]] = []
    for entry in entries:
        item = normalize(entry)
        if item is not None:
            results.append(item)
        if len(results) >= limit:
            break

    ranked, ranking = rank_results(
        query,
        results,
        account=read_json(ACCOUNT_PATH),
        local=read_json(LOCAL_PATH),
        session=session,
    )
    return {"ok": True, "available": True, "error": "", "ranking": ranking, "results": ranked}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("query", nargs="?", default="")
    parser.add_argument("--limit", type=int, default=8)
    parser.add_argument("--session-context", default="{}")
    parser.add_argument("--probe", action="store_true")
    args = parser.parse_args(argv)

    if args.probe:
        print(json.dumps({"available": shutil.which("yt-dlp") is not None}, separators=(",", ":")))
        return 0

    query = clean_text(args.query, 180)
    limit = max(1, min(12, args.limit))
    if not query:
        print(json.dumps({"ok": False, "available": shutil.which("yt-dlp") is not None,
                          "error": "Search query is empty", "ranking": {}, "results": []}, separators=(",", ":")))
        return 2

    print(json.dumps(search(query, limit, parse_session(args.session_context)), ensure_ascii=False, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
