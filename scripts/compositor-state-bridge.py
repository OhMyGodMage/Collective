#!/usr/bin/env python3
"""Event-driven state bridge for Collective compositor backends.

This helper normalizes Scroll, Hyprland, and Triad into the compact state shape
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
    """Add Niri-compatible layout hints from actual compositor geometry.

    WorkspaceWell already knows how to draw Niri's scrolling-layout hints.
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
        # Hyprland plugins and Scroll's PaperWM-like geometry.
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


class ScrollBackend(Backend):
    def __init__(self) -> None:
        super().__init__("Scroll")

    @staticmethod
    def app_id(node: dict[str, Any]) -> str:
        app = str(node.get("app_id") or "")
        if app:
            return app
        props = node.get("window_properties")
        if isinstance(props, dict):
            return str(props.get("class") or props.get("instance") or "")
        return ""

    def snapshot(self) -> dict[str, Any]:
        raw_workspaces = run_json(["scrollmsg", "-t", "get_workspaces"])
        tree = run_json(["scrollmsg", "-t", "get_tree"])

        workspaces: list[dict[str, Any]] = []
        if isinstance(raw_workspaces, list):
            for ordinal, ws in enumerate(raw_workspaces, start=1):
                if not isinstance(ws, dict):
                    continue
                num = as_int(ws.get("num"), -1)
                name = str(ws.get("name") or "")
                idx = num if num > 0 else as_int(name, ordinal)
                wsid = as_int(ws.get("id"), idx)
                workspaces.append({
                    "id": wsid,
                    "idx": idx,
                    "index": idx,
                    "name": name or str(idx),
                    "output": str(ws.get("output") or ""),
                    "is_active": bool(ws.get("visible")),
                    "is_focused": bool(ws.get("focused")),
                    "is_urgent": bool(ws.get("urgent")),
                    "active_window_id": None,
                    "context_kind": "workspace",
                    "layout": str(ws.get("layout") or ""),
                    "window_count": 0,
                })

        workspace_by_id = {as_int(ws.get("id"), -1): ws for ws in workspaces}
        windows: list[dict[str, Any]] = []

        def visit(node: Any, output: str = "", workspace: dict[str, Any] | None = None, floating_tree: bool = False) -> None:
            if not isinstance(node, dict):
                return
            node_type = str(node.get("type") or "")
            next_output = output
            next_workspace = workspace
            if node_type == "output" and str(node.get("name") or "") != "__i3":
                next_output = str(node.get("name") or "")
            if node_type == "workspace" and str(node.get("name") or "") != "__i3_scratch":
                wsid = as_int(node.get("id"), -1)
                next_workspace = workspace_by_id.get(wsid)
                if next_workspace is None:
                    num = as_int(node.get("num"), -1)
                    name = str(node.get("name") or "")
                    idx = num if num > 0 else as_int(name, len(workspaces) + 1)
                    next_workspace = {
                        "id": wsid if wsid >= 0 else idx,
                        "idx": idx,
                        "index": idx,
                        "name": name or str(idx),
                        "output": next_output,
                        "is_active": bool(node.get("visible")),
                        "is_focused": bool(node.get("focused")),
                        "is_urgent": bool(node.get("urgent")),
                        "active_window_id": None,
                        "context_kind": "workspace",
                        "layout": str(node.get("layout") or ""),
                        "window_count": 0,
                    }
                    workspaces.append(next_workspace)
                    workspace_by_id[as_int(next_workspace["id"])] = next_workspace

            app = self.app_id(node)
            is_window = bool(app) or node.get("pid") is not None or node.get("window") is not None
            if is_window and next_workspace is not None:
                x, y, width, height = rect_tuple(node.get("rect"))
                floating_value = str(node.get("floating") or "")
                floating = floating_tree or floating_value in {"user_on", "auto_on"}
                fullscreen = as_int(node.get("fullscreen_mode"), 0) > 0
                win = {
                    "id": as_int(node.get("id")),
                    "title": str(node.get("name") or app or "Window"),
                    "app_id": app,
                    "workspace_id": as_int(next_workspace.get("id"), 0),
                    "output": next_output or str(next_workspace.get("output") or ""),
                    "is_focused": bool(node.get("focused")),
                    "is_floating": floating,
                    "is_fullscreen": fullscreen,
                    "is_urgent": bool(node.get("urgent")),
                    "visible": bool(node.get("visible", True)),
                    "x": x,
                    "y": y,
                    "width": width,
                    "height": height,
                    "state_label": state_label("Floating" if floating else "Tiled", "Fullscreen" if fullscreen else ""),
                }
                windows.append(win)
                if win["is_focused"]:
                    next_workspace["active_window_id"] = win["id"]

            for child in node.get("nodes") or []:
                visit(child, next_output, next_workspace, floating_tree)
            for child in node.get("floating_nodes") or []:
                visit(child, next_output, next_workspace, True)

        visit(tree)
        assign_grid_positions(windows)
        return finish_snapshot(self.name, workspaces, windows)

    def events(self) -> Iterable[str]:
        command = ["scrollmsg", "-m", "-t", "subscribe", '["workspace","window","output"]']
        global ACTIVE_CHILD
        proc = subprocess.Popen(command, text=True, stdout=subprocess.PIPE, stderr=None, bufsize=1)
        ACTIVE_CHILD = proc
        assert proc.stdout is not None
        try:
            for line in proc.stdout:
                if line.strip():
                    yield line
        finally:
            if ACTIVE_CHILD is proc:
                ACTIVE_CHILD = None
            if proc.poll() is None:
                proc.terminate()
            try:
                proc.wait(timeout=0.4)
            except subprocess.TimeoutExpired:
                proc.kill()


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


