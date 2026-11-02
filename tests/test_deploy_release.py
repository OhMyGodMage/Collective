from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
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
