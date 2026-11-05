from __future__ import annotations

import hashlib
import importlib.util
import json
from pathlib import Path
import tarfile

import pytest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("package_deploy", ROOT / "scripts" / "package-deploy.py")
assert SPEC and SPEC.loader
deploy = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(deploy)


def write_allowlist(path: Path, *, paths=None, scripts=None, generated=None) -> None:
    path.write_text(json.dumps({
        "schema": 1,
        "paths": paths if paths is not None else ["shell.qml", "qml"],
        "scripts": scripts if scripts is not None else ["scripts/runtime.py"],
        "generated": generated if generated is not None else ["native-build-manifest.json"],
    }), encoding="utf-8")


def make_source(root: Path) -> tuple[Path, Path]:
    (root / "qml" / "Collective" / "Media").mkdir(parents=True)
    (root / "scripts").mkdir()
    (root / "shell.qml").write_text("import QtQuick\n", encoding="utf-8")
    (root / "qml" / "Collective" / "Media" / "qmldir").write_text("module Collective.Media\n", encoding="utf-8")
    (root / "scripts" / "runtime.py").write_text("print('runtime')\n", encoding="utf-8")
    native_paths = [
        "Collective/Media/libcollective_mediaplugin.so",
        "Collective/Media/qmldir",
        "Collective/Media/collective_media.qmltypes",
        "Collective/lib/libcollective_media.so",
        "Caelestia/Blobs/libcollective_blobsplugin.so",
        "Caelestia/Blobs/qmldir",
        "Caelestia/Blobs/collective_blobs.qmltypes",
        "Caelestia/lib/libcollective_blobs.so",
    ]
    artifacts = {}
    for relative in native_paths:
        native_file = root / "qml" / relative
        native_file.parent.mkdir(parents=True, exist_ok=True)
        native_file.write_bytes(("native:" + relative).encode())
        artifacts[relative] = hashlib.sha256(native_file.read_bytes()).hexdigest()
    (root / "collective-release.json").write_text(json.dumps({
        "version": "4.17.4",
        "nativeModules": {"blobs": "Caelestia.Blobs", "media": "Collective.Media"},
    }), encoding="utf-8")
    (root / "native-build-manifest.json").write_text(json.dumps({
        "sourceCommit": "a" * 40,
        "releaseVersion": "4.17.4",
        "architecture": "x86_64",
        "nativeModules": {"blobs": "Caelestia.Blobs", "media": "Collective.Media"},
        "artifacts": artifacts,
    }), encoding="utf-8")
    source_archive = root.parent / "source.tar.gz"
    with tarfile.open(source_archive, "w:gz") as archive:
        archive.add(root, arcname="collective-v4.17.4-aaaaaaaaaa-patch")
    return source_archive, root / "qml" / native_paths[0]


def test_payload_contains_only_allowlisted_runtime_files(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["shell.qml", "qml", "collective-release.json"])
    entries, metadata = deploy.collect_payload(source, allowlist, source_archive)

    names = {entry["path"] for entry in entries}
    assert names == {
        "shell.qml",
        "qml/Collective/Media/libcollective_mediaplugin.so",
        "qml/Collective/Media/qmldir",
        "qml/Collective/Media/collective_media.qmltypes",
        "qml/Collective/lib/libcollective_media.so",
        "qml/Caelestia/Blobs/libcollective_blobsplugin.so",
        "qml/Caelestia/Blobs/qmldir",
        "qml/Caelestia/Blobs/collective_blobs.qmltypes",
        "qml/Caelestia/lib/libcollective_blobs.so",
        "collective-release.json",
        "native-build-manifest.json",
        "scripts/runtime.py",
    }
    assert metadata["releaseId"] == "collective-4.17.4-aaaaaaaaaaaa"
    assert metadata["sourceArchiveSha256"] == deploy.sha256_file(source_archive)