class TriadBackend(Backend):
    def __init__(self) -> None:
        super().__init__("Triad")

    @staticmethod
    def payload(raw: Any, key: str) -> Any:
        if not isinstance(raw, dict) or not raw.get("ok"):
            return []
        triad = raw.get("triad")
        if not isinstance(triad, dict):
            return []
        return triad.get(key, [])

    def snapshot(self) -> dict[str, Any]:
        # Triad exposes one authoritative state snapshot containing workspaces,
        # windows, outputs, and active-workspace identity. Using it avoids two
        # separate round trips after every native event and keeps one coherent
        # generation of compositor state.
        raw = run_json(["triad", "msg", "state"])
        triad = raw.get("triad") if isinstance(raw, dict) and raw.get("ok") else None
        state = triad.get("state") if isinstance(triad, dict) else None
        if not isinstance(state, dict):
            raise RuntimeError("Triad state response did not contain triad.state")
        layout_state = state.get("layout") if isinstance(state.get("layout"), dict) else {}
        raw_workspaces = layout_state.get("workspaces") or []
        raw_windows = state.get("windows") or []

        focused_window = next((w for w in raw_windows if isinstance(w, dict) and w.get("is_focused")), None) if isinstance(raw_windows, list) else None
        focused_workspace_idx = as_int(focused_window.get("workspace_idx"), -1) if isinstance(focused_window, dict) else as_int(layout_state.get("active_workspace_idx"), -1)
        focused_output = str(focused_window.get("output") or "") if isinstance(focused_window, dict) else ""

        workspaces: list[dict[str, Any]] = []
        columns_by_workspace: dict[int, dict[int, tuple[int, int]]] = {}
        if isinstance(raw_workspaces, list):
            for ws in raw_workspaces:
                if not isinstance(ws, dict):
                    continue
                idx = as_int(ws.get("workspace_idx"), as_int(ws.get("tag_id"), 0))
                if idx <= 0:
                    continue
                name = str(ws.get("name") or idx)
                output = str(ws.get("output") or "")
                active = bool(ws.get("is_active") or ws.get("is_output_visible"))
                workspaces.append({
                    "id": idx,
                    "idx": idx,
                    "index": idx,
                    "name": name,
                    "output": output,
                    "is_active": active,
                    "is_focused": idx == focused_workspace_idx and (not focused_output or output == focused_output),
                    "is_urgent": bool(ws.get("is_urgent")),
                    "active_window_id": ws.get("focused_window_id"),
                    "context_kind": "workspace",
                    "layout": str(ws.get("layout") or ""),
                    "layout_kind": str(ws.get("layout_kind") or ""),
                    "window_count": 0,
                })
                colmap: dict[int, tuple[int, int]] = {}
                for col in ws.get("columns") or []:
                    if not isinstance(col, dict):
                        continue
                    col_idx = as_int(col.get("idx"), 1)
                    for row_idx, window_id in enumerate(col.get("windows") or [], start=1):
                        colmap[as_int(window_id)] = (col_idx, row_idx)
                columns_by_workspace[idx] = colmap

        windows: list[dict[str, Any]] = []
        if isinstance(raw_windows, list):
            for win in raw_windows:
                if not isinstance(win, dict):
                    continue
                wid = as_int(win.get("id"))
                wsid = as_int(win.get("workspace_idx"), as_int(win.get("tag_id"), 0))
                if wid < 0 or wsid <= 0:
                    continue
                floating = bool(win.get("is_floating"))
                fullscreen = bool(win.get("is_fullscreen"))
                size = win.get("actual_size") if isinstance(win.get("actual_size"), dict) else {}
                fg = win.get("floating_geometry") if isinstance(win.get("floating_geometry"), dict) else {}
                width = max(1.0, as_float(size.get("width"), as_float(fg.get("width"), 1.0)))
                height = max(1.0, as_float(size.get("height"), as_float(fg.get("height"), 1.0)))
                x = as_float(fg.get("x"), 0.0) if floating else 0.0
                y = as_float(fg.get("y"), 0.0) if floating else 0.0
                normalized = {
                    "id": wid,
                    "title": str(win.get("title") or ""),
                    "app_id": str(win.get("app_id") or ""),
                    "workspace_id": wsid,
                    "output": str(win.get("output") or ""),
                    "is_focused": bool(win.get("is_focused")),
                    "is_floating": floating,
                    "is_fullscreen": fullscreen,
                    "is_urgent": bool(win.get("is_urgent", False)),
                    "visible": not bool(win.get("is_minimized")),
                    "x": x,
                    "y": y,
                    "width": width,
                    "height": height,
                    "state_label": state_label("Floating" if floating else "Tiled", "Fullscreen" if fullscreen else ""),
                }
                position = columns_by_workspace.get(wsid, {}).get(wid)
                if position:
                    normalized["layout"] = {
                        "pos_in_scrolling_layout": [position[0], position[1]],
                        "tile_size": [width, height],
                        "window_size": [round(width), round(height)],
                        "tile_pos_in_workspace_view": [float(position[0]), float(position[1])],
                        "window_offset_in_tile": [0.0, 0.0],
                    }
                elif floating:
                    normalized["layout"] = {
                        "pos_in_scrolling_layout": [1, 1],
                        "tile_size": [width, height],
                        "window_size": [round(width), round(height)],
                        "tile_pos_in_workspace_view": [x, y],
                        "window_offset_in_tile": [0.0, 0.0],
                    }
                windows.append(normalized)

        # Non-scroller layouts can omit columns. Give any remaining tiled
        # windows deterministic Stage positions without modifying Triad state.
        missing = [w for w in windows if "layout" not in w]
        if missing:
            assign_grid_positions(missing)
        return finish_snapshot(self.name, workspaces, windows)

    def events(self) -> Iterable[str]:
        global ACTIVE_CHILD
        proc = subprocess.Popen(
            ["triad", "msg", "event-stream"],
            text=True,
            stdout=subprocess.PIPE,
            stderr=None,
            bufsize=1,
        )
        ACTIVE_CHILD = proc
        assert proc.stdout is not None
        try:
            for line in proc.stdout:
                if line.strip():
                    yield line
        finally:
            if ACTIVE_CHILD is proc:
                ACTIVE_CHILD = None
            if proc.poll() is None:
                proc.terminate()
            try:
                proc.wait(timeout=0.4)
            except subprocess.TimeoutExpired:
                proc.kill()


