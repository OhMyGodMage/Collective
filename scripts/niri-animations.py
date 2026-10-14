#!/usr/bin/env python3
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

HOME = Path.home()
NIRI = HOME / ".config/niri"
MAIN = NIRI / "config.kdl"
ROOT = NIRI / "animations/collective"
LIBRARY = ROOT / "library"
ACTIVE = ROOT / "active.kdl"
BASELINE = ROOT / "baseline.kdl"
PREVIOUS = ROOT / ".preview-previous.kdl"
STATE = ROOT / "state.json"
MANIFEST = ROOT / "manifest.json"
EVALUATIONS = HOME / ".config/collective/animation-lab.json"
SOURCE_REVISION = "aa26f4e157b818630cb281f6e1968b641c079d69"
ALLOWED_QUALIFICATIONS = {"experimental", "tested", "qualified", "rejected"}


def fail(message, code=1):
    print(json.dumps({"ok": False, "error": str(message)}))
    raise SystemExit(code)


def load_json(path, fallback):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return fallback


def atomic_write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp-{os.getpid()}-{uuid.uuid4().hex[:8]}")
    with tmp.open("wb") as handle:
        handle.write(data)
        handle.flush()
        os.fsync(handle.fileno())
    os.replace(tmp, path)


def save_json(path, data):
    atomic_write(path, (json.dumps(data, indent=2, sort_keys=True) + "\n").encode())


def digest_bytes(data):
    return hashlib.sha256(data).hexdigest()


def digest(path):
    return digest_bytes(path.read_bytes()) if path.is_file() else ""


def run(cmd, timeout=10):
    return subprocess.run(cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)


def niri_version():
    try:
        result = run(["niri", "--version"], 4)
        return (result.stdout or result.stderr).strip()
    except Exception:
        return "unknown"


def profile_path(name):
    if name == "baseline":
        return BASELINE
    path = LIBRARY / f"{name}.kdl"
    return path


def manifest():
    data = load_json(MANIFEST, {"profiles": []})
    return data if isinstance(data, dict) else {"profiles": []}


def evaluations():
    data = load_json(EVALUATIONS, {"version": 1, "profiles": {}})
    if not isinstance(data, dict) or not isinstance(data.get("profiles"), dict):
        return {"version": 1, "profiles": {}}
    return data


def profile_record(name):
    for item in manifest().get("profiles", []):
        if item.get("id") == name:
            return item
    return None


def all_profiles():
    evals = evaluations().get("profiles", {})
    result = []
    for raw in manifest().get("profiles", []):
        item = dict(raw)
        record = evals.get(item.get("id"), {})
        if item.get("id") == "baseline":
            item["status"] = "qualified"
        else:
            item["status"] = str(record.get("status", item.get("status", "experimental")))
        if record:
            item["evaluation"] = record
        result.append(item)
    return result


def validate_tree_with(candidate_bytes):
    if not MAIN.is_file():
        return False, "Niri config missing"
    parent = NIRI.parent
    with tempfile.TemporaryDirectory(prefix=".collective-niri-validate-", dir=parent) as td:
        staged = Path(td) / "niri"
        shutil.copytree(NIRI, staged, symlinks=True, ignore=shutil.ignore_patterns(".collective-niri-validate-*"))
        active = staged / "animations/collective/active.kdl"
        atomic_write(active, candidate_bytes)
        result = run(["niri", "validate", "-c", str(staged / "config.kdl")], 12)
        text = ((result.stderr or "") + "\n" + (result.stdout or "")).strip()
        return result.returncode == 0, text[-2400:]


def touch_main():
    os.utime(MAIN, None)


def expected_active_name(state):
    if state.get("mode") == "preview" and state.get("preview"):
        return state.get("preview")
    return state.get("current", "baseline")


def drift_for(state):
    expected = profile_path(expected_active_name(state))
    if not ACTIVE.is_file() or not expected.is_file():
        return True
    return digest(ACTIVE) != digest(expected)


def validate_live():
    result = run(["niri", "validate", "-c", str(MAIN)], 10)
    return result.returncode == 0