def test_payload_archive_contains_hash_manifest_and_preserves_modes(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["shell.qml", "qml", "collective-release.json"])
    entries, metadata = deploy.collect_payload(source, allowlist, source_archive)
    output = tmp_path / "runtime.tar.gz"
    digest = deploy.write_payload(source, entries, metadata, output)

    assert output.is_file()
    assert digest == deploy.sha256_file(output)
    with tarfile.open(output, "r:gz") as archive:
        names = set(archive.getnames())
        assert "deployment-manifest.json" in names
        assert "payload/shell.qml" in names
        manifest = json.load(archive.extractfile("deployment-manifest.json"))
        assert manifest["files"] == entries
        shell_info = archive.getmember("payload/shell.qml")
        assert shell_info.mode == (source / "shell.qml").stat().st_mode & 0o777


def test_allowlist_rejects_parent_traversal(tmp_path: Path) -> None:
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["../outside"])
    with pytest.raises(SystemExit, match="unsafe path"):
        deploy.load_allowlist(allowlist)


def test_payload_rejects_symlinked_runtime_entries(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)
    (source / "linked.qml").symlink_to(source / "shell.qml")
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["linked.qml"], scripts=[], generated=[])
    with pytest.raises(SystemExit, match="symlink"):
        deploy.collect_payload(source, allowlist, source_archive)



def test_shared_collector_rejects_nested_symlinks_and_duplicate_allowlist_paths(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["shell.qml", "qml", "shell.qml"], scripts=[], generated=[])
    with pytest.raises(SystemExit, match="duplicate paths"):
        deploy.load_allowlist(allowlist)

    write_allowlist(allowlist, paths=["shell.qml", "qml"], scripts=[], generated=[])
    nested = source / "qml" / "nested-link"
    nested.symlink_to(source / "shell.qml")
    with pytest.raises(SystemExit, match="unsupported runtime payload file type"):
        deploy.collect_payload(source, allowlist, source_archive)


def test_shared_collector_rejects_intermediate_symlink_components(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)

    outside = tmp_path / "outside"
    external_file = outside / "Collective" / "Media" / "outside.qml"
    external_file.parent.mkdir(parents=True)
    external_file.write_text("outside checkout\\n", encoding="utf-8")
    real_directory = source / "qml" / "Collective"
    real_directory.rename(source / "qml" / "Collective-real")
    real_directory.symlink_to(outside / "Collective", target_is_directory=True)

    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["qml/Collective/Media"], scripts=[], generated=[])
    with pytest.raises(SystemExit, match="symlink component"):
        deploy.collect_payload(source, allowlist, source_archive)

    assert external_file.read_bytes() == b"outside checkout\\n"


def test_shared_collector_rejects_symlink_directories_during_traversal(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)

    outside = tmp_path / "outside"
    outside.mkdir()
    external_file = outside / "outside.qml"
    external_file.write_text("outside checkout\\n", encoding="utf-8")
    (source / "qml" / "linked-directory").symlink_to(outside, target_is_directory=True)

    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["qml"], scripts=[], generated=[])
    with pytest.raises(SystemExit, match="symlink component"):
        deploy.collect_payload(source, allowlist, source_archive)

    assert external_file.read_bytes() == b"outside checkout\\n"


def test_payload_rejects_native_hash_mismatch(tmp_path: Path) -> None:
    source = tmp_path / "collective-v4.17.4-aaaaaaaaaa-patch"
    source.mkdir()
    source_archive, _ = make_source(source)
    manifest_path = source / "native-build-manifest.json"
    native = json.loads(manifest_path.read_text(encoding="utf-8"))
    native["artifacts"]["Collective/lib/libcollective_media.so"] = "0" * 64
    manifest_path.write_text(json.dumps(native), encoding="utf-8")
    allowlist = tmp_path / "collective-deploy.json"
    write_allowlist(allowlist, paths=["shell.qml", "qml", "collective-release.json"])
    with pytest.raises(SystemExit, match="hash-mismatched"):
        deploy.collect_payload(source, allowlist, source_archive)
