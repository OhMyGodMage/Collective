# Collective Architecture Reference

**Snapshot:** Collective 4.17.4, `main` baseline at `65c2c09bdd78b7a857956631cbb2ec2b18014c45`. The unmerged review candidate is tracked separately on `work/quickshell-maintenance-review`.  
**Purpose:** A practical map of the current implementation and the boundaries the restructuring work is intended to strengthen. Sections marked *target* describe a planned contract, not a claim that the refactor is complete.

## 1. Process and QML topology

### Application root

`shell.qml` is the composition root. It creates shared services and IPC handlers, then instantiates a screen scope for each Quickshell output.

**Shared/root scope**

- `CompositorState`: detects the desktop/session and delegates state/actions to one adapter.
- `StageController`: Stage state, navigation, and timeline events; expected to remain free of background timers/processes.
- `Settings` with monitor overrides disabled: source for global settings consumed by shared services.
- `SystemStats`: system and power-profile probes.
- `NotificationBridge`: notification source/bridge.
- `QuickSettingsState`: optional networking/Bluetooth bridges and bounded brightness/VPN requests.
- Wallpaper picker controller and IPC entry points for Stage and wallpaper picker.

**Per-output scope**

Each output has its own settings resolver, reservation `PanelWindow`, `ShellSurface`, `StageSurface`, `Dock`, and `WallpaperPickerOverlay`. Visual/input surfaces remain per output while global settings persistence and other shared services have one owner.

The reservation window is separate from the full-screen shell surface: it owns the configured exclusive zone but has an empty mask. `ShellSurface` owns the visible SDF shell, modal input mask, top drawer and Search; Stage has a sibling full-output overlay.

### Bar, surfaces, drawers

- `Bar.qml` contains the visible module rows, shared design tokens, drawer entry points, OSD state, and a per-Bar `SceneController` and `CollectiveRuntime`.
- `components/ShellSurface.qml` owns the visual enclosure/material fields, dynamic input Region, modal keyboard focus, screenshot shortcut handoff, and shell morph opacity used during Stage transitions.
- `components/PopoutHost.qml` owns drawer geometry and open/switch/close animations. Its content tree currently instantiates Hub, Lab, power profile, system, storage, calendar, media, connectivity, window, and audio panels; visibility/enabled state selects the active panel.
- `components/SearchDrawer.qml` owns Search UI and request lifecycle.
- `components/Dock.qml` owns the per-output pinned/running app dock, app-group shelf, focus/launch actions, and pin ordering.
- `components/StageSurface.qml` and `components/stage/` own Stage presentation and experiences. Keep persistent playback/render surfaces alive according to their documented ownership rules, even when the visible Stage closes.
- `components/WallpaperPickerOverlay.qml` is a separate output-aware overlay with lazy/revealed gallery behavior.

## 2. State ownership and helper processes

| Component | Current responsibility | Audit questions |
|---|---|---|
| `services/Settings.qml` | Global settings persistence plus per-output resolved settings and monitor overrides | Candidate branch uses one watched global file owner; per-output instances consume shared global data and watch only their own monitor override. Validate propagation and precedence before merge. |
| `services/SystemStats.qml` | Shared CPU/GPU/memory/storage and power-profile display values | Measure probe duration and cadence; retain overlap guards and sensor fallbacks. |
| `services/QuickSettingsState.qml` | Optional dynamic Networking/Bluetooth adapters, brightness/VPN commands and deadlines | Are optional imports isolated? Are helper calls bounded and triggered only when needed? |
| `services/SceneController.qml` | Scene persistence transaction and SwayNC DND synchronization | It is created per Bar; determine which state/actions are global and which feedback needs output context before consolidating. |
| `services/NotificationBridge.qml` | Event-driven notification bridge | Preserve listener/retry/shutdown lifecycle. |
| `services/WallpaperPalette.qml` | Event-driven wallpaper state/config watching, cached quantization, palette contract | Preserve cache reuse/passive mode; measure per-output duplication before changing ownership. |
| `services/SnapshotCompositorState.qml` | Shared bridge process, snapshot application, event-driven lifecycle, delayed restart | Preserve normalized-state transitions and clean process reaping. |
| `scripts/compositor-state-bridge.py` | Hyprland event-driven snapshot bridge | Main retains the 45 ms trailing quiet window; the review candidate adds a 250 ms maximum batch latency. Validate under sustained events without adding idle polling. |

