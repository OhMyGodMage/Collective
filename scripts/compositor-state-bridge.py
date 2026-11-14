#!/usr/bin/env python3
"""Event-driven state bridge for Collective compositor backends.

This helper normalizes Hyprland into the compact state shape
consumed by Collective's QML compositor facade. It does not poll while idle:
initial state comes from each compositor's query IPC and subsequent snapshots are
refreshed only after native compositor events.

Standard-library only by design so the shell does not grow a Python package
runtime dependency.
"""
from __future__ import annotations

import argparse
import json
import os
import queue
import signal
import socket
import subprocess
import sys
import threading
import time
from typing import Any, Callable, Iterable

COMMAND_TIMEOUT = 2.5
RECONNECT_SECONDS = 1.0
EVENT_DEBOUNCE_SECONDS = 0.045
MAX_EVENT_LATENCY_SECONDS = 0.250
ACTIVE_CHILD: subprocess.Popen[str] | None = None
ACTIVE_SOCKET: socket.socket | None = None


def stop_active_child() -> None:
    global ACTIVE_CHILD
    child = ACTIVE_CHILD
    ACTIVE_CHILD = None
    if child is None or child.poll() is not None:
        return
    child.terminate()
    try:
        child.wait(timeout=0.35)
    except subprocess.TimeoutExpired:
        child.kill()


def stop_active_stream() -> None:
    """Interrupt whichever native event source is currently being consumed."""
    global ACTIVE_SOCKET

    stop_active_child()
    active_socket = ACTIVE_SOCKET
    ACTIVE_SOCKET = None
    if active_socket is None:
        return
    try:
        active_socket.shutdown(socket.SHUT_RDWR)
    except OSError:
        pass
    try:
        active_socket.close()
    except OSError:
        pass


def handle_termination(signum: int, _frame: Any) -> None:
    stop_active_stream()
    raise SystemExit(128 + signum)


signal.signal(signal.SIGTERM, handle_termination)
signal.signal(signal.SIGINT, handle_termination)


def log(message: str) -> None:
    print(f"collective-compositor-bridge: {message}", file=sys.stderr, flush=True)


def run_text(argv: list[str], timeout: float = COMMAND_TIMEOUT) -> str:
    proc = subprocess.run(
        argv,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=timeout,
        check=False,
    )
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise RuntimeError(detail or f"{' '.join(argv)} exited {proc.returncode}")
    return proc.stdout


def run_json(argv: list[str], timeout: float = COMMAND_TIMEOUT) -> Any:
    raw = run_text(argv, timeout=timeout)
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        raise RuntimeError(f"invalid JSON from {' '.join(argv)}: {exc}") from exc


def as_int(value: Any, default: int = -1) -> int:
    try:
        return int(value)
    except (TypeError, ValueError, OverflowError):
        return default


def as_float(value: Any, default: float = 0.0) -> float:
    try:
        return float(value)
    except (TypeError, ValueError, OverflowError):
        return default


def boolish(value: Any) -> bool:
    if isinstance(value, str):
        return value.lower() in {"1", "true", "yes", "on", "user_on", "auto_on"}
    return bool(value)


def state_label(*parts: str) -> str:
    return " · ".join(part for part in parts if part)


def rect_tuple(rect: Any) -> tuple[float, float, float, float]:
    if not isinstance(rect, dict):
        return (0.0, 0.0, 1.0, 1.0)
    return (
        as_float(rect.get("x")),
        as_float(rect.get("y")),
        max(1.0, as_float(rect.get("width"), 1.0)),
        max(1.0, as_float(rect.get("height"), 1.0)),
    )


def assign_grid_positions(windows: list[dict[str, Any]]) -> None:
    """Add normalized layout hints from actual compositor geometry.

    WorkspaceWell uses these optional hints to arrange windows.
    Mapping real x/y rectangles to stable column/row ordinals keeps the Stage
    diorama useful without teaching the visual layer a compositor-specific
    geometry vocabulary.
    """
    by_workspace: dict[tuple[str, int], list[dict[str, Any]]] = {}
    for win in windows:
        if win.get("is_floating"):
            continue
        key = (str(win.get("output") or ""), as_int(win.get("workspace_id"), 0))
        by_workspace.setdefault(key, []).append(win)

    for group in by_workspace.values():
        if not group:
            continue
        xs = sorted({round(as_float(win.get("x")), 3) for win in group})
        # Nearby x positions are one visual column. This is intentionally based
        # on actual layout rather than container-tree depth so it also works for
        # Hyprland plugin layouts and tiled geometry.
        columns: list[float] = []
        for x in xs:
            if not columns or abs(x - columns[-1]) > 8.0:
                columns.append(x)
        for col_idx, col_x in enumerate(columns, start=1):
            members = [w for w in group if abs(as_float(w.get("x")) - col_x) <= 8.0]
            members.sort(key=lambda w: (as_float(w.get("y")), as_int(w.get("id"), 0)))
            for row_idx, win in enumerate(members, start=1):
                win["layout"] = {
                    "pos_in_scrolling_layout": [col_idx, row_idx],
                    "tile_size": [max(1.0, as_float(win.get("width"), 1.0)), max(1.0, as_float(win.get("height"), 1.0))],
                    "window_size": [max(1, round(as_float(win.get("width"), 1.0))), max(1, round(as_float(win.get("height"), 1.0)))],
                    "tile_pos_in_workspace_view": [as_float(win.get("x")), as_float(win.get("y"))],
                    "window_offset_in_tile": [0.0, 0.0],
                }