def restore_preview(state=None, token=None):
    state = state or load_json(STATE, {"current": "baseline", "mode": "applied"})
    if state.get("mode") != "preview":
        return state
    if token is not None and str(state.get("token", "")) != str(token):
        return state
    previous_name = str(state.get("previous", state.get("current", "baseline")))
    if PREVIOUS.is_file():
        previous_bytes = PREVIOUS.read_bytes()
    else:
        previous = profile_path(previous_name)
        if not previous.is_file():
            raise RuntimeError("preview rollback source is missing")
        previous_bytes = previous.read_bytes()
    ok, detail = validate_tree_with(previous_bytes)
    if not ok:
        raise RuntimeError("preview rollback failed Niri validation: " + detail)
    atomic_write(ACTIVE, previous_bytes)
    touch_main()
    next_state = {
        "version": 1,
        "mode": "applied",
        "current": previous_name,
        "updatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
    }
    save_json(STATE, next_state)
    try:
        PREVIOUS.unlink()
    except FileNotFoundError:
        pass
    return next_state


def snapshot(message=""):
    state = load_json(STATE, {"version": 1, "mode": "applied", "current": "baseline"})
    if state.get("mode") == "preview":
        expires = float(state.get("expiresAt", 0))
        if expires and expires <= time.time():
            try:
                state = restore_preview(state)
            except Exception:
                pass
    preview_active = state.get("mode") == "preview"
    remaining = max(0, int(round(float(state.get("expiresAt", 0)) - time.time()))) if preview_active else 0
    return {
        "ok": True,
        "message": message,
        "current": str(state.get("current", "baseline")),
        "preview": str(state.get("preview", "")) if preview_active else "",
        "previewActive": preview_active,
        "previewRemaining": remaining,
        "configValid": validate_live(),
        "rollbackReady": BASELINE.is_file() and (not preview_active or PREVIOUS.is_file()),
        "drift": drift_for(state),
        "niriVersion": niri_version(),
        "sourceRevision": str(manifest().get("libraryRevision", SOURCE_REVISION)),
        "profiles": all_profiles(),
    }


def require_profile(name):
    record = profile_record(name)
    path = profile_path(name)
    if not record or not path.is_file():
        raise RuntimeError(f"unknown animation profile: {name}")
    if record.get("valid") is False:
        raise RuntimeError(f"{name} is installed but not compatible with the Niri version validated during Collective v4.0 validation")
    return record, path


def watchdog(token, seconds):
    time.sleep(max(1, seconds))
    state = load_json(STATE, {})
    if state.get("mode") == "preview" and str(state.get("token", "")) == token:
        try:
            restore_preview(state, token)
        except Exception:
            pass


