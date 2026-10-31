# Collective Architecture Reference

**Snapshot:** Collective 4.17.4, `main` baseline at `d72755a2b6eeb60715bc07ee0d7b8cb2067c2993`; compositor-boundary work is in progress on `work/compositor-boundary-contract`  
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

Each output has its own settings resolver, reservation `PanelWindow`, `ShellSurface`, `StageSurface`, and `WallpaperPickerOverlay`. That layout means visual/input surfaces are per output while certain services are shared.

The reservation window is separate from the full-screen shell surface: it owns the configured exclusive zone but has an empty mask. `ShellSurface` owns the visible SDF shell, modal input mask, top drawer and Search; Stage has a sibling full-output overlay.

### Bar, surfaces, drawers

- `Bar.qml` contains the visible module rows, shared design tokens, drawer entry points, OSD state, and a per-Bar `SceneController` and `CollectiveRuntime`.
- `components/ShellSurface.qml` owns the visual enclosure/material fields, dynamic input Region, modal keyboard focus, screenshot shortcut handoff, and shell morph opacity used during Stage transitions.
- `components/PopoutHost.qml` owns drawer geometry and open/switch/close animations. Its content tree currently instantiates Hub, Lab, power profile, system, storage, calendar, media, connectivity, window, and audio panels; visibility/enabled state selects the active panel.
- `components/SearchDrawer.qml` owns Search UI and request lifecycle.
- `components/StageSurface.qml` and `components/stage/` own Stage presentation and experiences. Keep persistent playback/render surfaces alive according to their documented ownership rules, even when the visible Stage closes.
- `components/WallpaperPickerOverlay.qml` is a separate output-aware overlay with lazy/revealed gallery behavior.

## 2. State ownership and helper processes

| Component | Current responsibility | Audit questions |
|---|---|---|
| `services/Settings.qml` | Settings defaults, schema handling, persistence, monitor overrides, watched file reload | Each instance watches global settings; can global parsing/persistence have one owner without changing precedence or cross-output propagation? |
| `services/SystemStats.qml` | Shared CPU/GPU/memory/storage and power-profile display values | Measure probe duration and cadence; retain overlap guards and sensor fallbacks. |
| `services/QuickSettingsState.qml` | Optional dynamic Networking/Bluetooth adapters, brightness/VPN commands and deadlines | Are optional imports isolated? Are helper calls bounded and triggered only when needed? |
| `services/SceneController.qml` | Scene persistence transaction and SwayNC DND synchronization | It is created per Bar; determine which state/actions are global and which feedback needs output context before consolidating. |
| `services/NotificationBridge.qml` | Event-driven notification bridge | Preserve listener/retry/shutdown lifecycle. |
| `services/WallpaperPalette.qml` | Event-driven wallpaper state/config watching, cached quantization, palette contract | Preserve cache reuse/passive mode; measure per-output duplication before changing ownership. |
| `services/SnapshotCompositorState.qml` | Shared bridge process, snapshot application, event-driven lifecycle, delayed restart | Preserve normalized-state transitions and clean process reaping. |
| `services/HalleyState.qml` + `scripts/halley-state.py` | Halley state/action adapter; helper polls and emits snapshots only when state changes | Measure each `halleyctl` command and snapshot latency; investigate subscription capability before changing cadence. |
| `services/HyprlandState.qml` + `services/SnapshotCompositorState.qml` | Hyprland normalized snapshot/action adapter | Preserve large window IDs, output filtering, event-driven refresh, and reconnect lifecycle. |
| `scripts/compositor-state-bridge.py` | Hyprland event-driven snapshot bridge | Coalesce event bursts without idle polling or dropping the latest state. |
| `services/HalleyState.qml` + `scripts/halley-state.py` | Halley state/action adapter | Preserve Field/Cluster contexts and Node semantics. |

## 3. Current compositor facade

`services/CompositorState.qml` selects only Halley or Hyprland using `XDG_CURRENT_DESKTOP` and `XDG_SESSION_DESKTOP`. Unknown or unsupported compositor sessions have no selected backend. The current adapters are:

