#!/usr/bin/env python3
"""Create a runtime-only deployment archive from a validated source release."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
NATIVE_MANIFEST = "native-build-manifest.json"
REQUIRED_NATIVE_ARTIFACTS = {
    "Collective/Media/libcollective_mediaplugin.so",
    "Collective/Media/qmldir",
    "Collective/Media/collective_media.qmltypes",
    "Collective/lib/libcollective_media.so",
    "Caelestia/Blobs/libcollective_blobsplugin.so",
    "Caelestia/Blobs/qmldir",
    "Caelestia/Blobs/collective_blobs.qmltypes",
    "Caelestia/lib/libcollective_blobs.so",
}


def fail(message: str) -> None:
    raise SystemExit(message)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def safe_relative(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    if path.is_absolute() or not path.parts or any(part in {"", ".", ".."} for part in path.parts):
        fail(f"unsafe path in deployment allowlist: {value!r}")
    return path


def extract_source_archive(archive_path: Path, destination: Path) -> Path:
    try:
        archive = tarfile.open(archive_path, "r:gz")
    except (OSError, tarfile.TarError) as error:
        fail(f"cannot open source release archive: {error}")
    roots: set[str] = set()
    with archive:
        members = archive.getmembers()
        for member in members:
            name = PurePosixPath(member.name)
            if name.is_absolute() or not name.parts or any(part in {"", ".", ".."} for part in name.parts):
                fail(f"unsafe path in source archive: {member.name!r}")
            roots.add(name.parts[0])
            if not (member.isdir() or member.isfile()):
                fail(f"unsupported source archive entry type: {member.name}")
        if len(roots) != 1:
            fail("source archive must contain exactly one top-level release directory")
        root_name = next(iter(roots))
        root_path = destination / root_name
        for member in members:
            target = destination.joinpath(*PurePosixPath(member.name).parts)
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
                os.chmod(target, member.mode & 0o777)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            source = archive.extractfile(member)
            if source is None:
                fail(f"cannot read source archive entry: {member.name}")
            with source, target.open("xb") as output:
                shutil.copyfileobj(source, output)
            os.chmod(target, member.mode & 0o777)
    return root_path


def load_allowlist(path: Path) -> tuple[list[str], list[str], list[str]]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read deployment allowlist {path}: {error}")
    if data.get("schema") != 1:
        fail("unsupported collective-deploy.json schema")
    paths = data.get("paths")
    scripts = data.get("scripts")
    generated = data.get("generated")
    if not all(isinstance(items, list) and all(isinstance(item, str) for item in items)
               for items in (paths, scripts, generated)):
        fail("deployment allowlist paths/scripts/generated must be string arrays")
    combined = paths + scripts + generated
    normalized = [safe_relative(item).as_posix() for item in combined]
    if len(set(normalized)) != len(normalized):
        fail("deployment allowlist contains duplicate paths")
    return paths, scripts, generated


def collect_payload(source_root: Path, allowlist: Path, source_archive: Path) -> tuple[list[dict], dict]:
    paths, scripts, generated = load_allowlist(allowlist)
    selected: set[str] = set()
    for entry in paths + scripts + generated:
        relative = safe_relative(entry).as_posix()
        candidate = source_root / relative
        if not candidate.exists() or candidate.is_symlink():
            fail(f"required deployment path is missing or is a symlink: {relative}")
        if candidate.is_file():
            selected.add(relative)
            continue
        if not candidate.is_dir():
            fail(f"deployment path is not a regular file or directory: {relative}")
        for child in sorted(candidate.rglob("*")):
            child_rel = child.relative_to(source_root).as_posix()
            info = child.lstat()
            if stat.S_ISDIR(info.st_mode):
                continue
            if not stat.S_ISREG(info.st_mode):
                fail(f"unsupported runtime payload file type: {child_rel}")
            selected.add(child_rel)

    entries = []
    for relative in sorted(selected):
        path = source_root / relative
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            fail(f"runtime payload entry is not a regular file: {relative}")
        entries.append({
            "path": relative,
            "mode": stat.S_IMODE(info.st_mode),
            "size": info.st_size,
            "sha256": sha256_file(path),
        })

    try:
        release = json.loads((source_root / "collective-release.json").read_text(encoding="utf-8"))
        native = json.loads((source_root / NATIVE_MANIFEST).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"release metadata is missing or invalid: {error}")
    version = str(release.get("version", "")).strip()
    commit = str(native.get("sourceCommit", "")).strip()
    if not version or len(commit) != 40 or any(c not in "0123456789abcdef" for c in commit.lower()):
        fail("release version or native build sourceCommit is invalid")
    if native.get("releaseVersion") != version:
        fail("native build manifest releaseVersion does not match collective-release.json")
    if native.get("nativeModules") != release.get("nativeModules"):
        fail("native build manifest module identities do not match collective-release.json")
    if source_root.name != f"collective-v{version}-{commit[:10]}-patch":
        fail("source archive directory identity does not match its release metadata")
    if native.get("architecture") != "x86_64":
        fail("runtime payload currently supports only the validated x86_64 native build")

    entry_map = {entry["path"]: entry for entry in entries}
    native_artifacts = native.get("artifacts")
    if not isinstance(native_artifacts, dict) or set(native_artifacts) != REQUIRED_NATIVE_ARTIFACTS:
        fail("native build manifest does not describe the complete required native module set")
    for artifact, expected_hash in native_artifacts.items():
        relative = f"qml/{safe_relative(artifact).as_posix()}"
        actual = entry_map.get(relative)
        if actual is None or actual["sha256"] != expected_hash:
            fail(f"native artifact is missing from payload or hash-mismatched: {relative}")

    metadata = {
        "schema": 1,
        "releaseId": f"collective-{version}-{commit[:12]}",
        "releaseVersion": version,
        "sourceCommit": commit,
        "architecture": "x86_64",
        "sourceArchiveSha256": sha256_file(source_archive),
        "allowlistSha256": sha256_file(allowlist),
        "fileCount": len(entries),
        "files": entries,
    }
    return entries, metadata


def write_payload(source_root: Path, entries: list[dict], metadata: dict, output: Path) -> str:
    manifest_bytes = (json.dumps(metadata, indent=2, sort_keys=True) + "\n").encode("utf-8")
    tar_buffer = io.BytesIO()
    with tarfile.open(fileobj=tar_buffer, mode="w", format=tarfile.PAX_FORMAT) as archive:
        directory = tarfile.TarInfo("payload")
        directory.type = tarfile.DIRTYPE
        directory.mode = 0o755
        directory.mtime = 0
        archive.addfile(directory)
        for entry in entries:
            relative = entry["path"]
            path = source_root / relative
            info = tarfile.TarInfo(f"payload/{relative}")
            info.size = entry["size"]
            info.mode = entry["mode"]
            info.mtime = 0
            info.uid = info.gid = 0
            info.uname = info.gname = ""
            with path.open("rb") as stream:
                archive.addfile(info, stream)
        info = tarfile.TarInfo("deployment-manifest.json")
        info.size = len(manifest_bytes)
        info.mode = 0o644
        info.mtime = 0
        info.uid = info.gid = 0
        info.uname = info.gname = ""
        archive.addfile(info, io.BytesIO(manifest_bytes))

    output.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary_name = tempfile.mkstemp(prefix=f".{output.name}.", suffix=".tmp", dir=output.parent)
    try:
        with os.fdopen(fd, "wb") as raw:
            with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as compressed:
                compressed.write(tar_buffer.getvalue())
        os.replace(temporary_name, output)
    except BaseException:
        try:
            os.unlink(temporary_name)
        except FileNotFoundError:
            pass
        raise
    return sha256_file(output)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_archive", type=Path, help="validated source .tar.gz from package-release.py")
    parser.add_argument("--output", type=Path, help="runtime payload archive path")
    args = parser.parse_args()
    source_archive = args.source_archive.expanduser().resolve()
    if not source_archive.is_file():
        fail(f"source archive does not exist: {source_archive}")
    output = args.output.expanduser().resolve() if args.output else Path(
        str(source_archive).removesuffix(".tar.gz") + "-runtime.tar.gz"
    )
    if output == source_archive or output.is_relative_to(ROOT):
        fail("runtime payload output must be distinct from the source archive and outside the checkout")

    with tempfile.TemporaryDirectory(prefix="collective-deploy-package-") as temporary:
        source_root = extract_source_archive(source_archive, Path(temporary))
        entries, metadata = collect_payload(source_root, source_root / "collective-deploy.json", source_archive)
        digest = write_payload(source_root, entries, metadata, output)

    print(f"release: {metadata['releaseId']}")
    print(f"source commit: {metadata['sourceCommit']}")
    print(f"runtime files: {metadata['fileCount']}")
    print(f"runtime archive: {output}")
    print(f"sha256: {digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
