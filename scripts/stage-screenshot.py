#!/usr/bin/env python3
"""Collective modal-shell screenshot dispatcher.

Stage and ordinary module/Search drawers can own Exclusive layer-shell keyboard
focus, which suppresses compositor-global Print bindings. This helper routes the
shell-captured Print key to the appropriate compositor screenshot path.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

SUPPORTED = {"halley", "hyprland", "niri", "scroll", "triad"}


def normalize_backend(value: str | None) -> str:
    text = (value or "").strip().lower()
    if "halley" in text:
        return "halley"
    if "triad" in text:
        return "triad"
    if "hypr" in text:
        return "hyprland"
    if "niri" in text:
        return "niri"
    if "scroll" in text:
        return "scroll"
    if "river" in text and os.environ.get("TRIAD_SESSION_ID"):
        return "triad"
    return text or "unknown"


def detect_backend() -> str:
    current = os.environ.get("XDG_CURRENT_DESKTOP", "")
    session = os.environ.get("XDG_SESSION_DESKTOP", "")
    return normalize_backend(f"{current};{session}")


def plan_for(backend: str) -> dict[str, object]:
    backend = normalize_backend(backend)
    if backend == "halley":
        return {
            "backend": backend,
            "engine": "halley-native-menu",
            "command": ["halleyctl", "capture", "menu"],
        }
    if backend == "niri":
        return {
            "backend": backend,
            "engine": "niri-native-ui",
            "command": ["niri", "msg", "action", "screenshot"],
        }
    if backend in {"hyprland", "scroll", "triad"}:
        return {
            "backend": backend,
            "engine": "grim-slurp-region",
            "selector": ["slurp"],
            "capture": ["grim", "-g", "<geometry>", "<path>"],
        }
    return {
        "backend": backend,
        "engine": "unsupported",
    }


def require(command: str) -> str:
    path = shutil.which(command)
    if not path:
        raise RuntimeError(f"required screenshot tool is missing: {command}")
    return path


def screenshot_path() -> Path:
    directory = Path.home() / "Pictures" / "Screenshots"
    directory.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S-%f")[:-3]
    return directory / f"collective-stage-screenshot-{stamp}.png"


def capture_halley() -> int:
    halleyctl = require("halleyctl")
    return subprocess.run([halleyctl, "capture", "menu"], check=False).returncode


def capture_niri() -> int:
    niri = require("niri")
    return subprocess.run([niri, "msg", "action", "screenshot"], check=False).returncode


def capture_region() -> int:
    slurp = require("slurp")
    grim = require("grim")
    selection = subprocess.run(
        [slurp],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    # slurp exits non-zero when the user cancels. Cancellation is not a shell error.
    if selection.returncode != 0:
        return 0 if not selection.stdout.strip() else selection.returncode
    geometry = selection.stdout.strip()
    if not geometry:
        return 0
    destination = screenshot_path()
    result = subprocess.run([grim, "-g", geometry, str(destination)], check=False)
    if result.returncode == 0:
        print(f"saved: {destination}")
    return result.returncode


def main() -> int:
    parser = argparse.ArgumentParser(description="Collective modal-shell screenshot dispatcher")
    parser.add_argument("--backend", default=None, help="Compositor name supplied by CompositorState")
    parser.add_argument("--dry-run", action="store_true", help="Print the selected capture plan without executing it")
    args = parser.parse_args()

    backend = normalize_backend(args.backend) if args.backend else detect_backend()
    plan = plan_for(backend)
    if args.dry_run:
        print(json.dumps(plan, sort_keys=True))
        return 0 if backend in SUPPORTED else 2

    if backend == "halley":
        return capture_halley()
    if backend == "niri":
        return capture_niri()
    if backend in {"hyprland", "scroll", "triad"}:
        return capture_region()
    raise RuntimeError(f"unsupported Collective screenshot compositor: {backend}")


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except RuntimeError as exc:
        print(f"collective-screenshot: {exc}", file=sys.stderr)
        raise SystemExit(1)
