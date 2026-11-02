# Collective Quickshell Optimization and Restructuring Plan

**Status:** Candidate path/state isolation and Git-pinned packaging implemented; event-burst coalescer added on `work/event-burst-coalescing`; validation pending
**Baseline:** `main` at `df2294fdd93d419b66bb3e3835f4fdee7e328c7e` (`Collective 4.17.4 audit snapshot`)  
**Branches:** `work/restructure-audit` (validated base) and `work/event-burst-coalescing` (event-coalescing candidate)
**Live installation:** `~/.config/quickshell/collective` — do not edit as part of audit/candidate development

## Decision update — 2026-11-02

The supported compositor scope is now **Halley and Hyprland only**. Niri, Scroll, and Triad adapters and the Niri-specific animation Lab integration are being retired from the current source. Labwc is installed but remains deferred until the Halley/Hyprland architecture is stable. This supersedes earlier planning text below that described retaining Niri, Scroll, and Triad pending a later decision.

The implementation is on `work/compositor-restructure-integration`. It is not merged or deployed, and automated validation of this branch is still pending. The live Quickshell installation remains untouched.

## Goals

Improve Collective's overall performance, code clarity, internal consistency, testability, and architectural flexibility without regressing existing features. Compositor integration must be modular: the current set of adapters is not a permanent list, and trying or retiring a compositor should require localized work rather than cleanup across shared UI code.

This is not a backend-removal project by itself. Halley and Hyprland are immediate validation targets. Existing Niri, Scroll, and Triad implementations are to be classified and kept intact until a deliberate decision is made about whether to retain or retire each one. A feature being compositor-specific is not sufficient reason to remove it.

## Hard constraints

- Preserve Stage, Music, adaptive artwork, desktop transparency, the cross-compositor screenshot bridge, Hub click/long-hold behavior, drawer/search keyboard focus, and current accepted frame geometry unless a change is separately specified, tested, and approved.
- Preserve all current user-facing features. Do not trade functionality or visual fidelity for fewer files, fewer QML objects, or a superficially cleaner design.
- Keep changes out of the live installation until they have been reviewed and validated.
- Make work reviewable and reversible: isolated branch, small logical changes, explicit impact/risk, tests, runtime validation, diff review, and commit.
- Do not claim a performance improvement without a comparable before/after measurement.
- Keep README, architecture documentation, tests, release checks, and the implementation synchronized.
- Separate shared shell API from backend-specific operations. Prefer declared capabilities over tests such as `compositorName === "Niri"` throughout shared UI.
- Preserve native source and binary modules unless a verified build/replacement plan proves they are redundant.

## Baseline evidence

- The source repository contains 165 tracked files at the baseline commit.
- Previous baseline validation reported `241 passed, 1 skipped`, plus successful `release-audit.py` and `stage-release-audit.py`. Re-run them from the isolated candidate before treating that result as reproducible.
- Idle runtime sample: `qs -c collective` (PID 1768) started at roughly 364 MiB RSS and ended around 354 MiB RSS over the sample; `halley-state.py` (PID 1924) was about 16.5 MiB RSS. The initial `ps` CPU values were 0.3% and 0.0%. The `top` output showed system-wide CPU, not a reliable per-process CPU profile, so no strong CPU conclusion can be drawn from it.
- Only the Halley state helper appeared beside Quickshell in that process sample. This is a starting observation, not a full renderer or interaction profile.
- 2026-10-14 Hyprland idle sample (60 seconds): the live `compositor-state-bridge.py hyprland` helper persisted at **21,764 KiB RSS (~21.3 MiB)**, with `ps` reporting **0.0% CPU** in the sampled rows. CPU was rounded and the command did not count snapshots or measure event-to-update latency; treat this as an idle process/memory observation, not a before/after performance result.
- `README.md` is materially stale: it describes “Collective Bar v1”, `~/.config/quickshell/collective-bar/`, the first Waybar replacement, and Niri-centric behavior rather than the current 4.17.4 implementation.

