# Collective Quickshell Optimization and Restructuring Plan

**Status (2026-11-14):** `main` at `65c2c09bdd78b7a857956631cbb2ec2b18014c45` remains the stable 4.17.4 baseline, deployed and runtime-started on 2026-11-05. Draft PR #7 (`work/quickshell-maintenance-review`) contains event coalescing, shared settings ownership, Dock lookup/UX, power-profile labels, and module-group dismissal changes. A prior candidate run reported 339 passed/1 skipped, QML lint/format and diff checks passed, and manual candidate checks covered Dock, Power Profile, and module-group dismissal. Those checks included a separate uncommitted `components/SearchDrawer.qml` adjustment and predate the queue-pressure correction; they are not clean exact-head validation. No configured CI/status checks exist. Release audits, packaging, formal Hyprland smoke/benchmark, and a clean exact-head validation remain outstanding. The PR is draft and nothing on this candidate is merged, released, deployed, or installed.
**Baseline:** `main` at `65c2c09bdd78b7a857956631cbb2ec2b18014c45`  
**Active candidate branch:** `work/quickshell-maintenance-review` (based directly on the current main baseline)

The ranked audit notes below retain historical findings. Treat older branch names, validation-pending statements, and baseline metrics as historical unless explicitly reconciled in this current-status section.
**Live installation:** `~/.config/quickshell/collective` — do not edit as part of audit/candidate development

## Superseded decision — 2026-11-02

This earlier decision described a transitional Halley + Hyprland support set. It is superseded by the 2026-11-04 decision below; retain this paragraph only as planning history.

The `work/compositor-restructure-integration` implementation was superseded by the later Hyprland-only integration and is historical. The current supported source is `main` at `65c2c09`; the 4.17.4 deployment is recorded in the Workboard.

## Decision update — 2026-11-04

**Hyprland is the only supported compositor backend.** Halley support was removed alongside the already-retired Niri, River, Scroll, and Triad integrations. Labwc and other compositor backends are unsupported. This source cleanup preserves shared workspace/window contracts, Stage functionality, screenshot focus handoff, and the Hyprland grim/slurp capture path. Historical release records remain unchanged.

