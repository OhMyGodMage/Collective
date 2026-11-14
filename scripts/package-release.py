#!/usr/bin/env python3
"""Build a release archive from a clean, validated Git commit and fresh native modules."""
from __future__ import annotations

import gzip
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from versioning import is_valid_version
NATIVE_PATHS = (
    Path("Collective/Media/libcollective_mediaplugin.so"),
    Path("Collective/Media/qmldir"),
    Path("Collective/Media/collective_media.qmltypes"),
    Path("Collective/lib/libcollective_media.so"),
    Path("Caelestia/Blobs/libcollective_blobsplugin.so"),
    Path("Caelestia/Blobs/qmldir"),
    Path("Caelestia/Blobs/collective_blobs.qmltypes"),
    Path("Caelestia/lib/libcollective_blobs.so"),
)


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, check=True, capture_output=True, text=True,
    )
    return result.stdout.strip()


def run_check(args: list[str], *, cwd: Path = ROOT, env: dict[str, str] | None = None) -> None:
    print("+", " ".join(args), flush=True)
    subprocess.run(args, cwd=cwd, env=env, check=True)


def require_tools() -> None:
    for tool in ("cmake", "ninja", "c++", "readelf"):
        if shutil.which(tool) is None:
            raise SystemExit(f"required native release tool is missing: {tool}")


def generated_artifacts(root: Path) -> list[Path]:
    found: list[Path] = []
    for current, directories, files in os.walk(root, topdown=True, followlinks=False):
        current_path = Path(current)
        for name in tuple(directories):
            if name in {".pytest_cache", "__pycache__"}:
                found.append((current_path / name).relative_to(root))
                directories.remove(name)
        for name in files:
            if Path(name).suffix in {".pyc", ".pyo"}:
                found.append((current_path / name).relative_to(root))
    return sorted(found)


def assert_no_generated_artifacts(root: Path) -> None:
    remaining = generated_artifacts(root)
    if remaining:
        details = ", ".join(path.as_posix() for path in remaining)
        raise SystemExit(f"generated cache artifacts remain in release tree: {details}")


def clean_generated_artifacts(root: Path) -> None:
    for relative in generated_artifacts(root):
        path = root / relative
        if path.is_dir() and not path.is_symlink():
            shutil.rmtree(path)
        else:
            path.unlink()
    assert_no_generated_artifacts(root)


def overlay_native_artifacts(install_root: Path, release_tree: Path) -> None:
    for relative in NATIVE_PATHS:
        installed = install_root / "usr" / relative
        target = release_tree / "qml" / relative
        if not installed.is_file():
            raise SystemExit(f"native build did not produce required artifact: {installed}")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(installed, target)


