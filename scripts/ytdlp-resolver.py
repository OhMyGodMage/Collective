#!/usr/bin/env python3
"""Collective's yt-dlp-compatible resolver wrapper.

The mpv ytdl hook invokes this file as though it were yt-dlp. For YouTube URLs
we try the logged-out PO-token path first. If YouTube explicitly returns its
LOGIN_REQUIRED / bot-confirmation challenge, we retry once with the dedicated
Collective YouTube browser profile. Other resolver failures are returned as-is;
Collective does not expose account cookies unnecessarily.

No cookies or credentials are copied into Collective. The configured Firefox-
format browser profile is read locally by yt-dlp only during the authenticated
fallback.
"""
from __future__ import annotations

import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from typing import Any
from urllib.parse import urlparse

CONFIG_DEFAULT = Path.home() / ".config" / "collective" / "youtube-resolver.json"
CACHE_ROOT = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "collective"
STATE_DEFAULT = CACHE_ROOT / "youtube-resolver-state.json"
LOCK_DEFAULT = CACHE_ROOT / "youtube-resolver.lock"

LOGIN_MARKERS = (
    "sign in to confirm you’re not a bot",
    "sign in to confirm you're not a bot",
    "login_required",
    "use --cookies-from-browser",
)


def fail(message: str, code: int = 2) -> int:
    print(f"[collective-youtube] {message}", file=sys.stderr)
    return code


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise RuntimeError(f"resolver configuration is missing: {path}")
    except (OSError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"resolver configuration is unreadable: {exc}") from exc
    if not isinstance(value, dict):
        raise RuntimeError("resolver configuration must be a JSON object")
    return value


def youtube_url_from_args(args: list[str]) -> str:
    # mpv's ytdl hook terminates options with `--`, followed by exactly one URL.
    # Keep a conservative fallback for direct/manual wrapper invocations.
    if "--" in args:
        index = len(args) - 1 - args[::-1].index("--")
        if index + 1 < len(args):
            return args[index + 1]
    for value in reversed(args):
        if value.startswith(("http://", "https://")):
            return value
    return ""


def is_youtube_url(value: str) -> bool:
    try:
        host = (urlparse(value).hostname or "").lower().rstrip(".")
    except ValueError:
        return False
    return host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com")


def login_required(stderr: str) -> bool:
    lowered = stderr.lower()
    return any(marker in lowered for marker in LOGIN_MARKERS)


