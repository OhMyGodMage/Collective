#!/usr/bin/env python3
"""Add missing defaults to existing Collective settings without repeating legacy migrations."""
import json
import math
import sys
from pathlib import Path


def validate(value, template, path="settings"):
    if isinstance(template, dict):
        if not isinstance(value, dict):
            raise ValueError(f"{path} must be an object")
        if path in ("settings.workspaces.labels", "settings.workspaces.icons"):
            limit = 32 if path.endswith("labels") else 8
            if any(not isinstance(item, str) or len(item) > limit for item in value.values()):
                raise ValueError(f"{path} values must be strings of at most {limit} characters")
        for key in value.keys() & template.keys():
            validate(value[key], template[key], f"{path}.{key}")
    elif isinstance(template, bool):
        if not isinstance(value, bool):
            raise ValueError(f"{path} must be true or false")
    elif isinstance(template, (int, float)):
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
            raise ValueError(f"{path} must be a finite number")
    elif isinstance(template, str):
        if not isinstance(value, str):
            raise ValueError(f"{path} must be a string")
    elif isinstance(template, list):
        if not isinstance(value, list) or any(not isinstance(item, str) or not item.strip() for item in value):
            raise ValueError(f"{path} must be a list of nonempty strings")


def merge(defaults, current):
    result = dict(defaults)
    for key, value in current.items():
        result[key] = merge(result[key], value) if isinstance(result.get(key), dict) and isinstance(value, dict) else value
    return result


def main():
    if len(sys.argv) != 4:
        raise ValueError("usage: merge-settings.py DEFAULT CURRENT OUTPUT")
    defaults = json.loads(Path(sys.argv[1]).read_text())
    current = json.loads(Path(sys.argv[2]).read_text())
    interface = current.get("interface")
    if isinstance(interface, dict) and "scene" not in interface and "focusMode" in interface:
        interface["scene"] = "focus" if interface.get("focusMode") else "normal"
    validate(current, defaults)
    result = merge(defaults, current)
    Path(sys.argv[3]).write_text(json.dumps(result, indent=2, allow_nan=False) + "\n")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        raise SystemExit(f"Settings validation failed: {error}")