def finish_snapshot(compositor: str, workspaces: list[dict[str, Any]], windows: list[dict[str, Any]]) -> dict[str, Any]:
    focused = next((w for w in windows if w.get("is_focused")), None)
    focused_id: int | float = as_int(focused.get("id"), -1) if focused else -1

    counts: dict[int, int] = {}
    focused_by_workspace: dict[int, Any] = {}
    for win in windows:
        wid = as_int(win.get("workspace_id"), 0)
        counts[wid] = counts.get(wid, 0) + 1
        if win.get("is_focused"):
            focused_by_workspace[wid] = win.get("id")

    for ws in workspaces:
        wsid = as_int(ws.get("id"), 0)
        ws["window_count"] = counts.get(wsid, as_int(ws.get("window_count"), 0))
        if ws.get("active_window_id") is None and wsid in focused_by_workspace:
            ws["active_window_id"] = focused_by_workspace[wsid]

    workspaces.sort(key=lambda w: (str(w.get("output") or ""), as_int(w.get("idx"), 0), as_int(w.get("id"), 0)))
    windows.sort(key=lambda w: (str(w.get("output") or ""), as_int(w.get("workspace_id"), 0), as_float(w.get("x")), as_float(w.get("y")), as_int(w.get("id"), 0)))
    return {
        "compositor": compositor,
        "focusedWindowId": focused_id,
        "windows": windows,
        "workspaces": workspaces,
    }


class Backend:
    def __init__(self, name: str) -> None:
        self.name = name

    def snapshot(self) -> dict[str, Any]:
        raise NotImplementedError

    def events(self) -> Iterable[str]:
        raise NotImplementedError


