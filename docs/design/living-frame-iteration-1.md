# Living Frame / Reactor Hub — Iteration 1

Status: candidate design and implementation contract  
Target: Hyprland-only current shell; candidate branch only  
Baseline: `main` at `89d17c339e9432c2795e990bf579e1984e353070`  
Live installation: untouched

## Goal

Replace the always-visible top-bar feel with a responsive frame that keeps the familiar left / center / right module organization, while retaining the existing shell's shared material, drawer, Stage, and click-through contracts.

## Iteration 1 scope

1. Three independently revealed zones, initially preserving existing module membership:
   - Left: Terminal, Storage, System Monitor, Connectivity, Power Profile, Tray.
   - Center: Clock and Window Title.
   - Right: Privacy, Media, Audio, Workspaces.
2. Adaptive zone width: a zone grows only to fit its visible modules; contextual modules remain hidden when inactive where the existing module already exposes reliable state.
3. Hover stability: brief reveal delay and close hysteresis; pointer movement between modules must not cause flicker.
4. Shared material: reuse the current wallpaper palette and LivingFrame material language. No new always-running shader or polling loop.
5. Existing controls remain authoritative: module clicks continue to open their current PopoutHost actions; the Corner Hub does not duplicate every frame control.
6. Existing scene behavior remains: gaming/focus/media modes retain their established reductions; Stage and modal drawers keep input ownership.
7. Corner Hub is not visually redesigned in this iteration. Its current click/hold semantics must be preserved while its later reactor presentation is researched separately.

## Interaction contract

- Resting: only the thin enclosure/frame is visually prominent; no empty panel-shaped backgrounds.
- Hover: only the zone under the pointer expands. Other zones remain collapsed.
- Transition: the zone expands inside the existing frame surface, not as a second floating bar.
- Context: an existing module may temporarily widen its zone when active (for example, active media); inactive contextual modules do not reserve permanent space.
- Exit: the zone retracts after a short grace period; crossing adjacent modules/zones does not close it immediately.
- Input: all transparent space remains click-through except explicit edge triggers and visible controls. A transparent visual is not assumed to be input-transparent.
- Modal priority: Stage, Search, and top drawers suppress frame interaction exactly as they do now.
- Multi-output: each screen calculates its own zone geometry and palette.

## Implementation sequence

### 1. Baseline and component boundaries
- Keep the change in a candidate branch.
- Inspect the current Bar, LivingFrame, CornerHub, PopoutHost, settings, and candidate launch/test workflow.
- Treat the current full-output ShellSurface mask, reservation window, Stage suppression, and dock as protected integration boundaries.
- Do not change the live installation, restart Quickshell, or change canonical continuity files.

### 2. Zone prototype
- Add a small, reversible zone controller/state model rather than embedding timers and interaction rules independently in every module.
- Begin with hover reveal and hysteresis using existing QML primitives.
- Preserve existing module instances and their service bindings; avoid reimplementing module behavior.
- Use existing wallpaper-aware palette tokens and motion settings.

### 3. Verification gates
- Static: QML syntax/imports, object ownership, no duplicate IDs, valid dimensions when output width is small.
- Interaction: each zone opens independently; adjacent-zone traversal does not flicker; click targets remain correct; hidden modules cannot accidentally receive input.
- Modal: Stage, Search, drawers, wallpaper picker, and dock suppression remain unchanged.
- Multi-output: output-local state and palette do not leak across screens.
- Performance: no repeating idle animation, polling loop, or full-screen shader; measure idle, hover, Stage, high-refresh desktop, and representative gaming behavior.
- Candidate launch only via the repository's isolated candidate launcher; do not invoke the normal live `qs -c collective` path.
- Do not promote/install until visual, input-region, and performance checks pass.

## Follow-on iterations (not included in Iteration 1)

- Reactor hub: mechanical energy-core identity, distinct click and hold presentations, mode indicators, and a searchable secondary command surface.
- Workspace overview: optional preview map, after verifying supported preview/capture behavior and resource cost.
- Material refinement: localized edge illumination/refraction only after capture, input, and frame-pacing implications are measured.
- Context capsules: short event-driven expansion for track changes, microphone activity, or power-profile changes.

## Research disposition

- Adapt: independent zones, content-driven sizing, event-driven state, contextual media expansion, shared palette/motion tokens.
- Inspiration only: shader/refraction treatments, workspace preview concepts, morphing media capsules.
- Defer: full reactor redesign, live workspace thumbnails, command palette integration, and any continuous shader until a bounded candidate proves its value.
- Reject: a conventional duplicate dashboard, duplicated controls in both frame and hub, idle particle animation, and any design that assumes transparent surfaces are automatically click-through.

## Acceptance criteria

Iteration 1 is successful only if the three zones are independently discoverable and predictable, the old always-visible-bar impression is materially reduced, existing module behavior is preserved, and there is no regression in input routing, modal ownership, Stage behavior, multi-output behavior, or measured high-refresh/gaming performance.

No live configuration or canonical documentation is changed by this design contract.
