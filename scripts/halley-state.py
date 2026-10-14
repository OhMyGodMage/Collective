#!/usr/bin/env python3
"""Small compatibility stream for Collective's Halley backend.

The supported Halley API is Rust-native; Collective currently consumes the
reference `halleyctl` client so this bridge remains source-only and package-free.
It emits one compact JSON snapshot per meaningful state change and intentionally
keeps its polling bounded until Collective grows a native halley-api bridge.
"""
from __future__ import annotations

import json
import subprocess
import sys
import time
from typing import Any

POLL_SECONDS = 0.70
TIMEOUT_SECONDS = 1.8


def run_json(*args: str) -> Any:
    proc = subprocess.run(
        ["halleyctl", *args],
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise RuntimeError(detail or f"halleyctl {' '.join(args)} failed")
    return json.loads(proc.stdout)


def grouped(raw: Any, key: str) -> list[tuple[str, list[dict[str, Any]]]]:
    if not isinstance(raw, list):
        return []
    result: list[tuple[str, list[dict[str, Any]]]] = []
    for group in raw:
        if not isinstance(group, dict):
            continue
        output = str(group.get("output") or "")
        entries = group.get(key)
        if not isinstance(entries, list):
            entries = []
        result.append((output, [item for item in entries if isinstance(item, dict)]))
    return result


def enum_text(value: Any) -> str:
    return str(value or "").strip().lower().replace("_", "-")


def snapshot() -> dict[str, Any]:
    node_groups = grouped(run_json("node", "list", "--json"), "nodes")
    cluster_groups = grouped(run_json("cluster", "list", "--json"), "clusters")

    nodes_by_output = {output: nodes for output, nodes in node_groups}
    clusters_by_output = {output: clusters for output, clusters in cluster_groups}
    outputs = sorted(set(nodes_by_output) | set(clusters_by_output))

    active_members: dict[str, set[int]] = {}
    active_cluster_ids: dict[str, int] = {}
    for output in outputs:
        clusters = clusters_by_output.get(output, [])
        active = next((cluster for cluster in clusters if cluster.get("active")), None)
        if not active:
            continue
        try:
            cluster_id = int(active.get("id"))
        except (TypeError, ValueError):
            continue
        active_cluster_ids[output] = cluster_id
        try:
            info = run_json("cluster", "info", f"id:{cluster_id}", "-o", output, "--json")
        except Exception:
            info = None
        members: set[int] = set()
        if isinstance(info, dict):
            for member in info.get("members") or []:
                if not isinstance(member, dict):
                    continue
                try:
                    members.add(int(member.get("id")))
                except (TypeError, ValueError):
                    pass
        active_members[output] = members

    windows: list[dict[str, Any]] = []
    focused_window_id = -1
    for output, nodes in node_groups:
        cluster_id = active_cluster_ids.get(output, 0)
        members = active_members.get(output, set())
        for node in nodes:
            kind = enum_text(node.get("kind"))
            role = enum_text(node.get("role"))
            if kind == "core" or role == "popup":
                continue
            try:
                node_id = int(node.get("id"))
            except (TypeError, ValueError):
                continue
            focused = bool(node.get("focused"))
            if focused:
                focused_window_id = node_id
            state = enum_text(node.get("state")) or "active"
            protocol = enum_text(node.get("protocol_family")) or "unknown"
            workspace_id = cluster_id if node_id in members else 0
            windows.append({
                "id": node_id,
                "title": str(node.get("title") or ""),
                "app_id": str(node.get("app_id") or ""),
                "workspace_id": workspace_id,
                "output": output or str(node.get("output") or ""),
                "is_focused": focused,
                "is_floating": False,
                "is_fullscreen": False,
                "is_urgent": False,
                "visible": bool(node.get("visible", True)),
                "latest": bool(node.get("latest")),
                "pinned": bool(node.get("pinned")),
                "state": state,
                "protocol_family": protocol,
                "x": float(node.get("x") or 0.0),
                "y": float(node.get("y") or 0.0),
                "width": max(1.0, float(node.get("width") or 1.0)),
                "height": max(1.0, float(node.get("height") or 1.0)),
                "state_label": state.replace("-", " ").title()
                    + (" · " + protocol.replace("-", " ").upper() if protocol else ""),
            })

    contexts: list[dict[str, Any]] = []
    windows_by_output: dict[str, list[dict[str, Any]]] = {}
    for window in windows:
        windows_by_output.setdefault(str(window.get("output") or ""), []).append(window)

    for output in outputs:
        clusters = clusters_by_output.get(output, [])
        active = next((cluster for cluster in clusters if cluster.get("active")), None)
        active_id = int(active.get("id")) if active and active.get("id") is not None else 0
        focused_on_output = next(
            (window for window in windows_by_output.get(output, []) if window.get("is_focused")),
            None,
        )
        contexts.append({
            "id": 0,
            "idx": 0,
            "index": 0,
            "name": "Field",
            "output": output,
            "is_active": active is None,
            "is_focused": active is None,
            "is_urgent": False,
            "active_window_id": focused_on_output.get("id") if active is None and focused_on_output else None,
            "context_kind": "field",
            "window_count": sum(1 for window in windows_by_output.get(output, []) if int(window.get("workspace_id") or 0) == 0),
        })
        for cluster in clusters:
            slot = cluster.get("slot")
            if slot is None:
                continue
            try:
                cluster_id = int(cluster.get("id"))
                slot_number = int(slot)
            except (TypeError, ValueError):
                continue
            cluster_active = bool(cluster.get("active"))
            contexts.append({
                "id": cluster_id,
                "idx": slot_number,
                "index": slot_number,
                "name": str(cluster.get("name") or f"Cluster {slot_number}"),
                "output": output,
                "is_active": cluster_active,
                "is_focused": bool(cluster.get("focused")) or cluster_active,
                "is_urgent": False,
                "active_window_id": focused_on_output.get("id") if cluster_active and focused_on_output else None,
                "context_kind": "cluster",
                "cluster_slot": slot_number,
                "layout": enum_text(cluster.get("layout")),
                "window_count": int(cluster.get("member_count") or 0),
            })

    contexts.sort(key=lambda item: (str(item.get("output") or ""), int(item.get("idx") or 0)))
    windows.sort(key=lambda item: (str(item.get("output") or ""), int(item.get("id") or 0)))
    return {
        "compositor": "Halley",
        "focusedWindowId": focused_window_id,
        "windows": windows,
        "workspaces": contexts,
    }


def main() -> int:
    previous = ""
    failures = 0
    while True:
        try:
            data = snapshot()
            encoded = json.dumps(data, separators=(",", ":"), sort_keys=True)
            if encoded != previous:
                print(encoded, flush=True)
                previous = encoded
            failures = 0
        except KeyboardInterrupt:
            return 0
        except Exception as exc:
            failures += 1
            if failures == 1 or failures % 10 == 0:
                print(f"collective-halley-state: {exc}", file=sys.stderr, flush=True)
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    raise SystemExit(main())