## Architecture map

### Application composition

- `shell.qml` is the top-level composition root and IPC entry point. It creates shared `CompositorState`, `StageController`, global settings, `SystemStats`, notification integration, and quick-settings state.
- A per-screen `Variants` scope creates a settings overlay, an input-transparent bar reservation, `ShellSurface`, `StageSurface`, and `WallpaperPickerOverlay`.
- `ShellSurface.qml` owns the full-output shell surface, SDF enclosure/material, input mask, screenshot shortcut bridge, drawer, and Search surface.
- `Bar.qml` owns visible modules, theme tokens, per-bar `SceneController`/runtime state, and drawer entry points.
- `PopoutHost.qml` owns drawer geometry and transitions. It currently declares all panel components in the content tree and switches them using `visible`/ `enabled`.

### Shared services and external work

- `Settings.qml` reads global settings and per-monitor overrides. It creates a watched global `FileView` and a watched monitor file in every `Settings` instance; the root composition has one global instance plus per-screen instances. Measure and review duplicated watching/reload behavior before centralizing it.
- `SystemStats.qml` is shared, with repeating system probes configured from settings and a separate five-second power-profile probe.
- `QuickSettingsState.qml` dynamically creates network/Bluetooth adapters, and issues bounded brightness/VPN helper calls on request.
- `SceneController.qml` is created inside each `Bar`; it owns DND/scene transactions and uses separate processes for state/action requests.
- `WallpaperPalette.qml` is event-driven and uses fingerprint/cache state to avoid unnecessary quantization. Shell surfaces also create passive palette consumers in `Bar.qml`.
- `StageController.qml` is intended to remain an idle-only state/controller service. `StageSurface.qml` and the Stage QML own rendering and persistent media lifecycle; do not optimize away the mapped media surface without proving the rendering contract remains intact.
- `NotificationBridge.qml` is event-driven and should retain its lifecycle guarantees.

### Compositor state and integration

- `CompositorState.qml` is already a facade, but chooses five backends: Halley, Hyprland, Niri, Scroll, and Triad.
- `HalleyState.qml` runs `scripts/halley-state.py`, which polls every 700 ms and may issue node, cluster, and per-active-cluster information queries.
- Hyprland, Scroll, and Triad share `SnapshotCompositorState.qml` and `scripts/compositor-state-bridge.py`. That bridge is event-driven while idle and reconnects after event-stream failures. Its current 45 ms delay occurs after each received event; it does not itself merge a whole burst into one quiet-window snapshot.
- Niri has a dedicated state adapter and native event stream.
- Shared-facing properties named `niri` remain pervasive (for example in `shell.qml`, `Bar.qml`, `StageController.qml`, workspace components, and media/context presentation). There are also compositor-name-specific special cases in geometry, workspace presentation, Stage copy, screenshots, and the Niri Animation Lab.
- `stage-screenshot.py`, `ShellSurface.qml`, `StageSurface.qml`, and `stage-release-audit.py` encode matching lists of supported screenshot backends. These contracts must be updated together, and screenshot support should become a backend capability rather than an unrelated duplicated list.
- The Niri Animation Lab is an optional Niri-specific integration, not equivalent to the general compositor-state backend. Keep it isolated and explain its availability when using another compositor rather than deleting it as collateral cleanup.

## Ranked workstreams

### P0 — Isolate candidate source paths and writable state

**Baseline issue:** `shell.qml` forced a machine-specific QML import path, and QML services resolved helper scripts from `~/.config/quickshell/collective/scripts/`. A checkout could therefore load modules or scripts from the live installation.