The Hyprland-only retirement is complete and merged (PR #4). Hyprland is the only supported compositor; Halley and the previously retired backends are out of scope. The current 4.17.4 baseline is deployed; no retired backend is being reintroduced.

## Goals

Improve Collective's overall performance, code clarity, internal consistency, testability, and architectural flexibility without regressing existing features. Compositor integration must be modular: the current set of adapters is not a permanent list, and trying or retiring a compositor should require localized work rather than cleanup across shared UI code.

The current backend scope is Hyprland only. Retired compositor adapters, helpers, and UI branches are not part of the supported source. Preserve generic Wayland functionality and shared UI behavior while keeping backend-specific code isolated.

## Hard constraints

- Preserve Stage, Music, adaptive artwork, desktop transparency, the modal screenshot bridge, Hub click/long-hold behavior, drawer/search keyboard focus, and current accepted frame geometry unless a change is separately specified, tested, and approved.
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
- Historical audit observation, superseded: an earlier README described Collective Bar v1 and obsolete paths. The current README describes 4.17.4; this candidate adds the Dock feature and architecture-map entry.

## Architecture map

### Application composition

- `shell.qml` is the top-level composition root and IPC entry point. It creates shared `CompositorState`, `StageController`, global settings, `SystemStats`, notification integration, and quick-settings state.
- A per-screen `Variants` scope creates a settings overlay, an input-transparent bar reservation, `ShellSurface`, `StageSurface`, and `WallpaperPickerOverlay`.
- `ShellSurface.qml` owns the full-output shell surface, SDF enclosure/material, input mask, screenshot shortcut bridge, drawer, and Search surface.
- `Bar.qml` owns visible modules, theme tokens, per-bar `SceneController`/runtime state, and drawer entry points.
- `PopoutHost.qml` owns drawer geometry and transitions. It currently declares all panel components in the content tree and switches them using `visible`/ `enabled`.

### Shared services and external work

- `Settings.qml` main baseline creates a watched global `FileView` in each instance. The review candidate assigns the global watcher to the root Settings owner and makes per-output instances consume its published global data while retaining per-monitor override watchers. Tests cover watcher count, global propagation, and override precedence; execution is pending.
- `SystemStats.qml` is shared, with repeating system probes configured from settings and a separate five-second power-profile probe.
- `QuickSettingsState.qml` dynamically creates network/Bluetooth adapters, and issues bounded brightness/VPN helper calls on request.
- `SceneController.qml` is created inside each `Bar`; it owns DND/scene transactions and uses separate processes for state/action requests.
- `WallpaperPalette.qml` is event-driven and uses fingerprint/cache state to avoid unnecessary quantization. Shell surfaces also create passive palette consumers in `Bar.qml`.
- `StageController.qml` is intended to remain an idle-only state/controller service. `StageSurface.qml` and the Stage QML own rendering and persistent media lifecycle; do not optimize away the mapped media surface without proving the rendering contract remains intact.
- `NotificationBridge.qml` is event-driven and should retain its lifecycle guarantees.

### Compositor state and integration

- `CompositorState.qml` exposes one supported backend: Hyprland, through `HyprlandState.qml` and `SnapshotCompositorState.qml`.
- `scripts/compositor-state-bridge.py` provides the Hyprland event-driven snapshot bridge. Preserve its event lifecycle and reconnect behavior.
- Earlier notes described historical `niri`-named facade properties. The focused current-source review found no such references in key QML consumers; GitHub code search returned no matches but was incomplete. No rename is included without an exact remaining source reference.
- `stage-screenshot.py` supports Hyprland region capture through `grim` and `slurp`. Keep screenshot focus handoff and Stage capture intact.

## Ranked workstreams

### P0 — Isolate candidate source paths and writable state

**Baseline issue:** `shell.qml` forced a machine-specific QML import path, and QML services resolved helper scripts from `~/.config/quickshell/collective/scripts/`. A checkout could therefore load modules or scripts from the live installation.

**Status: merged and deployed:** the path/state isolation implementation is in the current `main` baseline at `65c2c09` and was included in the 4.17.4 live deployment recorded in the Workboard. Its candidate-path tests and release checks were included in the completed validation history.

**Implemented behavior:** `shell.qml` uses `DefaultEnv` for the import-path fallback; repository-owned helper scripts resolve from `Quickshell.shellDir`; `scripts/launch-candidate.sh` launches the checked-out root with `qs -p`, selects that checkout's `qml/` directory, and initializes per-checkout settings and writable cache directories. Wallpaper palette/poster caching honors candidate-specific settings/cache environment variables. `scripts/package-release.py` packages the exact clean, validated Git `HEAD` and reports its commit and SHA-256 digest.

This is path/state isolation, not a system sandbox: external Waypaper state/synchronization, compositor IPC, and actual system-control actions remain real integrations. The direct working-tree deployment transaction is separately documented in the current architecture reference.

**Acceptance:** automated tests prove candidate import, helper, settings, and writable-cache paths; runtime logs/process arguments confirm module and child-process origins; the default installed invocation remains unchanged. Do not describe this as a full sandbox or deploy until the exact branch commit passes local and live validation.

**Risk:** high if import resolution or native module discovery is changed without testing. Validate a cold start, plugin imports, every helper entry point, IPC, and graceful shutdown.

### P1 — Measure and improve hidden-panel lifecycle

**Observed issue:** `PopoutHost.qml` constructs ten panels, while only one is visible at a time. Hidden panels can still hold QML bindings, signal connections, PipeWire object trackers, and other state. MediaPanel's 750 ms position timer is correctly limited to visible + playing, but its MPRIS connections remain attached while instantiated.

**Work:** record baseline object/process/resource behavior; inventory per-panel state and side effects; evaluate lazy creation with deliberate state retention where needed. Do not unload a panel if that loses pinned player choice, pending operations, open-prompt state, or a required media/control lifecycle. Prefer a panel loader/registry with explicit activation/deactivation hooks over many ad hoc visibility conditions if proven simpler.

**Acceptance:** all drawer open/switch/close/focus behavior survives; Audio device and stream controls remain correct; Media progress/seek/player selection remains correct; no hidden process remains active without a documented reason; first-open latency and idle memory are compared before/after.

**Risk:** high. Object destruction can reset state and introduce first-open delays. Prototype one panel at a time.

### P1 — Correct event-burst coalescing in the shared state bridge

**Observed issue:** the original bridge slept 45 ms after each event and queried a full snapshot after each sleep, which did not consolidate an event burst.

**Main implementation (merged):** native event iteration runs on a dedicated reader thread and signals through a bounded one-marker queue. Snapshot refresh uses a trailing 45 ms quiet window; idle remains blocked on the queue. Pending changes flush on stream end/error, shutdown is explicit, and reconnect starts with a fresh authoritative snapshot. The existing tests cover burst collapse, independent events, idle behavior, disconnect flushing, and reconnect state acquisition.

**Current candidate on `work/quickshell-maintenance-review`:** adds a 250 ms maximum batch latency alongside the 45 ms quiet window. The bounded queue marker retains the first event timestamp for the maximum-latency deadline and the latest timestamp for the quiet-window deadline. A queue-pressure regression test covers repeated marker replacement while the consumer is delayed. This correction is newly committed; clean exact-head tests and runtime validation have not yet been run.

**Validation already observed (before the queue-pressure correction):** the candidate reported 339 passed/1 skipped, QML lint/format and diff checks passed, and user runtime checks covered Dock, Power Profile, Search interaction with a local-only SearchDrawer adjustment, and module-group dismissal. The suite/lint included that uncommitted SearchDrawer change, so these results do not constitute clean validation of the PR head. No configured CI/status checks exist.

**Remaining work:** run focused/full tests and both release audits plus the release packager from a clean exact-head checkout; then compare an interactive Hyprland event stream and validate shutdown/reconnect behavior. No performance improvement is claimed without comparable measurements.

**Acceptance:** deterministic tests prove burst collapse, later independent events, bounded snapshot latency under sustained events, disconnect flushing, reconnect state acquisition, and no idle polling. Measure Hyprland responsiveness and helper CPU before/after.

**Risk:** medium/high because focus/window/title updates are user-visible. Extend tests before changing the stream loop.

### P1 — Establish a capability-oriented, replaceable compositor adapter contract

**Work:**
1. Define the stable shared data model for outputs, contexts/workspaces, windows, focus, normalized layout hints, operations, and capability reporting.
2. Give adapters explicit identity and status, and have them implement/declare supported operations (including screenshots) instead of scattering compositor-name checks in UI.
3. Migrate the shared API name from historical `niri` to a neutral name in small batches. Keep a compatibility alias only while migration tests require it, then remove it in a dedicated change.
4. Keep compositor-specific geometry, native operations, and richer features behind adapter/profile APIs; unsupported capabilities must be explicit rather than silently dropped.
5. Maintain an adapter registry/manifest that makes adding/removing a backend localized. It is acceptable for adding an adapter to require one registration entry and its own tests; shared UI should not need an unrelated rewrite.
6. Keep the Hyprland implementation intact while the shared API is maintained; do not reintroduce retired compositor implementations without an explicit scope decision.

**Acceptance:** Hyprland passes the capability contract suite; the shell can start on an unknown/partially supported Wayland compositor without crashing and can explain unavailable actions; every existing retained adapter has contract coverage; adding a mock adapter requires no backend-specific branch in shared UI.

**Risk:** high and cross-cutting. Do not combine this with large UI cleanup or visual changes. Preserve backend-specific functionality and existing window identity/layout fidelity.

### P2 — Reduce duplicated settings and scene work

**Observed issue:** each per-screen `Settings` object in the main baseline watches global settings as well as its own monitor override. Each `Bar` owns a `SceneController` with DND state and initial refresh. Passive wallpaper palette instances are also created per output.

**Current candidate:** one root Settings instance owns and watches the global `bar.json`; per-output Settings instances consume the owner's published global data and keep only their own monitor override watcher. Global writes are delegated to the owner, and write state/completion is forwarded to consumers. The candidate adds QML regression coverage for one global watcher, cross-output global propagation, and monitor override precedence.

**Validation status:** the reported candidate suite (339 passed/1 skipped) includes QML regression coverage for watcher ownership, propagation, and monitor precedence. That run included the separate local-only SearchDrawer adjustment and predates the latest queue-pressure correction. External file reload, atomic writes, and actual watcher/reload counts on a two-output runtime remain unverified. Do not globalize `SceneController` or wallpaper palette consumers in this change.

**Acceptance:** global changes propagate to every screen, per-monitor overrides remain isolated, saves remain atomic, and no duplicate global watchers remain. DND/scene behavior is unchanged.

**Risk:** high for settings precedence and DND persistence. Keep the candidate isolated until focused and full tests pass.

### P2 — Reduce Dock catalogue and window lookup work

**Observed structure:** components/Dock.qml constructs the visible app model from pinned applications and windows on the current output. The previous implementation repeatedly searched the catalogue by ID/alias and filtered/re-resolved the window list for each displayed app.

**Current candidate:** work/quickshell-maintenance-review builds catalogue-by-ID and catalogue-by-normalized-identity maps, plus per-output window groups by identity and resolved application ID. Existing lookup functions retain their call surface, and unknown/transient app grouping and pinned order remain represented. A source-level regression guard checks that the old repeated scans are no longer used.

**Validation status:** the reported candidate suite includes Dock UI/source tests, and manual candidate runtime checks covered Dock behavior. Those checks predate the latest queue-pressure correction and were performed with a separate local-only SearchDrawer adjustment present. Equivalent before/after runtime workloads remain unmeasured; do not claim a measured performance improvement based on source structure alone.

**Acceptance:** preserve alias resolution, first-match catalogue precedence, pinned ordering, unknown-app grouping, output filtering, focus and launch behavior; show a repeatable reduction in lookup work without input/render regressions.

**Risk:** medium. Identity collisions and QML binding invalidation must be checked before merge.
### Retired — Halley state acquisition

**Historical observation:** the retired `halley-state.py` helper built snapshots every 700 ms using separate `halleyctl` queries.

**Disposition:** no Halley backend work is planned. The helper and adapter are removed from the supported source.

**Acceptance:** not applicable; Halley is unsupported.

**Risk:** medium/high. Do not lower update frequency simply to reduce CPU.

### P2 — Simplify shared UI and geometry after adapter boundary is clear

**Work:** consolidate redundant helpers and duplicated policies; extract stable shared tokens/functions only when it reduces conceptual complexity; document invariants where comments are materially useful; remove superseded historical comment chains after verification; investigate `FrameWindow.qml` and `LauncherHandle.qml` as possible unused components through static, dynamic, test, and packaging references before removal. Keep shared frame geometry compositor-neutral while preserving the accepted default.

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
- **Compositor:** capability tests and runtime smoke checks on Hyprland only.
- **Performance:** repeat measurements under the same display/session/workload; report RSS, per-process CPU, helper count/duration, state-update latency, first-open latency, and frame/render impact where available.

## Change/approval record

1. Baseline repository and commit established.
2. User approved the general optimization/restructuring pass, compositor modularity, and documentation consistency checks.
3. User clarified the intended outcome is to be able to try compositors and remove them later with minimal cleanup **without reducing the functionality of retained or experimental backends**.
4. Event-burst coalescing source and deterministic tests were added on `work/event-burst-coalescing`, based on commit `7e8276f0ec6764696d192a7361c7b6fd000ecf51`. The maintenance candidate extends this with bounded maximum-latency coalescing; a queue-pressure correction is now part of draft PR #7. The candidate remains unmerged, unreleased, undeployed, and uninstalled; `main` and the live install remain untouched.

## Immediate next actions

1. Recreate or fetch a clean checkout of the exact PR head and run focused event-bridge tests, the complete Python suite, and the QML UI/source tests. Do not include the local-only SearchDrawer adjustment.
2. Run `scripts/release-audit.py`, `scripts/stage-release-audit.py`, and `scripts/package-release.py` against that exact clean head.
3. Review Dock identity collisions, pinned ordering, unknown-app grouping, and output filtering; perform a comparable runtime benchmark before claiming a performance gain.
4. Run a candidate-only Hyprland smoke test covering protected Stage, Music, adaptive artwork, transparency, screenshot handoff, Hub long-hold, Dock, and settings reload/save behavior. Do not alter the live installation or restart the live shell.
5. Resolve review findings and obtain separate approval before marking PR #7 ready, merging, releasing, deploying, or restarting.
