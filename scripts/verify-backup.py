#!/usr/bin/env python3
"""Compare rollback data, modes and link targets without following symlinks."""
import hashlib
import os
from pathlib import Path
import stat
import sys


def snapshot(root):
    result = {}
    for path in [root, *sorted(root.rglob("*"))]:
        info = path.lstat()
        mode = info.st_mode
        if stat.S_ISLNK(mode):
            data = os.readlink(path)
        elif stat.S_ISREG(mode):
            digest = hashlib.sha256()
            with path.open("rb") as stream:
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(block)
            data = digest.hexdigest()
        elif stat.S_ISDIR(mode):
            data = None
        else:
            raise ValueError(f"Unexpected special file in shell tree: {path}")
        result[str(path.relative_to(root))] = (mode, data)
    return result


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: verify-backup.py ORIGINAL COPY")
    try:
        if snapshot(Path(sys.argv[1])) != snapshot(Path(sys.argv[2])):
            raise ValueError("Rollback copy differs from the live tree")
    except (OSError, ValueError) as error:
        raise SystemExit(str(error))
