from __future__ import annotations

import importlib.util
import queue
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]


def load_bridge():
    path = ROOT / "scripts/compositor-state-bridge.py"
    spec = importlib.util.spec_from_file_location("collective_compositor_bridge_debounce", path)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now


class ScheduledNotifications:
    """Deterministic queue that advances a fake clock instead of sleeping."""

    def __init__(self, clock: FakeClock, notifications):
        self.clock = clock
        self.notifications = sorted(notifications, key=lambda item: item[0])

    def get(self, timeout=None):
        if not self.notifications:
            raise AssertionError("consumer waited with no scheduled terminal event")
        arrival, notification = self.notifications[0]
        if timeout is None:
            self.clock.now = max(self.clock.now, arrival)
            self.notifications.pop(0)
            return notification

        deadline = self.clock.now + timeout
        if arrival <= deadline:
            self.clock.now = max(self.clock.now, arrival)
            self.notifications.pop(0)
            return notification

        self.clock.now = deadline
        raise queue.Empty


class FakeBackend:
    name = "Test"

    def __init__(self):
        self.snapshot_calls = 0

    def snapshot(self):
        self.snapshot_calls += 1
        return {"generation": self.snapshot_calls}

    def events(self):
        return iter(())


def event():
    return ("event", None)


def ended():
    return ("end", None)


def test_one_snapshot_for_many_events_inside_quiet_window(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    notifications = ScheduledNotifications(clock, [
        (0.000, event()),
        (0.010, event()),
        (0.020, event()),
        (0.100, ended()),
    ])
    backend = FakeBackend()

    bridge.consume_event_notifications(
        backend, "", notifications, quiet_window=0.050, monotonic=clock.monotonic
    )

    assert backend.snapshot_calls == 1
    assert clock.now == pytest.approx(0.100)
    capsys.readouterr()


def test_later_event_after_quiet_window_causes_a_new_snapshot(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    notifications = ScheduledNotifications(clock, [
        (0.000, event()),
        (0.010, event()),
        (0.080, event()),
        (0.150, ended()),
    ])
    backend = FakeBackend()

    bridge.consume_event_notifications(
        backend, "", notifications, quiet_window=0.050, monotonic=clock.monotonic
    )

    assert backend.snapshot_calls == 2
    capsys.readouterr()


def test_sustained_events_trigger_snapshots_within_maximum_latency(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    notifications = ScheduledNotifications(clock, [
        (time, event()) for time in [i / 50 for i in range(17)]
    ] + [(0.350, ended())])
    backend = FakeBackend()

    bridge.consume_event_notifications(
        backend, "", notifications,
        quiet_window=0.050, max_latency=0.100,
        monotonic=clock.monotonic,
    )

    # Continuous events cannot keep extending a single trailing debounce forever.
    assert backend.snapshot_calls == 4
    assert clock.now == pytest.approx(0.350)
    capsys.readouterr()


def test_queue_pressure_preserves_batch_start_for_maximum_latency(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    bounded = queue.Queue(maxsize=1)

    # Simulate the reader replacing its queued marker while the consumer is
    # delayed by other work. The queue stays bounded at one event marker.
    for timestamp in (0.000, 0.020, 0.040, 0.060):
        clock.now = timestamp
        bridge._notify_backend_event(bounded, monotonic=clock.monotonic)
        assert bounded.qsize() <= 1

    marker = bounded.get_nowait()
    assert marker == ("event", (0.000, 0.060))

    # The consumer resumes at 200 ms, after the 100 ms maximum deadline.
    # It must flush at its first opportunity instead of restarting the
    # maximum-latency clock from the most recent queued event.
    clock.now = 0.200
    notifications = ScheduledNotifications(clock, [
        (0.200, marker),
        (0.300, ended()),
    ])

    class TimedBackend(FakeBackend):
        def __init__(self):
            super().__init__()
            self.snapshot_times = []

        def snapshot(self):
            self.snapshot_times.append(clock.now)
            return super().snapshot()

    backend = TimedBackend()
    bridge.consume_event_notifications(
        backend, "", notifications,
        quiet_window=0.050, max_latency=0.100,
        monotonic=clock.monotonic,
    )

    assert backend.snapshot_calls == 1
    assert backend.snapshot_times == [pytest.approx(0.200)]
    capsys.readouterr()


def test_idle_event_stream_does_not_poll_snapshots(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    notifications = ScheduledNotifications(clock, [(0.250, ended())])
    backend = FakeBackend()

    bridge.consume_event_notifications(
        backend, "", notifications, quiet_window=0.050, monotonic=clock.monotonic
    )

    assert backend.snapshot_calls == 0
    assert clock.now == pytest.approx(0.250)
    capsys.readouterr()


def test_pending_event_is_flushed_when_event_stream_disconnects(capsys):
    bridge = load_bridge()
    clock = FakeClock()
    disconnected = RuntimeError("simulated event stream disconnect")
    notifications = ScheduledNotifications(clock, [
        (0.000, event()),
        (0.010, ("error", disconnected)),
    ])
    backend = FakeBackend()

    with pytest.raises(RuntimeError, match="simulated event stream disconnect"):
        bridge.consume_event_notifications(
            backend, "", notifications, quiet_window=0.050, monotonic=clock.monotonic
        )

    assert backend.snapshot_calls == 1
    capsys.readouterr()


def test_stream_takes_a_fresh_snapshot_after_reconnect(monkeypatch, capsys):
    bridge = load_bridge()
    monkeypatch.setattr(bridge, "RECONNECT_SECONDS", 0)

    class DisconnectingBackend(FakeBackend):
        events_started = 0

        def snapshot(self):
            self.snapshot_calls += 1
            if self.snapshot_calls == 3:
                raise KeyboardInterrupt
            return {"generation": self.snapshot_calls}

        def events(self):
            self.events_started += 1
            yield "change"
            raise RuntimeError("simulated disconnect")

    backend = DisconnectingBackend()
    assert bridge.stream(backend) == 0

    # Snapshot 1 is the initial connection, snapshot 2 flushes the event before
    # the disconnect is reported, and snapshot 3 is the required reconnect read.
    assert backend.snapshot_calls == 3
    assert backend.events_started == 1
    capsys.readouterr()
