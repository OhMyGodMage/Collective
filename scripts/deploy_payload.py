"""Shared runtime payload collection and native-artifact validation."""
from __future__ import annotations
import hashlib
import json
from pathlib import Path, PurePosixPath
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from versioning import is_valid_version
import stat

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

def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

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

def load_allowlist(path: Path) -> tuple[list[str], list[str], list[str]]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read deployment allowlist {path}: {error}")
    if not isinstance(data, dict) or data.get("schema") != 1:
        fail("unsupported collective-deploy.json schema")
    groups = [data.get(key) for key in ("paths", "scripts", "generated")]
    if not all(isinstance(items, list) and all(isinstance(item, str) for item in items) for items in groups):
        fail("deployment allowlist paths/scripts/generated must be string arrays")
    normalized = [safe_relative(item).as_posix() for group in groups for item in group]
    if len(set(normalized)) != len(normalized):
        fail("deployment allowlist contains duplicate paths")
    return groups[0], groups[1], groups[2]

def source_path_without_symlinks(source_root: Path, relative: str) -> Path:
    """Return a source path only when every component below the root is non-symlink."""
    current = source_root
    for part in PurePosixPath(relative).parts:
        current = current / part
        try:
            info = current.lstat()
        except FileNotFoundError:
            return current
        if stat.S_ISLNK(info.st_mode):
            fail(f"deployment path contains a symlink component: {relative}")
    return current


def collect_runtime_files(source_root: Path, allowlist_path: Path) -> tuple[list[dict], dict[str, bytes]]:
    paths, scripts, generated = load_allowlist(allowlist_path)
    selected: set[str] = set()
    for entry in paths + scripts + generated:
        relative = safe_relative(entry).as_posix()
        candidate = source_path_without_symlinks(source_root, relative)
        if not candidate.exists():
            fail(f"required deployment path is missing: {relative}")
        info = candidate.lstat()
        if stat.S_ISREG(info.st_mode):
            selected.add(relative)
        elif stat.S_ISDIR(info.st_mode):
            for child in sorted(candidate.rglob("*")):
                child_rel = child.relative_to(source_root).as_posix()
                child = source_path_without_symlinks(source_root, child_rel)
                child_info = child.lstat()
                if stat.S_ISDIR(child_info.st_mode):
                    continue
                if not stat.S_ISREG(child_info.st_mode):
                    fail(f"unsupported runtime payload file type: {child_rel}")
                selected.add(child_rel)
        else:
            fail(f"deployment path is not a regular file or directory: {relative}")
    entries, files = [], {}
    for relative in sorted(selected):
        path = source_path_without_symlinks(source_root, relative)
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            fail(f"runtime payload entry is not a regular file: {relative}")
        data = path.read_bytes()
        files[relative] = data
        entries.append({"path": relative, "mode": stat.S_IMODE(info.st_mode), "size": len(data), "sha256": sha256_bytes(data)})
    return entries, files

def load_release_metadata(source_root: Path) -> tuple[dict, dict]:
    try:
        release = json.loads((source_root / "collective-release.json").read_text(encoding="utf-8"))
        native = json.loads((source_root / NATIVE_MANIFEST).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"release metadata is missing or invalid: {error}")
    if not isinstance(release, dict) or not isinstance(native, dict):
        fail("release metadata or native build manifest is malformed")
    version, commit = str(release.get("version", "")).strip(), str(native.get("sourceCommit", "")).strip()
    if not is_valid_version(version) or len(commit) != 40 or any(c not in "0123456789abcdef" for c in commit.lower()):
        fail("release version or native build sourceCommit is invalid")
    if native.get("releaseVersion") != version:
        fail("native build manifest releaseVersion does not match collective-release.json")
    if native.get("nativeModules") != release.get("nativeModules"):
        fail("native build manifest module identities do not match collective-release.json")
    if native.get("architecture") != "x86_64":
        fail("runtime payload currently supports only the validated x86_64 native build")
    return release, native

def validate_native_artifacts(entries: list[dict], native: dict) -> None:
    entry_map = {entry["path"]: entry for entry in entries}
    artifacts = native.get("artifacts")
    if not isinstance(artifacts, dict) or set(artifacts) != REQUIRED_NATIVE_ARTIFACTS:
        fail("native build manifest does not describe the complete required native module set")
    for artifact, expected_hash in artifacts.items():
        relative = f"qml/{safe_relative(artifact).as_posix()}"
        actual = entry_map.get(relative)
        if actual is None or actual["sha256"] != expected_hash:
            fail(f"native artifact is missing from payload or hash-mismatched: {relative}")

def collect_payload(source_root: Path, allowlist_path: Path) -> tuple[list[dict], dict[str, bytes], dict, dict]:
    entries, files = collect_runtime_files(source_root, allowlist_path)
    release, native = load_release_metadata(source_root)
    validate_native_artifacts(entries, native)
    return entries, files, release, native
