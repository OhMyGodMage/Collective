#!/usr/bin/env python3
"""Collective YouTube account/local-context helper.

Uses Google's installed-app OAuth 2.0 flow with PKCE and a loopback callback.
Only the read-only YouTube scope is requested. Client credentials, OAuth tokens,
and context snapshots stay in user-owned local paths; no browser cookies are read.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import fcntl
import http.server
import json
import os
import re
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import time
from typing import Any
from urllib import error, parse, request

HOME = Path.home()
CLIENT_PATH = Path(os.environ.get(
    "COLLECTIVE_YOUTUBE_OAUTH_CLIENT",
    HOME / ".config" / "collective" / "youtube-oauth-client.json",
)).expanduser().resolve()
DATA_ROOT = Path(os.environ.get(
    "COLLECTIVE_YOUTUBE_CONTEXT_ROOT",
    HOME / ".local" / "share" / "collective" / "youtube",
)).expanduser().resolve()
TOKEN_PATH = DATA_ROOT / "oauth-token.json"
ACCOUNT_PATH = DATA_ROOT / "account-context.json"
LOCAL_PATH = DATA_ROOT / "local-context.json"
AUTH_STATE_PATH = DATA_ROOT / "auth-state.json"
AUTH_LOCK_PATH = DATA_ROOT / "auth-state.lock"
AUTH_ACTIVE_STATES = {"starting", "waiting_for_browser", "exchanging_token", "syncing"}
SCOPE = "https://www.googleapis.com/auth/youtube.readonly"
AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
API_ROOT = "https://www.googleapis.com/youtube/v3"
USER_AGENT = "Collective-YouTube-Context/4.11.0"
SYNC_PAGE_SIZE = 50
SUBSCRIPTIONS_CAP = 500
PLAYLISTS_CAP = 200
LIKED_VIDEOS_CAP = 500


def compact(value: Any, limit: int = 220) -> str:
    return " ".join(str(value or "").split())[:limit]


def emit(payload: dict[str, Any], code: int = 0) -> int:
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
    return code


def read_json(path: Path, default: Any) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, TypeError, ValueError):
        return default


def atomic_json(path: Path, payload: Any, mode: int = 0o600) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + f".tmp-{os.getpid()}")
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.chmod(tmp, mode)
    os.replace(tmp, path)


def sanitized_error(value: Any, limit: int = 260) -> str:
    text = compact(value, limit * 2)
    text = re.sub(r"(?i)(access_token|refresh_token|client_secret)([\"']?\s*[:=]\s*[\"']?)[^,}\s\"']+",
                  r"\1\2<redacted>", text)
    return text[:limit]


def auth_lock_handle():
    DATA_ROOT.mkdir(parents=True, exist_ok=True)
    fd = os.open(AUTH_LOCK_PATH, os.O_RDWR | os.O_CREAT, 0o600)
    os.fchmod(fd, 0o600)
    handle = os.fdopen(fd, "r+")
    fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
    return handle


def worker_alive(state: dict[str, Any]) -> bool:
    try:
        pid = int(state.get("pid", 0) or 0)
    except (TypeError, ValueError):
        return False
    if pid <= 0:
        return False
    proc = Path(f"/proc/{pid}/cmdline")
    try:
        command = proc.read_bytes().replace(b"\\0", b" ").decode("utf-8", "replace")
        return "youtube-context.py" in command and "authorize-worker" in command
    except OSError:
        try:
            os.kill(pid, 0)
            return True
        except OSError:
            return False


def public_auth_state(state: dict[str, Any] | None = None) -> dict[str, Any]:
    raw = state if isinstance(state, dict) else {}
    connected = TOKEN_PATH.is_file() and bool(read_json(TOKEN_PATH, {}).get("refresh_token"))
    current = compact(raw.get("state"), 40) or ("complete" if connected else "idle")
    return {
        "state": current,
        "message": compact(raw.get("message"), 180),
        "error": sanitized_error(raw.get("error"), 220),
        "started_at": int(raw.get("started_at", 0) or 0),
        "updated_at": int(raw.get("updated_at", 0) or 0),
        "connected": connected,
    }


def write_auth_state_unlocked(state: str, *, launch_id: str, pid: int,
                              started_at: int, message: str = "", error_text: str = "") -> dict[str, Any]:
    payload = {
        "schema": 1,
        "state": compact(state, 40),
        "launch_id": compact(launch_id, 128),
        "pid": max(0, int(pid or 0)),
        "started_at": max(0, int(started_at or 0)),
        "updated_at": int(time.time()),
        "message": compact(message, 180),
        "error": sanitized_error(error_text, 220),
    }
    atomic_json(AUTH_STATE_PATH, payload)
    return payload


def update_auth_state(state: str, *, launch_id: str, message: str = "", error_text: str = "") -> bool:
    handle = auth_lock_handle()
    try:
        current = read_json(AUTH_STATE_PATH, {})
        if not isinstance(current, dict) or current.get("launch_id") != launch_id:
            return False
        write_auth_state_unlocked(
            state,
            launch_id=launch_id,
            pid=int(current.get("pid", 0) or 0),
            started_at=int(current.get("started_at", 0) or int(time.time())),
            message=message,
            error_text=error_text,
        )
        return True
    finally:
        fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        handle.close()


def auth_status() -> dict[str, Any]:
    handle = auth_lock_handle()
    try:
        state = read_json(AUTH_STATE_PATH, {})
        if not isinstance(state, dict):
            state = {}
        if compact(state.get("state"), 40) in AUTH_ACTIVE_STATES and not worker_alive(state):
            state = write_auth_state_unlocked(
                "error",
                launch_id=compact(state.get("launch_id"), 128),
                pid=int(state.get("pid", 0) or 0),
                started_at=int(state.get("started_at", 0) or int(time.time())),
                error_text="Authorization worker stopped before the browser flow completed",
            )
        public = public_auth_state(state)
    finally:
        fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        handle.close()
    if public["state"] == "error":
        return {"ok": False, **public}
    return {"ok": True, **public}


def start_authorization() -> dict[str, Any]:
    client_config()
    handle = auth_lock_handle()
    try:
        current = read_json(AUTH_STATE_PATH, {})
        if isinstance(current, dict) and compact(current.get("state"), 40) in AUTH_ACTIVE_STATES and worker_alive(current):
            return {"ok": True, "started": False, **public_auth_state(current)}
        launch_id = secrets.token_urlsafe(18)
        started_at = int(time.time())
        write_auth_state_unlocked(
            "starting", launch_id=launch_id, pid=0, started_at=started_at,
            message="Starting browser authorization…",
        )
        command = [sys.executable, str(Path(__file__).resolve()), "authorize-worker", "--launch-id", launch_id]
        try:
            proc = subprocess.Popen(
                command,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
                close_fds=True,
            )
        except OSError as exc:
            failed = write_auth_state_unlocked(
                "error", launch_id=launch_id, pid=0, started_at=started_at,
                error_text=f"Could not start authorization worker: {sanitized_error(exc)}",
            )
            return {"ok": False, **public_auth_state(failed)}
        state = write_auth_state_unlocked(
            "starting", launch_id=launch_id, pid=proc.pid, started_at=started_at,
            message="Starting browser authorization…",
        )
        return {"ok": True, "started": True, **public_auth_state(state)}
    finally:
        fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        handle.close()


def client_config() -> dict[str, str]:
    raw = read_json(CLIENT_PATH, {})
    block = raw.get("installed") if isinstance(raw, dict) else None
    if not isinstance(block, dict):
        raise RuntimeError(f"OAuth client file must contain an 'installed' desktop-app client: {CLIENT_PATH}")
    client_id = compact(block.get("client_id"), 512)
    client_secret = compact(block.get("client_secret"), 512)
    if not client_id:
        raise RuntimeError(f"OAuth client_id is missing: {CLIENT_PATH}")
    return {"client_id": client_id, "client_secret": client_secret}


def form_post(url: str, fields: dict[str, str], timeout: int = 25) -> dict[str, Any]:
    data = parse.urlencode(fields).encode("utf-8")
    req = request.Request(url, data=data, headers={"User-Agent": USER_AGENT})
    try:
        with request.urlopen(req, timeout=timeout) as response:
            return json.loads(response.read().decode("utf-8"))
    except error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")
        raise RuntimeError(f"OAuth HTTP {exc.code}: {compact(detail)}") from exc
    except (OSError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"OAuth request failed: {compact(exc)}") from exc


def token_with_refresh() -> dict[str, Any]:
    token = read_json(TOKEN_PATH, {})
    if not isinstance(token, dict) or not token.get("refresh_token"):
        raise RuntimeError("YouTube account is not connected")
    now = int(time.time())
    if token.get("access_token") and int(token.get("expires_at", 0)) > now + 90:
        return token
    client = client_config()
    fields = {
        "client_id": client["client_id"],
        "refresh_token": str(token["refresh_token"]),
        "grant_type": "refresh_token",
    }
    if client.get("client_secret"):
        fields["client_secret"] = client["client_secret"]
    refreshed = form_post(TOKEN_URL, fields)
    access = compact(refreshed.get("access_token"), 4096)
    if not access:
        raise RuntimeError("Google did not return an access token")
    token["access_token"] = access
    token["expires_at"] = now + max(60, int(refreshed.get("expires_in", 3600)))
    token["scope"] = compact(refreshed.get("scope") or token.get("scope") or SCOPE, 1024)
    atomic_json(TOKEN_PATH, token)
    return token


def api_get(endpoint: str, params: dict[str, Any], token: dict[str, Any]) -> dict[str, Any]:
    query = parse.urlencode({k: v for k, v in params.items() if v is not None})
    req = request.Request(
        f"{API_ROOT}/{endpoint}?{query}",
        headers={
            "Authorization": f"Bearer {token['access_token']}",
            "Accept": "application/json",
            "User-Agent": USER_AGENT,
        },
    )
    try:
        with request.urlopen(req, timeout=25) as response:
            return json.loads(response.read().decode("utf-8"))
    except error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")
        raise RuntimeError(f"YouTube API HTTP {exc.code}: {compact(detail)}") from exc
    except (OSError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"YouTube API request failed: {compact(exc)}") from exc


def optional_nonnegative_int(value: Any) -> int | None:
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return None
    return parsed if parsed >= 0 else None


def paged_bounded(endpoint: str, params: dict[str, Any], token: dict[str, Any], cap: int) -> dict[str, Any]:
    cap = max(1, int(cap))
    max_pages = max(1, (cap + SYNC_PAGE_SIZE - 1) // SYNC_PAGE_SIZE)
    results: list[dict[str, Any]] = []
    page_token: str | None = None
    api_total: int | None = None
    pages = 0
    next_token = ""
    for _ in range(max_pages):
        call = dict(params)
        call["maxResults"] = min(SYNC_PAGE_SIZE, cap - len(results))
        call["pageToken"] = page_token
        payload = api_get(endpoint, call, token)
        pages += 1
        page_info = payload.get("pageInfo") if isinstance(payload, dict) else {}
        if api_total is None and isinstance(page_info, dict):
            api_total = optional_nonnegative_int(page_info.get("totalResults"))
        items = payload.get("items") if isinstance(payload, dict) else []
        if isinstance(items, list):
            room = max(0, cap - len(results))
            results.extend(item for item in items[:room] if isinstance(item, dict))
        next_token = compact(payload.get("nextPageToken"), 256) if isinstance(payload, dict) else ""
        if not next_token or len(results) >= cap:
            break
        page_token = next_token
    exhausted = not bool(next_token)
    truncated_by_cap = bool(next_token) and len(results) >= cap
    if api_total is None and exhausted:
        api_total = len(results)
    reported_gap = max(0, api_total - len(results)) if exhausted and api_total is not None else 0
    count_consistent = reported_gap == 0
    complete = exhausted and count_consistent
    termination = "cap" if truncated_by_cap else "exhausted" if exhausted else "page_limit"
    return {
        "items": results,
        "api_total": api_total,
        "complete": complete,
        "pages": pages,
        "cap": cap,
        "exhausted": exhausted,
        "truncated_by_cap": truncated_by_cap,
        "count_consistent": count_consistent,
        "reported_gap": reported_gap,
        "termination": termination,
    }


def previous_source_meta(account: dict[str, Any], source: str, items: list[dict[str, Any]], cap: int) -> dict[str, Any]:
    sync = account.get("sync") if isinstance(account.get("sync"), dict) else {}
    sources = sync.get("sources") if isinstance(sync.get("sources"), dict) else {}
    old = sources.get(source) if isinstance(sources.get(source), dict) else {}
    api_total = optional_nonnegative_int(old.get("api_total"))
    synced_count = len(items)
    old_cap = int(old.get("cap", cap) or cap)
    inferred_gap = max(0, api_total - synced_count) if api_total is not None else 0
    termination = compact(old.get("termination"), 24)
    if not termination and compact(old.get("status"), 24) == "ok" and inferred_gap > 0:
        termination = "cap" if synced_count >= old_cap else "exhausted"
    exhausted = bool(old.get("exhausted", termination == "exhausted"))
    truncated_by_cap = bool(old.get("truncated_by_cap", termination == "cap"))
    reported_gap = optional_nonnegative_int(old.get("reported_gap"))
    if reported_gap is None:
        reported_gap = inferred_gap if exhausted else 0
    count_consistent = bool(old.get("count_consistent", reported_gap == 0))
    return {
        "status": compact(old.get("status"), 24) or "stale",
        "synced_count": synced_count,
        "api_total": api_total,
        "complete": bool(old.get("complete", False)) and count_consistent,
        "cap": old_cap,
        "pages": int(old.get("pages", 0) or 0),
        "updated_at": int(old.get("updated_at", account.get("synced_at", 0)) or 0),
        "preserved_previous": True,
        "error": "",
        "exhausted": exhausted,
        "truncated_by_cap": truncated_by_cap,
        "count_consistent": count_consistent,
        "reported_gap": reported_gap,
        "termination": termination,
    }


def fetch_source(account: dict[str, Any], source: str, list_key: str, endpoint: str,
                 params: dict[str, Any], token: dict[str, Any], cap: int) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    previous = account.get(list_key, []) if isinstance(account.get(list_key), list) else []
    try:
        page = paged_bounded(endpoint, params, token, cap)
        items = page["items"]
        now = int(time.time())
        reported_gap = int(page.get("reported_gap", 0) or 0)
        warning = ""
        if reported_gap > 0 and page.get("termination") == "exhausted":
            warning = (f"API reported {page.get('api_total')} results but pagination returned "
                       f"{len(items)} before ending")
        return items, {
            "status": "ok",
            "synced_count": len(items),
            "api_total": page.get("api_total"),
            "complete": bool(page.get("complete")),
            "cap": cap,
            "pages": int(page.get("pages", 0) or 0),
            "updated_at": now,
            "preserved_previous": False,
            "error": "",
            "warning": warning,
            "exhausted": bool(page.get("exhausted")),
            "truncated_by_cap": bool(page.get("truncated_by_cap")),
            "count_consistent": bool(page.get("count_consistent", True)),
            "reported_gap": reported_gap,
            "termination": compact(page.get("termination"), 24),
        }
    except Exception as exc:
        meta = previous_source_meta(account, source, previous, cap)
        meta["status"] = "stale"
        meta["error"] = sanitized_error(exc, 180)
        return previous, meta


def authorize(progress: Any = None) -> dict[str, Any]:
    client = client_config()
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode("ascii")).digest()).rstrip(b"=").decode("ascii")
    state = secrets.token_urlsafe(32)
    result: dict[str, str] = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self) -> None:  # noqa: N802
            parsed = parse.urlparse(self.path)
            values = parse.parse_qs(parsed.query)
            result["state"] = values.get("state", [""])[0]
            result["code"] = values.get("code", [""])[0]
            result["error"] = values.get("error", [""])[0]
            body = ("Collective YouTube authorization complete. You can close this tab."
                    if result["code"] else "Collective YouTube authorization was not completed.")
            data = ("<!doctype html><meta charset='utf-8'><title>Collective YouTube</title>"
                    f"<body style='font-family:sans-serif;background:#111;color:#eee;padding:32px'>{body}</body>").encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, _format: str, *_args: Any) -> None:
            return

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    server.timeout = 180
    port = server.server_address[1]
    redirect_uri = f"http://127.0.0.1:{port}"
    if progress:
        progress("waiting_for_browser", "Waiting for browser authorization…")
    params = {
        "client_id": client["client_id"],
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": SCOPE,
        "state": state,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "access_type": "offline",
        "prompt": "consent",
        "include_granted_scopes": "true",
    }
    url = AUTH_URL + "?" + parse.urlencode(params)
    try:
        subprocess.Popen(["xdg-open", url], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    except OSError as exc:
        server.server_close()
        raise RuntimeError(f"Could not open the OAuth consent page: {compact(exc)}") from exc
    server.handle_request()
    server.server_close()
    if result.get("error"):
        raise RuntimeError(f"Google authorization failed: {result['error']}")
    if not result.get("code") or result.get("state") != state:
        raise RuntimeError("Google authorization timed out or returned an invalid state")
    if progress:
        progress("exchanging_token", "Exchanging authorization code…")
    fields = {
        "client_id": client["client_id"],
        "code": result["code"],
        "code_verifier": verifier,
        "grant_type": "authorization_code",
        "redirect_uri": redirect_uri,
    }
    if client.get("client_secret"):
        fields["client_secret"] = client["client_secret"]
    token = form_post(TOKEN_URL, fields)
    refresh = compact(token.get("refresh_token"), 4096)
    access = compact(token.get("access_token"), 4096)
    if not access or not refresh:
        raise RuntimeError("Google did not return both access and refresh tokens; revoke the grant and try again")
    stored = {
        "access_token": access,
        "refresh_token": refresh,
        "expires_at": int(time.time()) + max(60, int(token.get("expires_in", 3600))),
        "scope": compact(token.get("scope") or SCOPE, 1024),
        "token_type": compact(token.get("token_type") or "Bearer", 64),
        "created_at": int(time.time()),
    }
    atomic_json(TOKEN_PATH, stored)
    return stored


def authorization_worker(launch_id: str) -> int:
    launch_id = compact(launch_id, 128)
    if not launch_id:
        return 2

    def progress(state: str, message: str) -> None:
        update_auth_state(state, launch_id=launch_id, message=message)

    try:
        authorize(progress)
        progress("syncing", "Syncing YouTube context…")
        sync_account()
        update_auth_state("complete", launch_id=launch_id, message="YouTube context connected and synced")
        return 0
    except Exception as exc:
        update_auth_state("error", launch_id=launch_id, error_text=sanitized_error(exc))
        return 1



def sync_account() -> dict[str, Any]:
    token = token_with_refresh()
    previous = read_json(ACCOUNT_PATH, {})
    if not isinstance(previous, dict):
        previous = {}

    channels = api_get("channels", {"part": "snippet,contentDetails", "mine": "true", "maxResults": 1}, token)
    items = channels.get("items") if isinstance(channels, dict) else []
    if not isinstance(items, list) or not items or not isinstance(items[0], dict):
        raise RuntimeError("YouTube channel context is unavailable; previous account snapshot preserved")
    channel = items[0]
    snippet = channel.get("snippet", {}) if isinstance(channel.get("snippet"), dict) else {}
    content = channel.get("contentDetails", {}) if isinstance(channel.get("contentDetails"), dict) else {}
    related = content.get("relatedPlaylists", {}) if isinstance(content.get("relatedPlaylists"), dict) else {}

    subscriptions_raw, subscriptions_meta = fetch_source(
        previous, "subscriptions", "subscriptions", "subscriptions",
        {"part": "snippet", "mine": "true"}, token, SUBSCRIPTIONS_CAP)
    playlists_raw, playlists_meta = fetch_source(
        previous, "playlists", "playlists", "playlists",
        {"part": "snippet,contentDetails", "mine": "true"}, token, PLAYLISTS_CAP)

    likes_id = compact(related.get("likes"), 128)
    if likes_id:
        likes_raw, likes_meta = fetch_source(
            previous, "liked_videos", "liked_videos", "playlistItems",
            {"part": "snippet,contentDetails", "playlistId": likes_id}, token, LIKED_VIDEOS_CAP)
    else:
        likes_raw = previous.get("liked_videos", []) if isinstance(previous.get("liked_videos"), list) else []
        likes_meta = previous_source_meta(previous, "liked_videos", likes_raw, LIKED_VIDEOS_CAP)
        likes_meta["status"] = "stale"
        likes_meta["error"] = "Liked-videos playlist is unavailable; previous cache preserved"

    if subscriptions_meta.get("preserved_previous"):
        subscriptions = [item for item in subscriptions_raw if isinstance(item, dict)]
    else:
        subscriptions = []
        for item in subscriptions_raw:
            snip = item.get("snippet", {}) if isinstance(item.get("snippet"), dict) else {}
            resource = snip.get("resourceId", {}) if isinstance(snip.get("resourceId"), dict) else {}
            channel_id = compact(resource.get("channelId"), 128)
            title = compact(snip.get("title"), 160)
            if channel_id or title:
                subscriptions.append({"channel_id": channel_id, "title": title})

    if playlists_meta.get("preserved_previous"):
        playlists = [item for item in playlists_raw if isinstance(item, dict)]
    else:
        playlists = []
        for item in playlists_raw:
            snip = item.get("snippet", {}) if isinstance(item.get("snippet"), dict) else {}
            details = item.get("contentDetails", {}) if isinstance(item.get("contentDetails"), dict) else {}
            playlist_id = compact(item.get("id"), 128)
            title = compact(snip.get("title"), 180)
            if playlist_id or title:
                playlists.append({
                    "id": playlist_id,
                    "title": title,
                    "count": int(details.get("itemCount", 0) or 0),
                })

    if likes_meta.get("preserved_previous"):
        liked = [item for item in likes_raw if isinstance(item, dict)]
    else:
        liked = []
        for item in likes_raw:
            snip = item.get("snippet", {}) if isinstance(item.get("snippet"), dict) else {}
            details = item.get("contentDetails", {}) if isinstance(item.get("contentDetails"), dict) else {}
            resource = snip.get("resourceId", {}) if isinstance(snip.get("resourceId"), dict) else {}
            video_id = compact(details.get("videoId") or resource.get("videoId"), 64)
            title = compact(snip.get("title"), 180)
            owner = compact(snip.get("videoOwnerChannelTitle") or snip.get("channelTitle"), 160)
            if video_id or title:
                liked.append({"video_id": video_id, "title": title, "channel": owner})

    subscriptions_meta["synced_count"] = len(subscriptions)
    playlists_meta["synced_count"] = len(playlists)
    likes_meta["synced_count"] = len(liked)
    for meta in (subscriptions_meta, playlists_meta, likes_meta):
        total = optional_nonnegative_int(meta.get("api_total"))
        synced_count = int(meta.get("synced_count", 0) or 0)
        if total is not None and synced_count < total:
            meta["complete"] = False
        if "termination" not in meta or not compact(meta.get("termination"), 24):
            if total is not None and synced_count < total:
                meta["termination"] = "cap" if synced_count >= int(meta.get("cap", 0) or 0) else "exhausted"
            else:
                meta["termination"] = "exhausted"
        meta.setdefault("exhausted", meta.get("termination") == "exhausted")
        meta.setdefault("truncated_by_cap", meta.get("termination") == "cap")
        if "reported_gap" not in meta:
            meta["reported_gap"] = max(0, total - synced_count) if meta.get("exhausted") and total is not None else 0
        meta.setdefault("count_consistent", int(meta.get("reported_gap", 0) or 0) == 0)
        meta.setdefault("warning", "")
    source_meta = {
        "subscriptions": subscriptions_meta,
        "playlists": playlists_meta,
        "liked_videos": likes_meta,
    }
    now = int(time.time())
    complete = all(meta.get("status") == "ok" for meta in source_meta.values())
    previous_sync = previous.get("sync") if isinstance(previous.get("sync"), dict) else {}
    last_success = now if complete else int(previous_sync.get("last_success_at", previous_sync.get("last_complete_at", previous.get("synced_at", 0))) or 0)
    snapshot = {
        "schema": 2,
        "synced_at": now,
        "channel": {
            "id": compact(channel.get("id"), 128),
            "title": compact(snippet.get("title"), 160),
        },
        "subscriptions": subscriptions,
        "playlists": playlists,
        "liked_videos": liked,
        "counts": {
            "subscriptions": {
                "synced": len(subscriptions), "api_total": subscriptions_meta.get("api_total"),
                "complete": bool(subscriptions_meta.get("complete")), "cap": SUBSCRIPTIONS_CAP,
                "count_consistent": bool(subscriptions_meta.get("count_consistent", True)),
                "reported_gap": int(subscriptions_meta.get("reported_gap", 0) or 0),
                "termination": compact(subscriptions_meta.get("termination"), 24),
                "truncated_by_cap": bool(subscriptions_meta.get("truncated_by_cap", False)),
            },
            "playlists": {
                "synced": len(playlists), "api_total": playlists_meta.get("api_total"),
                "complete": bool(playlists_meta.get("complete")), "cap": PLAYLISTS_CAP,
                "count_consistent": bool(playlists_meta.get("count_consistent", True)),
                "reported_gap": int(playlists_meta.get("reported_gap", 0) or 0),
                "termination": compact(playlists_meta.get("termination"), 24),
                "truncated_by_cap": bool(playlists_meta.get("truncated_by_cap", False)),
            },
            "liked_videos": {
                "synced": len(liked), "api_total": likes_meta.get("api_total"),
                "complete": bool(likes_meta.get("complete")), "cap": LIKED_VIDEOS_CAP,
                "count_consistent": bool(likes_meta.get("count_consistent", True)),
                "reported_gap": int(likes_meta.get("reported_gap", 0) or 0),
                "termination": compact(likes_meta.get("termination"), 24),
                "truncated_by_cap": bool(likes_meta.get("truncated_by_cap", False)),
            },
        },
        "sync": {
            "status": "ok" if complete else "partial",
            "last_attempt_at": now,
            "last_success_at": last_success,
            "sources": source_meta,
        },
    }
    atomic_json(ACCOUNT_PATH, snapshot)
    return snapshot


def local_context() -> dict[str, Any]:
    data = read_json(LOCAL_PATH, {})
    if not isinstance(data, dict):
        data = {}
    data.setdefault("schema", 1)
    data.setdefault("searches", [])
    data.setdefault("channels", {})
    data.setdefault("videos", {})
    return data


def record(kind: str, value: str, video_id: str, title: str, channel: str) -> dict[str, Any]:
    data = local_context()
    now = int(time.time())
    kind = compact(kind, 32).lower()
    value = compact(value, 180)
    title = compact(title, 180)
    channel = compact(channel, 160)
    video_id = compact(video_id, 64)
    if kind == "search" and value:
        entries = [item for item in data["searches"] if isinstance(item, dict) and item.get("value") != value]
        entries.insert(0, {"value": value, "timestamp": now})
        data["searches"] = entries[:40]
    elif kind in {"play", "queue"}:
        if channel:
            channels = data["channels"] if isinstance(data.get("channels"), dict) else {}
            entry = channels.get(channel, {"plays": 0, "queues": 0, "last": 0})
            entry["plays"] = int(entry.get("plays", 0)) + (1 if kind == "play" else 0)
            entry["queues"] = int(entry.get("queues", 0)) + (1 if kind == "queue" else 0)
            entry["last"] = now
            channels[channel] = entry
            if len(channels) > 120:
                channels = dict(sorted(channels.items(), key=lambda kv: int(kv[1].get("last", 0)), reverse=True)[:120])
            data["channels"] = channels
        if video_id:
            videos = data["videos"] if isinstance(data.get("videos"), dict) else {}
            entry = videos.get(video_id, {"title": title, "channel": channel, "plays": 0, "queues": 0, "last": 0})
            entry["title"] = title or entry.get("title", "")
            entry["channel"] = channel or entry.get("channel", "")
            entry["plays"] = int(entry.get("plays", 0)) + (1 if kind == "play" else 0)
            entry["queues"] = int(entry.get("queues", 0)) + (1 if kind == "queue" else 0)
            entry["last"] = now
            videos[video_id] = entry
            if len(videos) > 160:
                videos = dict(sorted(videos.items(), key=lambda kv: int(kv[1].get("last", 0)), reverse=True)[:160])
            data["videos"] = videos
    data["updated_at"] = now
    atomic_json(LOCAL_PATH, data)
    return data


def normalized_count(account: dict[str, Any], name: str, items: list[Any], cap: int) -> dict[str, Any]:
    counts = account.get("counts") if isinstance(account.get("counts"), dict) else {}
    raw = counts.get(name) if isinstance(counts.get(name), dict) else {}
    sync = account.get("sync") if isinstance(account.get("sync"), dict) else {}
    sources = sync.get("sources") if isinstance(sync.get("sources"), dict) else {}
    source = sources.get(name) if isinstance(sources.get(name), dict) else {}
    synced = optional_nonnegative_int(raw.get("synced"))
    if synced is None:
        synced = len(items)
    api_total = optional_nonnegative_int(raw.get("api_total"))
    if api_total is None:
        api_total = optional_nonnegative_int(source.get("api_total"))
    resolved_cap = int(raw.get("cap", source.get("cap", cap)) or cap) if raw or source else cap
    termination = compact(raw.get("termination") or source.get("termination"), 24)
    if not termination and api_total is not None and synced < api_total:
        termination = "cap" if synced >= resolved_cap else "exhausted"
    truncated_by_cap = bool(raw.get("truncated_by_cap", source.get("truncated_by_cap", termination == "cap")))
    exhausted = termination == "exhausted"
    reported_gap = optional_nonnegative_int(raw.get("reported_gap"))
    if reported_gap is None:
        reported_gap = optional_nonnegative_int(source.get("reported_gap"))
    if reported_gap is None:
        reported_gap = max(0, api_total - synced) if exhausted and api_total is not None else 0
    count_consistent = bool(raw.get("count_consistent", source.get("count_consistent", reported_gap == 0)))
    complete = bool(raw.get("complete", source.get("complete", False))) if raw or source else False
    if api_total is not None and synced >= api_total:
        complete = True
        count_consistent = True
        reported_gap = 0
    if reported_gap > 0:
        complete = False
        count_consistent = False
    return {
        "synced": synced,
        "api_total": api_total,
        "complete": complete,
        "cap": resolved_cap,
        "count_consistent": count_consistent,
        "reported_gap": reported_gap,
        "termination": termination,
        "truncated_by_cap": truncated_by_cap,
    }


def snapshot() -> dict[str, Any]:
    account = read_json(ACCOUNT_PATH, {})
    if not isinstance(account, dict):
        account = {}
    local = local_context()
    configured = CLIENT_PATH.is_file()
    connected = TOKEN_PATH.is_file() and bool(read_json(TOKEN_PATH, {}).get("refresh_token"))
    subscriptions = account.get("subscriptions", []) if isinstance(account.get("subscriptions"), list) else []
    liked = account.get("liked_videos", []) if isinstance(account.get("liked_videos"), list) else []
    playlists = account.get("playlists", []) if isinstance(account.get("playlists"), list) else []
    sub_count = normalized_count(account, "subscriptions", subscriptions, SUBSCRIPTIONS_CAP)
    playlist_count = normalized_count(account, "playlists", playlists, PLAYLISTS_CAP)
    liked_count = normalized_count(account, "liked_videos", liked, LIKED_VIDEOS_CAP)
    subscribed_names = [compact(item.get("title"), 160).lower() for item in subscriptions if isinstance(item, dict) and item.get("title")]
    liked_channels: dict[str, int] = {}
    for item in liked:
        if not isinstance(item, dict):
            continue
        channel = compact(item.get("channel"), 160).lower()
        if channel:
            liked_channels[channel] = liked_channels.get(channel, 0) + 1
    local_channels: dict[str, int] = {}
    channels = local.get("channels", {}) if isinstance(local.get("channels"), dict) else {}
    for name, info in channels.items():
        if not isinstance(info, dict):
            continue
        score = int(info.get("plays", 0)) * 3 + int(info.get("queues", 0))
        if score > 0:
            local_channels[compact(name, 160).lower()] = score
    sync = account.get("sync") if isinstance(account.get("sync"), dict) else {}
    return {
        "ok": True,
        "configured": configured,
        "connected": connected,
        "client_path": str(CLIENT_PATH),
        "schema": int(account.get("schema", 1) or 1),
        "synced_at": int(account.get("synced_at", 0) or 0),
        "channel": account.get("channel", {}),
        "subscriptions": subscriptions,
        "playlists": playlists,
        "liked_videos": liked,
        "subscription_count": sub_count["synced"],
        "playlist_count": playlist_count["synced"],
        "liked_count": liked_count["synced"],
        "subscription_total": sub_count["api_total"],
        "playlist_total": playlist_count["api_total"],
        "liked_total": liked_count["api_total"],
        "counts": {
            "subscriptions": sub_count,
            "playlists": playlist_count,
            "liked_videos": liked_count,
        },
        "sync": sync,
        "affinity": {
            "subscriptions": subscribed_names,
            "liked_channels": liked_channels,
            "local_channels": local_channels,
        },
        "local": {
            "searches": local.get("searches", [])[:12],
            "tracked_channels": len(channels),
            "tracked_videos": len(local.get("videos", {})) if isinstance(local.get("videos"), dict) else 0,
        },
    }


def count_message(label: str, info: dict[str, Any]) -> str:
    synced = int(info.get("synced", 0) or 0)
    total = optional_nonnegative_int(info.get("api_total"))
    if total is None:
        return f"{synced} {label} cached"
    if bool(info.get("complete")) or synced >= total:
        return f"{total} {label}"
    if info.get("count_consistent") is False and compact(info.get("termination"), 24) == "exhausted":
        return f"{synced} {label} returned · API reports {total}"
    return f"{synced}/{total} {label} cached"


def sync_message(payload: dict[str, Any]) -> str:
    counts = payload.get("counts") if isinstance(payload.get("counts"), dict) else {}
    subscriptions = counts.get("subscriptions") if isinstance(counts.get("subscriptions"), dict) else {}
    status = payload.get("sync") if isinstance(payload.get("sync"), dict) else {}
    prefix = "Partially synced" if status.get("status") == "partial" else "Synced"
    return f"{prefix} · {count_message('subscriptions', subscriptions)}"


def disconnect() -> None:
    TOKEN_PATH.unlink(missing_ok=True)
    ACCOUNT_PATH.unlink(missing_ok=True)
    AUTH_STATE_PATH.unlink(missing_ok=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status")
    sub.add_parser("snapshot")
    sub.add_parser("authorize")
    sub.add_parser("authorize-start")
    worker = sub.add_parser("authorize-worker")
    worker.add_argument("--launch-id", required=True)
    sub.add_parser("auth-status")
    sub.add_parser("sync")
    sub.add_parser("disconnect")
    rec = sub.add_parser("record")
    rec.add_argument("--kind", required=True, choices=["search", "play", "queue"])
    rec.add_argument("--value", default="")
    rec.add_argument("--video-id", default="")
    rec.add_argument("--title", default="")
    rec.add_argument("--channel", default="")
    args = parser.parse_args(argv)

    try:
        if args.command in {"status", "snapshot"}:
            return emit(snapshot())
        if args.command == "authorize-start":
            payload = start_authorization()
            return emit(payload, 0 if payload.get("ok") else 1)
        if args.command == "auth-status":
            payload = auth_status()
            return emit(payload, 0 if payload.get("ok") else 1)
        if args.command == "authorize-worker":
            return authorization_worker(args.launch_id)
        if args.command == "authorize":
            authorize()
            synced = sync_account()
            AUTH_STATE_PATH.unlink(missing_ok=True)
            payload = snapshot()
            payload["message"] = "Connected · " + sync_message(payload)
            return emit(payload)
        if args.command == "sync":
            synced = sync_account()
            payload = snapshot()
            payload["message"] = sync_message(payload)
            return emit(payload)
        if args.command == "record":
            record(args.kind, args.value, args.video_id, args.title, args.channel)
            return emit({"ok": True})
        if args.command == "disconnect":
            disconnect()
            return emit({"ok": True, "connected": False, "message": "YouTube context disconnected"})
    except Exception as exc:  # user-facing helper; keep one concise JSON failure contract
        return emit({"ok": False, "error": compact(exc, 260), "configured": CLIENT_PATH.is_file()}, 1)
    return emit({"ok": False, "error": "Unknown command"}, 2)


if __name__ == "__main__":
    raise SystemExit(main())