**Implemented on `work/restructure-audit` (validation pending):**
- `shell.qml` now uses `DefaultEnv` for the import-path fallback, so an explicit candidate environment can override it without changing the normal installed invocation.
- Repository-owned helper scripts in Quick Settings, system stats, Halley, Hyprland, Scroll, Triad, Niri Animation Lab, and Wallpaper Picker resolve from `Quickshell.shellDir`.
- `scripts/launch-candidate.sh` launches the checked-out root with `qs -p`, selects only that checkout's `qml/` directory for QML imports, and initializes per-checkout settings and writable cache directories.
- `Settings.qml` and wallpaper palette/poster caching honor the candidate-specific settings/cache environment variables.
- `tests/test_candidate_paths.py` and `release-audit.py` now enforce these path contracts.
- `scripts/package-release.py` now requires a clean Git tree, runs the Python suite and both release audits, packages the exact `HEAD` with `git archive`, and reports the commit plus SHA-256 digest.

This is path/state isolation, not a system sandbox: external Waypaper state/synchronization, compositor IPC, and actual system-control actions remain real integrations.

**Remaining work:** run the new tests, both release checks, and packaging flow locally; verify candidate imports/helper process paths on the desktop after stopping the live shell. Deployment into the live install and rollback automation still need a separate reviewed implementation.

**Acceptance:** automated tests prove candidate import, helper, settings, and writable-cache paths; runtime logs/process arguments confirm module and child-process origins; the default installed invocation remains unchanged. Do not describe this as a full sandbox or deploy until the exact branch commit passes local and live validation.

**Risk:** high if import resolution or native module discovery is changed without testing. Validate a cold start, plugin imports, every helper entry point, IPC, and graceful shutdown.

### P1 — Measure and improve hidden-panel lifecycle

**Observed issue:** `PopoutHost.qml` constructs ten panels, while only one is visible at a time. Hidden panels can still hold QML bindings, signal connections, PipeWire object trackers, and other state. MediaPanel's 750 ms position timer is correctly limited to visible + playing, but its MPRIS connections remain attached while instantiated.

**Work:** record baseline object/process/resource behavior; inventory per-panel state and side effects; evaluate lazy creation with deliberate state retention where needed. Do not unload a panel if that loses pinned player choice, pending operations, open-prompt state, or a required media/control lifecycle. Prefer a panel loader/registry with explicit activation/deactivation hooks over many ad hoc visibility conditions if proven simpler.

**Acceptance:** all drawer open/switch/close/focus behavior survives; Audio device and stream controls remain correct; Media progress/seek/player selection remains correct; no hidden process remains active without a documented reason; first-open latency and idle memory are compared before/after.

**Risk:** high. Object destruction can reset state and introduce first-open delays. Prototype one panel at a time.

### P1 — Correct event-burst coalescing in the shared state bridge

**Observed issue:** the original bridge slept 45 ms after each event and queried a full snapshot after each sleep, which did not consolidate an event burst.

**Implementation on `work/event-burst-coalescing` (validation pending):**
- Native event iteration runs on a dedicated reader thread and signals through a bounded one-marker queue, so event bursts do not accumulate an unbounded queue of redundant notifications. The marker retains the latest event timestamp even when the queue is full, preventing queue pressure from ending the quiet window prematurely.
- Snapshot refresh uses a trailing 45 ms quiet window. Events within the window reset the deadline; a later event causes a later snapshot. Idle remains blocked on the queue rather than polling.
- A pending change is flushed when a stream ends or errors, the active subprocess/socket has an explicit shutdown path, and each reconnect starts with a fresh authoritative snapshot.
- `tests/test_compositor_event_coalescing.py` covers burst collapse, later independent events, idle behavior, disconnect flushing, and fresh state acquisition after reconnect using a fake clock for deterministic debounce tests.

**Remaining work:** run the focused and full Python tests, both release audits, and the release packager on the candidate branch; then compare an interactive Hyprland burst and validate shutdown/reconnect behavior at runtime. The implementation is not yet deployed and no performance improvement is claimed until comparable measurements exist.