class HyprlandBackend(Backend):
    def __init__(self) -> None:
        super().__init__("Hyprland")

    @staticmethod
    def address_id(address: Any) -> int:
        raw = str(address or "0")
        try:
            return int(raw, 16) if raw.lower().startswith("0x") else int(raw)
        except (TypeError, ValueError):
            return -1

    def snapshot(self) -> dict[str, Any]:
        monitors = run_json(["hyprctl", "-j", "monitors", "all"])
        raw_workspaces = run_json(["hyprctl", "-j", "workspaces"])
        clients = run_json(["hyprctl", "-j", "clients"])
        active = run_json(["hyprctl", "-j", "activewindow"])

        monitor_by_id: dict[int, dict[str, Any]] = {}
        active_by_output: dict[str, int] = {}
        focused_output = ""
        if isinstance(monitors, list):
            for mon in monitors:
                if not isinstance(mon, dict):
                    continue
                mid = as_int(mon.get("id"), -1)
                monitor_by_id[mid] = mon
                name = str(mon.get("name") or "")
                active_ws = mon.get("activeWorkspace") or {}
                active_by_output[name] = as_int(active_ws.get("id"), 0)
                if mon.get("focused"):
                    focused_output = name

        workspaces: list[dict[str, Any]] = []
        if isinstance(raw_workspaces, list):
            for ordinal, ws in enumerate(raw_workspaces, start=1):
                if not isinstance(ws, dict):
                    continue
                wsid = as_int(ws.get("id"), -1)
                if wsid <= 0:  # Collective's ordinary rail intentionally omits special workspaces.
                    continue
                name = str(ws.get("name") or wsid)
                output = str(ws.get("monitor") or "")
                idx = as_int(name, wsid if wsid > 0 else ordinal)
                is_active = active_by_output.get(output) == wsid
                workspaces.append({
                    "id": wsid,
                    "idx": idx,
                    "index": idx,
                    "name": name,
                    "output": output,
                    "is_active": is_active,
                    "is_focused": is_active and output == focused_output,
                    "is_urgent": False,
                    "active_window_id": self.address_id(ws.get("lastwindow")),
                    "context_kind": "workspace",
                    "layout": str(ws.get("tiledLayout") or ""),
                    "window_count": as_int(ws.get("windows"), 0),
                })

        active_id = self.address_id(active.get("address")) if isinstance(active, dict) else -1
        workspaces_by_id = {as_int(ws.get("id"), -1): ws for ws in workspaces}
        windows: list[dict[str, Any]] = []
        if isinstance(clients, list):
            for client in clients:
                if not isinstance(client, dict) or not client.get("mapped", True) or client.get("hidden", False):
                    continue
                ws = client.get("workspace") or {}
                wsid = as_int(ws.get("id"), -1)
                if wsid <= 0:
                    continue
                cid = self.address_id(client.get("address"))
                if cid < 0:
                    continue
                monitor_id = as_int(client.get("monitor"), -1)
                mon = monitor_by_id.get(monitor_id, {})
                output = str(mon.get("name") or workspaces_by_id.get(wsid, {}).get("output") or "")
                at = client.get("at") if isinstance(client.get("at"), list) else [0, 0]
                size = client.get("size") if isinstance(client.get("size"), list) else [1, 1]
                x = as_float(at[0] if len(at) > 0 else 0)
                y = as_float(at[1] if len(at) > 1 else 0)
                width = max(1.0, as_float(size[0] if len(size) > 0 else 1, 1.0))
                height = max(1.0, as_float(size[1] if len(size) > 1 else 1, 1.0))
                floating = bool(client.get("floating"))
                fullscreen = as_int(client.get("fullscreen"), 0) != 0 or as_int(client.get("fullscreenClient"), 0) != 0
                windows.append({
                    "id": cid,
                    "address": str(client.get("address") or ""),
                    "title": str(client.get("title") or ""),
                    "app_id": str(client.get("class") or client.get("initialClass") or ""),
                    "workspace_id": wsid,
                    "output": output,
                    "is_focused": cid == active_id,
                    "is_floating": floating,
                    "is_fullscreen": fullscreen,
                    "is_urgent": bool(client.get("urgent", False)),
                    "visible": bool(client.get("visible", True)),
                    "x": x,
                    "y": y,
                    "width": width,
                    "height": height,
                    "state_label": state_label("Floating" if floating else "Tiled", "Fullscreen" if fullscreen else ""),
                })

        assign_grid_positions(windows)
        return finish_snapshot(self.name, workspaces, windows)

    @staticmethod
    def event_socket() -> str:
        runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
        if not signature:
            raise RuntimeError("HYPRLAND_INSTANCE_SIGNATURE is not set")
        return os.path.join(runtime, "hypr", signature, ".socket2.sock")

    def events(self) -> Iterable[str]:
        path = self.event_socket()
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(2.0)
        sock.connect(path)
        sock.settimeout(None)
        global ACTIVE_SOCKET
        ACTIVE_SOCKET = sock
        file = sock.makefile("r", encoding="utf-8", errors="replace")
        try:
            for line in file:
                if line.strip():
                    yield line
        finally:
            if ACTIVE_SOCKET is sock:
                ACTIVE_SOCKET = None
            file.close()
            sock.close()


def backend_for(name: str) -> Backend:
    key = name.strip().lower()
    if key in {"hyprland", "hypr"}:
        return HyprlandBackend()
    raise ValueError(f"unsupported backend: {name}")


def emit_snapshot(backend: Backend, previous: str) -> str:
    data = backend.snapshot()
    encoded = json.dumps(data, separators=(",", ":"), sort_keys=True)
    if encoded != previous:
        print(encoded, flush=True)
        return encoded
    return previous


def _publish_terminal(
    notifications: queue.Queue[tuple[str, Any]],
    terminal: tuple[str, Any],
    stop_reader: threading.Event,
) -> None:
    # Preserve ordering behind any queued event marker, but allow an interrupted
    # consumer to stop the reader without leaving a blocked daemon thread behind.
    while not stop_reader.is_set():
        try:
            notifications.put(terminal, timeout=0.05)
            return
        except queue.Full:
            continue


def _notify_backend_event(
    notifications: queue.Queue[tuple[str, Any]],
    monotonic: Callable[[], float] = time.monotonic,
) -> None:
    """Signal an event, retaining the batch's first and latest timestamps."""
    now = monotonic()
    marker = ("event", (now, now))
    try:
        notifications.put_nowait(marker)
        return
    except queue.Full:
        pass

    # Keep the first timestamp for the maximum-latency deadline while moving
    # the latest timestamp forward for the trailing quiet-window deadline.
    try:
        queued = notifications.get_nowait()
    except queue.Empty:
        queued = None
    if queued is not None and queued[0] != "event":
        # A terminal marker is not expected while reading events, but preserve
        # it defensively if the reader lifecycle ever changes.
        try:
            notifications.put_nowait(queued)
        except queue.Full:
            pass
        return

    first_event_time = now
    if queued is not None:
        detail = queued[1]
        if isinstance(detail, (tuple, list)) and len(detail) == 2:
            first_event_time = float(detail[0])
        elif isinstance(detail, (int, float)):
            # Accept markers produced by an older reader during a transition.
            first_event_time = float(detail)
    try:
        notifications.put_nowait(("event", (first_event_time, now)))
    except queue.Full:
        # The consumer can race this replacement; another event will retry.
        pass


