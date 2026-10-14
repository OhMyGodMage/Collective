from __future__ import annotations
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "scripts/wallpaper-index.py"
SPEC = importlib.util.spec_from_file_location("wallpaper_index", HELPER)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def test_sniffs_common_extensionless_image_signatures():
    cases = [
        (b"\xff\xd8\xff\xe0rest", "image/jpeg"),
        (b"\x89PNG\r\n\x1a\nrest", "image/png"),
        (b"GIF89arest", "image/gif"),
        (b"BMrest", "image/bmp"),
        (b"RIFF\x00\x00\x00\x00WEBPrest", "image/webp"),
        (b"II*\x00rest", "image/tiff"),
        (b"MM\x00*rest", "image/tiff"),
        (b"not an image", None),
    ]
    for header, expected in cases:
        assert MODULE.sniff_mime(header) == expected


def test_scans_extensionless_images_without_renaming_or_recursion(tmp_path):
    pictures = tmp_path / "Pictures"
    pictures.mkdir()
    (pictures / "jpg(10)").write_bytes(b"\xff\xd8\xff\xe0image payload")
    (pictures / "jpg(2)").write_bytes(b"\xff\xd8\xff\xe0image payload")
    (pictures / "ordinary.txt").write_text("not an image", encoding="utf-8")
    (pictures / "has-extension.jpg").write_bytes(b"not checked by extensionless helper")
    hidden = pictures / ".hidden"
    hidden.write_bytes(b"\xff\xd8\xff\xe0hidden image")
    sub = pictures / "nested"
    sub.mkdir()
    (sub / "nested-no-extension").write_bytes(b"\xff\xd8\xff\xe0image payload")

    images = MODULE.scan_extensionless(pictures)
    assert [item["name"] for item in images] == ["jpg(2)", "jpg(10)"]
    assert all(item["mime"] == "image/jpeg" for item in images)
    assert all(Path(item["path"]).exists() for item in images)
    assert all(item["url"].startswith("file://") for item in images)
    assert (pictures / "jpg(10)").exists()


def test_indexer_fails_explicitly_for_missing_directory(tmp_path):
    try:
        MODULE.scan_extensionless(tmp_path / "missing")
    except (NotADirectoryError, FileNotFoundError):
        pass
    else:
        raise AssertionError("missing directory should be reported")


def test_recursive_media_scan_includes_animated_icons_and_keeps_video_source(tmp_path):
    pictures = tmp_path / "Pictures"
    (pictures / "Animated").mkdir(parents=True)
    (pictures / "Icons").mkdir()
    (pictures / ".hidden").mkdir()
    (pictures / "Animated" / "rain.gif").write_bytes(b"GIF89a" + b"\x00" * 16)
    (pictures / "Icons" / "loop.gif").write_bytes(b"GIF89a" + b"\x00" * 16)
    (pictures / "Animated" / "extensionless").write_bytes(b"\xff\xd8\xff\xe0" + b"image")
    (pictures / "Animated" / "clip.webm").write_bytes(b"test video placeholder")
    (pictures / ".hidden" / "secret.gif").write_bytes(b"GIF89a")

    rows = MODULE.scan_media(pictures, generate_video_posters=False)
    by_name = {row["name"]: row for row in rows}
    assert set(by_name) == {"Animated/rain.gif", "Icons/loop.gif", "Animated/extensionless", "Animated/clip.webm"}
    assert by_name["Animated/rain.gif"]["mime"] == "image/gif"
    assert by_name["Animated/extensionless"]["mime"] == "image/jpeg"
    assert by_name["Animated/clip.webm"]["mime"].startswith("video/")
    assert Path(by_name["Animated/clip.webm"]["path"]).name == "clip.webm"
    assert by_name["Animated/clip.webm"]["url"] == Path(by_name["Animated/clip.webm"]["path"]).as_uri()

def test_recursive_media_index_exports_original_source_url(tmp_path):
    pictures = tmp_path / "Wallpapers"
    animated = pictures / "Animated"
    animated.mkdir(parents=True)
    (animated / "loop.webm").write_bytes(b"test video placeholder")
    rows = MODULE.scan_media(pictures, generate_video_posters=False)
    assert len(rows) == 1
    row = rows[0]
    assert row["path"].endswith("loop.webm")
    assert row["source_url"] == Path(row["path"]).as_uri()
    assert row["url"] == row["source_url"]


def test_recursive_index_includes_classic_tiff_suffixes(tmp_path):
    pictures = tmp_path / "Pictures"
    pictures.mkdir()
    (pictures / "little.tif").write_bytes(b"II*\x00" + b"\x00" * 16)
    (pictures / "big-endian.tiff").write_bytes(b"MM\x00*" + b"\x00" * 16)
    found = MODULE.scan_media(pictures, generate_video_posters=False)
    by_name = {item["name"]: item for item in found}
    assert by_name["little.tif"]["mime"] == "image/tiff"
    assert by_name["big-endian.tiff"]["mime"] == "image/tiff"


def _minimal_classic_tiff(byte_order):
    import struct
    order = "<" if byte_order == "little" else ">"
    pack = lambda fmt, *values: struct.pack(order + fmt, *values)
    header = (b"II" if order == "<" else b"MM") + pack("H", 42) + pack("I", 8)
    pixel_offset = 8 + 2 + 9 * 12 + 4
    tags = [
        (256, 4, 1, pack("I", 1)),
        (257, 4, 1, pack("I", 1)),
        (258, 3, 1, pack("H", 8) + b"\x00\x00"),
        (259, 3, 1, pack("H", 1) + b"\x00\x00"),
        (262, 3, 1, pack("H", 1) + b"\x00\x00"),
        (273, 4, 1, pack("I", pixel_offset)),
        (277, 3, 1, pack("H", 1) + b"\x00\x00"),
        (278, 4, 1, pack("I", 1)),
        (279, 4, 1, pack("I", 1)),
    ]
    directory = pack("H", len(tags)) + b"".join(
        pack("HHI", tag, kind, count) + value for tag, kind, count, value in tags
    ) + pack("I", 0)
    return header + directory + b"\x00"


def test_installed_qt_tiff_plugin_decodes_classic_tiff_both_byte_orders():
    from PySide6.QtGui import QImage
    for order in ("little", "big"):
        image = QImage.fromData(_minimal_classic_tiff(order), "TIFF")
        assert not image.isNull(), f"Qt TIFF decoder failed for {order}-endian classic TIFF"
        assert (image.width(), image.height()) == (1, 1)
