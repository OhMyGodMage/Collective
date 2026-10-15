from __future__ import annotations

import importlib.util
import socket
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_bridge():
    path = ROOT / "scripts/compositor-state-bridge.py"
    spec = importlib.util.spec_from_file_location(
        "collective_compositor_bridge_shutdown", path
    )
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


def test_hyprland_event_reader_shutdown_unblocks_and_cleans_up(monkeypatch, tmp_path):
    bridge = load_bridge()
    socket_path = str(tmp_path / "hyprland-events.sock")
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(socket_path)
    server.listen(1)
    monkeypatch.setattr(
        bridge.HyprlandBackend, "event_socket", staticmethod(lambda: socket_path)
    )
    bridge.ACTIVE_SOCKET = None

    backend = bridge.HyprlandBackend()
    events = backend.events()
    received = []
    failures = []
    finished = threading.Event()

    def consume():
        try:
            received.extend(events)
        except Exception as exc:
            failures.append(exc)
        finally:
            finished.set()

    thread = threading.Thread(target=consume, daemon=True)
    peer = None
    try:
        thread.start()
        peer, _ = server.accept()
        deadline = time.monotonic() + 1.0
        while bridge.ACTIVE_SOCKET is None and time.monotonic() < deadline:
            time.sleep(0.005)

        assert bridge.ACTIVE_SOCKET is not None
        bridge.stop_active_stream()
        thread.join(timeout=1.0)

        assert finished.is_set(), "event reader did not exit after socket shutdown"
        assert not thread.is_alive(), "event reader thread remained alive"
        assert bridge.ACTIVE_SOCKET is None
        assert received == []
        assert failures == []
    finally:
        bridge.stop_active_stream()
        if peer is not None:
            peer.close()
        server.close()
        if thread.is_alive():
            thread.join(timeout=1.0)
