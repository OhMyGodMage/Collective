# Collective v4.8.0-r8 — Compositor Bridge + Continuous Stage Morph (Item-Layer Handoff)

## v4.8.0-r10 — Stage Super+Space close ownership

- Stage now consumes Super+Space locally while it owns exclusive keyboard focus.
- The local path is deliberately close-only: the compositor remains responsible for opening Stage, while Stage can close itself even when an exclusive layer-shell grab prevents the compositor from seeing the second chord.
- Existing Escape and unmodified H/D/G/M/T/R/O routing is unchanged.
- No Halley configuration, Stage geometry, morph animation, compositor backend, or Elephant configuration is changed.



## v4.8.0-r9 — Context OSD morph ownership

- Fixes the blank purple 238×54 Context OSD card that could remain visible after closing Stage.
- `ContextOsd` again owns its visibility through `reveal`; Stage morph opacity is now a separate multiplicative input instead of replacing the component's opacity binding.
- Keeps the r8 continuous shell↔Stage morph unchanged.

Collective v4.8.0-r8 keeps the shell's compositor-specific state behind a backend

## r8 correction — mapped shell, item-layer crossfade

- Keeps `ShellSurface` mapped throughout Stage transitions.
- Avoids unsupported `PanelWindow.opacity`; Quickshell PanelWindow has no such property in the deployed runtime.
- Crossfades the shell's QQuickItem visual layers (`materialLayer`, LivingFrame, Bar, OSD, drawer host, Search) using the shared Stage transition progress.
- Preserves the rounded Stage convergence geometry and reverse close morph from r7 without a layer-shell remap snap.

## r7 transition continuity

- Keeps the ordinary `ShellSurface` mapped while Stage is active and crossfades its opacity against Stage transition progress instead of unmapping/remapping it.
- Exposes Stage transition progress through `StageSurface` so the shell and Stage share one handoff timeline.
- Replaces the transition aperture's chamfered corners with rounded corners that match the normal Collective enclosure.
- Crossfades the convergence proxy at both the shell and settled-Stage endpoints, preserving the existing mechanical squeeze while eliminating corner-style flicker and close-time enclosure snapping.

contract while preserving the existing Niri behavior.

## Halley integration

- Adds `CompositorState.qml` as the shell-facing compositor facade.
- Keeps Niri on its existing event-stream backend.
- Adds a Halley backend using Halley Nodes for windows and native Field/Cluster
  contexts rather than inventing Niri-style workspaces.
- Adds bounded `halleyctl` state glue that emits only changed snapshots; the UI
  contract is intentionally ready for a future persistent `halley-api` bridge.
- Window/context modules route actions through backend capabilities so unsupported
  Halley operations are hidden rather than exposed as no-op controls.
- Audio full-mixer and shell window-close paths now use the compositor facade.

## Full-output Stage

- Moves Collective Stage out of `ShellSurface` into a dedicated overlay
  `StageSurface` per output.
- Stage anchors to all four output edges, ignores desktop exclusion geometry and
  owns a full-output input region while opening/open/closing.
- Shell frame/bar geometry remains independent underneath Stage.
- Stage wording and workspace/context presentation adapt to Niri or Halley.
- Halley Stage geometry uses Node coordinates for its spatial window well.

## Compatibility policy

Niri remains the established primary backend. Halley is the first alternate
backend. Future Wayland compositor backends are added only when tested live;
they plug into the same `CompositorState` contract rather than forking the shell.

## Validation

The release keeps the existing guarded patch/installer transaction: exact
precondition hashes, staged candidate validation, static audits, source tests,
Quickshell semantic smoke, atomic writes, post-write verification and timestamped
rollback.

## r2 validation fix

- Treat missing compositor capability flags as the historical Niri defaults while preserving explicit backend `false` values.
- Removes undefined-to-bool bindings found by the pre-install PySide6 UI harness; no v4.8.0-r1 files were installed.

## r3 Stage exclusion fix

- Removes `exclusiveZone` from the dedicated Stage surface because assigning it forces Quickshell `PanelWindow` back to Normal exclusion behavior.
- Sets `exclusionMode: ExclusionMode.Ignore` directly on the Stage `PanelWindow`, so Collective's bar reservation cannot offset the fullscreen Stage plane.
- Adds release/test guards that reject future Stage surfaces which set an exclusive zone.

## r4 audit-contract fix

- Carries forward the r3 Stage exclusion fix unchanged.
- Updates the main release audit alongside StageController so the candidate version contract is self-consistent.
- r4 is based directly on the successfully installed r2 state; r3 never wrote live files.

## r5 Stage shell-occlusion fix

- Hides the ordinary `ShellSurface` for the full Stage ownership lifetime while keeping the separate reservation window intact.
- Fixes the final bar-height strip visible through Stage: QML `enabled: false` disabled bar input but did not stop the underlying frame/bar from rendering beneath Stage's translucent material.
- Adds release and Stage-audit guards requiring the normal shell surface to be hidden whenever Stage owns the output.

## r6 settled-Stage rail fix

- Stops the convergence-frame canvas at the same settled-open threshold already used by the transition dim layer.
- Prevents the animation enclosure from repainting its `barHeight - 2` top rail after Stage reaches `transitionProgress == 1`.
- Keeps the rail during opening and closing, so the existing enclosure animation remains intact while the final Stage plane is truly edge-to-edge.
- Adds a regression guard for the settled-open upper-bound condition.
