#!/usr/bin/env python3
"""Index extensionless image files in a single wallpaper directory.

The regular Qt FolderListModel remains responsible for conventional image suffixes.
This helper reads at most 64 bytes from extensionless regular files and emits JSON for
formats whose signatures identify supported raster images. It does not rename files,
write caches, recurse into subdirectories, or continuously watch the filesystem.
"""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Optional

SUPPORTED_MIMES = {
    "image/jpeg", "image/png", "image/gif", "image/webp", "image/bmp", "image/tiff",
}


def sniff_mime(header: bytes) -> Optional[str]:
    """Identify a supported raster image from its leading bytes, or return None."""
    if header.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if header.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if header.startswith((b"GIF87a", b"GIF89a")):
        return "image/gif"
    if header.startswith(b"BM"):
        return "image/bmp"
    # Classic TIFF supports both little-endian (II 2A 00) and big-endian (MM 00 2A) headers.
    if header.startswith((b"II*\x00", b"MM\x00*")):
        return "image/tiff"
    if len(header) >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WEBP":
        return "image/webp"
    return None


def natural_key(value: str):
    return [(0, int(part)) if part.isdigit() else (1, part.casefold())
            for part in re.split(r"(\d+)", value)]


def scan_extensionless(directory: Path) -> list[dict[str, str]]:
    if not directory.is_dir():
        raise NotADirectoryError(str(directory))
    images: list[dict[str, str]] = []
    for path in directory.iterdir():
        if path.name.startswith(".") or path.suffix:
            continue
        try:
            if not path.is_file():
                continue
            with path.open("rb") as handle:
                mime = sniff_mime(handle.read(64))
            if mime not in SUPPORTED_MIMES:
                continue
            absolute = path.absolute()
            images.append({
                "name": path.name,
                "path": str(absolute),
                "url": absolute.as_uri(),
                "mime": mime,
            })
        except (OSError, ValueError):
            # Files disappearing or becoming unreadable during a scan are skipped.
            continue
    images.sort(key=lambda item: natural_key(item["name"]))
    return images


# Extensions admitted into the recursive gallery. Video suffixes deliberately
# create a poster URL but never replace the original `path` used for applying.
IMAGE_MIMES = {
    ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".png": "image/png",
    ".gif": "image/gif", ".webp": "image/webp", ".bmp": "image/bmp",
    ".tif": "image/tiff", ".tiff": "image/tiff",
}
VIDEO_EXTENSIONS = {".mp4", ".webm", ".mkv", ".mov", ".m4v", ".avi"}
MAX_WALK_FILES = 50000
MAX_VIDEO_POSTERS = 256


def create_video_poster(path: Path, cache_dir: Path | None = None, deadline: float | None = None) -> Optional[Path]:
    """Return a cached bounded-size JPEG poster for a video, or None on failure."""
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return None
    try:
        absolute = path.resolve(strict=True)
        stat = absolute.stat()
        identity = f"v1\0{absolute}\0{stat.st_size}\0{stat.st_mtime_ns}"
        cache_key = hashlib.sha256(identity.encode("utf-8", errors="surrogateescape")).hexdigest()
        cache_root = os.environ.get("COLLECTIVE_CACHE_DIR", "").strip()
        base_cache = Path(cache_root).expanduser() if cache_root else Path.home() / ".cache" / "collective"
        cache = cache_dir or (base_cache / "wallpaper-posters")
        poster = cache / f"{cache_key}.jpg"
        if poster.is_file() and poster.stat().st_size > 0:
            return poster
        cache.mkdir(parents=True, exist_ok=True)
    except (OSError, ValueError):
        return None

    # Seek into the clip first; if the clip is shorter or has awkward timestamps,
    # retry from zero. Work is capped per clip and cached across picker openings.
    for seek in ("1", "0"):
        try:
            remaining = deadline - time.monotonic() if deadline is not None else 4.0
            if remaining <= 0:
                break
            attempt_timeout = min(4.0, remaining)
            fd, temp_name = tempfile.mkstemp(prefix=cache_key + ".", suffix=".jpg", dir=cache)
            os.close(fd)
            temporary = Path(temp_name)
            try:
                command = [
                    ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
                    "-ss", seek, "-i", str(absolute), "-map", "0:v:0", "-an", "-sn", "-dn",
                    "-frames:v", "1", "-vf", "scale=960:540:force_original_aspect_ratio=decrease:force_divisible_by=2",
                    "-q:v", "5", "-threads", "2", str(temporary),
                ]
                result = subprocess.run(command, stdout=subprocess.DEVNULL,
                                        stderr=subprocess.DEVNULL, timeout=attempt_timeout, check=False)
                if result.returncode == 0 and temporary.is_file() and temporary.stat().st_size > 0:
                    os.replace(temporary, poster)
                    return poster
            finally:
                try:
                    temporary.unlink()
                except OSError:
                    pass
        except (OSError, subprocess.TimeoutExpired):
            continue
    return None


