from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tarfile

import pytest

ROOT = Path(__file__).resolve().parents[1]


def load_script(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


deploy = load_script("deploy_release", "deploy-release.py")


def make_payload(path: Path) -> Path:
    files = {
        "shell.qml": (b"new shell contents\n", 0o640),
        "components/NewComponent.qml": (b"new component\n", 0o600),
    }
    entries = [
        {
            "path": name,
            "mode": mode,
            "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        }
        for name, (data, mode) in sorted(files.items())
    ]
    manifest = {
        "schema": 1,
        "releaseId": "collective-4.17.5-" + "b" * 12,
        "releaseVersion": "4.17.5",
        "sourceCommit": "b" * 40,
        "architecture": "x86_64",
        "sourceArchiveSha256": "c" * 64,
        "fileCount": len(entries),
        "files": entries,
    }
    with tarfile.open(path, "w:gz") as archive:
        root = tarfile.TarInfo("payload")
        root.type = tarfile.DIRTYPE
        root.mode = 0o755
        archive.addfile(root)
        for name, (data, mode) in files.items():
            info = tarfile.TarInfo("payload/" + name)
            info.size = len(data)
            info.mode = mode
            archive.addfile(info, __import__("io").BytesIO(data))
        raw = (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()
        info = tarfile.TarInfo("deployment-manifest.json")
        info.size = len(raw)
        info.mode = 0o644
        archive.addfile(info, __import__("io").BytesIO(raw))
    return path


def setup_target(tmp_path: Path) -> tuple[Path, Path, Path]:
    target = tmp_path / "runtime"
    target.mkdir()
    old = target / "shell.qml"
    old.write_bytes(b"old shell contents\n")
    old.chmod(0o600)
    payload = make_payload(tmp_path / "runtime.tar.gz")
    transactions = tmp_path / "transactions"
    return target, payload, transactions



def make_git_checkout(tmp_path: Path) -> tuple[Path, Path]:
    source = tmp_path / "checkout"
    source.mkdir()
    def git(*args: str) -> str:
        result = subprocess.run(["git", "-C", str(source), *args], check=True,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        return result.stdout.strip()

    git("init")
    git("config", "user.email", "tests@example.invalid")
    git("config", "user.name", "Collective tests")
    (source / "plugin").mkdir()
    (source / "plugin" / "source.cpp").write_text("native source\\n")
    artifacts = [
        "Collective/Media/libcollective_mediaplugin.so",
        "Collective/Media/qmldir",
        "Collective/Media/collective_media.qmltypes",
        "Collective/lib/libcollective_media.so",
        "Caelestia/Blobs/libcollective_blobsplugin.so",
        "Caelestia/Blobs/qmldir",
        "Caelestia/Blobs/collective_blobs.qmltypes",
        "Caelestia/lib/libcollective_blobs.so",
    ]
    artifact_hashes = {}
    for relative in artifacts:
        path = source / "qml" / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        data = ("artifact:" + relative).encode()
        path.write_bytes(data)
        artifact_hashes[relative] = hashlib.sha256(data).hexdigest()
    git("add", "plugin", "qml")
    git("commit", "-m", "native baseline")
    native_commit = git("rev-parse", "HEAD")
    (source / "shell.qml").write_text("import QtQuick\\n")
    (source / "Bar.qml").write_text("Item {}\\n")
    (source / "collective-release.json").write_text(json.dumps({
        "version": "4.17.4",
        "nativeModules": {"blobs": "Caelestia.Blobs", "media": "Collective.Media"},
    }))
    (source / "native-build-manifest.json").write_text(json.dumps({
        "sourceCommit": native_commit,
        "releaseVersion": "4.17.4",
        "architecture": "x86_64",
        "nativeModules": {"blobs": "Caelestia.Blobs", "media": "Collective.Media"},
        "artifacts": artifact_hashes,
    }))
    (source / "scripts").mkdir()
    (source / "scripts" / "runtime.py").write_text("print('runtime')\\n")
    (source / "collective-deploy.json").write_text(json.dumps({
        "schema": 1,
        "paths": ["Bar.qml", "shell.qml", "collective-release.json", "qml"],
        "scripts": ["scripts/runtime.py"],
        "generated": ["native-build-manifest.json"],
    }))
    git("add", ".")
    git("commit", "-m", "runtime fixture")
    target = tmp_path / "installed"
    target.mkdir()
    (target / "native-build-manifest.json").write_bytes((source / "native-build-manifest.json").read_bytes())
    return source, target


def test_working_tree_payload_includes_dirty_runtime_and_unique_identity(tmp_path: Path) -> None:
    source, target = make_git_checkout(tmp_path)
    (source / "shell.qml").write_text("modified shell\\n")
    manifest, files = deploy.working_tree_payload(source, target)

    assert manifest["workingTreeDirty"] is True
    assert files["shell.qml"] == b"modified shell\\n"
    assert manifest["sourceCommit"] != manifest["nativeBuildSourceCommit"]
    assert "-wt-" in manifest["releaseId"]
    assert manifest["workingTreeDigest"][:12] in manifest["releaseId"]


def test_working_tree_deployment_refuses_native_source_changes(tmp_path: Path) -> None:
    source, target = make_git_checkout(tmp_path)
    (source / "plugin" / "source.cpp").write_text("changed native source\\n")
    with pytest.raises(SystemExit, match="native plugin sources differ"):
        deploy.working_tree_payload(source, target)


def test_working_tree_deployment_requires_installed_native_manifest(tmp_path: Path) -> None:
    source, target = make_git_checkout(tmp_path)
    (target / "native-build-manifest.json").unlink()
    with pytest.raises(SystemExit, match="installed native-build-manifest.json"):
        deploy.working_tree_payload(source, target)


def test_working_tree_install_and_rollback_use_existing_transaction_engine(tmp_path: Path) -> None:
    source, target = make_git_checkout(tmp_path)
    (source / "shell.qml").write_text("deployed shell\\n")
    payload = deploy.working_tree_payload(source, target)
    transactions = tmp_path / "transactions"

    transaction_dir = deploy.install(payload, target, transactions)
    assert (target / "shell.qml").read_text() == "deployed shell\\n"
    transaction = json.loads((transaction_dir / "transaction.json").read_text())
    assert transaction["state"] == "installed"
    assert transaction["payloadSha256"]

    deploy.rollback(transaction_dir, target)
    assert not (target / "shell.qml").exists()
    assert (target / "native-build-manifest.json").is_file()


def test_check_is_read_only_and_reports_predecessor(tmp_path: Path, capsys) -> None:
    target, payload, transactions = setup_target(tmp_path)
    before = (target / "shell.qml").read_bytes(), (target / "shell.qml").stat().st_mode & 0o777

    manifest, files, created, state, predecessor = deploy.check(payload, target, transactions)

    assert manifest["releaseVersion"] == "4.17.5"
    assert set(files) == {"shell.qml", "components/NewComponent.qml"}
    assert created == ["components"]
    assert predecessor.startswith("unmanaged-")
    assert state["shell.qml"]["mode"] == 0o600
    assert (target / "shell.qml").read_bytes() == before[0]
    assert (target / "shell.qml").stat().st_mode & 0o777 == before[1]
    assert not transactions.exists()
    assert "preflight: PASS" in capsys.readouterr().out


def test_install_preserves_existing_modes_and_uses_payload_mode_for_new_files(tmp_path: Path) -> None:
    target, payload, transactions = setup_target(tmp_path)

    transaction_dir = deploy.install(payload, target, transactions)

    assert (target / "shell.qml").read_bytes() == b"new shell contents\n"
    assert (target / "shell.qml").stat().st_mode & 0o777 == 0o600
    created = target / "components" / "NewComponent.qml"
    assert created.read_bytes() == b"new component\n"
    assert created.stat().st_mode & 0o777 == 0o600
    transaction = json.loads((transaction_dir / "transaction.json").read_text())
    assert transaction["state"] == "installed"
    assert transaction["predecessorId"].startswith("unmanaged-")
    assert transaction["target"] == str(target.resolve())


def test_rollback_restores_overwritten_file_and_removes_new_file(tmp_path: Path) -> None:
    target, payload, transactions = setup_target(tmp_path)
    transaction_dir = deploy.install(payload, target, transactions)

    deploy.rollback(transaction_dir, target)

    restored = target / "shell.qml"
    assert restored.read_bytes() == b"old shell contents\n"
    assert restored.stat().st_mode & 0o777 == 0o600
    assert not (target / "components" / "NewComponent.qml").exists()
    assert not (target / "components").exists()
    transaction = json.loads((transaction_dir / "transaction.json").read_text())
    assert transaction["state"] == "rolled_back"


def test_rollback_refuses_to_overwrite_post_install_user_changes(tmp_path: Path) -> None:
    target, payload, transactions = setup_target(tmp_path)
    transaction_dir = deploy.install(payload, target, transactions)
    (target / "shell.qml").write_text("user modification\n", encoding="utf-8")

    with pytest.raises(SystemExit, match="changed after installation"):
        deploy.rollback(transaction_dir, target)

    assert (target / "shell.qml").read_text() == "user modification\n"
    assert (target / "components" / "NewComponent.qml").is_file()


def test_rollback_recovers_a_partially_restored_transaction(tmp_path: Path) -> None:
    target, payload, transactions = setup_target(tmp_path)
    transaction_dir = deploy.install(payload, target, transactions)
    record = json.loads((transaction_dir / "transaction.json").read_text())
    backup = transaction_dir / "backup" / "shell.qml"
    (target / "shell.qml").write_bytes(backup.read_bytes())
    os.chmod(target / "shell.qml", record["files"]["shell.qml"]["backup"]["mode"])

    deploy.rollback(transaction_dir, target)

    assert (target / "shell.qml").read_bytes() == b"old shell contents\n"
    assert not (target / "components" / "NewComponent.qml").exists()


def test_preflight_rejects_symlink_target_entries(tmp_path: Path) -> None:
    target, payload, transactions = setup_target(tmp_path)
    (target / "shell.qml").unlink()
    (target / "shell.qml").symlink_to(tmp_path / "outside")

    with pytest.raises(SystemExit, match="symlink"):
        deploy.check(payload, target, transactions)


def test_payload_rejects_unlisted_archive_entries(tmp_path: Path) -> None:
    payload = make_payload(tmp_path / "runtime.tar.gz")
    replacement = tmp_path / "extra.tar.gz"
    with tarfile.open(payload, "r:gz") as source, tarfile.open(replacement, "w:gz") as output:
        for member in source.getmembers():
            stream = source.extractfile(member) if member.isfile() else None
            output.addfile(member, stream)
        extra = tarfile.TarInfo("unexpected.txt")
        extra.size = 1
        output.addfile(extra, __import__("io").BytesIO(b"x"))

    with pytest.raises(SystemExit, match="unexpected entry"):
        deploy.load_payload(replacement)
