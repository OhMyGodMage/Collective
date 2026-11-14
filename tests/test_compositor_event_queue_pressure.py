from __future__ import annotations

import importlib.util
import queue
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_bridge():
    path = ROOT / "scripts/compositor-state-bridge.py"
    spec = importlib.util.spec_from_file_location("collective_compositor_bridge_queue_pressure", path)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


def test_full_queue_preserves_first_and_latest_event_timestamps(monkeypatch):
    bridge = load_bridge()
    notifications = queue.Queue(maxsize=1)
    notifications.put_nowait(("event", 1.0))
    bridge._notify_backend_event(notifications, monotonic=lambda: 2.0)

    assert notifications.qsize() == 1
    assert notifications.get_nowait() == ("event", (1.0, 2.0))