**Acceptance:** deterministic tests prove many events inside the debounce window produce one snapshot, a later event produces a new snapshot, events are not lost after reconnect, and idle state does not poll. Measure Hyprland responsiveness and helper CPU before/after.

**Risk:** medium/high because focus/window/title updates are user-visible. Extend tests before changing the stream loop.

### P1 — Establish a capability-oriented, replaceable compositor adapter contract

**Work:**
1. Define the stable shared data model for outputs, contexts/workspaces, windows, focus, normalized layout hints, operations, and capability reporting.
2. Give adapters explicit identity and status, and have them implement/declare supported operations (including screenshots) instead of scattering compositor-name checks in UI.
3. Migrate the shared API name from historical `niri` to a neutral name in small batches. Keep a compatibility alias only while migration tests require it, then remove it in a dedicated change.
4. Keep compositor-specific geometry, native operations, and richer features behind adapter/profile APIs; unsupported capabilities must be explicit rather than silently dropped.
5. Maintain an adapter registry/manifest that makes adding/removing a backend localized. It is acceptable for adding an adapter to require one registration entry and its own tests; shared UI should not need an unrelated rewrite.
6. Keep current implementations intact while the API is migrated. Decide separately whether Niri, Scroll, and Triad should be retired after the adapter model and optional-feature boundary are proven.

**Acceptance:** Halley and Hyprland pass a capability contract suite; the shell can start on an unknown/partially supported Wayland compositor without crashing and can explain unavailable actions; every existing retained adapter has contract coverage; adding a mock adapter requires no backend-specific branch in shared UI.

**Risk:** high and cross-cutting. Do not combine this with large UI cleanup or visual changes. Preserve backend-specific functionality and existing window identity/layout fidelity.

### P2 — Reduce duplicated settings and scene work

**Observed issue:** each per-screen `Settings` object watches global settings as well as its own monitor override. Each `Bar` owns a `SceneController` with DND state and initial refresh. Passive wallpaper palette instances are also created per output.

**Work:** measure duplicate file reloads, D-Bus/process calls, and palette extraction paths. Consider a single persisted global-settings owner plus read-only per-screen resolved settings, with monitor override resolution isolated. Keep OSD placement and monitor-specific visuals per screen. Do not globalize `SceneController` until its transaction and feedback semantics are separately specified.

**Acceptance:** global changes and external file edits propagate to every screen once, per-monitor overrides remain isolated, saves are atomic, DND/scene transactions remain consistent, and a two-output test shows no duplicate probes/reloads beyond deliberate per-output work.

**Risk:** high for settings precedence and DND persistence. First instrument and test; then refactor.

### P2 — Optimize Halley state acquisition based on timing

**Observed issue:** `halley-state.py` builds a snapshot every 700 ms using separate `halleyctl` queries, including `cluster info` for active clusters. It emits only changed snapshots, but still performs acquisition work on every loop.

**Work:** measure command durations/counts, timeouts, snapshot duration, and update latency; investigate whether Halley exposes a stable event/subscription API. If not, consider bounded caching or adaptive polling with explicit maximum staleness.

**Acceptance:** no stale focus/context state beyond an agreed bound, predictable recovery after a failed command, less idle process work when measured, and tests for missing outputs/clusters plus slow/failed `halleyctl` calls.

**Risk:** medium/high. Do not lower update frequency simply to reduce CPU.

### P2 — Simplify shared UI and geometry after adapter boundary is clear

**Work:** consolidate redundant helpers and duplicated policies; extract stable shared tokens/functions only when it reduces conceptual complexity; document invariants where comments are materially useful; remove superseded historical comment chains after verification; investigate `FrameWindow.qml` and `LauncherHandle.qml` as possible unused components through static, dynamic, test, and packaging references before removal. Generalize hard-coded Niri-derived frame geometry as named visual design tokens or an optional geometry profile while preserving the accepted default.

**Acceptance:** no behavior loss, no cross-file reference is broken, comments describe current rationale rather than a release chronology, and the diff is easier to reason about than the original.

