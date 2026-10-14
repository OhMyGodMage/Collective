# Collective v4.9.0 — Native Multi-Compositor Backends

Collective v4.9.0 turns the v4.8 compositor facade into a real multi-compositor
boundary. The visual shell continues to consume one stable contract while
Scroll, Hyprland, and River/Triad now receive native state/action backends
alongside the existing Halley and dormant Niri adapters.

## Backend architecture

- `CompositorState.qml` now detects both `XDG_CURRENT_DESKTOP` and
  `XDG_SESSION_DESKTOP`, with explicit River/Triad disambiguation.
- Adds `ScrollState.qml`, `HyprlandState.qml`, and `TriadState.qml`.
- Adds `SnapshotCompositorState.qml` as the shared QML snapshot/diff layer.
- Adds `scripts/compositor-state-bridge.py`, a standard-library-only bridge that
  uses native compositor event streams and performs state queries only at
  bootstrap or after an event. There is no idle polling for the new backends.
- Halley's existing bounded bridge remains unchanged for this release rather
  than mixing a Halley transport rewrite into the backend expansion.

## Normalized shell contract

All active backends expose the same shell-facing state:

- workspaces/contexts, windows, focused window and focused title
- workspace focus/cycling and per-output filtering
- window focus/close
- explicit capability flags for fullscreen, floating, move-to-workspace, and
  compositor-specific window-state operations
- Timeline event taps generated from normalized state transitions

Scroll, Hyprland, and Triad additionally normalize geometry into the layout hints
already understood by Collective Stage, so Workspace Diorama remains useful
without compositor-specific visual code.

## Large native window IDs

Hyprland addresses and Triad window IDs can exceed QML's signed 32-bit `int`
range. v4.9 promotes window identity at the compositor/Stage boundary to `var`
(JavaScript Number), preserving exact identifiers up to 2^53 while keeping
workspace indices integer-valued.

## Actions

- Scroll uses native Sway-compatible criteria/commands through `scrollmsg`.
- Hyprland uses `hyprctl dispatch` and retains the raw client address beside the
  normalized numeric ID so target selection remains exact.
- Triad uses its native `triad msg` command surface, including targeted
  focus/close/fullscreen/floating and move-to-workspace operations.

## Compatibility

- Existing visual components continue accepting their historical `niri`
  property name; it points at `CompositorState` and is compositor-agnostic.
- Niri is not required or assumed to be installed. `NiriState.qml` remains as a
  dormant compatibility/reference backend and starts no process outside Niri.
- Unsupported sessions remain inert rather than spawning another compositor's
  IPC client.
