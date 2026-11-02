#!/usr/bin/env python3
"""Read-only compatibility check for Collective's installed native QML modules.

This reuses the release preflight's ELF dependency resolver against an installed
Quickshell QML tree. It does not rebuild, install, replace, or restart anything.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import platform
import shutil
import sys
from pathlib import Path
from typing import Any

AUDIT_SCRIPT = Path(__file__).with_name("native-module-audit.py")


def load_audit_module():
    spec = importlib.util.spec_from_file_location("collective_native_module_audit", AUDIT_SCRIPT)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load native-module audit: {AUDIT_SCRIPT}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def audit_installed_tree(root: Path, machine: str | None) -> tuple[list[str], dict[str, Any]]:
    return load_audit_module().audit(root, machine)


def format_error(error: str) -> str:
    if error.startswith("Collective/"):
        return f"[Collective.Media] {error}"
    if error.startswith("Caelestia/"):
        return f"[Caelestia.Blobs] {error}"
    return error


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        required=True,
        help="installed QML root containing Collective/ and Caelestia/ (normally ~/.config/quickshell/collective/qml)",
    )
    parser.add_argument(
        "--machine",
        default=platform.machine(),
        help="expected ELF machine family (default: current machine)",
    )
    parser.add_argument("--json", dest="json_path", type=Path, help="write a JSON report")
    args = parser.parse_args(argv)

    root = args.root.expanduser().resolve()
    if not root.is_dir():
        print(f"ERROR: installed QML root does not exist or is not a directory: {root}", file=sys.stderr)
        return 2
    if shutil.which("readelf") is None:
        print("ERROR: readelf is required (usually provided by binutils)", file=sys.stderr)
        return 2

    try:
        errors, report = audit_installed_tree(root, args.machine)
    except (OSError, RuntimeError, ImportError) as error:
        print(f"ERROR: ABI checker could not run: {error}", file=sys.stderr)
        return 2

    operational_errors = [
        error for error in errors
        if "readelf failed:" in error or "cannot inspect dependency" in error
    ]
    report["checkType"] = "installed-native-module-compatibility"
    report["expectedMachine"] = args.machine
    report["status"] = "error" if operational_errors else ("failed" if errors else "passed")

    if args.json_path:
        try:
            args.json_path.expanduser().resolve().write_text(
                json.dumps(report, indent=2, sort_keys=True) + "\n",
                encoding="utf-8",
            )
        except OSError as error:
            print(f"ERROR: could not write JSON report: {error}", file=sys.stderr)
            return 2

    if operational_errors:
        print("Collective native-module compatibility check: ERROR", file=sys.stderr)
        for error in operational_errors:
            print(f"  - {format_error(error)}", file=sys.stderr)
        return 2

    if errors:
        print("Collective native-module compatibility check: FAILED", file=sys.stderr)
        for error in errors:
            print(f"  - {format_error(error)}", file=sys.stderr)
        print(
            "The installed native modules may be incompatible with the current system libraries. "
            "No files were changed; use the normal candidate build and release workflow for any repair.",
            file=sys.stderr,
        )
        return 1

    # Keep successful post-transaction checks quiet; pacman only displays actionable failures.
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
