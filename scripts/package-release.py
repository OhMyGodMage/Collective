#!/usr/bin/env python3
"""Audit and create a reproducible Collective patch archive."""
from __future__ import annotations

import gzip
import hashlib
import os
import subprocess
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if not ROOT.name.startswith("collective-v") or not ROOT.name.endswith("-patch"):
    raise SystemExit(f"unexpected patch directory name: {ROOT.name}")

out = Path(sys.argv[1]).expanduser().resolve() if len(sys.argv) > 1 else ROOT.parent / f"{ROOT.name}.tar.gz"

# Run the same source-level audit used by the installer before packaging.
subprocess.run([sys.executable, str(ROOT / "scripts/release-audit.py"), str(ROOT)], check=True)

# Verify the preserved foundation without depending on external sha256sum.
for raw in (ROOT / "FOUNDATION-SHA256SUMS").read_text().splitlines():
    if not raw.strip():
        continue
    expected, rel = raw.split(None, 1)
    rel = rel.lstrip(" *")
    path = ROOT / rel
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != expected:
        raise SystemExit(f"foundation checksum mismatch: {rel}")

skip_parts = {"__pycache__", ".git", ".pytest_cache"}
paths = [p for p in ROOT.rglob("*") if not any(part in skip_parts for part in p.relative_to(ROOT).parts) and p.suffix != ".pyc"]
paths.sort(key=lambda p: p.relative_to(ROOT).as_posix())

out.parent.mkdir(parents=True, exist_ok=True)
tmp = out.with_suffix(out.suffix + ".tmp")
with tmp.open("wb") as raw_out:
    with gzip.GzipFile(filename="", mode="wb", fileobj=raw_out, mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.PAX_FORMAT) as tar:
            # Add the top-level directory explicitly.
            root_info = tarfile.TarInfo(ROOT.name)
            root_info.type = tarfile.DIRTYPE
            root_info.mode = 0o755
            root_info.uid = root_info.gid = 0
            root_info.uname = root_info.gname = ""
            root_info.mtime = 0
            tar.addfile(root_info)

            for path in paths:
                rel = path.relative_to(ROOT)
                arcname = f"{ROOT.name}/{rel.as_posix()}"
                info = tar.gettarinfo(str(path), arcname=arcname)
                info.uid = info.gid = 0
                info.uname = info.gname = ""
                info.mtime = 0
                if info.isfile():
                    # Preserve executability for scripts, normalize everything else.
                    executable = os.access(path, os.X_OK) or path.suffix in {".py", ".fish"}
                    info.mode = 0o755 if executable else 0o644
                    with path.open("rb") as src:
                        tar.addfile(info, src)
                else:
                    info.mode = 0o755
                    tar.addfile(info)

tmp.replace(out)
digest = hashlib.sha256(out.read_bytes()).hexdigest()
print(f"archive: {out}")
print(f"sha256:  {digest}")
