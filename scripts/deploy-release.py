#!/usr/bin/env python3
"""Preflight, promote, and roll back a Collective runtime payload."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from deploy_payload import collect_payload as collect_runtime_payload, sha256_file
from versioning import is_valid_version


def fail(message: str) -> None:
    raise SystemExit(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def safe_relative(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    if path.is_absolute() or not path.parts or any(part in {"", ".", ".."} for part in path.parts):
        fail(f"unsafe payload path: {value!r}")
    return path


def reject_symlink_components(path: Path) -> None:
    absolute = Path(os.path.abspath(path))
    current = Path(absolute.anchor)
    for part in absolute.parts[1:]:
        current = current / part
        try:
            info = current.lstat()
        except FileNotFoundError:
            continue
        if stat.S_ISLNK(info.st_mode):
            fail(f"refusing symlink path component: {current}")


def load_payload(path: Path | tuple[dict, dict[str, bytes]]) -> tuple[dict, dict[str, bytes]]:
    if isinstance(path, tuple):
        return path
    try:
        archive = tarfile.open(path, "r:gz")
    except (OSError, tarfile.TarError) as error:
        fail(f"cannot open runtime payload: {error}")
    with archive:
        members = archive.getmembers()
        by_name = {}
        for member in members:
            name = PurePosixPath(member.name)
            if name.is_absolute() or not name.parts or any(part in {"", ".", ".."} for part in name.parts):
                fail(f"unsafe path in runtime archive: {member.name!r}")
            if member.name in by_name:
                fail(f"duplicate runtime archive entry: {member.name}")
            if not (member.isdir() or member.isfile()):
                fail(f"unsupported runtime archive entry type: {member.name}")
            by_name[member.name] = member

        allowed_names = {"payload", "deployment-manifest.json"}
        for name in by_name:
            if name not in allowed_names and not name.startswith("payload/"):
                fail(f"unexpected entry in runtime archive: {name}")
        payload_root = by_name.get("payload")
        if payload_root is None or not payload_root.isdir():
            fail("runtime archive is missing its payload directory")
        manifest_member = by_name.get("deployment-manifest.json")
        if manifest_member is None or not manifest_member.isfile():
            fail("runtime archive is missing deployment-manifest.json")
        manifest_stream = archive.extractfile(manifest_member)
        if manifest_stream is None:
            fail("cannot read deployment-manifest.json")
        try:
            manifest = json.load(manifest_stream)
        except (OSError, json.JSONDecodeError) as error:
            fail(f"deployment manifest is invalid: {error}")
        if manifest.get("schema") != 1 or not isinstance(manifest.get("files"), list):
            fail("unsupported or malformed deployment manifest")

        expected: dict[str, dict] = {}
        for entry in manifest["files"]:
            relative = safe_relative(entry.get("path", "")).as_posix()
            if relative in expected:
                fail(f"duplicate path in deployment manifest: {relative}")
            if not isinstance(entry.get("mode"), int) or entry["mode"] & ~0o777:
                fail(f"invalid file mode in deployment manifest: {relative}")
            if not isinstance(entry.get("size"), int) or entry["size"] < 0:
                fail(f"invalid file size in deployment manifest: {relative}")
            if not isinstance(entry.get("sha256"), str) or len(entry["sha256"]) != 64:
                fail(f"invalid file hash in deployment manifest: {relative}")
            expected[relative] = entry

        actual_names = {
            name.removeprefix("payload/")
            for name, member in by_name.items()
            if name.startswith("payload/") and member.isfile()
        }
        if actual_names != set(expected):
            missing = sorted(set(expected) - actual_names)
            extra = sorted(actual_names - set(expected))
            fail(f"payload file list differs from manifest (missing={missing}, extra={extra})")

        files: dict[str, bytes] = {}
        for relative, entry in expected.items():
            member = by_name[f"payload/{relative}"]
            if not member.isfile() or member.mode != entry["mode"] or member.size != entry["size"]:
                fail(f"payload metadata mismatch: {relative}")
            stream = archive.extractfile(member)
            if stream is None:
                fail(f"cannot read payload file: {relative}")
            data = stream.read()
            if len(data) != entry["size"] or digest(data) != entry["sha256"]:
                fail(f"payload hash or size mismatch: {relative}")
            files[relative] = data

        release_version = str(manifest.get("releaseVersion", ""))
        source_commit = str(manifest.get("sourceCommit", ""))
        expected_id = f"collective-{release_version}-{source_commit[:12]}"
        working_digest = manifest.get("workingTreeDigest")
        expected_release_id = expected_id if working_digest is None else expected_id + "-wt-" + str(working_digest)
        if (not is_valid_version(release_version)
                or not re.fullmatch(r"[0-9a-f]{40}", source_commit)
                or (working_digest is not None and not re.fullmatch(r"[0-9a-f]{64}", str(working_digest)))
                or manifest.get("architecture") != "x86_64"
                or manifest.get("releaseId") != expected_release_id
                or manifest.get("fileCount") != len(expected)):
            fail("runtime release identity or architecture is invalid")
        return manifest, files


def payload_digest(payload: Path | tuple[dict, dict[str, bytes]], manifest: dict, files: dict[str, bytes]) -> str:
    if isinstance(payload, Path):
        return digest(payload.read_bytes())
    raw = json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode("utf-8")
    hasher = hashlib.sha256(raw)
    for relative in sorted(files):
        hasher.update(relative.encode("utf-8") + b"\\0" + files[relative])
    return hasher.hexdigest()


def working_tree_payload(source_root: Path, target: Path) -> tuple[dict, dict[str, bytes]]:
    source_root = source_root.resolve()
    target = Path(os.path.abspath(target))
    reject_symlink_components(target)
    if not target.is_dir() or target.is_symlink():
        fail(f"target must be an existing non-symlink directory: {target}")

    def git(*args: str) -> str:
        result = subprocess.run(["git", "-C", str(source_root), *args], check=False,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if result.returncode:
            fail(f"git {' '.join(args)} failed: {result.stderr.strip()}")
        return result.stdout

    head = git("rev-parse", "HEAD").strip()
    if not re.fullmatch(r"[0-9a-f]{40}", head):
        fail("cannot identify the working-tree base commit")
    installed_manifest = target / "native-build-manifest.json"
    if not installed_manifest.is_file() or installed_manifest.is_symlink():
        fail("quick deployment requires a readable installed native-build-manifest.json; use the formal release workflow")
    try:
        installed_native = json.loads(installed_manifest.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"installed native build manifest is unreadable; use the formal release workflow: {error}")
    if not isinstance(installed_native, dict):
        fail("installed native build manifest is malformed; use the formal release workflow")
    native_commit = str(installed_native.get("sourceCommit", ""))
    if not re.fullmatch(r"[0-9a-f]{40}", native_commit):
        fail("installed native build manifest has no valid sourceCommit; use the formal release workflow")
    diff = subprocess.run(["git", "-C", str(source_root), "diff", "--quiet", native_commit, "--", "plugin"],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    native_status = git("status", "--porcelain=v1", "--untracked-files=all", "--", "plugin")
    if diff.returncode not in (0, 1) or diff.returncode == 1 or native_status:
        fail("native plugin sources differ from the installed native build; use the formal build/release workflow")
    entries, files, release, native = collect_runtime_payload(source_root, source_root / "collective-deploy.json")
    if native.get("sourceCommit") != native_commit or native != installed_native:
        fail("checkout native manifest does not match the installed native build; use the formal release workflow")
    status = git("status", "--porcelain=v1", "--untracked-files=all")
    hasher = hashlib.sha256()
    hasher.update(status.encode("utf-8"))
    hasher.update(sha256_file(source_root / "collective-deploy.json").encode("ascii"))
    for entry in entries:
        hasher.update(entry["path"].encode("utf-8") + b"\\0")
        hasher.update(str(entry["mode"]).encode("ascii") + b"\\0")
        hasher.update(files[entry["path"]])
    tree_hash = hasher.hexdigest()
    version = str(release["version"])
    manifest = {
        "schema": 1,
        "releaseId": f"collective-{version}-{head[:12]}-wt-{tree_hash}",
        "releaseVersion": version,
        "sourceCommit": head,
        "nativeBuildSourceCommit": native_commit,
        "architecture": "x86_64",
        "sourceArchiveSha256": None,
        "allowlistSha256": sha256_file(source_root / "collective-deploy.json"),
        "fileCount": len(entries),
        "files": entries,
        "workingTreeDigest": tree_hash,
        "workingTreeDirty": bool(status),
        "workingTreeStatus": status.splitlines(),
    }
    print(f"working-tree base: {head}")
    print(f"working-tree changes: {len(status.splitlines())}")
    print(f"runtime files: {len(entries)}")
    print(f"native build: reused ({native_commit})")
    return manifest, files


def target_preflight(target: Path, files: dict[str, bytes]) -> tuple[list[str], dict[str, dict]]:
    if not target.exists() or not target.is_dir():
        fail(f"target must be an existing directory: {target}")
    if target.is_symlink():
        fail(f"target directory must not be a symlink: {target}")
    reject_symlink_components(target)
    created_dirs: set[str] = set()
    current_state: dict[str, dict] = {}

    for relative in sorted(files):
        parts = safe_relative(relative).parts
        parent = target
        for part in parts[:-1]:
            parent = parent / part
            if parent.exists():
                if parent.is_symlink() or not parent.is_dir():
                    fail(f"target path component is not a real directory: {parent}")
            else:
                created_dirs.add(parent.relative_to(target).as_posix())
        destination = target.joinpath(*parts)
        if destination.is_symlink():
            fail(f"refusing to replace symlink: {destination}")
        if destination.exists():
            info = destination.lstat()
            if not stat.S_ISREG(info.st_mode):
                fail(f"target entry is not a regular file: {destination}")
            data = destination.read_bytes()
            current_state[relative] = {
                "exists": True,
                "mode": stat.S_IMODE(info.st_mode),
                "sha256": digest(data),
            }
        else:
            current_state[relative] = {"exists": False}
    return sorted(created_dirs, key=lambda value: (value.count("/"), value)), current_state


def predecessor_identity(target: Path, state: dict[str, dict]) -> str:
    installed_manifest = target / "native-build-manifest.json"
    if installed_manifest.is_file() and not installed_manifest.is_symlink():
        try:
            native = json.loads(installed_manifest.read_text(encoding="utf-8"))
            version = str(native.get("releaseVersion", ""))
            commit = str(native.get("sourceCommit", ""))
            if version and len(commit) == 40:
                return f"collective-{version}-{commit[:12]}"
        except (OSError, json.JSONDecodeError):
            pass
    canonical = json.dumps(state, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return f"unmanaged-{digest(canonical)[:16]}"


def atomic_json(path: Path, value: dict) -> None:
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    os.replace(temporary, path)


def check(payload: Path | tuple[dict, dict[str, bytes]], target: Path, transaction_root: Path) -> tuple[dict, dict[str, bytes], list[str], dict[str, dict], str]:
    manifest, files = load_payload(payload)
    target = Path(os.path.abspath(target))
    reject_symlink_components(target)
    created_dirs, state = target_preflight(target, files)
    transaction_root = Path(os.path.abspath(transaction_root))
    reject_symlink_components(transaction_root)
    if (transaction_root == target or transaction_root.is_relative_to(target)
            or target.is_relative_to(transaction_root)):
        fail("transaction root and deployment target must be separate directory trees")
    transaction_dir = transaction_root / manifest["releaseId"]
    if transaction_dir.exists():
        fail(f"transaction already exists for this release: {transaction_dir}")
    predecessor = predecessor_identity(target, state)
    print(f"preflight: PASS ({len(files)} files)")
    print(f"release: {manifest['releaseId']}")
    print(f"predecessor: {predecessor}")
    print(f"new directories: {len(created_dirs)}")
    print("mode policy: preserve existing file modes; use payload modes for new files")
    print("service policy: no service or Quickshell stop/restart")
    return manifest, files, created_dirs, state, predecessor


def install(payload: Path | tuple[dict, dict[str, bytes]], target: Path, transaction_root: Path) -> Path:
    manifest, files, created_dirs, state, predecessor = check(payload, target, transaction_root)
    target = Path(os.path.abspath(target))
    transaction_root = Path(os.path.abspath(transaction_root))
    transaction_dir = transaction_root / manifest["releaseId"]
    backup_root = transaction_dir / "backup"
    backup_root.mkdir(parents=True, mode=0o700)
    backups = {}

    try:
        for relative, previous in state.items():
            if not previous["exists"]:
                backups[relative] = {"exists": False}
                continue
            source = target / relative
            backup = backup_root.joinpath(*safe_relative(relative).parts)
            backup.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, backup)
            os.chmod(backup, previous["mode"])
            backup_info = backup.lstat()
            if (not stat.S_ISREG(backup_info.st_mode)
                    or stat.S_IMODE(backup_info.st_mode) != previous["mode"]
                    or digest(backup.read_bytes()) != previous["sha256"]):
                fail(f"backup verification failed: {relative}")
            backups[relative] = {
                "exists": True,
                "mode": previous["mode"],
                "sha256": previous["sha256"],
            }

        transaction = {
            "schema": 1,
            "releaseId": manifest["releaseId"],
            "sourceCommit": manifest["sourceCommit"],
            "releaseVersion": manifest["releaseVersion"],
            "payloadSha256": payload_digest(payload, manifest, files),
            "sourceArchiveSha256": manifest.get("sourceArchiveSha256"),
            "allowlistSha256": manifest.get("allowlistSha256"),
            "predecessorId": predecessor,
            "target": str(target),
            "state": "prepared",
            "createdDirectories": created_dirs,
            "files": {
                relative: {
                    "installedSha256": digest(data),
                    "installedMode": state[relative].get("mode", next(
                        entry["mode"] for entry in manifest["files"] if entry["path"] == relative
                    )),
                    "backup": backups[relative],
                }
                for relative, data in files.items()
            },
        }
        atomic_json(transaction_dir / "transaction.json", transaction)

        for relative, data in files.items():
            destination = target / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            mode = state[relative].get("mode")
            if mode is None:
                mode = next(entry["mode"] for entry in manifest["files"] if entry["path"] == relative)
            fd, temporary_name = tempfile.mkstemp(prefix=f".{destination.name}.collective-", dir=destination.parent)
            try:
                with os.fdopen(fd, "wb") as stream:
                    stream.write(data)
                    stream.flush()
                    os.fsync(stream.fileno())
                os.chmod(temporary_name, mode)
                os.replace(temporary_name, destination)
            except BaseException:
                try:
                    os.unlink(temporary_name)
                except FileNotFoundError:
                    pass
                raise

        transaction["state"] = "installed"
        atomic_json(transaction_dir / "transaction.json", transaction)
    except BaseException:
        if (transaction_dir / "transaction.json").is_file():
            try:
                rollback(transaction_dir, target)
            except BaseException as rollback_error:
                fail(f"installation failed and automatic recovery also failed; transaction retained at {transaction_dir}: {rollback_error}")
        else:
            shutil.rmtree(transaction_dir, ignore_errors=True)
        raise

    print(f"install: PASS ({len(files)} files)")
    print(f"transaction: {transaction_dir}")
    print("Quickshell was not restarted.")
    return transaction_dir


def rollback(transaction_dir: Path, target: Path) -> None:
    transaction_dir = Path(os.path.abspath(transaction_dir))
    target = Path(os.path.abspath(target))
    reject_symlink_components(transaction_dir)
    reject_symlink_components(target)
    record_path = transaction_dir / "transaction.json"
    if not record_path.is_file() or record_path.is_symlink():
        fail(f"transaction record is missing or unsafe: {record_path}")
    try:
        transaction = json.loads(record_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"transaction record is invalid: {error}")
    if (transaction.get("schema") != 1 or transaction.get("target") != str(target)
            or transaction_dir.name != transaction.get("releaseId")):
        fail("transaction identity or target does not match")
    if transaction_dir == target or transaction_dir.is_relative_to(target) or target.is_relative_to(transaction_dir):
        fail("transaction directory and deployment target must be separate directory trees")
    if transaction.get("state") not in {"prepared", "installed"}:
        fail(f"transaction cannot be rolled back from state {transaction.get('state')!r}")

    # Validate every destination and backup before changing any file.
    for relative, item in transaction["files"].items():
        destination = target / safe_relative(relative)
        if destination.is_symlink():
            fail(f"refusing rollback through symlink: {destination}")
        reject_symlink_components(destination)
        backup_info = item["backup"]
        current_hash = None
        if destination.exists():
            info = destination.lstat()
            if not stat.S_ISREG(info.st_mode):
                fail(f"rollback destination is not a regular file: {destination}")
            current_hash = digest(destination.read_bytes())
        if backup_info["exists"]:
            backup = transaction_dir / "backup" / Path(*safe_relative(relative).parts)
            reject_symlink_components(backup)
            if not backup.is_file():
                fail(f"rollback backup is missing or unsafe: {relative}")
            if (stat.S_IMODE(backup.stat().st_mode) != backup_info["mode"]
                    or digest(backup.read_bytes()) != backup_info["sha256"]):
                fail(f"rollback backup verification failed: {relative}")
            if current_hash not in {item["installedSha256"], backup_info["sha256"]}:
                fail(f"rollback refused because deployed file changed after installation: {relative}")
            if current_hash == item["installedSha256"] and stat.S_IMODE(destination.stat().st_mode) != item["installedMode"]:
                fail(f"rollback refused because deployed file mode changed after installation: {relative}")
            if current_hash == backup_info["sha256"] and stat.S_IMODE(destination.stat().st_mode) != backup_info["mode"]:
                fail(f"rollback refused because restored file mode changed: {relative}")
            if current_hash is None:
                fail(f"rollback destination disappeared after installation: {relative}")
        elif current_hash not in {None, item["installedSha256"]}:
            fail(f"rollback refused because newly deployed file changed: {relative}")
        elif current_hash == item["installedSha256"] and stat.S_IMODE(destination.stat().st_mode) != item["installedMode"]:
            fail(f"rollback refused because newly deployed file mode changed: {relative}")

    for relative, item in transaction["files"].items():
        destination = target / relative
        backup_info = item["backup"]
        current_hash = digest(destination.read_bytes()) if destination.is_file() and not destination.is_symlink() else None
        if backup_info["exists"] and current_hash == item["installedSha256"]:
            backup = transaction_dir / "backup" / Path(*safe_relative(relative).parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            fd, temporary_name = tempfile.mkstemp(prefix=f".{destination.name}.rollback-", dir=destination.parent)
            try:
                with os.fdopen(fd, "wb") as stream:
                    stream.write(backup.read_bytes())
                    stream.flush()
                    os.fsync(stream.fileno())
                os.chmod(temporary_name, backup_info["mode"])
                os.replace(temporary_name, destination)
            except BaseException:
                try:
                    os.unlink(temporary_name)
                except FileNotFoundError:
                    pass
                raise
        elif not backup_info["exists"] and current_hash == item["installedSha256"]:
            destination.unlink()

    for relative in sorted(transaction["createdDirectories"], key=lambda value: value.count("/"), reverse=True):
        directory = target / safe_relative(relative)
        try:
            directory.rmdir()
        except OSError:
            pass

    transaction["state"] = "rolled_back"
    atomic_json(record_path, transaction)
    print(f"rollback: PASS ({len(transaction['files'])} files)")
    print(f"transaction: {transaction_dir}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="operation", required=True)
    for operation in ("check", "install"):
        command = subparsers.add_parser(operation)
        command.add_argument("--payload", type=Path, required=True)
        command.add_argument("--target", type=Path, required=True)
        command.add_argument("--transaction-root", type=Path, required=True)
    for operation in ("working-tree-check", "working-tree-install"):
        command = subparsers.add_parser(operation)
        command.add_argument("--source-root", type=Path, default=Path.cwd())
        command.add_argument("--target", type=Path, required=True)
        command.add_argument("--transaction-root", type=Path, required=True)
    rollback_parser = subparsers.add_parser("rollback")
    rollback_parser.add_argument("--transaction", type=Path, required=True)
    rollback_parser.add_argument("--target", type=Path, required=True)
    args = parser.parse_args()

    if args.operation == "rollback":
        rollback(args.transaction, args.target)
        return 0
    if args.operation.startswith("working-tree-"):
        payload = working_tree_payload(args.source_root, args.target)
        if args.operation == "working-tree-check":
            check(payload, args.target, args.transaction_root)
        else:
            install(payload, args.target, args.transaction_root)
        return 0
    if not args.payload.is_file():
        fail(f"payload archive does not exist: {args.payload}")
    if args.operation == "check":
        check(args.payload, args.target, args.transaction_root)
    else:
        install(args.payload, args.target, args.transaction_root)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