def do_preview(name, seconds):
    state = load_json(STATE, {"version": 1, "mode": "applied", "current": "baseline"})
    if state.get("mode") == "preview":
        state = restore_preview(state)
    if drift_for(state):
        raise RuntimeError("active Niri animation include changed outside Collective Lab; no mutation performed")
    _, path = require_profile(name)
    candidate = path.read_bytes()
    ok, detail = validate_tree_with(candidate)
    if not ok:
        raise RuntimeError("candidate failed Niri validation: " + detail)
    atomic_write(PREVIOUS, ACTIVE.read_bytes())
    token = uuid.uuid4().hex
    next_state = {
        "version": 1,
        "mode": "preview",
        "current": str(state.get("current", "baseline")),
        "previous": str(state.get("current", "baseline")),
        "preview": name,
        "token": token,
        "expiresAt": time.time() + seconds,
        "updatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
    }
    save_json(STATE, next_state)
    try:
        atomic_write(ACTIVE, candidate)
        touch_main()
    except Exception:
        restore_preview(next_state, token)
        raise
    subprocess.Popen(
        [sys.executable, str(Path(__file__).resolve()), "_watchdog", token, str(seconds)],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    return snapshot(f"Previewing {name} for {seconds} seconds")


def do_apply(name):
    state = load_json(STATE, {"version": 1, "mode": "applied", "current": "baseline"})
    _, path = require_profile(name)
    candidate = path.read_bytes()
    ok, detail = validate_tree_with(candidate)
    if not ok:
        raise RuntimeError("candidate failed Niri validation: " + detail)
    if state.get("mode") == "preview" and state.get("preview") == name and digest(ACTIVE) == digest(path):
        next_state = {
            "version": 1,
            "mode": "applied",
            "current": name,
            "updatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        }
        save_json(STATE, next_state)
        try:
            PREVIOUS.unlink()
        except FileNotFoundError:
            pass
        return snapshot(f"Applied {name}")
    if state.get("mode") == "preview":
        state = restore_preview(state)
    if drift_for(state):
        raise RuntimeError("active Niri animation include changed outside Collective Lab; no mutation performed")
    atomic_write(ACTIVE, candidate)
    touch_main()
    save_json(STATE, {
        "version": 1,
        "mode": "applied",
        "current": name,
        "updatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
    })
    return snapshot(f"Applied {name}")


def do_qualify(name, status):
    if name == "baseline":
        raise RuntimeError("Collective Baseline qualification is fixed")
    record, _ = require_profile(name)
    if status not in ALLOWED_QUALIFICATIONS:
        raise RuntimeError("invalid qualification state")
    data = evaluations()
    data["profiles"][name] = {
        "status": status,
        "testedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        "niriVersion": niri_version(),
        "shellVersion": "4.0.1",
        "source": str(record.get("source", "")),
        "sourceRevision": str(record.get("sourceRevision", SOURCE_REVISION)),
        "license": str(record.get("license", "")),
    }
    save_json(EVALUATIONS, data)
    return snapshot(f"{name} marked {status}")


def do_test_window():
    command = shutil.which("footclient") or shutil.which("foot")
    if not command:
        raise RuntimeError("Foot/footclient is unavailable")
    args = [command, "-a", "collective-animation-test", "-T", "Collective Animation Test",
            "sh", "-lc", "printf '\\n  Collective Animation Lab\\n  Open / hold / close test\\n\\n'; sleep 1.8"]
    subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return snapshot("Opened disposable animation test window")


def do_recheck_library():
    data = manifest()
    changed = False
    for item in data.get("profiles", []):
        path = profile_path(str(item.get("id")))
        if not path.is_file():
            item["valid"] = False
            item["validation"] = "missing file"
            changed = True
            continue
        ok, detail = validate_tree_with(path.read_bytes())
        item["valid"] = ok
        item["validation"] = "" if ok else detail[-800:]
        changed = True
    data["validatedWith"] = niri_version()
    data["validatedAt"] = dt.datetime.now(dt.timezone.utc).isoformat()
    if changed:
        save_json(MANIFEST, data)
    return snapshot("Rechecked animation library compatibility")


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status")
    p = sub.add_parser("preview"); p.add_argument("name"); p.add_argument("--seconds", type=int, default=20)
    p = sub.add_parser("apply"); p.add_argument("name")
    sub.add_parser("revert-preview")
    sub.add_parser("test-window")
    p = sub.add_parser("qualify"); p.add_argument("name"); p.add_argument("status")
    sub.add_parser("recheck-library")
    p = sub.add_parser("_watchdog"); p.add_argument("token"); p.add_argument("seconds", type=int)
    args = parser.parse_args()
    try:
        if args.command == "_watchdog":
            watchdog(args.token, args.seconds)
            return
        if not ROOT.is_dir() or not ACTIVE.is_file() or not BASELINE.is_file() or not MANIFEST.is_file():
            raise RuntimeError("Collective v4 animation runtime is not initialized")
        if args.command == "status": result = snapshot()
        elif args.command == "preview": result = do_preview(args.name, max(5, min(120, args.seconds)))
        elif args.command == "apply": result = do_apply(args.name)
        elif args.command == "revert-preview":
            state = load_json(STATE, {"current": "baseline", "mode": "applied"})
            if state.get("mode") == "preview": restore_preview(state)
            result = snapshot("Saved animation restored")
        elif args.command == "test-window": result = do_test_window()
        elif args.command == "qualify": result = do_qualify(args.name, args.status)
        elif args.command == "recheck-library": result = do_recheck_library()
        else: raise RuntimeError("unsupported command")
        print(json.dumps(result))
    except Exception as exc:
        fail(exc)

if __name__ == "__main__":
    main()
