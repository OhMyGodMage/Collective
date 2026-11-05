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
sys.path.insert(0, str(Path(__file__).resolve().parent))
from deploy_payload import collect_payload as collect_runtime_payload, load_allowlist, sha256_file

def fail(message: str) -> None:
    raise SystemExit(message)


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


def collect_payload(source_root: Path, allowlist: Path, source_archive: Path) -> tuple[list[dict], dict]:
    entries, _files, release, native = collect_runtime_payload(source_root, allowlist)
    version = str(release["version"]).strip()
    commit = str(native["sourceCommit"]).strip()
    if source_root.name != f"collective-v{version}-{commit[:10]}-patch":
        fail("source archive directory identity does not match its release metadata")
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
