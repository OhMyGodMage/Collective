#!/usr/bin/env python3
"""Discover and launch XDG desktop applications for Collective Dock.

The catalogue is deliberately independent of Elephant. It reads desktop-entry
metadata using only the Python standard library and launches by desktop ID.
"""
from __future__ import annotations

import configparser
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any


def data_dirs() -> list[Path]:
    home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    roots = [home]
    roots.extend(Path(item) for item in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if item)
    result: list[Path] = []
    seen: set[str] = set()
    for root in roots:
        key = str(root.expanduser())
        if key not in seen:
            seen.add(key)
            result.append(root.expanduser())
    return result


def desktop_id(path: Path, applications: Path) -> str:
    relative = path.relative_to(applications)
    return "-".join(relative.parts)


def parse_entry(path: Path, applications: Path) -> dict[str, Any] | None:
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.optionxform = str
    try:
        with path.open(encoding="utf-8", errors="replace") as stream:
            parser.read_file(stream)
        entry = parser["Desktop Entry"]
    except (OSError, KeyError, ValueError, configparser.Error):
        return None

    if entry.get("Type", "Application") != "Application":
        return None
    try:
        if entry.getboolean("Hidden", fallback=False) or entry.getboolean("NoDisplay", fallback=False):
            return None
    except ValueError:
        return None
    if not entry.get("Name", "").strip():
        return None

    current_desktops = {
        value.strip().lower()
        for value in (os.environ.get("XDG_CURRENT_DESKTOP", "") + ":" + os.environ.get("XDG_SESSION_DESKTOP", "")).split(":")
        if value.strip()
    }
    only_show = {value.strip().lower() for value in entry.get("OnlyShowIn", "").split(";") if value.strip()}
    not_show = {value.strip().lower() for value in entry.get("NotShowIn", "").split(";") if value.strip()}
    if only_show and not (only_show & current_desktops):
        return None
    if not_show & current_desktops:
        return None

    try_exec = entry.get("TryExec", "").strip()
    if try_exec and shutil.which(try_exec) is None and not Path(try_exec).is_file():
        return None

    identifier = desktop_id(path, applications)
    aliases = {
        identifier.removesuffix(".desktop").lower(),
        path.stem.lower(),
        entry.get("Name", "").strip().lower(),
        entry.get("GenericName", "").strip().lower(),
        entry.get("StartupWMClass", "").strip().lower(),
        entry.get("TryExec", "").strip().lower(),
    }
    executable = entry.get("Exec", "").strip().split(maxsplit=1)
    if executable:
        aliases.add(Path(executable[0].replace("%", "")).name.lower())

    return {
        "id": identifier,
        "name": entry.get("Name", "").strip(),
        "icon": entry.get("Icon", "application-x-executable").strip() or "application-x-executable",
        "comment": entry.get("Comment", "").strip(),
        "categories": [value for value in entry.get("Categories", "").split(";") if value],
        "startup_wm_class": entry.get("StartupWMClass", "").strip(),
        "aliases": sorted(value for value in aliases if value),
        "desktop_file": str(path),
    }


def catalogue() -> list[dict[str, Any]]:
    # First occurrence wins, so user-local entries override system entries.
    found: dict[str, dict[str, Any]] = {}
    for data_root in data_dirs():
        applications = data_root / "applications"
        if not applications.is_dir():
            continue
        try:
            paths = sorted(applications.rglob("*.desktop"))
        except OSError:
            continue
        for path in paths:
            item = parse_entry(path, applications)
            if item and item["id"] not in found:
                found[item["id"]] = item
    return sorted(found.values(), key=lambda item: (item["name"].casefold(), item["id"].casefold()))


def launch(identifier: str) -> int:
    item = next((entry for entry in catalogue() if entry["id"] == identifier or entry["id"].removesuffix(".desktop") == identifier), None)
    if not item:
        print(f"Unknown desktop application: {identifier}", file=sys.stderr)
        return 2

    desktop_id_value = item["id"].removesuffix(".desktop")
    gtk_launch = shutil.which("gtk-launch")
    gio = shutil.which("gio")
    if gtk_launch:
        command = [gtk_launch, desktop_id_value]
    elif gio:
        command = [gio, "launch", item["desktop_file"]]
    else:
        print("Neither gtk-launch nor gio is available", file=sys.stderr)
        return 3

    try:
        subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as exc:
        print(f"Could not launch {item['name']}: {exc}", file=sys.stderr)
        return 4
    return 0


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[1] == "catalog":
        json.dump(catalogue(), sys.stdout, ensure_ascii=False, separators=(",", ":"))
        sys.stdout.write("\n")
        return 0
    if len(argv) == 3 and argv[1] == "launch":
        return launch(argv[2])
    print(f"Usage: {argv[0]} catalog | launch DESKTOP_ID", file=sys.stderr)
    return 64


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