| Adapter | State transport | Current source location |
|---|---|---|
| Halley | Python compatibility loop around `halleyctl`, 700 ms poll | `services/HalleyState.qml`, `scripts/halley-state.py` |
| Hyprland | Native event socket plus normalized `hyprctl` snapshots | `services/HyprlandState.qml`, `services/SnapshotCompositorState.qml`, `scripts/compositor-state-bridge.py` |

The facade exposes normalized workspaces/contexts and windows, focus identity/title, workspace helpers, action methods, and capability booleans for selected window operations. Hyprland addresses and other large window IDs are carried as `var` where necessary to avoid a signed 32-bit QML `int` limit.

**Current boundary:** shared UI receives the facade through the neutral `compositor` property and consumes normalized window/workspace data, optional `grid_position` hints, and explicit operation capabilities. Halley's Field/Cluster concepts remain native backend semantics rather than being flattened into ordinary numbered workspaces. Shared presentation geometry uses neutral design tokens.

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

Examples include `halleyctl` and `hyprctl`; their arguments, event parsing, IDs, state fields, and protocol-specific error handling must remain behind the corresponding adapters.

A backend may have richer native functionality. Keep it available via its adapter or a separately registered optional integration rather than forcing every backend to implement the same lowest-common-denominator feature set.

### Adding and retiring adapters

Adding one should require a new adapter, one minimal registration/manifest change (unless future discovery becomes practical), backend-specific tests, capability tests, and documentation. Shared UI should not require new backend-name branches for ordinary operations.

The current supported set is Hyprland and Halley. Niri, Scroll, and Triad/River integrations have been removed from the active source; historical release notes/tests may retain references for provenance. Any future backend addition requires explicit approval, an adapter contract, capability tests, and live validation.

## 5. Known coupling and restructuring targets

1. **Candidate source root (implementation added; validation pending):** `shell.qml` uses `DefaultEnv` for its compatibility fallback, helper references use `Quickshell.shellDir`, and `scripts/launch-candidate.sh` selects the checkout’s `qml/` directory. Candidate settings and writable palette/poster caches use per-checkout paths. The installed Waypaper state/sync integration and system/compositor commands remain real, so this is path/state isolation rather than an OS sandbox. Verify with the Bash candidate-path tests and a desktop smoke test before deployment.
2. **Neutral facade naming:** current UI consumers use the `compositor` facade property. Keep this name stable and do not reintroduce compositor-specific aliases in shared UI.
3. **Capability routing:** screenshot UI reads `supportsScreenshotBridge` from the facade. The native dispatcher maps the two supported backends to their distinct capture mechanisms; tests and release checks validate this capability contract rather than duplicating UI name lists.
4. **Geometry tokens:** `ShellSurface.qml` expresses the accepted frame dimensions through neutral reference tokens. Preserve the measured values and verify the resulting silhouette/input mask in live runtime tests.
5. **Hidden panels:** all ten `PopoutHost` panels are declared at once. Test a loader/activation strategy, accounting for player pinning, stream trackers, operations, panel state, and first-open latency.
6. **Duplicate settings file observers:** the root global settings instance plus each screen settings instance loads/watches the global settings file. Instrument reload counts before centralizing ownership.
7. **Halley bridge cost:** every 700 ms snapshot can run node/cluster queries plus per-active-cluster detail queries. Profile command counts and latency before considering an event source or adaptive strategy.
8. **Event debounce:** the Hyprland bridge already uses a bounded trailing quiet-window debounce with deterministic burst/reconnect tests. Verify shutdown, reconnect, and event-to-update latency on the live compositor before claiming runtime correctness or performance gains.
9. **Release-audit rigidity:** source-text assertions protect many valuable feature contracts, but several encode exact names/strings/backend sets. Replace each brittle guard with an explicit contract/invariant test before removing the source-shape assertion.
10. **Unused-looking files:** `components/FrameWindow.qml` and `components/LauncherHandle.qml` should be checked against all static/dynamic loading, settings, release, packaging, and runtime references before classifying as removable.
11. **Documentation synchronization:** README, architecture reference, restructuring plan, release checks, and tests must change together when source contracts or workflow behavior change.
12. **Deployment boundary:** `scripts/package-release.py` now builds a deterministic archive from a clean, validated Git `HEAD`. A reviewed deployment transaction, live-install backup/rollback, and recovery proof are still separate required work; packaging must not automatically alter the installed shell.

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