**Risk:** medium. Avoid broad automated rename/delete passes.

### P2 — Refresh documentation and enforce drift checks

**Work:** replace the old v1 README narrative with current-purpose documentation; add an architecture/backend guide and contributor validation instructions. Document how to add, test, temporarily enable, and retire a compositor; list generic versus optional integrations; document install/native-module/helper-path assumptions, settings locations, and support/limitation status. Add a source check that flags new compositor-specific command/name use in shared UI unless it is registered/justified, plus a check that backend support claims/tests/release rules agree.

**Acceptance:** a new contributor can build the source mental model, run baseline checks, and add a mock backend without inferring architecture from old version comments. README and backend documentation match the tested source.

**Risk:** low when written after architecture choices; avoid documenting unverified support as guaranteed.

### P3 — Modernize release audit/test structure

**Observed issue:** `scripts/release-audit.py` and `scripts/stage-release-audit.py` contain many source-text assertions tied to exact implementation details, names, and old backend lists. They provide valuable guards, but will create avoidable friction if every abstraction rename requires many unrelated string edits.

**Work:** first retain all current guards and baseline outputs; separate invariant/behavior checks from source-shape checks; centralize backend capability/support expectations; add tests for the architectural contract. Migrate brittle assertions only in the same changes that establish replacement coverage.

**Acceptance:** no protection disappears without replacement, release checks fail clearly for behavior drift, tests pass from the candidate root, and adding a backend requires updating only the registry/contract tests plus that adapter's tests.

**Risk:** high if guards are deleted wholesale. Replace check-for-check where possible.

## Validation matrix

Every affected change should declare which checks it needs.

- **Static/source:** source audit, no accidental machine paths, imports resolve, no dead references, diff/whitespace check.
- **Python:** pytest suite and relevant bridge/helper unit tests.
- **Release:** `python scripts/release-audit.py` and `python scripts/stage-release-audit.py` run from the isolated candidate.
- **QML/native:** `qmllint` where supported, Quickshell cold start with plugin imports, controlled shutdown, relevant Qt/native module compatibility.
- **Runtime:** idle at least 30 seconds; open and close every panel; rapidly switch drawers; exercise Search and keyboard focus; open/close Stage; media playback and track change; wallpaper change; settings reload/save; monitor hotplug or dual-output run.
- **Compositor:** capability tests and runtime smoke checks on Halley and Hyprland; test other adapters before any decision to retire them.
- **Performance:** repeat measurements under the same display/session/workload; report RSS, per-process CPU, helper count/duration, state-update latency, first-open latency, and frame/render impact where available.

## Change/approval record

1. Baseline repository and commit established.
2. User approved the general optimization/restructuring pass, compositor modularity, and documentation consistency checks.
3. User clarified the intended outcome is to be able to try compositors and remove them later with minimal cleanup **without reducing the functionality of retained or experimental backends**.
4. Event-burst coalescing source and deterministic tests were added on `work/event-burst-coalescing`, based on validated commit `7e8276f0ec6764696d192a7361c7b6fd000ecf51`. The new candidate has not been validated or deployed; `main` and the live install remain untouched by this workstream.

## Immediate next actions

1. Run the full test suite, both release audits, and `python scripts/package-release.py` on the updated branch. The packager repeats those checks before writing an archive.
2. If checks pass, launch the candidate with the live shell stopped and verify QML imports, helper process paths, settings isolation, and clean shutdown; do not merge or deploy yet.
3. Design and validate a separate installation/rollback transaction that consumes a pinned artifact without altering the live installation during candidate development.
4. Capture a process-specific idle baseline plus one interactive workflow baseline.
5. Validate the event-burst coalescer candidate (focused tests, full suite, both audits, packaging), then perform candidate-only runtime smoke tests and a comparable interactive measurement. Keep hidden-panel lazy-loading as a separate experiment.