## 3. Current compositor facade

`services/CompositorState.qml` selects Hyprland using `XDG_CURRENT_DESKTOP` and `XDG_SESSION_DESKTOP`. The only instantiated adapter is:

| Adapter | State transport | Current source location |
|---|---|---|
| Hyprland | Native event socket plus normalized `hyprctl` snapshots | `services/HyprlandState.qml`, `services/SnapshotCompositorState.qml`, `scripts/compositor-state-bridge.py` |

The facade exposes normalized workspaces/contexts and windows, focus identity/title, workspace helpers, action methods, and capability booleans for selected window operations. Hyprland addresses and other large window IDs are carried as `var` where necessary to avoid a signed 32-bit QML `int` limit.

**Legacy naming note:** Earlier architecture notes described consumers receiving the facade through a property named `niri`. The focused review found no such references in the current facade, ShellSurface, StageSurface, StageController, Bar, workspace modules, PopoutHost, WindowPanel, or ConfigurationLab. GitHub code search also returned no matches but marked its result incomplete. No API rename is justified or included in this batch; reopen only if an exact current reference is found.

## 4. Target adapter contract

The target is a narrow shared contract, with compositor-specific implementations kept behind it.

### Shared model

- Stable adapter identity/display label and initialization/status result.
- Normalized output, context/workspace and window records, with stable identities.
- Focus state and workspace/context ordering that do not depend on native field names.
- Normalized layout hints where an experience needs them; these hints must be optional and explicitly described instead of pretending all layouts are equivalent.
- Operation methods with a consistent result/error contract.
- Declared capabilities for optional actions and external operations (including screenshots), so controls can be enabled, hidden, or explained based on supported behavior.
- Clear lifecycle ownership for event subscriptions, helper processes, retries, and teardown.

### Backend-specific code belongs behind the adapter

The Hyprland implementation uses `hyprctl` and its event socket; arguments, event parsing, IDs, state fields, and protocol-specific error handling should not be scattered through visual components.

A backend may have richer native functionality. Keep it available via its adapter or a separately registered optional integration rather than forcing every backend to implement the same lowest-common-denominator feature set.

### Adding and retiring adapters

Adding one should require a new adapter, one minimal registration/manifest change (unless future discovery becomes practical), backend-specific tests, capability tests, and documentation. Shared UI should not require new backend-name branches for ordinary operations.

Retiring one should remove only its registration, adapter/helper code, backend-specific tests, and optional dependencies once cross-reference and release tests prove no remaining path depends on it. Hyprland is the only supported backend. Other compositor integrations are unsupported and must not be reintroduced without an explicit scope decision.

## 5. Known coupling and restructuring targets