def read_state(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (FileNotFoundError, OSError, json.JSONDecodeError):
        return {}


def write_state(path: Path, value: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    temp = Path(temp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(value, handle, sort_keys=True)
            handle.write("\n")
        os.chmod(temp, 0o600)
        os.replace(temp, path)
    finally:
        if temp.exists():
            temp.unlink()


def run_resolver(command: list[str], timeout_seconds: float) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=max(5.0, timeout_seconds),
            check=False,
        )
    except subprocess.TimeoutExpired as exc:
        stdout = exc.stdout or b""
        stderr = (exc.stderr or b"") + b"\n[collective-youtube] resolver timed out"
        return subprocess.CompletedProcess(command, 124, stdout=stdout, stderr=stderr)


def emit(proc: subprocess.CompletedProcess[bytes], *, prefix: str = "") -> int:
    if proc.stdout:
        sys.stdout.buffer.write(proc.stdout)
        sys.stdout.buffer.flush()
    if prefix:
        print(prefix, file=sys.stderr)
    if proc.stderr:
        sys.stderr.buffer.write(proc.stderr)
        if not proc.stderr.endswith(b"\n"):
            sys.stderr.buffer.write(b"\n")
        sys.stderr.buffer.flush()
    return int(proc.returncode)


def validated_config() -> dict[str, Any]:
    config_path = Path(os.environ.get("COLLECTIVE_YOUTUBE_RESOLVER_CONFIG", CONFIG_DEFAULT)).expanduser()
    config = load_json(config_path)

    provider_root = Path(str(config.get("provider_root", ""))).expanduser()
    auth_profile = Path(str(config.get("auth_profile", ""))).expanduser()
    browser = str(config.get("browser", "firefox") or "firefox").strip()
    yt_dlp = Path(str(config.get("yt_dlp", "/usr/bin/yt-dlp"))).expanduser()

    if not yt_dlp.is_file() or not os.access(yt_dlp, os.X_OK):
        raise RuntimeError(f"yt-dlp executable is unavailable: {yt_dlp}")
    if not (provider_root / "plugin" / "yt_dlp_plugins").is_dir():
        raise RuntimeError(f"PO-token plugin is unavailable: {provider_root}")
    if not (provider_root / "server" / "src" / "generate_once.ts").is_file():
        raise RuntimeError(f"PO-token generator is unavailable: {provider_root}")
    if not (provider_root / "server" / "node_modules").is_dir():
        raise RuntimeError(f"PO-token runtime dependencies are unavailable: {provider_root}")
    # The authenticated profile is intentionally validated only if anonymous
    # YouTube resolution actually requires fallback. Anonymous playback must
    # remain usable if the secondary profile is temporarily unavailable.
    if browser != "firefox":
        raise RuntimeError("Collective currently supports Firefox-format browser profiles only")

    config["provider_root"] = str(provider_root)
    config["auth_profile"] = str(auth_profile)
    config["browser"] = browser
    config["yt_dlp"] = str(yt_dlp)
    return config


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    try:
        config = validated_config()
    except RuntimeError as exc:
        return fail(str(exc))

    yt_dlp = config["yt_dlp"]
    url = youtube_url_from_args(args)
    if not is_youtube_url(url):
        # Preserve mpv's normal yt-dlp behavior for non-YouTube URLs without
        # attaching the YouTube profile or provider to unrelated services.
        return emit(run_resolver([yt_dlp, "--ignore-config", *args], float(config.get("timeout_seconds", 40))))

    provider_root = config["provider_root"]
    profile = config["auth_profile"]
    browser = config["browser"]
    timeout_seconds = float(config.get("timeout_seconds", 40))
    cooldown_seconds = max(0, int(config.get("anonymous_cooldown_seconds", 900)))

    common = [
        yt_dlp,
        "--ignore-config",
        "--plugin-dirs", provider_root,
        "--extractor-args", "youtube:player-client=mweb",
        "--extractor-args", f"youtubepot-bgutilscript:server_home={provider_root}/server",
    ]

    state_path = Path(os.environ.get("COLLECTIVE_YOUTUBE_RESOLVER_STATE", STATE_DEFAULT)).expanduser()
    lock_path = Path(os.environ.get("COLLECTIVE_YOUTUBE_RESOLVER_LOCK", LOCK_DEFAULT)).expanduser()
    lock_path.parent.mkdir(parents=True, exist_ok=True)

    # One resolver at a time prevents rapid Stage source changes from starting
    # concurrent YouTube challenge/cookie extraction jobs.
    with lock_path.open("a+b") as lock:
        fcntl.flock(lock.fileno(), fcntl.LOCK_EX)

        now = int(time.time())
        state = read_state(state_path)
        blocked_until = int(state.get("anonymous_blocked_until", 0) or 0)

        if now >= blocked_until:
            anonymous = run_resolver([*common, *args], timeout_seconds)
            if anonymous.returncode == 0:
                if blocked_until:
                    write_state(state_path, {"anonymous_blocked_until": 0})
                return emit(anonymous)

            anonymous_stderr = anonymous.stderr.decode("utf-8", errors="replace")
            if not login_required(anonymous_stderr):
                return emit(anonymous)

            blocked_until = now + cooldown_seconds
            write_state(state_path, {
                "anonymous_blocked_until": blocked_until,
                "reason": "youtube_login_required",
            })

        if not (Path(profile) / "cookies.sqlite").is_file():
            return fail(f"authenticated browser profile is unavailable: {profile}", 3)

        authenticated = run_resolver([
            *common,
            "--cookies-from-browser", f"{browser}:{profile}",
            *args,
        ], timeout_seconds)
        if authenticated.returncode == 0:
            return emit(authenticated)

        auth_stderr = authenticated.stderr.decode("utf-8", errors="replace")
        if login_required(auth_stderr):
            prefix = "[collective-youtube] authenticated playback profile was rejected by YouTube"
        else:
            prefix = "[collective-youtube] authenticated YouTube fallback failed"
        return emit(authenticated, prefix=prefix)


if __name__ == "__main__":
    raise SystemExit(main())