def _read_backend_events(
    backend: Backend,
    notifications: queue.Queue[tuple[str, Any]],
    stop_reader: threading.Event,
) -> None:
    """Read the blocking native event iterator off-thread and signal changes.

    The queue is bounded to one marker: individual event payloads are not needed
    because every refresh reads the compositor's authoritative current snapshot.
    """
    try:
        for _event in backend.events():
            if stop_reader.is_set():
                return
            _notify_backend_event(notifications)
    except Exception as exc:
        terminal = ("error", exc)
    else:
        terminal = ("end", None)
    _publish_terminal(notifications, terminal, stop_reader)


def consume_event_notifications(
    backend: Backend,
    previous: str,
    notifications: queue.Queue[tuple[str, Any]],
    quiet_window: float = EVENT_DEBOUNCE_SECONDS,
    max_latency: float = MAX_EVENT_LATENCY_SECONDS,
    monotonic: Callable[[], float] = time.monotonic,
) -> str:
    """Coalesce event bursts while bounding the delay before a snapshot."""
    pending = False
    quiet_deadline: float | None = None
    max_deadline: float | None = None
    while True:
        deadline = min(quiet_deadline, max_deadline) if pending else None
        timeout = None if deadline is None else max(0.0, deadline - monotonic())
        try:
            kind, detail = notifications.get(timeout=timeout)
        except queue.Empty:
            if pending:
                previous = emit_snapshot(backend, previous)
                pending = False
                quiet_deadline = None
                max_deadline = None
            continue

        if kind == "event":
            now = monotonic()
            # A notification can arrive at the same instant as the maximum
            # deadline. Flush the old batch before treating it as a new one.
            if pending and max_deadline is not None and now >= max_deadline:
                previous = emit_snapshot(backend, previous)
                pending = False
                quiet_deadline = None
                max_deadline = None

            if isinstance(detail, (tuple, list)) and len(detail) == 2:
                first_event_time, latest_event_time = map(float, detail)
            elif isinstance(detail, (int, float)):
                # Accept scalar markers from existing callers and older tests.
                first_event_time = latest_event_time = float(detail)
            else:
                first_event_time = latest_event_time = now
            if not pending:
                pending = True
                max_deadline = first_event_time + max(0.0, max_latency)
            quiet_deadline = latest_event_time + max(0.0, quiet_window)
            continue

        # A disconnected/failed stream cannot deliver more events. Flush its
        # pending change before reconnecting; the next loop also takes a fresh
        # snapshot, so state remains correct even if a connection drops mid-burst.
        if pending:
            previous = emit_snapshot(backend, previous)
            pending = False
        if kind == "error":
            if detail is None:
                raise RuntimeError("compositor event reader failed without an error")
            raise detail
        if kind == "end":
            return previous
        raise RuntimeError(f"unknown compositor event notification: {kind}")


def stream(backend: Backend) -> int:
    previous = ""
    failures = 0
    while True:
        notifications: queue.Queue[tuple[str, Any]] = queue.Queue(maxsize=1)
        stop_reader = threading.Event()
        reader: threading.Thread | None = None
        try:
            # The initial snapshot on every connection is intentional: after a
            # reconnect it reconciles state even if native events were missed.
            previous = emit_snapshot(backend, previous)
            failures = 0
            reader = threading.Thread(
                target=_read_backend_events,
                args=(backend, notifications, stop_reader),
                name=f"collective-{backend.name.lower()}-event-reader",
                daemon=True,
            )
            reader.start()
            previous = consume_event_notifications(backend, previous, notifications)
            log(f"{backend.name} event stream ended; reconnecting")
        except KeyboardInterrupt:
            return 0
        except Exception as exc:
            failures += 1
            if failures == 1 or failures % 10 == 0:
                log(f"{backend.name}: {exc}")
        finally:
            stop_reader.set()
            if reader is not None and reader.is_alive():
                stop_active_stream()
                reader.join(timeout=0.5)
        time.sleep(RECONNECT_SECONDS)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("backend", choices=["hyprland", "hypr"])
    parser.add_argument("--once", action="store_true", help="emit one normalized snapshot and exit")
    args = parser.parse_args()
    backend = backend_for(args.backend)
    if args.once:
        print(json.dumps(backend.snapshot(), separators=(",", ":"), sort_keys=True))
        return 0
    return stream(backend)


if __name__ == "__main__":
    raise SystemExit(main())