def main() -> int:
    if len(sys.argv) > 2:
        raise SystemExit("usage: python scripts/package-release.py [OUTPUT.tar.gz]")
    try:
        repo_root = Path(git("rev-parse", "--show-toplevel")).resolve()
    except (subprocess.CalledProcessError, FileNotFoundError) as error:
        raise SystemExit(f"cannot identify a Git checkout: {error}") from error
    if repo_root != ROOT:
        raise SystemExit(f"run packaging from the repository checkout: {ROOT}")
    dirty = git("status", "--porcelain", "--untracked-files=normal")
    if dirty:
        raise SystemExit("refusing to package a dirty working tree. Commit intended changes first.")

    try:
        manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"cannot read collective-release.json: {error}") from error
    version = str(manifest.get("version", "")).strip()
    if not is_valid_version(version):
        raise SystemExit(f"invalid release version in collective-release.json: {version!r}")

    commit = git("rev-parse", "HEAD")
    short_commit = commit[:10]
    archive_root = f"collective-v{version}-{short_commit}-patch"
    out = (
        Path(sys.argv[1]).expanduser().resolve()
        if len(sys.argv) == 2
        else ROOT.parent / f"{archive_root}.tar.gz"
    )
    if out.is_relative_to(ROOT):
        raise SystemExit("archive output must be outside the Git working tree")

    require_tools()

    with tempfile.TemporaryDirectory(prefix="collective-release-") as temporary:
        temp = Path(temporary)
        source_tree = temp / "source"
        source_tree.mkdir()
        tar_result = subprocess.run(
            ["git", "archive", "--format=tar", f"--prefix={archive_root}/", commit],
            cwd=ROOT, check=True, stdout=subprocess.PIPE,
        )
        import tarfile
        import io
        with tarfile.open(fileobj=io.BytesIO(tar_result.stdout), mode="r:") as archive:
            archive.extractall(source_tree, filter="data")
        release_tree = source_tree / archive_root

        # Validate and build only the exact tree exported from the pinned commit.
        run_check([sys.executable, "-m", "pytest", "-q"], cwd=release_tree)
        run_check([
            sys.executable, str(release_tree / "scripts/release-audit.py"), str(release_tree),
        ], cwd=release_tree)
        run_check([
            sys.executable, str(release_tree / "scripts/stage-release-audit.py"),
        ], cwd=release_tree)

        build = temp / "build"
        install_root = temp / "install"
        run_check([
            "cmake", "-S", str(release_tree / "plugin"), "-B", str(build), "-G", "Ninja",
            "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_INSTALL_PREFIX=/usr",
        ])
        run_check(["cmake", "--build", str(build), "--parallel"])
        run_check([
            "cmake", "--install", str(build), "--prefix", "/usr",
        ], env={**os.environ, "DESTDIR": str(install_root)})

        overlay_native_artifacts(install_root, release_tree)

        audit_root = release_tree / "qml"
        audit_report_path = temp / "native-module-audit.json"
        run_check([
            sys.executable, str(release_tree / "scripts/native-module-audit.py"),
            str(audit_root), "--machine", "x86_64", "--json", str(audit_report_path),
        ])
        audit_report = json.loads(audit_report_path.read_text(encoding="utf-8"))
        cmake_version = subprocess.run(
            ["cmake", "--version"], check=True, capture_output=True, text=True,
        ).stdout.splitlines()[0]
        compiler_version = subprocess.run(
            ["c++", "--version"], check=True, capture_output=True, text=True,
        ).stdout.splitlines()[0]

        metadata = {
            "schema": 1,
            "sourceCommit": commit,
            "releaseVersion": version,
            "architecture": "x86_64",
            "buildType": "Release",
            "buildSystem": "CMake + Ninja",
            "cmakeVersion": cmake_version,
            "compilerVersion": compiler_version,
            "nativeModules": manifest.get("nativeModules", {}),
            "elfDependencies": {
                module: {
                    artifact: {
                        "soname": info["soname"],
                        "needed": info["needed"],
                        "rpath": info["rpath"],
                        "runpath": info["runpath"],
                    }
                    for artifact, info in details.items()
                }
                for module, details in audit_report["modules"].items()
            },
            "artifacts": {
                str(relative): hashlib.sha256((release_tree / "qml" / relative).read_bytes()).hexdigest()
                for relative in NATIVE_PATHS
            },
        }
        (release_tree / "native-build-manifest.json").write_text(
            json.dumps(metadata, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )

        # Re-audit after writing the release tree so packaging validates the exact files archived.
        run_check([
            sys.executable, str(release_tree / "scripts/native-module-audit.py"),
            str(release_tree / "qml"), "--machine", "x86_64",
        ])

        # Tests and audits run inside the exact source export; remove their generated
        # caches before archiving and fail closed if any cache artifacts remain.
        clean_generated_artifacts(release_tree)

        tar_output = subprocess.run(
            ["tar", "--sort=name", "--owner=0", "--group=0", "--numeric-owner",
             "--mtime=@0", "-cf", "-", archive_root],
            cwd=source_tree, check=True, stdout=subprocess.PIPE,
        ).stdout
        out.parent.mkdir(parents=True, exist_ok=True)
        temporary_output = out.with_suffix(out.suffix + ".tmp")
        with temporary_output.open("wb") as raw:
            with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as compressed:
                compressed.write(tar_output)
        temporary_output.replace(out)

    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    print(f"source commit: {commit}")
    print(f"archive root:  {archive_root}")
    print(f"archive:       {out}")
    print(f"sha256:        {digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
