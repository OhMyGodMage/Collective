from __future__ import annotations

import importlib.util
from pathlib import Path
import subprocess

import pytest

ROOT = Path(__file__).resolve().parents[1]


def load_script(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


audit = load_script("native_module_audit", "native-module-audit.py")
packager = load_script("package_release", "package-release.py")


def make_module_tree(root: Path) -> None:
    for spec in audit.MODULES.values():
        for key in ("plugin", "library"):
            path = root / spec[key]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"placeholder")
        for metadata in spec["metadata"]:
            path = root / metadata
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("module metadata", encoding="utf-8")


def fake_info(*, needed=(), rpath=(), runpath=(), machine="Advanced Micro Devices X86-64", elf_class="ELF64"):
    return {
        "machine": machine, "class": elf_class, "soname": None,
        "needed": list(needed), "rpath": list(rpath), "runpath": list(runpath),
    }


def test_generated_cache_artifacts_are_removed_before_archive(tmp_path: Path) -> None:
    pytest_cache = tmp_path / ".pytest_cache" / "v" / "cache"
    python_cache = tmp_path / "scripts" / "__pycache__"
    test_cache = tmp_path / "tests" / "__pycache__"
    pytest_cache.mkdir(parents=True)
    python_cache.mkdir(parents=True)
    test_cache.mkdir(parents=True)
    (pytest_cache / "nodeids").write_text("generated", encoding="utf-8")
    (python_cache / "module.cpython-314.pyc").write_bytes(b"bytecode")
    (test_cache / "test_example.cpython-314.pyc").write_bytes(b"bytecode")
    (tmp_path / "scripts" / "ordinary.py").write_text("print('kept')\n", encoding="utf-8")

    assert packager.generated_artifacts(tmp_path)
    packager.clean_generated_artifacts(tmp_path)

    assert packager.generated_artifacts(tmp_path) == []
    assert (tmp_path / "scripts" / "ordinary.py").is_file()


def test_generated_artifact_check_fails_closed(tmp_path: Path) -> None:
    cache = tmp_path / "module" / "__pycache__"
    cache.mkdir(parents=True)
    (cache / "module.pyc").write_bytes(b"bytecode")

    with pytest.raises(SystemExit, match="generated cache artifacts remain"):
        packager.assert_no_generated_artifacts(tmp_path)


