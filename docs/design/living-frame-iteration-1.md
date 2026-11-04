# Living Frame / Reactor Hub — Iteration 1

Status: current candidate geometry refinement committed; awaiting static and runtime validation  
Target: Hyprland-only current shell; candidate branch only  
Baseline: `main` at `89d17c339e9432c2795e990bf579e1984e353070`  
Candidate branch: `work/living-frame-zones-r2`  
Live installation: untouched

## Prototype implemented

- Three independent zone reveal states with a 65 ms reveal delay and 180 ms close grace period.
- Hidden module rows are disabled until revealed, preventing invisible controls from receiving clicks.
- The full-width top material has been reduced to the thin frame rail; three localized shelves join the enclosure's existing material and outline SDF groups, so each drawer is one continuous frame silhouette rather than a separately bordered panel.
- Zone surface geometry animates using the existing spatial motion token; the wallpaper palette and shared material renderer remain in use.
- A root-level hover observer remains active while module rows are hidden.
- Overlapping zone bounds select the nearest zone to avoid revealing multiple groups on compact outputs.
- Existing drawer origins pin their corresponding zone while the drawer is open.
- Added source-level regression tests in `tests/test_living_frame_zones.py` for independent zone state, input gating, drawer-origin pinning, and localized material geometry.

The initial candidate was tested locally and produced the runtime feedback recorded below. The shared-field attachment revision still requires focused tests, QML lint, native-module rebuild, and a candidate runtime pass. This remains a candidate prototype, not approved for promotion.

## First runtime feedback and geometry correction

The first Hyprland candidate launch completed its native-module build and audit, and Quickshell loaded the candidate configuration. The owner reported that the reduced resting presentation and existing interactions worked well, but expanded groups showed three visual defects: expansion appeared not to complete, the expanded material obscured parts of the frame outline, and a contrasting strip remained along the lower edge.

The follow-up source revision addresses the likely geometry causes:

- Shelf height now derives from the tallest live module row plus 8px of lower clearance; it no longer assumes the configured module-height token fully describes every row.
- Each zone material shape joins the enclosure's existing `blobGroup`; its expanded outline silhouette joins the enclosure's existing `outlineBlobGroup`. No independent zone border groups remain, so the renderer computes one exterior contour for the frame and active shelves.
- Shelf geometry begins one pixel inside the enclosure's 2px top rail. This deliberate overlap makes the opening grow downward from the frame and prevents a top seam or second border. Both material and outline shapes detach when the animated material height reaches zero.
- Native shape geometry invalidates on every real subpixel width/height change, preventing stale terminal animation frames from remaining on screen.
- The enclosure material is now 2px on all four edges. The configured outline stroke remains independent and unchanged.
- Input/layout margins continue to derive from the same reduced frame-thickness value.

These are source-level corrections based on the reported visual behavior; they are not yet runtime-confirmed. The next candidate test must verify complete expansion/retraction, clean lower edges, continuous frame outline, and consistent thickness on all four edges before further visual features are added.

## Goal

Replace the always-visible top-bar feel with a responsive frame that keeps the familiar left / center / right module organization, while retaining the existing shell's shared material, drawer, Stage, and click-through contracts.

**Window geometry target:** in the finished design, the thin Living Frame should occupy the narrow perimeter around a maximized (not exclusive-fullscreen) application window. The shell must not cover the application's usable content area or require exclusive fullscreen. This iteration changes only shell visuals and zone geometry; Hyprland window gaps, borders, maximize rules, and fullscreen behavior remain untouched until their current runtime geometry is measured.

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
- Implemented in `Bar.qml` on this candidate branch using a root-level `HoverHandler`, independent per-zone reveal/close timers, and row-level input gating.
- Preserves existing module instances and service bindings.
- Uses the existing motion duration token for opacity transitions; no new polling or idle animation was introduced.
- Next: run the source tests and candidate QML runtime locally, then correct any hit-region, animation, or module-geometry issues before extending the design.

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