def scan_media(directory: Path, generate_video_posters: bool = True) -> list[dict[str, str]]:
    """Recursively index visible supported images, extensionless images and videos.

    `path` is always the original asset. `url` is the image/ GIF itself or a cached
    poster for a video, so a preview can never accidentally be applied as wallpaper.
    Symlinks and hidden folders/files are skipped; traversal is bounded.
    """
    directory = directory.expanduser()
    if not directory.is_dir():
        raise NotADirectoryError(str(directory))
    base = directory.resolve()
    entries: list[dict[str, str]] = []
    visited = 0
    poster_attempts = 0
    poster_deadline = time.monotonic() + 15.0
    stop_scan = False
    for dirpath, dirnames, filenames in os.walk(base, topdown=True, followlinks=False):
        dirnames[:] = sorted((d for d in dirnames if not d.startswith(".") and not (Path(dirpath) / d).is_symlink()), key=natural_key)
        for filename in sorted(filenames, key=natural_key):
            visited += 1
            if visited > MAX_WALK_FILES:
                stop_scan = True
                break
            if filename.startswith("."):
                continue
            path = Path(dirpath) / filename
            if path.is_symlink() or not path.is_file():
                continue
            suffix = path.suffix.casefold()
            mime: Optional[str] = None
            preview_url: str
            if suffix in IMAGE_MIMES:
                mime = IMAGE_MIMES[suffix]
                try:
                    absolute = path.resolve(strict=True)
                    preview_url = absolute.as_uri()
                except (OSError, ValueError):
                    continue
            elif not suffix:
                try:
                    with path.open("rb") as handle:
                        mime = sniff_mime(handle.read(64))
                    if mime not in SUPPORTED_MIMES:
                        continue
                    absolute = path.resolve(strict=True)
                    preview_url = absolute.as_uri()
                except (OSError, ValueError):
                    continue
            elif suffix in VIDEO_EXTENSIONS:
                mime = "video/" + ("quicktime" if suffix == ".mov" else suffix[1:])
                try:
                    absolute = path.resolve(strict=True)
                    preview = None
                    if generate_video_posters and poster_attempts < MAX_VIDEO_POSTERS:
                        poster_attempts += 1
                        preview = create_video_poster(absolute, deadline=poster_deadline)
                    preview_url = preview.resolve().as_uri() if preview else absolute.as_uri()
                except (OSError, ValueError):
                    continue
            else:
                continue

            relative_name = path.relative_to(base).as_posix()
            entries.append({
                "name": relative_name,
                "path": str(absolute),
                "source_url": absolute.as_uri(),
                "url": preview_url,
                "mime": mime or "",
            })
        if stop_scan:
            break
    entries.sort(key=lambda item: natural_key(item["name"]))
    return entries


def recursive_self_test() -> None:
    """Exercise recursion and original-path/preview separation without FFmpeg."""
    with tempfile.TemporaryDirectory(prefix="collective-wallpaper-index-test-") as temp_name:
        root = Path(temp_name) / "Pictures"
        (root / "Animated").mkdir(parents=True)
        (root / "Icons").mkdir()
        (root / ".hidden").mkdir()
        (root / "Animated" / "rain.gif").write_bytes(b"GIF89a" + b"\x00" * 16)
        (root / "Icons" / "loop.gif").write_bytes(b"GIF89a" + b"\x00" * 16)
        (root / "Animated" / "no-extension").write_bytes(b"\xff\xd8\xff\xe0" + b"image")
        (root / "Animated" / "classic-tiff").write_bytes(b"II*\x00" + b"\x00" * 16)
        (root / "Icons" / "scan.tiff").write_bytes(b"MM\x00*" + b"\x00" * 16)
        (root / "Animated" / "clip.webm").write_bytes(b"test video placeholder")
        (root / ".hidden" / "ignored.gif").write_bytes(b"GIF89a")
        found = scan_media(root, generate_video_posters=False)
        by_name = {item["name"]: item for item in found}
        expected = {"Animated/rain.gif", "Icons/loop.gif", "Animated/no-extension", "Animated/classic-tiff", "Icons/scan.tiff", "Animated/clip.webm"}
        if set(by_name) != expected:
            raise SystemExit(f"recursive index self-test failed: expected {sorted(expected)}, got {sorted(by_name)}")
        if by_name["Animated/rain.gif"]["mime"] != "image/gif":
            raise SystemExit("recursive index self-test failed: nested GIF MIME is wrong")
        if by_name["Animated/classic-tiff"]["mime"] != "image/tiff" or by_name["Icons/scan.tiff"]["mime"] != "image/tiff":
            raise SystemExit("recursive index self-test failed: TIFF MIME is wrong")
        video = by_name["Animated/clip.webm"]
        if not video["mime"].startswith("video/") or Path(video["path"]).suffix != ".webm":
            raise SystemExit("recursive index self-test failed: video path/type was not preserved")
        if video["url"] != Path(video["path"]).as_uri():
            raise SystemExit("recursive index self-test failed: no-poster fallback URL should preserve source")


def self_test() -> None:
    fixtures = [
        (b"\xff\xd8\xff\xe0", "image/jpeg"),
        (b"\x89PNG\r\n\x1a\n", "image/png"),
        (b"GIF89a", "image/gif"),
        (b"BM", "image/bmp"),
        (b"RIFF\x00\x00\x00\x00WEBP", "image/webp"),
        (b"II*\x00", "image/tiff"),
        (b"MM\x00*", "image/tiff"),
        (b"not an image", None),
    ]
    for data, expected in fixtures:
        actual = sniff_mime(data)
        if actual != expected:
            raise SystemExit(f"signature self-test failed: expected {expected}, got {actual}")
    print("WALLPAPER INDEX SIGNATURE TESTS OK")


def main(argv: list[str]) -> int:
    if argv == ["--self-test"]:
        self_test()
        recursive_self_test()
        print("WALLPAPER INDEX RECURSIVE MEDIA TESTS OK")
        return 0
    if len(argv) != 1:
        print("usage: wallpaper-index.py PICTURES_DIRECTORY | --self-test", file=sys.stderr)
        return 2
    try:
        images = scan_media(Path(argv[0]).expanduser())
    except (OSError, NotADirectoryError) as exc:
        print(f"wallpaper index: {exc}", file=sys.stderr)
        return 1
    print(json.dumps({"images": images}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