def test_missing_build_dependency_fails_closed(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(packager.shutil, "which", lambda tool: None if tool == "ninja" else "/usr/bin/" + tool)
    with pytest.raises(SystemExit, match="ninja"):
        packager.require_tools()


def test_failed_build_command_propagates(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    def failed(*args, **kwargs):
        raise subprocess.CalledProcessError(1, args[0])
    monkeypatch.setattr(packager.subprocess, "run", failed)
    with pytest.raises(subprocess.CalledProcessError):
        packager.run_check(["cmake", "--build", str(tmp_path)])


def test_missing_native_artifact_fails_before_archive(tmp_path: Path) -> None:
    with pytest.raises(SystemExit, match="did not produce required artifact"):
        packager.overlay_native_artifacts(tmp_path / "install", tmp_path / "release")


def test_overlay_replaces_stale_tracked_binaries(tmp_path: Path) -> None:
    install, release = tmp_path / "install", tmp_path / "release"
    relative = packager.NATIVE_PATHS[0]
    fresh, stale = install / "usr" / relative, release / "qml" / relative
    fresh.parent.mkdir(parents=True)
    stale.parent.mkdir(parents=True)
    fresh.write_bytes(b"fresh-build")
    stale.write_bytes(b"stale-tracked-binary")
    for other in packager.NATIVE_PATHS[1:]:
        src = install / "usr" / other
        src.parent.mkdir(parents=True, exist_ok=True)
        src.write_bytes(b"fresh")
    packager.overlay_native_artifacts(install, release)
    assert stale.read_bytes() == b"fresh-build"
    assert all((release / "qml" / item).is_file() for item in packager.NATIVE_PATHS)


def test_audit_rejects_missing_module_layout(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    make_module_tree(tmp_path)
    monkeypatch.setattr(audit.shutil, "which", lambda _: "/usr/bin/readelf")
    monkeypatch.setattr(audit, "ldconfig_paths", lambda: {})
    monkeypatch.setattr(audit, "dynamic_info", lambda path: fake_info(runpath=["$ORIGIN/../lib"]))
    (tmp_path / audit.MODULES["Collective.Media"]["plugin"]).unlink()
    errors, _ = audit.audit(tmp_path, "x86_64")
    assert any("missing native binary" in error for error in errors)


def test_audit_rejects_unresolved_dependency(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    make_module_tree(tmp_path)
    monkeypatch.setattr(audit.shutil, "which", lambda _: "/usr/bin/readelf")
    monkeypatch.setattr(audit, "ldconfig_paths", lambda: {})
    monkeypatch.setattr(audit, "dynamic_info", lambda path: fake_info(
        needed=["libUnavailable.so.99"], runpath=["$ORIGIN/../lib"]
    ))
    errors, _ = audit.audit(tmp_path, "x86_64")
    assert any("libUnavailable.so.99 cannot be resolved" in error for error in errors)


def test_rpath_is_inherited_but_runpath_is_not(tmp_path: Path) -> None:
    owner = tmp_path / "app" / "bin" / "plugin.so"
    inherited = tmp_path / "app" / "lib"
    (owner.parent).mkdir(parents=True)
    inherited.mkdir(parents=True)
    (inherited / "libchild.so").touch()
    cache = {}
    rpath_info = fake_info(rpath=["$ORIGIN/../lib"])
    resolved, child_rpath = audit.resolve_needed("libchild.so", owner, rpath_info, [], cache, [])
    assert resolved == (inherited / "libchild.so").resolve()
    assert child_rpath == [inherited.resolve()]
    runpath_info = fake_info(runpath=["$ORIGIN/../lib"])
    resolved, child_rpath = audit.resolve_needed("libchild.so", owner, runpath_info, [], cache, [])
    assert resolved == (inherited / "libchild.so").resolve()
    assert child_rpath == []


def test_inherited_rpath_resolves_grandchild_but_runpath_does_not(tmp_path: Path) -> None:
    app = tmp_path / "app"
    plugin = app / "bin" / "plugin.so"
    child = app / "lib" / "libchild.so"
    grandchild = app / "lib" / "libgrandchild.so"
    child.parent.mkdir(parents=True)
    child.touch()
    grandchild.touch()
    inherited = [app / "lib"]
    child_info = fake_info()
    resolved, _ = audit.resolve_needed("libgrandchild.so", child, child_info, inherited, {}, [])
    assert resolved == grandchild.resolve()
    resolved, _ = audit.resolve_needed("libgrandchild.so", child, child_info, [], {}, [])
    assert resolved is None


def test_audit_checks_architecture_of_transitive_dependencies(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    make_module_tree(tmp_path)
    system_lib = tmp_path / "system" / "libbad.so"
    system_lib.parent.mkdir()
    system_lib.touch()
    plugin_path = (tmp_path / audit.MODULES["Collective.Media"]["plugin"]).resolve()
    media_lib = (tmp_path / audit.MODULES["Collective.Media"]["library"]).resolve()
    blobs_plugin = (tmp_path / audit.MODULES["Caelestia.Blobs"]["plugin"]).resolve()
    blobs_lib = (tmp_path / audit.MODULES["Caelestia.Blobs"]["library"]).resolve()
    monkeypatch.setattr(audit.shutil, "which", lambda _: "/usr/bin/readelf")
    monkeypatch.setattr(audit, "ldconfig_paths", lambda: {"libbad.so": [system_lib]})
    def info(path: Path):
        if path.resolve() == plugin_path:
            return fake_info(needed=["libcollective_media.so"], runpath=["$ORIGIN/../lib"])
        if path.resolve() == media_lib:
            return fake_info(needed=["libMpvQt.so.4", "libbad.so"], runpath=["$ORIGIN/../lib"])
        if path.resolve() in (blobs_plugin, blobs_lib):
            return fake_info(runpath=["$ORIGIN/../lib"])
        return fake_info(machine="AArch64")
    monkeypatch.setattr(audit, "dynamic_info", info)
    # The QML plugin depends on the backing library; MpvQt is a dependency
    # of that backing library, not of the thin QML plugin itself.
    libdir = tmp_path / "controlled"
    libdir.mkdir()
    (libdir / "libMpvQt.so.4").touch()
    monkeypatch.setattr(audit, "ldconfig_paths", lambda: {
        "libcollective_media.so": [(tmp_path / audit.MODULES["Collective.Media"]["library"])],
        "libMpvQt.so.4": [libdir / "libMpvQt.so.4"],
        "libbad.so": [system_lib],
    })
    errors, _ = audit.audit(tmp_path, "x86_64")
    assert any("does not match x86_64" in error for error in errors), errors


def test_machine_check_includes_elf_class() -> None:
    assert audit.machine_matches(fake_info(), "x86_64")
    assert not audit.machine_matches(fake_info(elf_class="ELF32"), "x86_64")


def test_ancestor_rpath_remains_available_through_child_runpath(tmp_path: Path) -> None:
    app = tmp_path / "app"
    plugin = app / "bin" / "plugin.so"
    child = app / "lib" / "libchild.so"
    child.parent.mkdir(parents=True)
    child.touch()
    parent_info = fake_info(rpath=["$ORIGIN/../lib"])
    _, inherited = audit.resolve_needed("libchild.so", plugin, parent_info, [], {}, [])
    child_info = fake_info(runpath=["$ORIGIN/other"])
    resolved, _ = audit.resolve_needed("libgrandchild.so", child, child_info, inherited, {}, [])
    assert resolved is None
    resolved, _ = audit.resolve_needed("libchild.so", child, child_info, inherited, {}, [])
    assert resolved == child.resolve()


def test_media_requires_mpvqt_on_backing_library_not_qml_plugin(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    make_module_tree(tmp_path)
    plugin_path = (tmp_path / audit.MODULES["Collective.Media"]["plugin"]).resolve()
    media_lib = (tmp_path / audit.MODULES["Collective.Media"]["library"]).resolve()
    monkeypatch.setattr(audit.shutil, "which", lambda _: "/usr/bin/readelf")
    monkeypatch.setattr(audit, "ldconfig_paths", lambda: {
        "libcollective_media.so": [media_lib],
        "libMpvQt.so.4": [Path("/usr/lib/libMpvQt.so.4")],
    })

    def info(path: Path):
        if path.resolve() == plugin_path:
            return fake_info(needed=["libcollective_media.so"], runpath=["$ORIGIN/../lib"])
        if path.resolve() == media_lib:
            return fake_info(needed=["libMpvQt.so.4"], runpath=["$ORIGIN/../lib"])
        return fake_info(runpath=["$ORIGIN/../lib"])

    monkeypatch.setattr(audit, "dynamic_info", info)
    errors, _ = audit.audit(tmp_path, "x86_64")
    assert not any("expected dependency matching 'libMpvQt.so.' is absent" in error for error in errors), errors

    def missing_mpvqt(path: Path):
        result = info(path)
        if path.resolve() == media_lib:
            return fake_info(needed=[], runpath=["$ORIGIN/../lib"])
        return result

    monkeypatch.setattr(audit, "dynamic_info", missing_mpvqt)
    errors, _ = audit.audit(tmp_path, "x86_64")
    assert any("Collective/lib/libcollective_media.so: expected dependency matching 'libMpvQt.so.' is absent" in error for error in errors), errors
