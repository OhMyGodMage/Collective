#!/usr/bin/env python3
"""Static preflight for Collective's bundled ELF QML modules.

Uses readelf only; candidate binaries are never executed. Dependency lookup models
DT_RPATH inheritance, direct-only DT_RUNPATH, LD_LIBRARY_PATH, ld.so.cache, and
standard library directories. This is a conservative preflight, not a replacement
for testing under the target runtime's actual dynamic loader.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

MODULES = {
    "Collective.Media": {
        "plugin": Path("Collective/Media/libcollective_mediaplugin.so"),
        "library": Path("Collective/lib/libcollective_media.so"),
        "metadata": (Path("Collective/Media/qmldir"), Path("Collective/Media/collective_media.qmltypes")),
        "required": ("libMpvQt.so.",),
    },
    "Caelestia.Blobs": {
        "plugin": Path("Caelestia/Blobs/libcollective_blobsplugin.so"),
        "library": Path("Caelestia/lib/libcollective_blobs.so"),
        "metadata": (Path("Caelestia/Blobs/qmldir"), Path("Caelestia/Blobs/collective_blobs.qmltypes")),
        "required": (),
    },
}
ELF_MACHINE = {
    "x86_64": ("Advanced Micro Devices X86-64", 2),
    "aarch64": ("AArch64", 2),
    "i686": ("Intel 80386", 1),
}
DEFAULT_LIBRARY_DIRS = (
    "/lib", "/lib64", "/usr/lib", "/usr/lib64",
    "/lib/x86_64-linux-gnu", "/usr/lib/x86_64-linux-gnu",
    "/lib/aarch64-linux-gnu", "/usr/lib/aarch64-linux-gnu",
)


def command(args: list[str]) -> str:
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout


def dynamic_info(path: Path) -> dict[str, Any]:
    header = command(["readelf", "-h", str(path)])
    dynamic = command(["readelf", "-d", str(path)])
    machine = re.search(r"^\s*Machine:\s*(.+)$", header, re.MULTILINE)
    elf_class = re.search(r"^\s*Class:\s*(.+)$", header, re.MULTILINE)
    soname = re.search(r"\(SONAME\).*?\[(.*?)\]", dynamic)
    needed = re.findall(r"\(NEEDED\).*?\[(.*?)\]", dynamic)
    rpath = re.search(r"\(RPATH\).*?\[(.*?)\]", dynamic)
    runpath = re.search(r"\(RUNPATH\).*?\[(.*?)\]", dynamic)
    return {
        "machine": machine.group(1).strip() if machine else "",
        "class": elf_class.group(1).strip() if elf_class else "",
        "soname": soname.group(1) if soname else None,
        "needed": needed,
        "rpath": rpath.group(1).split(":") if rpath else [],
        "runpath": runpath.group(1).split(":") if runpath else [],
    }


def ldconfig_paths() -> dict[str, list[Path]]:
    result: dict[str, list[Path]] = {}
    executable = shutil.which("ldconfig")
    if not executable:
        return result
    try:
        output = command([executable, "-p"])
    except (OSError, subprocess.CalledProcessError):
        return result
    for line in output.splitlines():
        match = re.match(r"\s*(\S+)\s+\([^)]*\)\s+=>\s+(\S+)", line)
        if match:
            result.setdefault(match.group(1), []).append(Path(match.group(2)))
    return result


def expand_search_path(entries: list[str], owner: Path) -> list[Path]:
    expanded: list[Path] = []
    for entry in entries:
        value = entry.replace("${ORIGIN}", str(owner.parent)).replace("$ORIGIN", str(owner.parent))
        value = value.replace("${LIB}", "lib64" if sys.maxsize > 2**32 else "lib")
        value = value.replace("$LIB", "lib64" if sys.maxsize > 2**32 else "lib")
        value = value.replace("${PLATFORM}", "")
        value = value.replace("$PLATFORM", "")
        path = Path(value)
        if not path.is_absolute():
            path = (owner.parent / path).resolve()
        expanded.append(path.resolve())
    return expanded


def resolve_needed(
    name: str,
    owner: Path,
    info: dict[str, Any],
    inherited_rpath: list[Path],
    cache: dict[str, list[Path]],
    library_path: list[Path],
) -> tuple[Path | None, list[Path]]:
    if "/" in name:
        candidate = Path(name)
        if not candidate.is_absolute():
            candidate = Path.cwd() / candidate
        return (candidate.resolve(), inherited_rpath) if candidate.is_file() else (None, inherited_rpath)

    own_rpath = expand_search_path(info["rpath"], owner) if info["rpath"] and not info["runpath"] else []
    effective_inherited = inherited_rpath + own_rpath
    # Ancestor DT_RPATH remains inherited even when this object has RUNPATH.
    # Own DT_RUNPATH is direct-dependency-only and follows LD_LIBRARY_PATH.
    search = effective_inherited + library_path + expand_search_path(info["runpath"], owner)
    for directory in search:
        candidate = directory / name
        if candidate.is_file():
            return candidate.resolve(), effective_inherited
    for candidate in cache.get(name, []):
        if candidate.is_file():
            return candidate.resolve(), effective_inherited
    for directory in DEFAULT_LIBRARY_DIRS:
        candidate = Path(directory) / name
        if candidate.is_file():
            return candidate.resolve(), effective_inherited
    return None, effective_inherited


def machine_matches(info: dict[str, Any], expected: str) -> bool:
    machine, elf_class = ELF_MACHINE.get(expected, (expected, 0))
    return machine in info["machine"] and (not elf_class or info["class"] == ("ELF64" if elf_class == 2 else "ELF32"))


def audit(root: Path, expected_machine: str | None = None) -> tuple[list[str], dict[str, Any]]:
    errors: list[str] = []
    report: dict[str, Any] = {"root": str(root), "modules": {}, "dependencyClosure": []}
    if not root.is_dir():
        return [f"module root does not exist or is not a directory: {root}"], report
    if shutil.which("readelf") is None:
        return ["readelf is required (usually provided by binutils)"], report

    cache = ldconfig_paths()
    library_path = [Path(item) for item in os.environ.get("LD_LIBRARY_PATH", "").split(":") if item]
    queue: list[tuple[Path, dict[str, Any], list[Path], str]] = []
    inspected: set[Path] = set()

    for module, spec in MODULES.items():
        module_report: dict[str, Any] = {}
        report["modules"][module] = module_report
        for key in ("plugin", "library"):
            relative = spec[key]
            path = root / relative
            if not path.is_file():
                errors.append(f"{module}: missing native binary: {relative}")
                continue
            try:
                info = dynamic_info(path)
            except (OSError, subprocess.CalledProcessError) as error:
                errors.append(f"{relative}: readelf failed: {error}")
                continue
            module_report[str(relative)] = info
            inspected.add(path.resolve())
            queue.append((path.resolve(), info, [], str(relative)))
            if expected_machine and not machine_matches(info, expected_machine):
                errors.append(f"{relative}: ELF {info['class']} {info['machine']!r} does not match {expected_machine}")
            if key == "plugin" and not (info["rpath"] or info["runpath"]):
                errors.append(f"{relative}: missing plugin RPATH/RUNPATH")
            if key == "library":
                for prefix in spec["required"]:
                    if not any(dep.startswith(prefix) for dep in info["needed"]):
                        errors.append(f"{relative}: expected dependency matching {prefix!r} is absent")
        for relative in spec["metadata"]:
            if not (root / relative).is_file():
                errors.append(f"{module}: missing module metadata: {relative}")

    while queue:
        owner, info, inherited_rpath, label = queue.pop(0)
        for dependency in info["needed"]:
            resolved, child_inherited = resolve_needed(
                dependency, owner, info, inherited_rpath, cache, library_path
            )
            if resolved is None:
                errors.append(f"{label}: dependency {dependency} cannot be resolved")
                continue
            if resolved not in inspected:
                try:
                    child_info = dynamic_info(resolved)
                except (OSError, subprocess.CalledProcessError) as error:
                    errors.append(f"{resolved}: cannot inspect dependency {dependency}: {error}")
                    continue
                inspected.add(resolved)
                if expected_machine and not machine_matches(child_info, expected_machine):
                    errors.append(f"dependency {resolved}: ELF {child_info['class']} {child_info['machine']!r} does not match {expected_machine}")
                queue.append((resolved, child_info, child_inherited, str(resolved)))
            report["dependencyClosure"].append({"owner": label, "needed": dependency, "resolved": str(resolved)})

    report["errors"] = errors
    return errors, report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="root containing Collective/ and Caelestia/ module directories")
    parser.add_argument("--machine", help="expected ELF machine family, e.g. x86_64")
    parser.add_argument("--json", dest="json_path", type=Path, help="write a JSON report")
    args = parser.parse_args()
    errors, report = audit(args.root.resolve(), args.machine)
    if args.json_path:
        args.json_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    if errors:
        print("\n".join(f"ERROR: {error}" for error in errors), file=sys.stderr)
        return 1
    print(f"native-module audit passed: {args.root}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