def backend_for(name: str) -> Backend:
    key = name.strip().lower()
    if key == "scroll":
        return ScrollBackend()
    if key in {"hyprland", "hypr"}:
        return HyprlandBackend()
    if key in {"triad", "river-triad"}:
        return TriadBackend()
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
    """Signal an event, retaining the newest timestamp if the queue is full."""
    marker = ("event", monotonic())
    try:
        notifications.put_nowait(marker)
        return
    except queue.Full:
        pass

    # Replace a stale event marker with this event's timestamp. Keeping only
    # the first marker can end the quiet window too early during a fast burst.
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
    try:
        notifications.put_nowait(marker)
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
    monotonic: Callable[[], float] = time.monotonic,
) -> str:
    """Refresh after a quiet window, merging event bursts without idle polling."""
    pending = False
    deadline: float | None = None
    while True:
        timeout = None if deadline is None else max(0.0, deadline - monotonic())
        try:
            kind, detail = notifications.get(timeout=timeout)
        except queue.Empty:
            if pending:
                previous = emit_snapshot(backend, previous)
                pending = False
                deadline = None
            continue

        if kind == "event":
            pending = True
            event_time = detail if isinstance(detail, (int, float)) else monotonic()
            deadline = float(event_time) + max(0.0, quiet_window)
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
    parser.add_argument("backend", choices=["scroll", "hyprland", "hypr", "triad", "river-triad"])
    parser.add_argument("--once", action="store_true", help="emit one normalized snapshot and exit")
    args = parser.parse_args()
    backend = backend_for(args.backend)
    if args.once:
        print(json.dumps(backend.snapshot(), separators=(",", ":"), sort_keys=True))
        return 0
    return stream(backend)


if __name__ == "__main__":
    raise SystemExit(main())
