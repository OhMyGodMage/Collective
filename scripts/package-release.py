#!/usr/bin/env python3
"""Build a deterministic release archive from a clean, validated Git commit."""
from __future__ import annotations

import gzip
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def run_check(args: list[str]) -> None:
    print("+", " ".join(args), flush=True)
    subprocess.run(args, cwd=ROOT, check=True)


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
        raise SystemExit(
            "refusing to package a dirty working tree. Commit intended changes first; "
            "the archive is built from HEAD, not uncommitted files."
        )

    try:
        manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"cannot read collective-release.json: {error}") from error
    version = str(manifest.get("version", "")).strip()
    if not version or not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]*", version):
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

    # Validate the exact clean checkout before taking the reproducible Git archive.
    run_check([sys.executable, "-m", "pytest", "-q"])
    run_check([sys.executable, str(ROOT / "scripts/release-audit.py"), str(ROOT)])
    run_check([sys.executable, str(ROOT / "scripts/stage-release-audit.py")])

    tar_result = subprocess.run(
        ["git", "archive", "--format=tar", f"--prefix={archive_root}/", commit],
        cwd=ROOT,
        check=True,
        stdout=subprocess.PIPE,
    )
    out.parent.mkdir(parents=True, exist_ok=True)
    temporary = out.with_suffix(out.suffix + ".tmp")
    with temporary.open("wb") as raw:
        with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as compressed:
            compressed.write(tar_result.stdout)
    temporary.replace(out)

    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    print(f"source commit: {commit}")
    print(f"archive root:  {archive_root}")
    print(f"archive:       {out}")
    print(f"sha256:        {digest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