1. **Candidate source root (merged and deployed):** checkout-aware imports/helpers and per-checkout writable settings/cache paths are in `main` at `65c2c09`. The 4.17.4 deployment and 114-file SHA256 verification are recorded in the Workboard. This is path/state isolation, not an OS sandbox; external Waypaper state/sync and system/compositor commands remain real.
2. **Historical `niri` property name:** no references were found in the focused current QML review; repository code search was incomplete. Do not rename speculatively. Reopen only on an exact current-source match.
3. **Backend name lists:** screenshot support and release checks separately enumerate backends. Replace duplicated lists with capability-aware routing/central metadata, backed by tests.
4. **Geometry names:** `ShellSurface.qml` comments and property names derive from legacy border/strut values. Preserve accepted visuals but express shared design dimensions as neutral tokens or an optional geometry profile.
5. **Hidden panels:** all ten `PopoutHost` panels are declared at once. Test a loader/activation strategy, accounting for player pinning, stream trackers, operations, panel state, and first-open latency.
6. **Duplicate settings file observers:** the review candidate gives the global `bar.json` watcher to the root owner; per-output Settings instances read its published data and retain their own monitor override watcher. Candidate QML regression coverage for one global watcher, propagation, and monitor precedence is included in the reported 339-pass/1-skip suite; external reload, atomic-write behavior, and a two-output runtime remain unverified.
8. **Event debounce:** main uses a 45 ms trailing quiet-window debounce. The review candidate adds a 250 ms maximum batch latency, preserving both first-event and latest-event timestamps in its bounded queue marker. Deterministic tests cover sustained events and queue pressure. The reported suite passed before the queue-pressure correction; the corrected branch still needs a clean-head test run and runtime validation.
9. **Release-audit rigidity:** source-text assertions protect many valuable feature contracts, but several encode exact names/strings/backend sets. Replace each brittle guard with an explicit contract/invariant test before removing the source-shape assertion.
10. **Unused-looking files:** `components/FrameWindow.qml` and `components/LauncherHandle.qml` should be checked against all static/dynamic loading, settings, release, packaging, and runtime references before classifying as removable.
11. **Documentation synchronization:** README, architecture reference, restructuring plan, release checks, and tests must change together when source contracts or workflow behavior change.
12. **Deployment boundary:** merged PR #6 added direct working-tree deployment through the transaction/backup/atomic-replacement/rollback engine. The 4.17.4 deployment at `65c2c09` is recorded as SHA256-verified and runtime-started in the Workboard. Keep future deployment/restart operations separately approved; packaging alone never alters the live shell.
13. **Dock lookup cost:** the review candidate replaces repeated catalogue scans and per-app window filtering with catalogue identity maps and pre-grouped per-output windows. This reduces repeated lookup work structurally; equivalent runtime benchmarking is still required before claiming a measured performance gain.

## 6. Rendering and interaction contracts

The shell's native blob components are not simple decorative rectangles: `BlobGroup`, `BlobRect`, and `BlobInvertedRect` share SDF material topology and deformation behavior. Shell geometry, input Regions, and draw order must stay in sync. Simplifying component count without checking the resulting silhouette/input mask is unsafe.

Stage owns an output-sized overlay and input handoff. The ordinary shell's `PanelWindow` remains mapped while item-level layers fade. The media renderer may need to remain mapped for persistent embedded playback. Those choices impose memory cost but encode behavior; change them only if a measured alternative preserves the renderer lifecycle.

Drawer and Search behavior also combines animation sequencing, keyboard focus capture, outside-click dismissal, screenshot focus handoff, and Stage ownership. Regression validation must cover transitions and interruption cases, not only whether a panel visibly opens.

## 7. Validation by layer

- **Pure tests:** adapter normalization, capability decisions, ID preservation, helper error handling, coalescing, settings merge/schema, screenshot planning.
- **Source/release audits:** retain feature guards; move stable interface invariants into dedicated contract tests; keep source formatting/path checks readable and explicit.
- **QML test doubles:** useful for property wiring, state transition, drawer behavior, and regression checks; not a substitute for native shader/plugin or Wayland layer-shell validation.
- **Quickshell runtime:** candidate cold start, import/plugin loading, child-process paths, clean shutdown, panel open/switch/close, Search focus, Stage transition, media track/seek/exit, wallpaper changes, and settings external reload.
- **Compositor tests:** output filtering, context/window focus, operation capabilities, screenshots, large identities, restart/reconnect, unsupported operations, and unknown compositor startup.
- **Performance:** equivalent idle/interactive samples, process-specific CPU/RSS, helper invocation rate and latency, first-open time, and render/input responsiveness.

Use the detailed change sequence and acceptance criteria in [RESTRUCTURING-PLAN.md](RESTRUCTURING-PLAN.md).
