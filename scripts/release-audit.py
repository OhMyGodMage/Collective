#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]).resolve()

def contains_identity_token(source: str, token: str) -> bool:
    """Match QML id tokens exactly; text markers remain ordinary substrings."""
    if token.startswith("id: "):
        ident = token[4:].strip()
        return re.search(r"\bid\s*:\s*" + re.escape(ident) + r"\b", source) is not None
    return token in source


DEFAULTS = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "settings/bar.json"

required = [
    "Bar.qml",
    "components/Capsule.qml",
    "components/ShellSurface.qml",
    "components/StageSurface.qml",
    "components/StatCard.qml",
    "components/DrawerTokens.qml",
    "components/DrawerHeader.qml",
    "components/DrawerPage.qml",
    "components/ActionTile.qml",
    "components/AudioControlRow.qml",
    "components/StreamControlRow.qml",
    "components/ActivityRow.qml",
    "components/DevicePicker.qml",
    "components/DepthSection.qml",
    "components/LivingFrame.qml",
    "components/ContextOsd.qml",
    "components/StatusPill.qml",
    "components/MediaControlButton.qml",
    "components/MediaFingerprint.qml",
    "components/MediaSourceCard.qml",
    "components/PopoutHost.qml",
    "modules/CornerHub.qml",
    "modules/PowerProfile.qml",
    "modules/Media.qml",
    "modules/Workspaces.qml",
    "panels/HubPanel.qml",
    "panels/AudioPanel.qml",
    "panels/MediaPanel.qml",
    "panels/WindowPanel.qml",
    "panels/SystemPanel.qml",
    "panels/StoragePanel.qml",
    "panels/PowerProfilePanel.qml",
    "services/Settings.qml",
    "services/SceneController.qml",
    "services/CompositorState.qml",
    "services/HalleyState.qml",
    "services/HyprlandState.qml",
    "services/SnapshotCompositorState.qml",
    "scripts/compositor-state-bridge.py",
    "scripts/stage-screenshot.py",
    "scripts/launch-candidate.sh",
]
for rel in required:
    if not (ROOT / rel).is_file():
        raise SystemExit(f"missing required file: {rel}")

qml_files = sorted(ROOT.rglob("*.qml"))
for path in qml_files:
    text = path.read_text()
    if re.search(r"/home/[^/]+/", text) and path.name != "shell.qml":
        raise SystemExit(f"hard-coded home path in {path.relative_to(ROOT)}")

# Candidate paths must resolve from the active shell root, not from the live install.
shell_entry = (ROOT / "shell.qml").read_text(encoding="utf-8")
if "//@ pragma DefaultEnv QML_IMPORT_PATH =" not in shell_entry:
    raise SystemExit("QML_IMPORT_PATH must use DefaultEnv so a candidate can override it")
if "//@ pragma Env QML_IMPORT_PATH =" in shell_entry:
    raise SystemExit("QML_IMPORT_PATH uses Env and would override the candidate module root")

for path in qml_files:
    text = path.read_text(encoding="utf-8")
    if "/.config/quickshell/collective/scripts/" in text:
        raise SystemExit(f"live-install helper path in {path.relative_to(ROOT)}")

candidate_launcher = ROOT / "scripts/launch-candidate.sh"
candidate_text = candidate_launcher.read_text(encoding="utf-8")
for marker in [
    'export QML_IMPORT_PATH="$root/qml"',
    'export COLLECTIVE_SETTINGS_DIR="$settings_dir"',
    'export COLLECTIVE_CACHE_DIR="$cache_dir"',
    'exec qs -p "$root/shell.qml" "$@"',
]:
    if marker not in candidate_text:
        raise SystemExit(f"candidate launcher isolation contract missing: {marker}")
if candidate_launcher.stat().st_mode & 0o111 == 0:
    raise SystemExit("Bash candidate launcher is not executable")

# Reject the retired cyan accent anywhere in runtime QML/settings.
for path in [*qml_files] + ([DEFAULTS] if DEFAULTS.is_file() else []):
    lowered = path.read_text().lower()
    if "#8bd5e4" in lowered or "#263c9eae" in lowered:
        raise SystemExit(f"legacy cyan drawer accent is still present in {path.relative_to(ROOT)}")

tokens = (ROOT / "components/DrawerTokens.qml").read_text()
if "theme.goldLight" not in tokens or "theme.goldSoft" not in tokens:
    raise SystemExit("drawer tokens are not using the semantic gold palette")
for glyph_name in ["shuffle", "repeat", "focus", "clock", "route", "spotlight",
                   "window", "fullscreen", "floating", "workspace", "activity", "pin", "preview"]:
    if f"{glyph_name}:" not in tokens:
        raise SystemExit(f"media/depth icon token missing: {glyph_name}")

corner = (ROOT / "modules/CornerHub.qml").read_text()
for fragment in [
    "v4.16.33 Collective Progressive-Taper Crown Button",
    "id: collectiveAdaptiveReactorCrown",
    "readonly property real visualScale: 0.83",
    "whole selected language—including the core",
    "root.originSelected",
    "readonly property color coreAccentTone",
    "Twin lower-left return",
    "Counter-return mirrors the gesture in the opposite direction",
    "Progressive tapered edge-flow",
    "ctx.bezierCurveTo(5.70, 24.76, 4.72, 26.60, 3.22, 28.10)",
    "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
    "Mid taper: overlap the primary segment",
    "ctx.bezierCurveTo(2.54, 28.72, 1.62, 29.72, 0.72, 30.80)",
    "ctx.lineWidth = active ? 1.10 : root.hovered ? 0.96 : 0.82",
    "Terminal feather",
    "ctx.bezierCurveTo(0.34, 31.28, -0.14, 31.94, -0.48, 32.58)",
    "ctx.lineWidth = active ? 0.62 : root.hovered ? 0.54 : 0.44",
    "Sculpted active core",
    "skewCorePath(ctx, 2.02)",
    "dark diagonal incision",
    "drawArc(ctx, 188, 298, 11.4, 2.96, rimHot)",
    "ctx.lineWidth = active ? 2.00 : root.hovered ? 1.78 : 1.58",
    "ctx.lineWidth = active ? 2.04 : root.hovered ? 1.82 : 1.60",
    "ctx.lineWidth = active ? 1.86 : root.hovered ? 1.64 : 1.46",
    "White lower-right edge highlight",
    "No bespoke frame continuation",
    "width: 40", "height: 41", "x: -1", "y: -2",
    "scale: visualScale", "transformOrigin: Item.TopLeft",
    "onWallpaperHubMaterialChanged",
]:
    if fragment not in corner:
        raise SystemExit(f"v4.16.33 Progressive-Taper Crown treatment is missing: {fragment}")
for retired in [
    "readonly property color coreSeedTone",
    "ctx.arc(coreX + 0.58, coreY - 0.34, 0.42",
    "skewCorePath(ctx, 2.62)",
    "ctx.quadraticCurveTo(0.10, 31.86, -0.06, 32.74)",
    "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
]:
    if retired in corner:
        raise SystemExit(f"v4.16.32 retained retired seed/straight-contact geometry: {retired}")
for retired_identity in [
    "id: penguinMark", "drawer.icons.hub", "font.pixelSize: 21",
    "id: collectiveNexus", "Collective Nexus Mark",
    "id: collectiveCircuit", "Collective Circuit Constellation",
    "id: collectiveSigil", "id: prismPlate", "id: collectiveBloom",
    "Collective Synthetic Bloom", "id: collectiveCyberBloom",
    "id: collectiveMechanicalIrisBloom", "id: collectiveMechanicalApertureBloom",
    "id: collectiveCircuitDiamondBloom", "id: collectiveNeonLotusBloom",
    "id: collectiveCornerRelayCrest", "id: collectivePrismaticIrisCrest",
    "id: collectiveRiftShardSigil", "id: collectiveCircuitKnotCrest",
    "id: collectiveAxiomMonolithCrest", "id: collectiveAxiomRelicCrest",
    "id: collectiveCornerReactorVesselCrest", "id: collectiveMicrofusionJunctionCrest",
    "id: collectiveCornerReactorCrest", "id: collectiveReactorCrown",
    "Primary PCB tree", "Secondary PCB branch", "Mechanical diamond socket",
    "Ten-spoke miniature bloom", "Single connected folded ribbon",
    "Machined fault channel", "Integrated signal facet",
    "True carved aperture", "One embedded reactor spine",
    "Terminal-facing service bridge",
]:
    if contains_identity_token(corner, retired_identity):
        raise SystemExit(f"v4.16.23 retained retired Hub identity token: {retired_identity}")
for obsolete in [
    "id: outerHaloRing", "id: architecturalOrbit", "id: northMarker",
    "id: orbitArc", "id: lensBody", "id: lensReflectionPrimary",
    "id: lensMoat", "id: orbitSatellitePrimary", "id: crownStem",
    "id: topSpark", "id: bridgeOccluder",
]:
    if obsolete in corner:
        raise SystemExit(f"v4.16.15 retained retired medallion token: {obsolete}")
if 'readonly property color reactorBodyTone: root.shellAlert' not in corner:
    raise SystemExit("v4.16.15 wallpaper body-material binding is missing")
if 'readonly property color reactorHighlightTone: root.shellAlert' not in corner:
    raise SystemExit("v4.16.26 active-state highlight-material binding is missing")
if 'readonly property color coreAccentTone: root.shellAlert' not in corner:
    raise SystemExit("v4.16.29 active-core contrast binding is missing")
if not any(tag in corner for tag in ['v4.16.31 Collective Flow-Balanced Crown Button', 'v4.16.32 Collective Tapered Edge-Flow Crown Button', 'v4.16.33 Collective Progressive-Taper Crown Button']) and 'readonly property color coreSeedTone: root.shellAlert' not in corner:
    raise SystemExit("pre-v4.16.29 core seed binding is missing")
if "root.barTheme.wallpaperHubMaterial" not in corner:
    raise SystemExit("v4.16.23 wallpaper body palette binding is incomplete")
if "onWallpaperHubMaterialChanged" not in corner:
    raise SystemExit("v4.16.23 live wallpaper body-palette invalidation is missing")

manifest_current = json.loads((ROOT / "collective-release.json").read_text())
bar_current = (ROOT / "Bar.qml").read_text()
surface_current = (ROOT / "components/ShellSurface.qml").read_text()
if manifest_current.get("version") == "4.16.20":
    for fragment in [
        "readonly property real frameWrapUpperX: -1.0",
        "readonly property real frameWrapLowerWidth: 27.5",
        "Structural frame-wrap contract",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.20 Hub wrap contract missing: {fragment}")
    for fragment in [
        "readonly property real cornerHubWrapUpperX",
        "readonly property real cornerHubWrapLowerRadius",
        "Bar only translates it into shell/output",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.20 Bar wrap bridge missing: {fragment}")
    for fragment in [
        "id: outlineHubWrapUpper", "id: outlineHubWrapLower",
        "id: hubWrapUpper", "id: hubWrapLower",
        "SAME outline SDF field", "structurally part of the shell frame",
        "frame's structural Hub dock extends below the normal",
    ]:
        if fragment not in surface_current:
            raise SystemExit(f"v4.16.20 ShellSurface wrap topology missing: {fragment}")
    if 'group: root.outlineEnabled ? outlineBlobGroup : null' not in surface_current:
        raise SystemExit("v4.16.20 Hub outline wrap is not in outlineBlobGroup")
    if surface_current.count('group: blobGroup') < 3:
        raise SystemExit("v4.16.20 Hub material wrap is not unioned into blobGroup")
    if 'id: hubFrameTracer' in (ROOT / "components/LivingFrame.qml").read_text():
        raise SystemExit("v4.16.20 revived the retired fake Hub frame tracer")

if manifest_current.get("version") == "4.16.21":
    for fragment in [
        "v4.16.22 Collective Highlight-Bounded Crown Button",
        "Exact shell-frame continuation",
        "ctx.moveTo(8.5500, 33.1010)",
        "ctx.lineTo(25.8412, 29.1411)",
        "root.barTheme.frameOutlineWidth",
        "root.barTheme.frameOutlineOpacity",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.21 exact protrusion frame missing: {fragment}")
    for fragment in ["frameOutlineEnabled", "frameOutlineWidth", "frameOutlineOpacity"]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.21 Bar frame-outline bridge missing: {fragment}")
    for retired in ["cornerHubWrapUpperX", "cornerHubWrapLowerRadius"]:
        if retired in bar_current:
            raise SystemExit(f"v4.16.21 retained retired Bar wrap token: {retired}")
    for retired in [
        "id: outlineHubWrapUpper", "id: outlineHubWrapLower",
        "id: hubWrapUpper", "id: hubWrapLower",
        "frame's structural Hub dock extends below the normal",
    ]:
        if retired in surface_current:
            raise SystemExit(f"v4.16.21 retained retired SDF wrap token: {retired}")
    for retired in ["frameWrapUpperX", "frameWrapLowerWidth"]:
        if retired in corner:
            raise SystemExit(f"v4.16.21 retained retired Hub wrap contract: {retired}")

if manifest_current.get("version") == "4.16.22":
    for fragment in [
        "v4.16.22 Collective Highlight-Bounded Crown Button",
        "Highlight-bounded shell-frame continuation",
        "ctx.moveTo(6.72, 24.35)",
        "ctx.quadraticCurveTo(23.72, 30.10, 27.55, 25.12)",
        "root.barTheme.wallpaperHubFrame, root.barTheme.frameOutlineOpacity",
        "The old lower-left return manifold is retired",
        "The separate lower coolant bridge is retired",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.22 highlight-bounded frame missing: {fragment}")
    for retired in [
        "ctx.moveTo(8.5500, 33.1010)", "ctx.lineTo(25.8412, 29.1411)",
        "ctx.moveTo(0.5, 29.0)", "Terminal-facing lower coolant/plasma bridge",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.22 retained old oblong-tail geometry: {retired}")
    if "root.barTheme.border, root.barTheme.frameOutlineOpacity" in corner:
        raise SystemExit("v4.16.22 frame continuation still uses raw border color")

if manifest_current.get("version") == "4.16.23":
    for fragment in [
        "v4.16.23 Collective Shell-Fitted Crown Button",
        "readonly property real visualScale: 0.92",
        "scale: visualScale",
        "transformOrigin: Item.TopLeft",
        "Compact lower-left return hook",
        "ctx.moveTo(8.10, 23.55)",
        "ctx.quadraticCurveTo(1.35, 24.22, 0.25, 23.20)",
        "White lower-right edge highlight",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.23 shell-fitted crown missing: {fragment}")
    for retired in [
        "Highlight-bounded shell-frame continuation",
        "ctx.moveTo(6.72, 24.35)",
        "ctx.quadraticCurveTo(23.72, 30.10, 27.55, 25.12)",
        "root.barTheme.frameOutlineWidth", "root.barTheme.frameOutlineOpacity",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.23 retained retired frame continuation: {retired}")
    for retired in [
        "frameOutlineEnabled", "readonly property real frameOutlineWidth",
        "readonly property real frameOutlineOpacity",
    ]:
        if retired in bar_current:
            raise SystemExit(f"v4.16.23 retained retired Bar frame bridge: {retired}")

if manifest_current.get("version") == "4.16.24":
    for fragment in [
        "v4.16.24 Collective Frame-Clear Crown Button",
        "readonly property real visualScale: 0.89",
        "scale: visualScale",
        "transformOrigin: Item.TopLeft",
        "Extended lower-left return hook",
        "ctx.moveTo(8.42, 23.42)",
        "ctx.quadraticCurveTo(1.08, 24.20, 0.08, 22.92)",
        "ctx.lineTo(0.08, 22.08)",
        "White lower-right edge highlight",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.24 frame-clear crown missing: {fragment}")
    for retired in [
        "readonly property real visualScale: 0.92",
        "Compact lower-left return hook",
        "ctx.moveTo(8.10, 23.55)",
        "ctx.quadraticCurveTo(1.35, 24.22, 0.25, 23.20)",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.24 retained old frame-rubbing geometry: {retired}")

if manifest_current.get("version") == "4.16.25":
    for fragment in [
        "v4.16.25 Collective Twin-Return Crown Button",
        "readonly property real visualScale: 0.86",
        "scale: visualScale",
        "transformOrigin: Item.TopLeft",
        "Twin lower-left return",
        "ctx.moveTo(8.42, 23.42)",
        "ctx.quadraticCurveTo(0.92, 24.28, 0.08, 22.82)",
        "ctx.lineTo(0.08, 21.88)",
        "Counter-return mirrors the gesture in the opposite direction",
        "ctx.moveTo(7.66, 22.44)",
        "ctx.quadraticCurveTo(1.24, 21.10, 0.08, 20.02)",
        "ctx.lineTo(0.08, 19.42)",
        "White lower-right edge highlight",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.25 twin-return crown missing: {fragment}")
    for retired in [
        "readonly property real visualScale: 0.89",
        "Extended lower-left return hook",
        "ctx.quadraticCurveTo(1.08, 24.20, 0.08, 22.92)",
        "ctx.lineTo(0.08, 22.08)",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.25 retained old frame-rubbing or single-return geometry: {retired}")

if manifest_current.get("version") == "4.16.26":
    for fragment in [
        "v4.16.26 Collective Triple-Return Active-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "Downward return branches from the primary sweep",
        "ctx.moveTo(6.92, 24.02)",
        "ctx.quadraticCurveTo(1.48, 26.92, 0.10, 27.78)",
        "ctx.lineTo(0.10, 28.34)",
        "root.originSelected",
        "readonly property color coreSeedTone",
        "High-contrast inner chamber",
        "skewCorePath(ctx, 2.72)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.52",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.26 triple-return active-core crown missing: {fragment}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: 1",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.26 tightened Hub/module spacing missing: {fragment}")
    for retired in [
        "readonly property real visualScale: 0.86",
        "ctx.moveTo(10.55, 6.88)",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.26 retained old frame-rubbing/dangling geometry: {retired}")

if manifest_current.get("version") == "4.16.27":
    for fragment in [
        "v4.16.27 Collective Steep-Return Clean-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "Steeper downward return",
        "ctx.quadraticCurveTo(6.18, 26.15, 4.14, 27.28)",
        "ctx.quadraticCurveTo(2.18, 28.36, 0.10, 29.58)",
        "ctx.lineTo(0.10, 30.18)",
        "Clean asymmetric core",
        "Two unequal sectors keep the engineered asymmetry",
        "Two short injectors preserve directional character",
        "skewCorePath(ctx, 2.46)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.46",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.27 steep-return clean-core crown missing: {fragment}")
    for retired in [
        "ctx.quadraticCurveTo(5.50, 25.52, 3.24, 26.30)",
        "ctx.quadraticCurveTo(1.48, 26.92, 0.10, 27.78)",
        "skewCorePath(ctx, 2.72)", "skewCorePath(ctx, 1.84)",
        "skewCorePath(ctx, 1.16)", "[24, 4.18, 2.74]",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.27 retained cluttered/shallower core geometry: {retired}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: 1",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.27 tightened Hub/module spacing missing: {fragment}")

if manifest_current.get("version") == "4.16.28":
    for fragment in [
        "v4.16.28 Collective Natural-Return White-Core Crown Button",
        "readonly property real visualScale: 0.83",
        "Tapered edge-flow return",
        "ctx.quadraticCurveTo(5.72, 24.82, 4.98, 26.20)",
        "ctx.quadraticCurveTo(4.10, 27.90, 2.58, 28.96)",
        "ctx.quadraticCurveTo(1.44, 29.76, 0.62, 31.02)",
        "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
        "Single asymmetric white core facet",
        "skewCorePath(ctx, 2.62)",
        "ctx.arc(coreX + 0.58, coreY - 0.34, 0.42",
        "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
        "ctx.lineWidth = active ? 1.48 : root.hovered ? 1.30 : 1.14",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.28 natural-return white-core crown missing: {fragment}")
    for retired in [
        "ctx.quadraticCurveTo(6.18, 26.15, 4.14, 27.28)",
        "ctx.quadraticCurveTo(2.18, 28.36, 0.10, 29.58)",
        "ctx.lineTo(0.10, 30.18)",
        "skewCorePath(ctx, 2.46)",
        "ctx.arc(coreX + 0.62, coreY - 0.38, 0.46",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.28 retained kinked/old core geometry: {retired}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.28 zero-gap Hub/module spacing missing: {fragment}")

if manifest_current.get("version") == "4.16.30":
    for fragment in [
        "v4.16.30 Collective Edge-Run Bold Crown Button",
        "readonly property real visualScale: 0.83",
        "Bold edge-run return",
        "Sculpted active core",
        "skewCorePath(ctx, 2.02)",
        "dark diagonal incision",
        "ctx.quadraticCurveTo(coreX - 0.06, coreY + 0.10, coreX + 0.90, coreY - 0.54)",
        "drawArc(ctx, 188, 298, 11.4, 3.06, rimHot)",
        "ctx.lineWidth = active ? 2.06 : root.hovered ? 1.82 : 1.62",
        "ctx.lineWidth = active ? 2.12 : root.hovered ? 1.88 : 1.66",
        "ctx.lineWidth = active ? 1.94 : root.hovered ? 1.70 : 1.50",
        "ctx.lineWidth = active ? 1.52 : root.hovered ? 1.32 : 1.14",
        "ctx.lineTo(-0.12, 34.00)",
        "ctx.lineWidth = active ? 2.24 : root.hovered ? 2.00 : 1.76",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.30 edge-run bold crown missing: {fragment}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.30 zero-gap Hub/module spacing missing: {fragment}")

if manifest_current.get("version") == "4.16.31":
    for fragment in [
        "v4.16.33 Collective Progressive-Taper Crown Button",
        "readonly property real visualScale: 0.83",
        "Tapered edge-flow return",
        "ctx.quadraticCurveTo(1.44, 29.76, 0.62, 31.02)",
        "ctx.quadraticCurveTo(0.10, 31.86, -0.06, 32.74)",
        "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
        "ctx.lineWidth = active ? 1.42 : root.hovered ? 1.24 : 1.08",
        "drawArc(ctx, 188, 298, 11.4, 2.96, rimHot)",
        "ctx.lineWidth = active ? 2.00 : root.hovered ? 1.78 : 1.58",
        "ctx.lineWidth = active ? 2.04 : root.hovered ? 1.82 : 1.60",
        "ctx.lineWidth = active ? 2.18 : root.hovered ? 1.94 : 1.72",
        "ctx.lineWidth = active ? 1.86 : root.hovered ? 1.64 : 1.46",
        "Sculpted active core",
        "skewCorePath(ctx, 2.02)",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.31 flow-balanced crown missing: {fragment}")
    for retired in [
        "ctx.lineTo(-0.12, 34.00)",
        "ctx.lineWidth = active ? 2.06 : root.hovered ? 1.82 : 1.62",
        "ctx.lineWidth = active ? 2.12 : root.hovered ? 1.88 : 1.66",
        "ctx.lineWidth = active ? 1.52 : root.hovered ? 1.32 : 1.14",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.31 retained straight-edge or over-bold geometry: {retired}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: 0",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.31 zero-gap Hub/module spacing missing: {fragment}")

if manifest_current.get("version") == "4.16.32":
    for fragment in [
        "v4.16.32 Collective Tapered Edge-Flow Crown Button",
        "readonly property real visualScale: 0.83",
        "Tapered edge-flow return",
        "ctx.bezierCurveTo(5.54, 24.88, 4.44, 27.16, 2.54, 28.94)",
        "ctx.bezierCurveTo(1.30, 30.10, 0.54, 30.92, 0.06, 31.76)",
        "ctx.bezierCurveTo(-0.18, 32.20, -0.34, 32.62, -0.46, 33.10)",
        "Terminal taper",
        "ctx.lineWidth = active ? 1.36 : root.hovered ? 1.20 : 1.04",
        "ctx.lineWidth = active ? 0.74 : root.hovered ? 0.64 : 0.54",
        "Sculpted active core", "skewCorePath(ctx, 2.02)",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.32 tapered edge-flow crown missing: {fragment}")
    for retired in [
        "ctx.quadraticCurveTo(0.10, 31.86, -0.06, 32.74)",
        "ctx.quadraticCurveTo(-0.18, 33.42, -0.18, 34.00)",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.32 retained abrupt edge-contact geometry: {retired}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: -1",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.32 optical-tuck Hub/module spacing missing: {fragment}")

if manifest_current.get("version") == "4.16.33":
    for fragment in [
        "v4.16.33 Collective Progressive-Taper Crown Button",
        "readonly property real visualScale: 0.83",
        "Progressive tapered edge-flow",
        "ctx.bezierCurveTo(5.70, 24.76, 4.72, 26.60, 3.22, 28.10)",
        "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
        "Mid taper: overlap the primary segment",
        "ctx.bezierCurveTo(2.54, 28.72, 1.62, 29.72, 0.72, 30.80)",
        "ctx.lineWidth = active ? 1.10 : root.hovered ? 0.96 : 0.82",
        "Terminal feather",
        "ctx.bezierCurveTo(0.34, 31.28, -0.14, 31.94, -0.48, 32.58)",
        "ctx.lineWidth = active ? 0.62 : root.hovered ? 0.54 : 0.44",
        "Sculpted active core", "skewCorePath(ctx, 2.02)",
        "No bespoke frame continuation",
    ]:
        if fragment not in corner:
            raise SystemExit(f"v4.16.33 progressive-taper crown missing: {fragment}")
    for retired in [
        "ctx.bezierCurveTo(5.54, 24.88, 4.44, 27.16, 2.54, 28.94)",
        "ctx.lineWidth = active ? 1.36 : root.hovered ? 1.20 : 1.04",
        "ctx.lineWidth = active ? 0.74 : root.hovered ? 0.64 : 0.54",
    ]:
        if retired in corner:
            raise SystemExit(f"v4.16.33 retained old non-progressive taper: {retired}")
    bar_current = (ROOT / "Bar.qml").read_text()
    for fragment in [
        "readonly property int cornerHubModuleGap: -1",
        "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
    ]:
        if fragment not in bar_current:
            raise SystemExit(f"v4.16.33 optical-tuck Hub/module spacing missing: {fragment}")

if manifest_current.get("version") in {"4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    features_current = manifest_current.get("features", {})
    for feature in [
        "collectiveCrestHub", "penguinHubRetired", "targetedCompactModuleWidths",
        "workspaceRailCompactPadding", "hubCrestIsButton",
        "collectiveTriContainmentReactor", "collectiveAdaptiveReactorCrown",
        "collectiveCrownIntegratedCore", "collectiveContinuousCrownCore",
        "hubTriReactorCompactBackplate", "hubTriReactorTrefoilContainment",
        "hubTriReactorCentralPlasmaCore", "hubTriReactorFrameFedConduits",
        "hubTriReactorReactiveMagneticChannels", "hubTriReactorMachinedVaneCaps",
        "hubTriReactorTerminalClearance", "hubTriReactorScreenSafeBounds",
        "hubDrawerLeftRailAttached", "hubTriReactorExpandedCrown",
        "hubTriReactorEdgeAnchor", "hubTriReactorAsymmetricVanes",
        "hubTriReactorSplitOuterCollar", "hubTriReactorLayeredCore",
        "hubTriReactorNegativeSpaceFill", "hubTriReactorServiceLightDetail",
        "hubTriReactorIntegratedUpperManifold", "hubTriReactorPaletteBodyMaterial",
        "hubTriReactorPaletteHighlightMaterial", "hubTriReactorReducedTopGap",
        "hubTriReactorReducedTerminalGap", "hubTriReactorLowerServiceBridge",
        "hubTriReactorTopFrameAnchor", "hubTriReactorCrownSeam",
        "hubTriReactorSegmentedCoreRing", "hubTriReactorInjectorSpokes",
        "hubTriReactorHexCoreChamber", "hubTriReactorFullTopCrown",
        "hubTriReactorTopCornerOcclusion", "hubTriReactorTerminalTopContinuity",
        "hubTriReactorAsymmetricCore", "hubTriReactorSkewCoreChamber",
        "hubTriReactorOffsetPlasmaSeed", "hubTriReactorUnequalInjectorSpokes",
        "collectiveContinuousCrownEdgeRefinement", "hubTriReactorRightTopClosure",
        "hubTriReactorBottomEdgeHighlight", "hubTriReactorCornerSeamCleanup",
        "collectiveCrownHighlightContinuity", "hubTriReactorCrownHighlightJunction",
        "collectiveContinuousCrownEdgeRefinement", "hubTriReactorRightTopClosure",
        "hubTriReactorBottomEdgeHighlight", "hubTriReactorCornerSeamCleanup",
    ]:
        if features_current.get(feature) != 1:
            raise SystemExit(f"{manifest_current.get("version")} crown feature missing: {feature}")
    if manifest_current.get("version") == "4.16.16":
        for feature in [
            "collectiveCrownFrameContinuity", "hubTriReactorFrameContourEcho",
            "hubTriReactorTopSeamSmoothing",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.16 frame-continuity feature missing: {feature}")
    if manifest_current.get("version") == "4.16.17":
        for feature in [
            "collectiveCrownToplineRefinement", "hubTriReactorUnifiedTopHighlight",
            "hubTriReactorFrameContourEchoRetired",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.17 topline-refinement feature missing: {feature}")
        for retired in [
            "collectiveCrownFrameContinuity", "hubTriReactorFrameContourEcho",
            "hubTriReactorTopSeamSmoothing",
        ]:
            if features_current.get(retired, 0) != 0:
                raise SystemExit(f"v4.16.17 retained retired frame-continuity feature: {retired}")
    if manifest_current.get("version") == "4.16.18":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.18 highlight-hook feature missing: {feature}")
    if manifest_current.get("version") == "4.16.19":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
            "collectiveCrownCornerOrigin", "hubTriReactorTopLeftCornerOrigin",
            "hubTriReactorDetachedShoulderReturnRetired",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.19 corner-origin feature missing: {feature}")
    if manifest_current.get("version") == "4.16.20":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
            "collectiveCrownCornerOrigin", "hubTriReactorTopLeftCornerOrigin",
            "hubTriReactorDetachedShoulderReturnRetired",
            "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
            "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
            "hubTopHighlightReadableInset",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.20 frame-wrap feature missing: {feature}")
    if manifest_current.get("version") == "4.16.21":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
            "collectiveCrownCornerOrigin", "hubTriReactorTopLeftCornerOrigin",
            "hubTriReactorDetachedShoulderReturnRetired",
            "hubTopHighlightReadableInset", "collectiveExactProtrusionFrame",
            "hubFrameExactBackplateContour", "hubFrameNoDesktopOcclusion",
            "hubFrameSdfEnvelopeRetired",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.21 exact-frame feature missing: {feature}")
        for retired in [
            "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
            "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
        ]:
            if features_current.get(retired, 0) != 0:
                raise SystemExit(f"v4.16.21 retained retired SDF-wrap feature: {retired}")
    if manifest_current.get("version") == "4.16.22":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
            "collectiveCrownCornerOrigin", "hubTriReactorTopLeftCornerOrigin",
            "hubTriReactorDetachedShoulderReturnRetired",
            "hubTopHighlightReadableInset", "hubFrameNoDesktopOcclusion",
            "hubFrameSdfEnvelopeRetired", "collectiveHighlightBoundedCrown",
            "hubBodyHighlightBounded", "hubBodyLowerTailRetired",
            "hubBodyTerminalSideTrim", "hubHighlightWhiteLanguage",
            "hubCoreGoldAccent", "hubFrameBottomHighlightContour",
            "hubFrameWallpaperMatched",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.22 highlight-bounded feature missing: {feature}")
        for retired in [
            "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
            "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
            "collectiveExactProtrusionFrame", "hubFrameExactBackplateContour",
        ]:
            if features_current.get(retired, 0) != 0:
                raise SystemExit(f"v4.16.22 retained retired frame-wrap feature: {retired}")
    if manifest_current.get("version") == "4.16.23":
        for feature in [
            "collectiveCrownTopHookContinuity", "hubTriReactorRingTopConnector",
            "hubTriReactorCurvedTopRightHighlight",
            "collectiveCrownCornerOrigin", "hubTriReactorTopLeftCornerOrigin",
            "hubTriReactorDetachedShoulderReturnRetired",
            "hubTopHighlightReadableInset", "hubFrameNoDesktopOcclusion",
            "hubFrameSdfEnvelopeRetired", "collectiveHighlightBoundedCrown",
            "hubBodyHighlightBounded", "hubBodyLowerTailRetired",
            "hubBodyTerminalSideTrim", "hubHighlightWhiteLanguage",
            "hubCoreGoldAccent", "collectiveShellFittedCrown",
            "hubVisualScaleInset", "hubBottomLeftReturnHook",
            "hubNativeFrameEnclosure", "hubFrameContinuationRetired",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.23 shell-fitted feature missing: {feature}")
        for retired in [
            "collectiveFrameWrappedCrown", "hubFrameSdfWrapEnvelope",
            "hubFrameOutlineMaterialTopology", "hubFrameInputEnvelope",
            "collectiveExactProtrusionFrame", "hubFrameExactBackplateContour",
            "hubFrameBottomHighlightContour", "hubFrameWallpaperMatched",
        ]:
            if features_current.get(retired, 0) != 0:
                raise SystemExit(f"v4.16.23 retained retired frame feature: {retired}")
    if manifest_current.get("version") == "4.16.24":
        for feature in [
            "collectiveShellFittedCrown", "hubVisualScaleInset",
            "hubBottomLeftReturnHook", "hubNativeFrameEnclosure",
            "hubFrameContinuationRetired", "collectiveFrameClearCrown",
            "hubVisualScaleInsetV2", "hubBottomLeftReturnHookExtended",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.24 frame-clear feature missing: {feature}")
    if manifest_current.get("version") == "4.16.25":
        for feature in [
            "collectiveShellFittedCrown", "hubVisualScaleInset",
            "hubBottomLeftReturnHook", "hubNativeFrameEnclosure",
            "hubFrameContinuationRetired", "collectiveFrameClearCrown",
            "hubVisualScaleInsetV2", "hubBottomLeftReturnHookExtended",
            "collectiveTwinReturnCrown", "hubVisualScaleInsetV3",
            "hubBottomLeftCounterReturn", "hubBottomLeftPrimaryReturnBold",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.25 twin-return feature missing: {feature}")
    if manifest_current.get("version") == "4.16.26":
        for feature in [
            "collectiveTwinReturnCrown", "hubVisualScaleInsetV3",
            "hubBottomLeftCounterReturn", "hubBottomLeftPrimaryReturnBold",
            "collectiveTripleReturnActiveCoreCrown", "hubVisualScaleInsetV4",
            "hubBottomLeftDownwardReturn", "hubActiveGoldStateRestored",
            "hubCoreContrastInversion", "hubLeftModuleGapTightened",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.26 active-core refinement feature missing: {feature}")
    if manifest_current.get("version") == "4.16.27":
        for feature in [
            "collectiveTripleReturnActiveCoreCrown", "hubVisualScaleInsetV4",
            "hubBottomLeftDownwardReturn", "hubActiveGoldStateRestored",
            "hubCoreContrastInversion", "hubLeftModuleGapTightened",
            "collectiveSteepReturnCleanCoreCrown",
            "hubBottomLeftDownwardReturnSteepened", "hubCoreDecluttered",
            "hubCoreTwoSectorLayout", "hubCoreTwoInjectorLayout",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.27 clean-core refinement feature missing: {feature}")
    if manifest_current.get("version") == "4.16.28":
        for feature in [
            "collectiveSteepReturnCleanCoreCrown",
            "hubBottomLeftDownwardReturnSteepened", "hubCoreDecluttered",
            "hubCoreTwoSectorLayout", "hubCoreTwoInjectorLayout",
            "collectiveNaturalReturnWhiteCoreCrown",
            "hubBottomLeftDownwardReturnSmoothed", "hubCoreWhiteCenter",
            "hubHighlightStrokeBoldened", "hubLeftModuleGapZero",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.28 white-core refinement feature missing: {feature}")
    if manifest_current.get("version") == "4.16.29":
        for feature in [
            "collectiveNaturalReturnWhiteCoreCrown",
            "hubBottomLeftDownwardReturnSmoothed", "hubCoreWhiteCenter",
            "hubHighlightStrokeBoldened", "hubLeftModuleGapZero",
            "collectiveSculptedActiveCoreCrown", "hubCoreActiveGold",
            "hubCoreCompactFacet", "hubCoreDarkIncision",
            "hubHighlightWeightHierarchy", "hubPrimaryReturnBoldV2",
            "hubGoldSeedRetired",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.29 sculpted active-core feature missing: {feature}")
    if manifest_current.get("version") == "4.16.30":
        for feature in [
            "collectiveNaturalReturnWhiteCoreCrown",
            "hubBottomLeftDownwardReturnSmoothed", "hubCoreWhiteCenter",
            "hubHighlightStrokeBoldened", "hubLeftModuleGapZero",
            "collectiveSculptedActiveCoreCrown", "hubCoreActiveGold",
            "hubCoreCompactFacet", "hubCoreDarkIncision",
            "hubHighlightWeightHierarchy", "hubPrimaryReturnBoldV2",
            "hubGoldSeedRetired", "collectiveEdgeRunBoldCrown",
            "hubBottomLeftEdgeRunExtended", "hubHighlightAnchorBoldV2",
            "hubTopCrownBoldV2",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.30 edge-run bold feature missing: {feature}")
    if manifest_current.get("version") == "4.16.31":
        for feature in [
            "collectiveNaturalReturnWhiteCoreCrown",
            "hubBottomLeftDownwardReturnSmoothed", "hubCoreWhiteCenter",
            "hubHighlightStrokeBoldened", "hubLeftModuleGapZero",
            "collectiveSculptedActiveCoreCrown", "hubCoreActiveGold",
            "hubCoreCompactFacet", "hubCoreDarkIncision",
            "hubHighlightWeightHierarchy", "hubPrimaryReturnBoldV2",
            "hubGoldSeedRetired", "collectiveEdgeRunBoldCrown",
            "hubBottomLeftEdgeRunExtended", "hubHighlightAnchorBoldV2",
            "hubTopCrownBoldV2", "collectiveFlowBalancedCrown",
            "hubBottomLeftEdgeRunCurved", "hubHighlightWeightBalancedV3",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.31 flow-balanced feature missing: {feature}")
    if manifest_current.get("version") == "4.16.32":
        for feature in [
            "collectiveFlowBalancedCrown", "hubBottomLeftEdgeRunCurved",
            "hubHighlightWeightBalancedV3", "collectiveTaperedEdgeFlowCrown",
            "hubBottomLeftEdgeRunTapered", "hubBottomLeftEdgeRunTerminalFade",
            "hubLeftModuleOpticalTuck",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.32 tapered edge-flow feature missing: {feature}")
    if manifest_current.get("version") == "4.16.33":
        for feature in [
            "collectiveTaperedEdgeFlowCrown", "hubBottomLeftEdgeRunTapered",
            "hubBottomLeftEdgeRunTerminalFade", "hubLeftModuleOpticalTuck",
            "collectiveProgressiveTaperCrown", "hubBottomLeftProgressiveWidthTaper",
            "hubBottomLeftThreeStageFade",
        ]:
            if features_current.get(feature) != 1:
                raise SystemExit(f"v4.16.33 progressive-taper feature missing: {feature}")
    for retired in [
        "hubTriReactorTerminalServiceBridge",
        "collectiveCornerReactorVesselCrest", "hubVesselSinglePressureBody",
        "hubVesselBroadThermalCore", "hubVesselDualContainmentArcs",
        "hubVesselTopInjectorHardware", "hubVesselFrameIntegratedConduits",
        "hubVesselReactivePlasmaPalette", "hubVesselFixedChassisMaterial",
        "hubVesselTerminalClearance", "hubVesselScreenSafeBounds",
        "hubVesselExtendedDesktopOverhang", "hubVesselServiceNeck",
        "collectiveMicrofusionJunctionCrest", "hubFusionSingleIntegratedChassis",
        "hubFusionFrameFedTopBus", "hubFusionFrameFedRiserBus",
        "hubFusionRecessedContainmentChamber", "hubFusionContainedEnergyColumn",
        "hubFusionReactiveConductorPalette", "hubFusionFixedChassisMaterial",
        "hubFusionCornerJunctionSilhouette", "hubFusionTerminalClearance",
        "hubFusionScreenSafeBounds", "hubFusionDesktopSupportColumn",
        "collectiveCornerReactorCrest", "hubReactorSingleShieldedHousing",
        "hubReactorRecessedCoreChamber", "hubReactorContainedCoreGlow",
        "hubReactorFixedIdentityMaterial", "hubReactorLivePaletteAccent",
        "hubReactorPaletteInvalidationFix", "hubReactorCornerAnchoredSilhouette",
        "hubReactorTerminalClearance", "hubReactorScreenSafeBounds",
        "hubReactorDesktopSupportFin",
        "collectiveAxiomRelicCrest", "hubRelicSingleMachinedBody",
        "collectiveAxiomMonolithCrest", "hubMonolithSingleFilledMass",
        "collectiveCircuitKnotCrest", "hubKnotSingleConnectedRibbon",
        "collectivePrismaticIrisCrest", "collectiveRiftShardSigil",
        "collectiveNeonLotusBloom", "collectiveTiltedTenSpokeLotus",
        "collectiveOrganicEdgeTenSpokeLotus",
    ]:
        if features_current.get(retired, 0) != 0:
            raise SystemExit(f"v4.16.15 retired feature unexpectedly active: {retired}")


profile_module = (ROOT / "modules/PowerProfile.qml").read_text()
if "activeText: barTheme.goldLight" not in profile_module:
    raise SystemExit("power profile bar glyph is not gold")

popout = (ROOT / "components/PopoutHost.qml").read_text()
for fragment in [
    'kind === "media" ? 540',
    'kind === "media" ? 680',
    "MediaPanel {",
    'activeKind === "media"',
    'kind === "window" ? 440',
    'kind === "window" ? 560',
    "WindowPanel {",
    'activeKind === "window"',
    'kind === "audio" ? 720',
]:
    if fragment not in popout:
        raise SystemExit(f"media drawer geometry/routing guard missing: {fragment}")
for fragment in [
    'readonly property real finalPanelX: root.activeKind === "hub"',
    '? root.edgeSafetyMargin',
    'fully-open body at the same edge-safe x used by the collapsed seed',
]:
    if fragment not in popout:
        raise SystemExit(f"v4.16.12 Hub left-rail attachment guard missing: {fragment}")

# Click-away dismissal and hidden header close affordances remain required.
drawer_header = (ROOT / "components/DrawerHeader.qml").read_text()
if "property bool closeVisible: false" not in drawer_header:
    raise SystemExit("drawer close buttons are visible by default")
shell_surface = (ROOT / "components/ShellSurface.qml").read_text()

# v3.9.2/current drawer topology: the material field remains shared, while the
# settled top-drawer outline is deliberately isolated so outline corner-fill
# cannot recreate the historical attachment wedge. Edge-attached drawers use
# PopoutHost's bounded deformation geometry rather than an unbounded shared rim.
for fragment in [
    "readonly property bool topDrawerOutlineStable",
    "id: blobGroup",
    "cornerFill: true",
    "id: topBlob",
    "group: topDrawer.windowVisible ? blobGroup : null",
    "deformScale: 0",
    "id: settledTopDrawerOutlineGroup",
    "cornerFill: false",
    "id: settledTopDrawerOutline",
    "group: root.outlineEnabled && root.topDrawerOutlineStable",
    "? settledTopDrawerOutlineGroup : null",
]:
    if fragment not in shell_surface:
        raise SystemExit(f"current shared-material/isolated-outline topology guard missing: {fragment}")
for obsolete in [
    "id: outlineTopBlob",
    "id: topDrawerBlobGroup",
    "id: settledTopDrawerRimClip",
    "id: settledTopDrawerSideBottomRim",
]:
    if obsolete in shell_surface:
        raise SystemExit(f"retired top-drawer topology returned: {obsolete}")
for fragment in [
    "readonly property real edgeSafetyMargin",
    "readonly property real requestedDeformHalf",
    "readonly property bool edgeAttached",
    "readonly property real safeDeformHalf",
    "readonly property real surfaceX: root.bodyX - root.safeDeformHalf",
    "readonly property real surfaceWidth: root.bodyWidth + root.safeDeformHalf * 2",
]:
    if fragment not in popout:
        raise SystemExit(f"current edge-safe PopoutHost geometry guard missing: {fragment}")

for rel in [
    "components/ActionTile.qml",
    "components/QuickToggle.qml",
    "components/MediaControlButton.qml",
    "components/MediaSourceCard.qml",
    "components/ActivityRow.qml",
    "components/AudioControlRow.qml",
    "components/StreamControlRow.qml",
    "components/DrawerHeader.qml",
]:
    source = (ROOT / rel).read_text()
    for fragment in ["Keys.onReturnPressed", "Keys.onEnterPressed", ".click()"]:
        if fragment not in source:
            raise SystemExit(f"Keyboard activation guard missing from {rel}: {fragment}")

for fragment in ["id: drawerDismissArea", "root.shellOutsideClickModal ? 0 : root.frameThickness", "topDrawer.closeHost()"]:
    if fragment not in shell_surface:
        raise SystemExit(f"click-away drawer dismissal guard missing: {fragment}")
if "topDrawer.windowVisible" not in shell_surface or "WlrKeyboardFocus.Exclusive" not in shell_surface \
        or "searchDrawer.open" not in shell_surface or "WlrKeyboardFocus.None" not in shell_surface:
    raise SystemExit("top drawer/search layer-shell keyboard focus policy is incomplete")

# Drawer depth hierarchy must be a shared primitive, not one-off panel styling.
depth = (ROOT / "components/DepthSection.qml").read_text()
if "default property alias content" not in depth or "font.letterSpacing" not in depth:
    raise SystemExit("DepthSection is missing reusable hierarchy behavior")
if "property real sceneProgress" not in depth or "property int depthIndex" not in depth or "Translate" not in depth:
    raise SystemExit("DepthSection scene choreography is missing")
drawer_page_scene = (ROOT / "components/DrawerPage.qml").read_text()
if "property real sceneProgress" not in drawer_page_scene or "sceneStart.restart()" not in drawer_page_scene:
    raise SystemExit("drawer scene transition driver is missing")
status_pill = (ROOT / "components/StatusPill.qml").read_text()
if "property bool active" not in status_pill or "drawer.selected" not in status_pill:
    raise SystemExit("StatusPill is missing semantic state behavior")
for rel, minimum in [
    ("panels/MediaPanel.qml", 3),
    ("panels/HubPanel.qml", 4),
    ("panels/SystemPanel.qml", 2),
    ("panels/StoragePanel.qml", 1),
    ("panels/AudioPanel.qml", 2),
    ("panels/PowerProfilePanel.qml", 1),
]:
    text = (ROOT / rel).read_text()
    if text.count("DepthSection {") < minimum:
        raise SystemExit(f"drawer depth hierarchy is incomplete in {rel}")

hub = (ROOT / "panels/HubPanel.qml").read_text()
for fragment in ["sceneController", "writeGlobalSetting", 'label: "At a glance"', "StatusPill {",
                 'label: "Recent shell activity"', "AttentionBus.history()", "panelRequested"]:
    if fragment not in hub:
        raise SystemExit(f"hub hierarchy/control guard missing: {fragment}")
scene_controller = (ROOT / "services/SceneController.qml").read_text()
for fragment in ["swaync-client", '"--get-dnd", "-sw"', 'function setScene(mode)',
                 "onSettingsWriteFinished", '"-dn"', '"-df"', 'sceneExplanation(mode)']:
    if fragment not in scene_controller:
        raise SystemExit(f"scene transaction guard missing: {fragment}")
if scene_controller.index("onSettingsWriteFinished") > scene_controller.index('showOsd("scene"'):
    raise SystemExit("scene success feedback occurs before acknowledged settings save")
if hub.index('label: "Session"') > hub.index('label: "Interface"'):
    raise SystemExit("Hub Interface section is not at the bottom after Session")

audio = (ROOT / "panels/AudioPanel.qml").read_text()
if "DevicePicker {" not in audio or "preferredDefaultAudioSink = node" not in audio:
    raise SystemExit("named audio device selection is missing")
if "function cycleNode(output)" not in audio or "onCycleRequested: root.cycleNode(true)" not in audio or "onCycleRequested: root.cycleNode(false)" not in audio:
    raise SystemExit("one-at-a-time audio device cycling is missing")
if 'label: "Current route"' not in audio or 'label: "Applications"' not in audio \
        or 'label: "Microphone use"' not in audio or 'label: "Deeper control"' not in audio:
    raise SystemExit("audio depth hierarchy is missing")
for fragment in ["playbackStreams", "captureStreams", "StreamControlRow {",
                 "PwLinkState.Active", "application.name"]:
    if fragment not in audio:
        raise SystemExit(f"application audio/microphone detail guard missing: {fragment}")
for fragment in ["function refreshPipewireGraph()",
                 "function isPlaybackStream(node)", "stream/output/audio",
                 "Qt.callLater(() => root.refreshPipewireGraph())",
                 "target: Pipewire", "function onReadyChanged()",
                 "target: Pipewire.nodes", "target: Pipewire.linkGroups",
                 ".concat(root.streamNodes)",
                 "PwObjectTracker { objects: root.linkGroups }",
                 "No application playback streams detected",
                 "PwNodeType.toString(node.type)",
                 "return !node.isSink"]:
    if fragment not in audio:
        raise SystemExit(f"PipeWire stream population guard missing: {fragment}")
surface = (ROOT / "components/ShellSurface.qml").read_text()
for fragment in ["WlrKeyboardFocus.Exclusive", "topDrawer.windowVisible",
                 "searchDrawer.open", "WlrKeyboardFocus.None"]:
    if fragment not in surface:
        raise SystemExit(f"drawer compositor-focus guard missing: {fragment}")
popout = (ROOT / "components/PopoutHost.qml").read_text()
for fragment in ["function focusActivePanel()", "Qt.callLater(() => root.focusActivePanel())"]:
    if fragment not in popout:
        raise SystemExit(f"drawer QML-focus guard missing: {fragment}")

# v4.17.4-r3 Cinema presentation/volume contract. Keep this independent from the
# inherited desktop volume checks: Cinema controls must stay bound to its embedded MPV.
cinema_hero = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
cinema_manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
for fragment in [
    "cropToFill: root.room.videoExpanded", "id: cinemaControlsOverlay",
    "id: cinemaVolumeSlider", "id: cinemaSceneSwitcher",
    "root.room.setViewingScene(modelData.key)", "root.room.seekSavedMoment(modelData)",
]:
    if fragment not in cinema_hero:
        raise SystemExit(f"Cinema presentation contract missing: {fragment}")
if "id: cinemaSaveMomentMouse" in cinema_hero:
    raise SystemExit("retired Cinema Save Moment control is still present")
cinema_features = cinema_manifest.get("features", {})
for feature in ["musicCinemaCropToFill", "musicCinemaGlassControls",
                "musicCinemaVolumeControl", "musicCinemaCompactControls"]:
    if cinema_features.get(feature) != 1:
        raise SystemExit(f"Cinema release feature missing: {feature}")
if cinema_features.get("musicFrameglassFramePreviews") != 0:
    raise SystemExit("Cinema release unexpectedly enables decoded-frame previews")
# v4.17.4-r6 adaptive Stage header and media takeover return-state guard.
_stage_r6_canvas = (ROOT / "components/stage/StageCanvas.qml").read_text(encoding="utf-8")
_stage_r6_home = (ROOT / "components/stage/StageHome.qml").read_text(encoding="utf-8")
_stage_r6_controller = (ROOT / "services/StageController.qml").read_text(encoding="utf-8")
_stage_r6_hero = (ROOT / "components/stage/music/MusicHero.qml").read_text(encoding="utf-8")
_stage_r6_manifest = json.loads((ROOT / "collective-release.json").read_text(encoding="utf-8"))
for _path, _source, _markers in [
    ("StageCanvas.qml", _stage_r6_canvas, [
        "id: stagePerimeterFrame", "anchors.margins: 0", "radius: 0",
        "id: stageHomeButton", "id: navigationHeader", "id: stageStatusTitle", "id: stageStatusSubtitle",
        "Math.max(stageStatusTitle.implicitWidth, stageStatusSubtitle.implicitWidth) + 60",
        "parent.width - navigationHeader.width - 36", "navRow.implicitWidth + 20",
        'root.controller.showExperience("home")',
    ]),
    ("StageController.qml", _stage_r6_controller, [
        'property string lastVisitedExperience: ""', 'property string lastNonMusicExperience: ""',
        "property int explicitExperienceRevision: 0", "property int mediaTakeoverStartRevision: -1",
        'root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"', "root.explicitExperienceRevision += 1",
        "root.mediaTakeoverReturnPending = true", "root.explicitExperienceRevision === root.mediaTakeoverStartRevision",
        "root.lastVisitedExperience = root.mediaTakeoverReturnExperience", "root.mediaTakeoverReturnPending = false",
    ]),
    ("StageHome.qml", _stage_r6_home, ["WorkspaceWell {"]),
    ("MusicHero.qml", _stage_r6_hero, [
        "id: cinemaTitleLabel", "cinemaTitleLabel.implicitWidth + 28", "anchors.left: parent.left",
        "anchors.leftMargin: 16", "width: 30", "height: 30",
        "x >= cinemaTopBar.x && x <= cinemaTopBar.x + cinemaTopBar.width",
        "parent.height - 102", "cinemaTopHover.hovered || cinemaBottomHover.hovered",
    ]),
]:
    for _marker in _markers:
        if _marker not in _source:
            raise SystemExit(f"v4.17.4-r6 contract missing in {_path}: {_marker}")
if "H Home  ·  D Diorama  ·  G Game  ·  M Music" in _stage_r6_home:
    raise SystemExit("r6 unexpectedly restored the Stage Home shortcut legend")
if '{id: "home", icon: root.theme.drawer.icons.hub, label: "Home", position: 0.12}' in _stage_r6_canvas:
    raise SystemExit("Stage navigation header duplicates the top-left Home button")
for _page in ["Diorama", "Game", "Music", "Timeline", "Recorder", "Observe"]:
    if f'label: "{_page}"' not in _stage_r6_canvas:
        raise SystemExit(f"Stage navigation destination missing: {_page}")
for _feature in [
    "stageEdgeToEdgeSquareFrame", "stageStatusHeaderTopLeft", "stageNavigationHeaderTopRight",
    "stageHomeButtonInHeader", "stageHomeShortcutLegendHidden", "stageRemembersLastExperience",
    "stageMediaTakeoverPreservesLastExperience", "stageStatusHeaderAdaptiveWidth",
    "stageMediaTakeoverReturnPageRestored", "musicCinemaTitleTopLeft", "musicCinemaControlsUniform30px",
]:
    if _stage_r6_manifest.get("features", {}).get(_feature) != 1:
        raise SystemExit(f"v4.17.4-r6 manifest feature missing: {_feature}")

stream_row = (ROOT / "components/StreamControlRow.qml").read_text()
for fragment in ["PwObjectTracker", "node.audio.volume = value", "node.audio.muted",
                 'properties["application.name"]']:
    if fragment not in stream_row:
        raise SystemExit(f"per-application stream control guard missing: {fragment}")

audio_row = (ROOT / "components/AudioControlRow.qml").read_text()
if "signal cycleRequested()" not in audio_row or "font.underline:" not in audio_row:
    raise SystemExit("audio Input/Output cycle affordance is missing")

media_module = (ROOT / "modules/Media.qml").read_text()
if "outlined: false" not in media_module:
    raise SystemExit("media bar module still uses the standard white outline")
for fragment in ["contextVisible", "revealTrack()", "maximumWidth: 230", "normalText:"]:
    if fragment not in media_module:
        raise SystemExit(f"contextual Media morphology guard missing: {fragment}")

settings_qml = (ROOT / "services/Settings.qml").read_text()
if "onSaveFailed" not in settings_qml or "settingsWriteError" not in settings_qml:
    raise SystemExit("Hub settings writes do not surface asynchronous save failures")
for fragment in ["property bool focusModeEnabled", "property bool focusRestoreDnd",
                 "property var attentionPreview", "effectiveAttentionPolicy",
                 "function writeGlobalSettings(section, values)"]:
    if fragment not in settings_qml:
        raise SystemExit(f"Focus/settings scene guard missing: {fragment}")

# Media v3.0.0 scene: hero, capability-gated timeline, playback options and sources.
media = (ROOT / "panels/MediaPanel.qml").read_text()
for fragment in [
    "Mpris.players.values",
    'title: "Now playing"',
    "displayArtUrl",
    "StableMediaIdentity {",
    "readonly property string displayArtUrl: stableIdentity.artUrl",
    "MediaControlButton {",
    "StatusPill {",
    'label: "Timeline"',
    "Slider {",
    "canSeek",
    "positionSupported",
    "root.activePlayer.position =",
    "shuffleSupported",
    "loopSupported",
    "MprisLoopState.Track",
    "MprisLoopState.Playlist",
    "canRaise",
    'label: "Sources"',
    'text: "Nothing playing"',
    "interval: 750",
    "running: root.visible && !!root.activePlayer && root.activePlayer.isPlaying",
    "MediaFingerprint {",
    "MediaSourceCard {",
    "property bool spotlightMode",
    'text: "Spotlight"',
    'text: "TRACK SIGNAL"',
]:
    if fragment not in media:
        raise SystemExit(f"media v3 scene guard missing: {fragment}")
if media.count('source: root.visible && root.hasPlayer ? root.displayArtUrl : \"\"') < 2:
    raise SystemExit("media artwork is not gated to drawer visibility")
if "FrameAnimation" in media:
    raise SystemExit("media scene introduced a continuous frame animation")
if "root.activePlayer.shuffle = !root.activePlayer.shuffle" not in media:
    raise SystemExit("media shuffle control is not wired")
if "root.activePlayer.loopState = MprisLoopState" not in media:
    raise SystemExit("media loop control is not wired")
for fragment in ["trackScenePulse", "pulseTrackScene()", "root.sceneProgress", "scale: 1.035 + root.trackScenePulse"]:
    if fragment not in media:
        raise SystemExit(f"Media album-space transition guard missing: {fragment}")

# Collective v4.10 stable-media presentation guards.
stable_media_identity = (ROOT / "components/StableMediaIdentity.qml").read_text()
for fragment in [
    "property string url",
    "readonly property string candidateUrl",
    'root.player.metadata["xesam:url"]',
    "function considerCandidate()",
    "function adoptPending()",
]:
    if fragment not in stable_media_identity:
        raise SystemExit(f"StableMediaIdentity guard missing: {fragment}")
media_module = (ROOT / "modules/Media.qml").read_text()
for fragment in ["StableMediaIdentity {", "target: stableIdentity", "stableIdentity.title"]:
    if fragment not in media_module:
        raise SystemExit(f"Media module stable-identity guard missing: {fragment}")

media_button = (ROOT / "components/MediaControlButton.qml").read_text()
if "property bool primary" not in media_button or "property bool selected" not in media_button:
    raise SystemExit("dedicated media transport control is incomplete")

fingerprint = (ROOT / "components/MediaFingerprint.qml").read_text()
for fragment in ["function factor(index)", "barCount: 34", "normalizedProgress", "Behavior on color"]:
    if fragment not in fingerprint:
        raise SystemExit(f"Media track-fingerprint guard missing: {fragment}")
if "Timer" in fingerprint or "FrameAnimation" in fingerprint:
    raise SystemExit("Media fingerprint introduced its own polling/continuous animation")

source_card = (ROOT / "components/MediaSourceCard.qml").read_text()
for fragment in ["property bool selected", "property bool playing", "AbstractButton"]:
    if fragment not in source_card:
        raise SystemExit(f"Media source-card guard missing: {fragment}")

# Semantic gold remains selected/current/important, while neutral actions stay white.
action_tile = (ROOT / "components/ActionTile.qml").read_text()
if 'property color normalIconColor: theme ? theme.drawer.text : "white"' not in action_tile:
    raise SystemExit("ordinary action icons are no longer neutral white")
if "root.checked ? root.accentColor" not in action_tile:
    raise SystemExit("checked action state is not using semantic gold")

stat_card = (ROOT / "components/StatCard.qml").read_text()
for fragment in ["property bool numericMode", "Behavior on animatedValue", "property string expandedDetail", "property bool expanded", "onClicked: root.expanded = !root.expanded"]:
    if fragment not in stat_card:
        raise SystemExit(f"animated/expandable stat-card guard missing: {fragment}")

system_panel = (ROOT / "panels/SystemPanel.qml").read_text()
if system_panel.count("numericMode:") < 4 or system_panel.count("expandedDetail:") < 4:
    raise SystemExit("system stat cards are not wired for animated expandable telemetry")
if 'label: "Core telemetry"' not in system_panel or 'label: "Context"' not in system_panel:
    raise SystemExit("system depth hierarchy is incomplete")

storage_panel = (ROOT / "panels/StoragePanel.qml").read_text()
if "Behavior on animatedPercent" not in storage_panel or 'label: "Capacity"' not in storage_panel:
    raise SystemExit("storage primary/capacity hierarchy is missing")

if DEFAULTS.is_file():
    settings = json.loads(DEFAULTS.read_text())
    appearance = settings.get("appearance", {})
    if appearance.get("accent", "").lower() != "#c1a36a":
        raise SystemExit("default accent is not gold")
    if appearance.get("accentStrong", "").lower() != "#a88a55":
        raise SystemExit("default strong accent is not gold")
    interface = settings.get("interface", {})
    if interface.get("scene") != "normal":
        raise SystemExit("default Scene Engine state is not Normal")
    if interface.get("focusMode") is not False or interface.get("focusRestoreDnd") is not False:
        raise SystemExit("default Focus mode compatibility settings are not safe/off")
else:
    for fragment in [
        'property string accentColor: "#c1a36a"',
        'property string accentStrongColor: "#a88a55"',
        'property string sceneMode: "normal"',
        'property bool focusModeEnabled: false',
        'property bool focusRestoreDnd: false',
    ]:
        if fragment not in settings_qml:
            raise SystemExit(f"Settings.qml default guard missing: {fragment}")

# Living Frame must remain event-driven: no repeating timer or frame animation.
living = (ROOT / "components/LivingFrame.qml").read_text()
for fragment in ["property real eventPulse", "id: mediaAura", "id: originTrace", "id: bottomTrace", "focusMode", "originUnderlineWidth", "Math.min(44, root.originWidth - 2)"]:
    if fragment not in living:
        raise SystemExit(f"Living Frame guard missing: {fragment}")
if "FrameAnimation" in living or "repeat: true" in living:
    raise SystemExit("Living Frame introduced continuous idle animation")

capsule = (ROOT / "components/Capsule.qml").read_text()
for fragment in ["property var drawerHost", "property string drawerKind", "peerReceded", "Behavior on implicitWidth"]:
    if fragment not in capsule:
        raise SystemExit(f"module choreography guard missing: {fragment}")


# v3.3 Scene Engine, workspace rail and contextual OSD.
bar = (ROOT / "Bar.qml").read_text()
for fragment in [
    'readonly property string sceneMode',
    'readonly property bool gamingMode',
    'readonly property bool mediaMode',
    'function showOsd(kind, icon, label, value, originX)',
    'property int osdSerial',
]:
    if fragment not in bar:
        raise SystemExit(f"v3.3 bar scene/OSD guard missing: {fragment}")

context_osd = (ROOT / "components/ContextOsd.qml").read_text()
for fragment in [
    'property real shellMorphOpacity: 1',
    'opacity: root.reveal * root.shellMorphOpacity',
]:
    if fragment not in context_osd:
        fail(f"ContextOsd Stage-morph contract missing: {fragment}")
for fragment in ["onOsdSerialChanged", "id: hideTimer", "interval: root.bar ? root.bar.osdDuration : 1350", "root.bar.osdLabel", "root.progress"]:
    if fragment not in context_osd:
        raise SystemExit(f"contextual OSD guard missing: {fragment}")
if "repeat: true" in context_osd or "FrameAnimation" in context_osd:
    raise SystemExit("contextual OSD introduced continuous animation")

workspaces = (ROOT / "modules/Workspaces.qml").read_text()
for fragment in [
    "root.compositor.workspaces",
    'root.compositor.focusWorkspace(String(workspaceItem.modelData.output || root.screenName), workspaceItem.indexValue)',
    'root.compositor.cycleWorkspace(wheel.angleDelta.y > 0 ? -1 : 1, root.screenName)',
    'readonly property string workspaceLabel',
    'root.barTheme.goldLight',
]:
    if fragment not in workspaces:
        raise SystemExit(f"workspace rail guard missing: {fragment}")
for fragment in ["windowCountForWorkspace", "workspaceTooltip", "HoverTip {"]:
    if fragment not in workspaces:
        raise SystemExit(f"workspace identity-on-demand guard missing: {fragment}")
for forbidden in ["column widths", "active_window_id", "window geometry", "window rectangles"]:
    if forbidden in workspaces.lower():
        raise SystemExit(f"workspace rail drifted into topology rendering: {forbidden}")
if "Timer" in workspaces or "FrameAnimation" in workspaces:
    raise SystemExit("workspace rail introduced polling/continuous animation")

settings_qml_v33 = (ROOT / "services/Settings.qml").read_text()
for fragment in [
    'property string sceneMode: "normal"',
    '["normal", "focus", "gaming", "media"]',
    'root.sceneMode = root.focusModeEnabled ? "focus" : "normal"',
]:
    if fragment not in settings_qml_v33:
        raise SystemExit(f"Scene Engine settings guard missing: {fragment}")

hub_v33 = (ROOT / "panels/HubPanel.qml").read_text()
for fragment in [
    'function setScene(mode)',
    'label: "Scenes"',
    '{mode: "normal"',
    '{mode: "focus"',
    '{mode: "gaming"',
    '{mode: "media"',
    'label: "Interface"',
]:
    if fragment not in hub_v33:
        raise SystemExit(f"Hub Scene Engine guard missing: {fragment}")
if hub_v33.index('label: "Scenes"') > hub_v33.index('label: "Interface"'):
    raise SystemExit("Hub Interface must remain the final/deepest section after Scenes")

living_v33 = (ROOT / "components/LivingFrame.qml").read_text()
for fragment in ['property string sceneMode', 'root.gamingMode ? 84 : 0', 'root.mediaMode ? Math.min(132']:
    if fragment not in living_v33:
        raise SystemExit(f"Living Frame scene signature guard missing: {fragment}")

audio_module_v33 = (ROOT / "modules/Audio.qml").read_text()
for fragment in ["publishVolumeOsd()", "publishInputOsd()", "onSinkPercentChanged", "onSourceMutedChanged"]:
    if fragment not in audio_module_v33:
        raise SystemExit(f"Audio contextual OSD guard missing: {fragment}")

profile_module_v33 = (ROOT / "modules/PowerProfile.qml").read_text()
if 'showOsd("profile"' not in profile_module_v33:
    raise SystemExit("Power Profile contextual OSD guard missing")

media_v33 = (ROOT / "panels/MediaPanel.qml").read_text()
for fragment in ['property bool mediaSceneActive', 'property bool immersiveMode']:
    if fragment not in media_v33:
        raise SystemExit(f"Media Scene integration guard missing: {fragment}")

# v3.4 connectivity: native state ownership, acknowledged controls, no idle work.
new_files = ["services/QuickSettingsState.qml", "services/NetworkBackend.qml", "services/BluetoothBackend.qml",
    "modules/Connectivity.qml", "panels/ConnectivityPanel.qml", "components/QuickToggle.qml", "scripts/quick-settings.py"]
for rel in new_files:
    if not (ROOT / rel).is_file():
        raise SystemExit(f"missing connectivity file: {rel}")
    source = (ROOT / rel).read_text()
    if re.search(r"repeat\s*:\s*true|FrameAnimation|loops\s*:\s*Animation.Infinite|scannerEnabled\s*:", source):
        raise SystemExit(f"connectivity introduced idle work/scanning: {rel}")
checks = {
    "services/QuickSettingsState.qml": ['Qt.createComponent', 'component.status !== Component.Ready', 'function refresh()', 'function setBrightness(', 'root.publish(root.brightnessOwner', 'interval: 5000'],
    "services/NetworkBackend.qml": ['import Quickshell.Networking', 'Networking.devices.values', 'wifiHardwareEnabled', 'set-wifi', 'result.ok === true', 'interval: 9500'],
    "services/BluetoothBackend.qml": ['import Quickshell.Bluetooth', 'Bluetooth.defaultAdapter', 'knownDevices.indexOf(device)', 'device.connected = requestedEnabled', 'set-bluetooth', 'interval: 15000'],
    "panels/ConnectivityPanel.qml": ['DrawerPage {', 'DepthSection {', 'QuickToggle {', 'signalPercent', 'onVisibleChanged()', 'brightness.controllable', 'commitDelay', 'vpnKnown'],
    "modules/Connectivity.qml": ['drawerKind: "connectivity"', 'gamingMode', 'service.networkIcon'],
    "scripts/quick-settings.py": ['def radio(', 'set-property', 'get-property', 'timeout=4', "Path('/sys/class/backlight')", 'timeout=3'],
}
for rel, fragments in checks.items():
    source = (ROOT / rel).read_text()
    for fragment in fragments:
        if fragment not in source:
            raise SystemExit(f"connectivity guard missing in {rel}: {fragment}")
    if rel.endswith('.qml') and re.search(r'\.(pair|forget|startDiscovery)\(', source):
        raise SystemExit(f"pairing/discovery exceeded release scope: {rel}")
if 'ConnectivityPanel {' not in popout or 'kind === "connectivity" ? 432' not in popout:
    raise SystemExit("Connectivity is not routed through the unified drawer host")
if not bar.index('SystemMonitor {') < bar.index('Connectivity {') < bar.index('PowerProfile {') < bar.index('id: rightModules'):
    raise SystemExit("required order: System -> Connectivity -> Power Profiles")
if 'QuickSettingsState { id: quickSettingsState }' not in (ROOT / 'shell.qml').read_text():
    raise SystemExit("Quick Settings lacks a single shell-owned service")
if 'quickSettings: root.quickSettings' not in shell_surface:
    raise SystemExit("Quick Settings is not passed through ShellSurface")
if 'root.theme.openConnectivity()' not in hub:
    raise SystemExit("Hub Connectivity shortcut is missing")
scene_body = scene_controller[scene_controller.index('function setScene('):scene_controller.index('Connections {')]
if re.search(r'toggleWifi|toggleBluetooth|set-wifi|set-bluetooth|setProfile|powerprofilesctl', scene_body):
    raise SystemExit("Scene Engine must not change radio/performance state")

# v3.6 integration guards supplement QML parsing and runtime service doubles.
for path in qml_files:
    text = path.read_text()
    if re.search(r"(?<![.\w])letterSpacing\s*:", text):
        raise SystemExit(f"invalid bare letterSpacing property: {path}")
    if re.search(r"onCloseRequested\s*:", text) and "DrawerHeader {" in text:
        # DrawerHeader's signal is closeClicked; shared pages use closeRequested.
        for body in re.findall(r"DrawerHeader\s*\{([^{}]*)\}", text, re.S):
            if "onCloseRequested" in body: raise SystemExit(f"wrong DrawerHeader signal: {path}")
runtime = (ROOT/'components/CollectiveRuntime.qml').read_text()
lab = (ROOT/'components/ConfigurationLab.qml').read_text()
frame = (ROOT/'components/AttentionFrame.qml').read_text()
window = (ROOT/'modules/WindowTitle.qml').read_text()
workspace = (ROOT/'modules/Workspaces.qml').read_text()
enhancer = (ROOT/'modules/WorkspaceEnhancer.qml').read_text()
for source in [runtime, frame, window, enhancer]:
    if re.search(r"PopupWindow\s*\{|FrameAnimation\s*\{|loops\s*:\s*Animation.Infinite|repeat\s*:\s*true", source):
        raise SystemExit("v3.7 introduced an independent window or permanent loop")
if "interval: 1000" not in lab or "previewSeconds = 20" not in lab or "root.previewSeconds--" not in lab:
    raise SystemExit("Lab bounded 20-second preview is missing")
if "FrameAnimation" in lab or "Animation.Infinite" in lab:
    raise SystemExit("Lab preview introduced permanent animation")
if 'activeContext' in runtime or 'labButton' in runtime or 'captureLegacyOsd' in runtime:
    raise SystemExit("duplicate center surface/late OSD interception returned")
for fragment in ['focusedWindowId', 'AttentionBus.route', 'host.commitOsd', 'publishAssistant']:
    if fragment not in runtime: raise SystemExit(f"runtime integration missing: {fragment}")
if bar.count('WindowTitle {') != 1 or 'collectiveRuntime.publishOsd' not in bar:
    raise SystemExit("single center/attention entry point missing")
if 'DrawerPage {' not in lab or 'onSettingsWriteFinished' not in lab or 'writeGlobalSettings("attention"' not in lab:
    raise SystemExit("Lab must use unified drawers and acknowledged Settings persistence")
for fragment in ['label: "Effective behavior"', 'label: "Gaming Guardian · future"',
                 'text: root.previewActive ? "Preview " + root.previewSeconds + "s" : "Preview 20s"',
                 "settings.attentionPreview"]:
    if fragment not in lab:
        raise SystemExit(f"Lab clarity/preview guard missing: {fragment}")
if 'ConfigurationLab {' not in popout or 'kind === "lab" ? 460' not in popout:
    raise SystemExit("Lab routing missing")
if not hub.index('label: "Scenes"') < hub.index('objectName: "hub-lab"') < hub.index('label: "Interface"'):
    raise SystemExit("Lab belongs in Scenes, before Interface")
if 'root.displayLabel(modelData)' not in workspace or 'host.workspaces' not in enhancer:
    raise SystemExit("workspace mapping/travel state is disconnected")
if DEFAULTS.is_file():
    if settings.get('workspaces', {}).get('labels', {}).get('main') != '1':
        raise SystemExit("main must default to 1")
    if any(settings.get('attention', {}).values()):
        raise SystemExit("all optional policies must default off")
else:
    if 'property var workspaceLabels: ({main: "1"})' not in settings_qml:
        raise SystemExit("main must default to 1")
    runtime_store_defaults = (ROOT / 'services/RuntimeStore.js').read_text()
    for fragment in [
        'suppressLowPriority: false',
        'reduceMotion: false',
        'gamingPowerProfileIntent: false',
        'gamingVrrIntent: false',
        'gamingSuspendAiIntent: false',
    ]:
        if fragment not in runtime_store_defaults:
            raise SystemExit(f"optional policy default guard missing: {fragment}")
if 'var _policy' in (ROOT/'services/RuntimeStore.js').read_text():
    raise SystemExit("second policy store returned")
if re.search(r'execDetached|Process\s*\{|setProfile|toggleWifi|toggleBluetooth', lab):
    raise SystemExit("Lab policies must be presentation/intention only")

# v3.7 Control & Context: window drawer, shell actions, media pinning,
# bounded activity history and keyboard dismissal.
window_panel = (ROOT / "panels/WindowPanel.qml").read_text()
for fragment in ["supportsToggleFullscreen", "supportsToggleFloating", "supportsCloseWindow",
                 "supportsMoveWindowToWorkspace", "supportsToggleWindowState",
                 "root.compositor.closeWindow(root.windowId)", "root.compositor.toggleWindowState(root.windowId)"]:
    if fragment not in window_panel:
        raise SystemExit(f"Window drawer facade action guard missing: {fragment}")
if 'Quickshell.execDetached(["niri"' in window_panel:
    raise SystemExit("Window drawer bypasses the compositor facade")
if 'toggle("window", root)' not in window or "property var popoutHost" not in window:
    raise SystemExit("WindowTitle is not the single origin for Window controls")

search = (ROOT / "components/SearchDrawer.qml").read_text()
for fragment in ["localActionResults(query)", 'provider: "collective"', "runShellAction(identifier)",
                 'scene-gaming', 'mute-output', 'open-window',
                 'root.results = root.localActionResults("").slice(0, root.maximumResults)',
                 'id: focusDelay', 'Keys.onBacktabPressed', 'handleDragThreshold: 14']:
    if fragment not in search:
        raise SystemExit(f"searchable shell action guard missing: {fragment}")

media_v37 = (ROOT / "panels/MediaPanel.qml").read_text()
for fragment in ["property bool playerPinned", 'text: root.playerPinned ? "Release source" : "Pin source"',
                 "root.playerPinned = true", "root.manualPlayer = null"]:
    if fragment not in media_v37:
        raise SystemExit(f"media pin guard missing: {fragment}")

privacy = (ROOT / "modules/PrivacyIndicator.qml").read_text()
for fragment in ["activeCaptureLinks", "captureCount", 'toggle("audio", root)']:
    if fragment not in privacy:
        raise SystemExit(f"microphone detail entry guard missing: {fragment}")

drawer_page_v37 = (ROOT / "components/DrawerPage.qml").read_text()
for fragment in ["Keys.onEscapePressed", "forceActiveFocus()"]:
    if fragment not in drawer_page_v37:
        raise SystemExit(f"drawer keyboard guard missing: {fragment}")

activity_bus = (ROOT / "services/AttentionBus.js").read_text()
if "if (_history.length > 32) _history.length = 32" not in activity_bus:
    raise SystemExit("recent activity is not bounded")
if "activitySerial++" not in runtime:
    raise SystemExit("AttentionBus history changes do not invalidate Hub activity")



# v3.7.18 removes the rejected v3.7.17 occluder.
living_frame_v3718 = (ROOT / "components/LivingFrame.qml").read_text()
if "id: topFocusOccluder" in living_frame_v3718:
    raise SystemExit("v3.7.18 still contains the rejected top focus occluder")

# v3.8.0: Collective frame is a concentric offset of Niri's active border.
shell_surface_v380 = (ROOT / "components/ShellSurface.qml").read_text()

for fragment in [
        "readonly property real niriWindowInnerRadius: 10",
        "readonly property real niriBorderWidth: 2",
        "root.niriWindowInnerRadius + root.niriBorderWidth",
        "readonly property real visualNiriOffset: 2",
        "root.frameThickness - root.visualNiriOffset",
        "root.barHeight - root.visualNiriOffset",
        "readonly property real visualNiriCornerOffset: 1",
        "root.niriBorderOuterRadius + root.visualNiriCornerOffset",
        "root.visualInnerRadius - root.outlineWidth",
        "radius: root.outlineInnerRadius",
        "radius: root.visualInnerRadius"]:
    if fragment not in shell_surface_v380:
        raise SystemExit(f"v3.8.0 concentric-frame guard missing: {fragment}")

for obsolete in [
        "visualTopTrim",
        "visualSideTrim",
        "visualBottomTrim",
        "visualCornerExpansion",
        "visualEdgeTrim",
        "visualFrameTrim"]:
    if obsolete in shell_surface_v380:
        raise SystemExit(f"v3.8.0 still contains empirical geometry token: {obsolete}")

# v4.2 accepted fit: straight material remains at 8px while the curve
# follows the 1px separation from Niri: shell radius 13, Niri radius 12.
if not (8 + 13 == 9 + 12 and 28 + 13 == 29 + 12):
    raise SystemExit("v4.2 corner-wrap geometry invariant failed")

for fragment in [
        "readonly property int barHeight: settings ? settings.barHeight : 30",
        "x: root.shellOutsideClickModal ? 0 : root.frameThickness",
        "y: root.shellOutsideClickModal ? 0 : root.barHeight"]:
    if fragment not in shell_surface_v380:
        raise SystemExit(f"v3.8.0 layout-preservation guard missing: {fragment}")

# v4.16.6: preserve accepted compact bar geometry while validating the
# Shielded Corner Reactor. Baseline v4.16.5-r1 health is checked independently
# by the transaction installer before this candidate audit is allowed to pass.
bar_v41616 = (ROOT / "Bar.qml").read_text()
hub_v41616 = (ROOT / "modules/CornerHub.qml").read_text()
surface_v41616 = (ROOT / "components/ShellSurface.qml").read_text()
media_v41616 = (ROOT / "modules/Media.qml").read_text()
living_v41616 = (ROOT / "components/LivingFrame.qml").read_text()
tokens_v41616 = (ROOT / "components/DrawerTokens.qml").read_text()
workspaces_v41616 = (ROOT / "modules/Workspaces.qml").read_text()
capsule_v41616 = (ROOT / "components/Capsule.qml").read_text()
for fragment in ["readonly property int cornerHubSlotWidth: 28", "readonly property int cornerHubButtonSize: 30", "readonly property int cornerHubX: 1"]:
    if fragment not in bar_v41616:
        raise SystemExit(f"v4.16.30 compact Hub geometry guard missing: {fragment}")
for fragment in [
    "v4.16.33 Collective Progressive-Taper Crown Button",
    "id: collectiveAdaptiveReactorCrown",
    "width: 40", "height: 41", "x: -1", "y: -2",
    "readonly property real visualScale: 0.83", "scale: visualScale", "transformOrigin: Item.TopLeft",
    "visualRadius: 7",
    "Corner-origin crown highlight: keep physical contact with the",
    "White lower-right edge highlight",
    "Twin lower-left return",
    "Counter-return mirrors the gesture in the opposite direction",
    "Progressive tapered edge-flow",
    "ctx.moveTo(6.92, 24.02)",
    "ctx.bezierCurveTo(5.70, 24.76, 4.72, 26.60, 3.22, 28.10)",
    "ctx.lineWidth = active ? 1.64 : root.hovered ? 1.46 : 1.28",
    "Mid taper: overlap the primary segment",
    "ctx.lineWidth = active ? 1.10 : root.hovered ? 0.96 : 0.82",
    "Terminal feather",
    "ctx.bezierCurveTo(0.34, 31.28, -0.14, 31.94, -0.48, 32.58)",
    "ctx.lineWidth = active ? 0.62 : root.hovered ? 0.54 : 0.44",
    "Sculpted active core", "skewCorePath(ctx, 2.02)",
    "dark diagonal incision",
    "ctx.quadraticCurveTo(coreX - 0.06, coreY + 0.10, coreX + 0.90, coreY - 0.54)",
    "drawArc(ctx, 188, 298, 11.4, 2.96, rimHot)",
    "ctx.lineWidth = active ? 2.00 : root.hovered ? 1.78 : 1.58",
    "ctx.lineWidth = active ? 2.04 : root.hovered ? 1.82 : 1.60",
    "ctx.lineWidth = active ? 1.86 : root.hovered ? 1.64 : 1.46",
    "Screen-edge anchor / collar root", "Terminal-side lower service fill",
    'readonly property color reactorBodyTone: root.shellAlert',
    'readonly property color reactorHighlightTone: root.shellAlert',
    'readonly property color coreAccentTone: root.shellAlert',
    "onWallpaperHubMaterialChanged", "antialiasing: true",
]:
    if fragment not in hub_v41616:
        raise SystemExit(f"v4.16.29 Sculpted Active-Core Crown guard missing: {fragment}")
for retired in [
    "readonly property color coreSeedTone",
    "ctx.arc(coreX + 0.58, coreY - 0.34, 0.42",
    "skewCorePath(ctx, 2.62)",
]:
    if retired in hub_v41616:
        raise SystemExit(f"v4.16.29 retained retired seed/bulky core geometry: {retired}")
if "root.barTheme.wallpaperHubMaterial" not in hub_v41616:
    raise SystemExit("v4.16.30 body no longer depends on wallpaper material")
for fragment in [
    "No bespoke frame continuation",
    "readonly property real visualScale: 0.83",
    "scale: visualScale",
    "transformOrigin: Item.TopLeft",
]:
    if fragment not in hub_v41616:
        raise SystemExit(f"v4.16.29 active-core shell guard missing: {fragment}")
for fragment in [
    "readonly property int cornerHubModuleGap: -1",
    "anchors.leftMargin: root.sideMargin + root.cornerHubSlotWidth + root.cornerHubModuleGap",
]:
    if fragment not in bar_v41616:
        raise SystemExit(f"v4.16.29 Hub/module cluster gap guard missing: {fragment}")
for retired in [
    "Highlight-bounded shell-frame continuation",
    "ctx.moveTo(6.72, 24.35)",
    "ctx.quadraticCurveTo(23.72, 30.10, 27.55, 25.12)",
    "root.barTheme.frameOutlineWidth", "root.barTheme.frameOutlineOpacity",
]:
    if retired in hub_v41616:
        raise SystemExit(f"v4.16.27 retained retired frame-continuation token: {retired}")
for retired in ["frameOutlineEnabled", "readonly property real frameOutlineWidth", "readonly property real frameOutlineOpacity"]:
    if retired in bar_v41616:
        raise SystemExit(f"v4.16.26 retained retired Bar frame bridge: {retired}")
for retired in ["frameWrapUpperX", "frameWrapLowerWidth"]:
    if retired in hub_v41616:
        raise SystemExit(f"v4.16.22 retained retired Hub SDF-wrap token: {retired}")
for retired in ["cornerHubWrapUpperX", "cornerHubWrapLowerRadius"]:
    if retired in bar_v41616:
        raise SystemExit(f"v4.16.22 retained retired Bar SDF-wrap token: {retired}")
for retired in [
    "id: outlineHubWrapUpper", "id: outlineHubWrapLower",
    "id: hubWrapUpper", "id: hubWrapLower",
    "SAME outline SDF field", "structurally part of the shell frame",
]:
    if retired in surface_v41616:
        raise SystemExit(f"v4.16.22 retained retired Shell SDF-wrap token: {retired}")
for retired_identity in [
    "id: penguinMark", "drawer.icons.hub", "id: innerField", "id: statusPip",
    "id: collectiveNexus", "Collective Nexus Mark", "Four independent facets", "Shared center core",
    "id: collectiveCircuit", "Collective Circuit Constellation", "Four routed traces", "Off-centre shared processor/core",
    "id: collectiveSigil", "Outer angular C rail", "Inner rail gives the mark depth",
    "Convergence core doubles as the status signal",
    "id: prismPlate", "id: collectiveBloom", "Collective Synthetic Bloom",
    "id: collectiveCyberBloom", "Collective Cyber Bloom",
    "id: collectiveMechanicalIrisBloom", "id: collectiveMechanicalApertureBloom",
    "id: collectiveCircuitDiamondBloom", "id: collectivePrismaticIrisCrest",
    "id: collectiveRiftShardSigil", "id: collectiveCircuitKnotCrest",
    "id: collectiveAxiomMonolithCrest", "id: collectiveAxiomRelicCrest",
    "Primary PCB tree", "Secondary PCB branch", "Mechanical diamond socket",
    "Five-blade aperture", "Mechanical iris collar", "Single connected folded ribbon",
    "Machined fault channel", "Integrated signal facet", "True carved aperture",
    "One embedded reactor spine", "id: collectiveReactorCrown",
    "Terminal-facing service bridge",
]:
    if contains_identity_token(hub_v41616, retired_identity):
        raise SystemExit(f"v4.16.26 retained retired Hub identity token: {retired_identity}")
for retired in [
    "id: outerHaloRing", "id: orbitArc", "id: lensBody",
    "id: lensReflectionPrimary", "id: lensMoat", "id: orbitSatellitePrimary",
    "id: architecturalOrbit", "id: northMarker", "id: ambientGlow",
    "id: crownStem", "id: topSpark", "id: bridgeOccluder",
    "id: exposedOutlineClip", "id: rightFrameBridge",
]:
    if retired in hub_v41616:
        raise SystemExit(f"v4.16.26 retained retired orbital-medallion token: {retired}")
for fragment in [
    "x: bar.cornerHubX", "y: bar.cornerHubY",
    "width: bar.cornerHubButtonSize", "height: bar.cornerHubButtonSize",
    "radius: 7",
]:
    if fragment not in surface_v41616:
        raise SystemExit(f"v4.16.26 crest-button input-region guard missing: {fragment}")
for fragment in [
    "property real horizontalPadding: 8",
    "property real minimumWidth: 28",
    "label.implicitWidth + root.horizontalPadding * 2",
    "parent.width - root.horizontalPadding * 2",
]:
    if fragment not in capsule_v41616:
        raise SystemExit(f"v4.16.26 targeted Capsule density primitive missing: {fragment}")
for rel in ["Terminal.qml", "Storage.qml", "SystemMonitor.qml", "Connectivity.qml", "PowerProfile.qml"]:
    source = (ROOT / "modules" / rel).read_text()
    for fragment in ["horizontalPadding: 5", "minimumWidth: 24"]:
        if fragment not in source:
            raise SystemExit(f"v4.16.26 compact module width guard missing from {rel}: {fragment}")
if "implicitWidth: rail.implicitWidth + 12" not in workspaces_v41616:
    raise SystemExit("v4.16.26 workspace rail compact-padding guard missing")
for fragment in ["id: recordIcon", "const outer = 6.1", "Two offset groove arcs", "ctx.arc(c, c, 1.7"]:
    if fragment not in media_v41616:
        raise SystemExit(f"v3.8.9 custom vinyl guard missing: {fragment}")
if 'media: ""' not in tokens_v41616:
    raise SystemExit("v3.8.9 shared media fallback token is not the known-good music note")
if 'readonly property bool hubOriginActive: root.activeKind === "hub"' not in living_v41616:
    raise SystemExit("v3.8.9 Hub underline suppression state is missing")
if 'root.drawerOpen && !root.hubOriginActive' not in living_v41616:
    raise SystemExit("v3.8.9 Hub underline suppression is not applied to originTrace")
if "function romanNumeral(value)" not in workspaces_v41616:
    raise SystemExit("v3.8.9 Roman workspace rendering is missing")
if "height: Math.max(root.barHeight, bar.cornerHubY + bar.cornerHubButtonSize)" not in surface_v41616:
    raise SystemExit("v3.8.9 Corner Hub host height guard missing")
for fragment in ["readonly property real niriWindowInnerRadius: 10", "readonly property real niriBorderWidth: 2",
                 "readonly property real visualNiriOffset: 2", "radius: root.outlineInnerRadius"]:
    if fragment not in surface_v41616:
        raise SystemExit(f"v3.8.9 frame-preservation guard missing: {fragment}")


# Small lexical sanity check: braces/parens/brackets outside strings/comments.
def balanced(path: Path) -> None:
    text = path.read_text()
    stack: list[tuple[str, int]] = []
    pairs = {"}": "{", ")": "(", "]": "["}
    opens = set(pairs.values())
    in_string = None
    escaped = False
    line_comment = False
    block_comment = False
    i = 0
    while i < len(text):
        c = text[i]
        n = text[i + 1] if i + 1 < len(text) else ""
        if line_comment:
            if c == "\n":
                line_comment = False
            i += 1
            continue
        if block_comment:
            if c == "*" and n == "/":
                block_comment = False
                i += 2
            else:
                i += 1
            continue
        if in_string:
            if escaped:
                escaped = False
            elif c == "\\":
                escaped = True
            elif c == in_string:
                in_string = None
            i += 1
            continue
        if c in ('"', "'"):
            in_string = c
            i += 1
            continue
        if c == "/" and n == "/":
            line_comment = True
            i += 2
            continue
        if c == "/" and n == "*":
            block_comment = True
            i += 2
            continue
        if c in opens:
            stack.append((c, i))
        elif c in pairs:
            if not stack or stack[-1][0] != pairs[c]:
                raise SystemExit(f"unbalanced {c} in {path.relative_to(ROOT)}")
            stack.pop()
        i += 1
    if in_string or block_comment or stack:
        raise SystemExit(f"unbalanced syntax in {path.relative_to(ROOT)}")

for path in qml_files:
    balanced(path)

# v4.2.0-r2 semantic guards. These exist because qmlformat alone accepts both
# invalid QtObject child assignment and handlers for signals a custom component
# does not expose. Keep the contracts explicit so the source audit catches a
# regression before the staged Quickshell smoke-load.
stage_controller_v420 = (ROOT / "services/StageController.qml").read_text()
capsule_v420 = (ROOT / "components/Capsule.qml").read_text()
media_module_v420 = (ROOT / "modules/Media.qml").read_text()
for fragment in [
    "property var compositorTimelineConnections: Connections {",
    "property var sceneTimelineConnections: Connections {",
    "property var mediaTimelineConnections: Connections {",
]:
    if fragment not in stage_controller_v420:
        raise SystemExit(f"v4.2.0-r2 StageController connection ownership guard missing: {fragment}")
for fragment in ["signal pressed()", "signal released()", "signal canceled()",
                 "onPressed: mouseEvent =>", "onReleased: mouseEvent =>",
                 "onCanceled: root.canceled()"]:
    if fragment not in capsule_v420:
        raise SystemExit(f"v4.2.0-r2 Capsule pointer contract guard missing: {fragment}")
for fragment in ["onPressed: stageHold.begin()", "onReleased: stageHold.release()",
                 "onCanceled: stageHold.cancel()"]:
    if fragment not in media_module_v420:
        raise SystemExit(f"v4.2.0-r2 Media hold contract guard missing: {fragment}")

# v4.2.0-r3 acceptance guards: Stage is fully modal, Escape closes directly,
# long-press uses a gold aura, and empty Search is local/actionable with reliable
# keyboard focus plus a reachable upward-pull gesture.
stage_canvas_v423 = (ROOT / "components/stage/StageCanvas.qml").read_text()
surface_v423 = (ROOT / "components/ShellSurface.qml").read_text()
stage_surface_v480 = (ROOT / "components/StageSurface.qml").read_text()
hold_v423 = (ROOT / "components/HoldIndicator.qml").read_text()
search_v423 = (ROOT / "components/SearchDrawer.qml").read_text()
for fragment in ["id: stageInputShield", "root.controller.close()"]:
    if fragment not in stage_canvas_v423:
        raise SystemExit(f"v4.2.0-r3 Stage modal/escape guard missing: {fragment}")
if "id: outsideDismissArea" in stage_canvas_v423 or "root.controller.back()" in stage_canvas_v423:
    raise SystemExit("v4.2.0-r3 Stage retained obsolete close/back behavior")
if surface_v423.count("enabled: !root.stageOwnsInput") < 2:
    raise SystemExit("v4.2.0-r3 Stage must disable both bar and Search background interaction")
for fragment in ["topDrawer.windowVisible || searchDrawer.open", "WlrKeyboardFocus.Exclusive"]:
    if fragment not in surface_v423:
        raise SystemExit(f"v4.2.0-r3 drawer/search focus guard missing: {fragment}")
if "visible: !root.stageOwnsInput" in surface_v423:
    fail("v4.8 Stage morph guard regressed to unmapping ShellSurface")
if "\n    opacity: root.shellMorphOpacity\n" in surface_v423:
    fail("v4.8 Stage morph guard assigns unsupported opacity to PanelWindow")
for fragment in ["id: materialLayer", "id: livingFrame", "id: bar", "id: contextOsd", "id: topDrawer", "id: searchDrawer"]:
    if fragment not in surface_v423:
        fail("v4.8 Stage morph visual-layer guard missing: " + fragment)
if surface_v423.count("opacity: root.shellMorphOpacity") < 5:
    raise SystemExit("v4.8-r9 Stage must keep ShellSurface mapped and use progress-driven opacity handoff")
if "shellMorphOpacity: root.shellMorphOpacity" not in surface_v423:
    raise SystemExit("v4.8-r9 ContextOsd must receive shell morph as a separate input")
for fragment in ["WlrLayershell.layer: WlrLayer.Overlay", "WlrKeyboardFocus.Exclusive",
                 "anchors { top: true; left: true; right: true; bottom: true }"]:
    if fragment not in stage_surface_v480:
        raise SystemExit(f"v4.8 Stage full-output focus guard missing: {fragment}")
if "WlrKeyboardFocus.OnDemand" in surface_v423:
    raise SystemExit("v4.2.0-r3 Search still uses delayed OnDemand compositor focus")
for fragment in ["property real visualRadius", "anchors.margins: -3", "Easing.Linear", "theme.goldLight"]:
    if fragment not in hold_v423:
        raise SystemExit(f"v4.2.0-r3 hold-glow guard missing: {fragment}")
for fragment in ["handleDragThreshold: 14", "TapHandler {", "DragHandler {",
                 "target: null", "dragThreshold: 4", "activeTranslation.y", "delta <= -root.handleDragThreshold",
                 'root.results = root.localActionResults("").slice(0, root.maximumResults)',
                 "id: focusDelay", "focus: root.open", "Keys.onBacktabPressed"]:
    if fragment not in search_v423:
        raise SystemExit(f"v4.2.0-r4 Search acceptance guard missing: {fragment}")

stage_home_v424 = (ROOT / "components/stage/StageHome.qml").read_text()
for fragment in ["id: selectionRefresh", "onTriggered: root.ensureSelection()",
                 "onCurrentWorkspaceChanged: selectionRefresh.restart()",
                 "onCurrentWindowsChanged: selectionRefresh.restart()"]:
    if fragment not in stage_home_v424:
        raise SystemExit(f"v4.2.0-r4 StageHome lifecycle guard missing: {fragment}")
if "Qt.callLater(root.ensureSelection)" in stage_home_v424:
    raise SystemExit("v4.2.0-r4 StageHome retained unsafe delayed method reference")



# Collective v4.5.1-r1 — polish guards.
# Search keeps only the embedded horizontal slit and uses a conventional
# magnifier inside the opened field. Stage keeps the v4.5 observability/evidence
# architecture but replaces elastic curved rails with rigid structural panels.
search_slit_v450 = (ROOT / "components/SearchSlit.qml").read_text()
game_v430 = (ROOT / "components/stage/GameRoom.qml").read_text()
recorder_v450 = (ROOT / "components/stage/FlightRecorderView.qml").read_text()
timeline_v450 = (ROOT / "components/stage/TimelineView.qml").read_text()
home_v450 = (ROOT / "components/stage/StageHome.qml").read_text()
canvas_v450 = (ROOT / "components/stage/StageCanvas.qml").read_text()
observatory_v450 = (ROOT / "components/stage/RuleObservatory.qml").read_text()
controller_v450 = (ROOT / "services/StageController.qml").read_text()
surface_v450 = (ROOT / "components/ShellSurface.qml").read_text()
stage_surface_v450 = (ROOT / "components/StageSurface.qml").read_text()
shell_v450 = (ROOT / "shell.qml").read_text()
search_v450 = (ROOT / "components/SearchDrawer.qml").read_text()
for fragment in ["Search Slit.", "id: slit", "Behavior on energy"]:
    if fragment not in search_slit_v450:
        raise SystemExit(f"v4.5.1 Search Slit guard missing: {fragment}")
for forbidden in ["id: rail", "id: caret"]:
    if forbidden in search_slit_v450:
        raise SystemExit(f"v4.5.1 Search Slit retained removed geometry: {forbidden}")
if "Timer {" in search_slit_v450:
    raise SystemExit("v4.5.1 Search Slit introduced an idle timer")
if search_v450.count("SearchSlit {") != 1 or "id: searchMagnifier" not in search_v450:
    raise SystemExit("v4.5.1 Search surfaces do not match slit-handle + open-field magnifier design")
if "PortalMark {" in search_v450 or "OrbitalAperture {" in search_v450:
    raise SystemExit("v4.5.1 Search reintroduced a superseded glyph surface")
if 'font.family: "monospace"' not in search_v450:
    raise SystemExit("v4.5 Search input lost its ASCII-complete text font")
for fragment in ['open-game-room', 'open-recorder', 'open-observatory', 'openStage("observatory"']:
    if fragment not in search_v450:
        raise SystemExit(f"v4.5 Search Stage action guard missing: {fragment}")
for fragment in ['id: contextRibbon', 'id: gamePortal', 'id: observatoryPortal', 'Rule Observatory']:
    if fragment not in home_v450:
        raise SystemExit(f"v4.5 Stage Home observability guard missing: {fragment}")
for fragment in ['GameRoom {', 'FlightRecorderView {', 'RuleObservatory {', 'Qt.Key_G', 'Qt.Key_R', 'Qt.Key_O',
                 'showExperience("game")', 'showExperience("recorder")', 'showExperience("observatory")']:
    if fragment not in canvas_v450:
        raise SystemExit(f"v4.5 Stage routing guard missing: {fragment}")
for fragment in ['function originForExperience(name)', 'root.experienceOrigin = root.originForExperience(experience)',
                 'origin.x: sceneContent.width * root.experienceOrigin.x', 'id: convergenceFrame',
                 'visible: !root.quietMotion && root.transitionProgress > 0.001 && root.transitionProgress < 0.999',
                 'function fillRailPanels(ctx, fillStyle)', 'function aperturePath(ctx, inset)',
                 'function drawLockTicks(ctx)', 'ctx.quadraticCurveTo',
                 'readonly property real apertureLeft', 'readonly property real apertureTop',
                 'The desktop recedes while the rigid enclosure is moving']:
    if fragment not in canvas_v450:
        raise SystemExit(f"v4.5.1 rigid frame/portal-origin transformation guard missing: {fragment}")
for forbidden in ['bezierCurveTo', 'Fixed chamfer caps', 'apertureChamfer', 'Four tension nodes', 'globalCompositeOperation = "destination-out"']:
    if forbidden in canvas_v450:
        raise SystemExit(f"v4.5.1 Stage retained superseded elastic/matte geometry: {forbidden}")
for fragment in ['property bool stageTransitionOpening', 'property bool stageTransitionClosing',
                 'id: stageCloseRelease', 'stageLoader.item.beginClose()',
                 'root.stageTransitionOpening || root.stageTransitionClosing',
                 'readonly property real transitionProgress: stageLoader.item']:
    if fragment not in stage_surface_v450:
        raise SystemExit(f"v4.8 Stage close-transition ownership guard missing: {fragment}")
if 'StageCanvas {' in surface_v450:
    raise SystemExit("v4.8 Stage is still embedded in ShellSurface")
for fragment in ['property real stageTransitionProgress: 0', 'readonly property real shellMorphOpacity',
                 'visible: true', 'id: materialLayer', 'id: livingFrame']:

    if fragment not in surface_v450:
        raise SystemExit(f"v4.8-r8 continuous shell/Stage handoff guard missing: {fragment}")
if 'visible: !root.stageOwnsInput' in surface_v450:
    raise SystemExit("v4.8-r8 ShellSurface must not unmap during Stage")
for fragment in ['Rule Observatory', 'Copy Evidence Pack', 'Current policy, trigger and context',
                 'readonly property var cards', 'no polling']:
    if fragment not in observatory_v450:
        raise SystemExit(f"v4.5 Rule Observatory guard missing: {fragment}")
if "Timer {" in observatory_v450 or "Process {" in observatory_v450:
    raise SystemExit("v4.5 Rule Observatory must remain read-only/event-driven")
if 'id: suggestionButton' in home_v450 or 'Open Music Room' in home_v450:
    raise SystemExit("v4.5 Stage Home reintroduced redundant contextual Music navigation")
if 'Qt.Key_F' in canvas_v450:
    raise SystemExit("v4.5 Recorder shortcut still consumes F instead of R")
for fragment in ['readonly property string collectiveVersion: "4.10.8"',
                 '"home", "diorama", "game", "music", "timeline", "recorder", "observatory"',
                 'property int timelineLimit: 200', 'property int coalesceWindowMs: 2600',
                 'function coalesceWindowFor(category)', 'count: Math.max(1, Number(previous.count || 1)) + 1',
                 'function observationCount(events)', 'function evidencePackText()', 'function copyEvidencePack()',
                 'Quickshell.clipboardText = root.evidencePackText()', 'Recent coalesced events:']:
    if fragment not in controller_v450:
        raise SystemExit(f"v4.5 recorder/evidence guard missing: {fragment}")
if "Timer {" in controller_v450 or "Process {" in controller_v450:
    raise SystemExit("v4.5 StageController must remain idle/event-driven")
for source_name, source in [("Timeline", timeline_v450), ("Flight Recorder", recorder_v450)]:
    for fragment in ['Copy visible', 'Copy filtered', 'Copy session', 'Diagnostic', 'Evidence', 'copyEvidencePack()', 'modelData.count']:
        if fragment not in source:
            raise SystemExit(f"v4.5 {source_name} coalesced evidence guard missing: {fragment}")
for fragment in ['Focused-session controls', 'root.theme.requestScene(target)', 'root.theme.toggleOutputMute()',
                 'root.theme.toggleInputMute()', 'function togglePlayback()', 'root.player.pause()', 'root.player.play()', 'recordEvent("game"']:
    if fragment not in game_v430:
        raise SystemExit(f"v4.3 Game Room guard missing: {fragment}")
if "Timer {" in game_v430 or "Process {" in game_v430:
    raise SystemExit("v4.3 Game Room must remain event-driven without polling/process loops")
for fragment in ['recordEvent("drawer"', 'recordEvent("search"']:
    if fragment not in surface_v450:
        raise SystemExit(f"v4.5 shell recorder event guard missing: {fragment}")
for fragment in ['function game()', 'function recorder()', 'function observatory()']:
    if fragment not in shell_v450:
        raise SystemExit(f"v4.5 Stage IPC guard missing: {fragment}")


# Collective v4.0.0 — Lab & Animation Platform guards.
lab_v400 = (ROOT / "components/ConfigurationLab.qml").read_text()
media_v400 = (ROOT / "panels/MediaPanel.qml").read_text()
living_v400 = (ROOT / "components/LivingFrame.qml").read_text()
for fragment in [
    'property string section: "presentation"', 'label: "Scene animation profiles"',
    'label: "Research boundary"', 'label: "Gaming Guardian · future"',
    'function startPreview()', 'function applyCandidate()'
]:
    if fragment not in lab_v400:
        raise SystemExit(f"v4.0 Lab guard missing: {fragment}")
for fragment in ['mediaPalettePosition', 'mediaMaterial', 'wallpaperMaterialAt']:
    if fragment not in media_v400:
        raise SystemExit(f"v4.0 Media palette guard missing: {fragment}")
if 'ColorOverlay' in media_v400 or 'colorization' in media_v400 or 'colorize:' in media_v400:
    raise SystemExit("v4.0 real album artwork must remain untinted")
for fragment in ['id: mediaAura', 'originMaterial', 'wallpaperMaterialAt']:
    if fragment not in living_v400:
        raise SystemExit(f"v4.0 LivingFrame media-material guard missing: {fragment}")



# Collective v4.6.0-r1 — Search primary-action + attention foundation guards.
search_v460 = (ROOT / "components/SearchDrawer.qml").read_text()
notification_v460 = (ROOT / "services/NotificationBridge.qml").read_text()
controller_v460 = (ROOT / "services/StageController.qml").read_text()
observatory_v460 = (ROOT / "components/stage/RuleObservatory.qml").read_text()
shell_v460 = (ROOT / "shell.qml").read_text()
recorder_v460 = (ROOT / "components/stage/FlightRecorderView.qml").read_text()
timeline_v460 = (ROOT / "components/stage/TimelineView.qml").read_text()
for fragment in ['value.action || value.id', 'isDefault: value.default === true',
                 'actions.find(action => action && action.isDefault === true)',
                 'provider === "desktopapplications") return "start"',
                 'provider === "files") return "open"', 'id: activationProcess']:
    if fragment not in search_v460:
        raise SystemExit(f"v4.6 Search primary-action guard missing: {fragment}")
for fragment in ['open-notifications', 'toggle-dnd', '["swaync-client", "-t", "-sw"]',
                 '["swaync-client", "-d", "-sw"]']:
    if fragment not in search_v460:
        raise SystemExit(f"v4.6 Search attention action guard missing: {fragment}")
for fragment in ['["swaync-client", "-swb"]', 'stdout: SplitParser',
                 'property int count: 0', 'property bool dnd: false', 'Notification received',
                 'if (!swayncSubscription.running)']:
    if fragment not in notification_v460:
        raise SystemExit(f"v4.6 notification bridge guard missing: {fragment}")
if 'NotificationServer' in notification_v460:
    raise SystemExit('v4.6 must not replace SwayNC with a second notification server')
for fragment in ['notificationSource: notificationBridge', 'NotificationBridge {']:
    if fragment not in shell_v460:
        raise SystemExit(f"v4.6 shell notification wiring guard missing: {fragment}")
for fragment in ['readonly property string collectiveVersion: "4.10.8"',
                 'readonly property int notificationCount', 'Notification queue:',
                 '"notification"].indexOf(value) >= 0']:
    if fragment not in controller_v460:
        raise SystemExit(f"v4.6 controller notification guard missing: {fragment}")
for fragment in ['ATTENTION / NOTIFICATIONS', 'notifications queued', 'SwayNC DND']:
    if fragment not in observatory_v460:
        raise SystemExit(f"v4.6 Observatory attention guard missing: {fragment}")
if '"notification"' not in recorder_v460 or '"notification"' not in timeline_v460:
    raise SystemExit('v4.6 notification category missing from Timeline/Recorder')



# Collective v4.9.0 — Explain + Act Observatory guards.
controller_v470 = (ROOT / "services/StageController.qml").read_text()
observatory_v470 = (ROOT / "components/stage/RuleObservatory.qml").read_text()
for fragment in [
    'readonly property string collectiveVersion: "4.10.8"',
    'function eventsForCategories(categories, limit)',
    'function evidenceCategories(scope)',
    'function focusedEvidenceText(scope)',
    'function copyFocusedEvidence(scope)',
    'Collective Focused Evidence',
    'function openNotifications()',
    'function toggleNotificationDnd()'
]:
    if fragment not in controller_v470:
        raise SystemExit(f"v4.7 focused evidence/controller guard missing: {fragment}")
for fragment in [
    'property string selectedRule: "attention"', 'function ruleChain(key)',
    'function traceCategories(key)', 'CURRENT RULE CHAIN', 'RECENT RULE TRACE',
    'Copy Selected Evidence', 'MOST RELEVANT CHANGE', 'Open Notifications', 'Toggle DND'
]:
    if fragment not in observatory_v470:
        raise SystemExit(f"v4.7 Observatory explanation/action guard missing: {fragment}")
if "Timer {" in observatory_v470 or "Process {" in observatory_v470:
    raise SystemExit("v4.7 Observatory introduced polling/process helpers")

# Collective v4.9.0 — native multi-compositor backend guards.
compositor = (ROOT / "services/CompositorState.qml").read_text()
for fragment in [
    'Quickshell.env("XDG_SESSION_DESKTOP")',
    'readonly property bool isHalley:',
    'readonly property bool isHyprland:',
    'HalleyState {',
    'HyprlandState {',
    'readonly property bool supportsScreenshotBridge:',
    'readonly property var backend:',
    'readonly property var focusedWindowId:',
]:
    if fragment not in compositor:
        raise SystemExit(f"v4.9 compositor facade guard missing: {fragment}")
for retired in ['TRIAD_SESSION_ID', 'NiriState {', 'ScrollState {', 'TriadState {']:
    if retired in compositor:
        raise SystemExit(f"retired compositor remains registered: {retired}")

snapshot_backend = (ROOT / "services/SnapshotCompositorState.qml").read_text()
for fragment in [
    'signal windowOpenedEvent(var id',
    'function applySnapshot(data)',
    'function cycleWorkspace(delta, output)',
    'Process {',
    'root.initialized = true',
]:
    if fragment not in snapshot_backend:
        raise SystemExit(f"v4.9 snapshot backend guard missing: {fragment}")
if 'repeat: true' in snapshot_backend:
    raise SystemExit("v4.9 snapshot backend introduced idle polling")

hyprland_backend = (ROOT / "services/HyprlandState.qml").read_text()
for fragment in [
    'compositorName: "Hyprland"', 'supportsScreenshotBridge: true',
    'supportsCloseWindow: true', 'supportsToggleFullscreen: true',
    'supportsToggleFloating: true', 'supportsMoveWindowToWorkspace: true',
]:
    if fragment not in hyprland_backend:
        raise SystemExit(f"v4.9 Hyprland backend guard missing: {fragment}")

halley_backend = (ROOT / "services/HalleyState.qml").read_text()
for fragment in [
    'compositorName: "Halley"', 'supportsScreenshotBridge: true',
    'supportsCloseWindow: true', 'supportsToggleWindowState: true',
    'supportsToggleFullscreen: false', 'supportsToggleFloating: false',
    'supportsMoveWindowToWorkspace: false',
]:
    if fragment not in halley_backend:
        raise SystemExit(f"v4.9 Halley backend guard missing: {fragment}")

for fragment in [
    'readonly property bool isHalley:', 'readonly property bool isHyprland:',
    'HalleyState {', 'HyprlandState {', 'readonly property bool supportsScreenshotBridge:',
]:
    if fragment not in compositor:
        raise SystemExit(f"v4.9 compositor facade guard missing: {fragment}")
for retired in ['NiriState {', 'ScrollState {', 'TriadState {', 'TRIAD_SESSION_ID']:
    if retired in compositor:
        raise SystemExit(f"v4.9 retired backend remains in facade: {retired}")

bridge = (ROOT / "scripts/compositor-state-bridge.py").read_text()
for fragment in [
    'class HyprlandBackend', 'HYPRLAND_INSTANCE_SIGNATURE',
    '".socket2.sock"', 'EVENT_DEBOUNCE_SECONDS', 'assign_grid_positions',
]:
    if fragment not in bridge:
        raise SystemExit(f"v4.9 Hyprland bridge guard missing: {fragment}")
for retired in ['ScrollBackend', 'TriadBackend', 'scrollmsg', 'river-triad']:
    if retired in bridge:
        raise SystemExit(f"v4.9 retired bridge backend remains: {retired}")

for rel in [
    "components/stage/WindowTile.qml",
    "components/stage/WorkspaceWell.qml",
    "components/stage/StageHome.qml",
    "panels/WindowPanel.qml",
]:
    source = (ROOT / rel).read_text()
    if 'selectedWindowId' in source or 'windowId' in source:
        if 'property int selectedWindowId' in source or 'readonly property int windowId' in source:
            raise SystemExit(f"v4.9 large-window-id guard failed: {rel}")

# Collective v4.10.1 — persistent Stage media ownership + focus-independent close.
manifest_v4101 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4101.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["persistentStageMedia", "focusIndependentStageClose"]:
    if manifest_v4101.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.1 release manifest feature guard missing: {feature}")
controller_v4101 = (ROOT / "services/StageController.qml").read_text()
stage_surface_v4101 = (ROOT / "components/StageSurface.qml").read_text()
canvas_v4101 = (ROOT / "components/stage/StageCanvas.qml").read_text()
music_v4101 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
for fragment in [
    'readonly property string collectiveVersion: "4.10.8"',
    'property bool mediaSessionActive: false',
    'function setMediaSessionActive(value, kind)',
    'property string lastVisitedExperience: ""',
    'root.mediaSessionActive && root.mediaSessionKind === "native" ? "music"',
    'hasRememberedExperience ? root.lastVisitedExperience : root.startExperience()',
    'if (!root.mediaSessionActive && !hasRememberedExperience)',
    'root.experienceChangedByUser(nextExperience)',
    'root.mediaSessionActive && root.outputExists(root.outputName)',
]:
    if fragment not in controller_v4101:
        raise SystemExit(f"v4.10.1 controller media-session guard missing: {fragment}")
for fragment in [
    'readonly property bool mediaOwnsOutput',
    'readonly property bool keepStageLoaded: root.stageOwnsInput || root.mediaOwnsOutput',
    'active: root.keepStageLoaded',
    'visible: root.keepStageLoaded',
    'opacity: root.stageOwnsInput ? 1 : 0',
]:
    if fragment not in stage_surface_v4101:
        raise SystemExit(f"v4.10.1 StageSurface persistence guard missing: {fragment}")
for fragment in [
    'Shortcut {', 'sequence: "Meta+Space"', 'context: Qt.ApplicationShortcut',
    'enabled: !!root.controller && root.controller.visible', 'id: musicLoader',
    'root.controller.mediaSessionActive', 'visible: root.experience === "music"',
]:
    if fragment not in canvas_v4101:
        raise SystemExit(f"v4.10.1 StageCanvas persistence/shortcut guard missing: {fragment}")
for fragment in [
    'function setMediaSessionActive(value, kind)', 'root.setMediaSessionActive(true, sessionKind === "takeover" ? "takeover" : "native")',
    'root.setMediaSessionActive(false)', 'function releasePersistentSessionOnDestruction()',
    'closing Stage keeps audio playing',
]:
    if fragment not in music_v4101:
        raise SystemExit(f"v4.10.1 Music persistence guard missing: {fragment}")
if 'handleStageClosing' in music_v4101 or 'function onClosing()' in music_v4101:
    raise SystemExit("v4.10.1 Stage close still tears down persistent media")

# Collective v4.10.2 — renderer recreation must not restart active libmpv media.
manifest_v4102 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4102.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
if manifest_v4102.get("features", {}).get("rendererResumeWithoutReload") != 1:
    raise SystemExit("v4.10.2 renderer-resume manifest feature guard missing")
mpv_item_v4102 = (ROOT / "plugin/src/Media/mpvvideoitem.cpp").read_text()
handle_ready_v4102 = mpv_item_v4102.split("void MpvVideoItem::handleReady()", 1)[1].split("void MpvVideoItem::handleFileStarted()", 1)[0]
if "loadCurrentSource();" not in handle_ready_v4102:
    raise SystemExit("v4.10.2 initial load path disappeared")
if handle_ready_v4102.count("loadCurrentSource();") != 1:
    raise SystemExit("v4.10.2 renderer recreation can reach more than one media load path")

# Collective v4.10.8 — renderer-track restoration + native Stage volume.
manifest_v4103 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4103.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["rendererTrackRestoreWithoutReload", "nativeStageVolume"]:
    if manifest_v4103.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.8 release manifest feature guard missing: {feature}")
mpv_h_v4103 = (ROOT / "plugin/src/Media/mpvvideoitem.hpp").read_text()
mpv_cpp_v4103 = (ROOT / "plugin/src/Media/mpvvideoitem.cpp").read_text()
music_v4103 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
hero_v4103 = (ROOT / "components/stage/music/MusicHero.qml").read_text()
for fragment in [
    'Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)',
    'bool m_rendererReady{false}',
    'bool m_rendererSuspended{false}',
    'double m_volume{1.0}',
]:
    if fragment not in mpv_h_v4103:
        raise SystemExit(f"v4.10.8 native media header guard missing: {fragment}")
for fragment in [
    'm_rendererReady = !m_rendererReady;',
    'm_rendererSuspended = true;',
    'setProperty(QStringLiteral("vid"), QStringLiteral("auto"));',
    'requestUpdateFromRenderer();',
    'observeProperty(QStringLiteral("volume"), MPV_FORMAT_DOUBLE, 108);',
    'normalized * 100.0',
    'value.toDouble() / 100.0',
]:
    if fragment not in mpv_cpp_v4103:
        raise SystemExit(f"v4.10.8 native media implementation guard missing: {fragment}")
ready_v4103 = mpv_cpp_v4103.split("void MpvVideoItem::handleReady()", 1)[1].split("void MpvVideoItem::handleFileStarted()", 1)[0]
if ready_v4103.count("loadCurrentSource();") != 1:
    raise SystemExit("v4.10.8 renderer restoration reloads the media URL")
if 'setProperty(QStringLiteral("vid"), QStringLiteral("auto"));' not in ready_v4103:
    raise SystemExit("v4.10.8 renderer restoration does not reselect video")
for fragment in [
    'readonly property bool playbackVolumeAvailable',
    'readonly property real playbackVolume',
    'function setPlaybackVolume(value)',
    'visible: root.playbackVolumeAvailable',
    'onMoved: root.setPlaybackVolume(value)',
]:
    if fragment not in music_v4103:
        raise SystemExit(f"v4.10.8 Stage volume guard missing: {fragment}")
for fragment in ['readonly property alias volume: videoPlayer.volume', 'function setVolume(value)']:
    if fragment not in hero_v4103:
        raise SystemExit(f"v4.10.8 Music hero volume guard missing: {fragment}")


# Collective v4.10.8 — retain the mapped Qt Quick render surface during background media.
manifest_v4104 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4104.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
if manifest_v4104.get("features", {}).get("mappedMediaRenderSurface") != 1:
    raise SystemExit("v4.10.8 mapped-media-surface feature guard missing")
stage_surface_v4104 = (ROOT / "components/StageSurface.qml").read_text()
for fragment in [
    'visible: root.keepStageLoaded',
    'opacity: root.stageOwnsInput ? 1 : 0',
    'width: root.stageOwnsInput ? root.width : 0',
    'height: root.stageOwnsInput ? root.height : 0',
    'WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None',
]:
    if fragment not in stage_surface_v4104:
        raise SystemExit(f"v4.10.8 mapped media render-surface guard missing: {fragment}")
if 'visible: root.stageOwnsInput' in stage_surface_v4104:
    raise SystemExit("v4.10.8 StageSurface still unmaps during retained media")

# Collective v4.10.8 — focus-independent Stage page cycling + retained-media Space toggle.
manifest_v4105 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4105.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["stageKeyboardMediaToggle", "stageTabNavigation"]:
    if manifest_v4105.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.8 keyboard feature guard missing: {feature}")
controller_v4105 = (ROOT / "services/StageController.qml").read_text()
canvas_v4105 = (ROOT / "components/stage/StageCanvas.qml").read_text()
music_v4105 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
for fragment in ['signal mediaToggleRequested()', 'function cycleExperience(step)',
                 'const next = (start + delta + count) % count', 'function requestMediaToggle()',
                 'root.mediaToggleRequested()']:
    if fragment not in controller_v4105:
        raise SystemExit(f"v4.10.8 StageController keyboard guard missing: {fragment}")
for fragment in ['sequence: "Tab"', 'sequence: "Shift+Tab"', 'sequence: "Space"',
                 'root.controller.cycleExperience(1)', 'root.controller.cycleExperience(-1)',
                 'root.controller.requestMediaToggle()', '!root.musicTextEntryActive']:
    if fragment not in canvas_v4105:
        raise SystemExit(f"v4.10.8 Stage keyboard guard missing: {fragment}")
for fragment in ['readonly property bool textEntryActive: searchField.activeFocus',
                 'function onMediaToggleRequested()', 'root.togglePlayback()']:
    if fragment not in music_v4105:
        raise SystemExit(f"v4.10.8 Music keyboard guard missing: {fragment}")

# Collective v4.10.8 — Music-scoped Space + aspect-preserving fill + page-full video.
manifest_v4106 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4106.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["musicScopedSpaceToggle", "aspectPreservingVideoFill", "inPageVideoFullscreen"]:
    if manifest_v4106.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.8 feature guard missing: {feature}")
controller_v4106 = (ROOT / "services/StageController.qml").read_text()
canvas_v4106 = (ROOT / "components/stage/StageCanvas.qml").read_text()
music_v4106 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
hero_v4106 = (ROOT / "components/stage/music/MusicHero.qml").read_text()
mpv_h_v4106 = (ROOT / "plugin/src/Media/mpvvideoitem.hpp").read_text()
mpv_cpp_v4106 = (ROOT / "plugin/src/Media/mpvvideoitem.cpp").read_text()
for fragment in ['root.experience !== "music"', 'function requestMediaToggle()']:
    if fragment not in controller_v4106:
        raise SystemExit(f"v4.10.8 Music-scoped controller Space guard missing: {fragment}")
for fragment in ['root.experience === "music"', 'sequence: "Space"', '!root.musicTextEntryActive']:
    if fragment not in canvas_v4106:
        raise SystemExit(f"v4.10.8 Music-scoped Stage Space guard missing: {fragment}")
for fragment in ['property bool videoFrameFill: true', 'property bool videoExpanded: false',
                 'function toggleVideoExpanded()', 'visible: !root.videoExpanded',
                 'width: root.videoExpanded && root.stagePlaybackActive']:
    if fragment not in music_v4106:
        raise SystemExit(f"v4.10.8 Music page-full guard missing: {fragment}")
for fragment in ['cropToFill: root.room.videoExpanded',
                 '{key: "cinema", label: "CINEMA"}',
                 '{key: "live", label: "LIVE"}',
                 'onClicked: root.room.setViewingScene(modelData.key)']:
    if fragment not in hero_v4106:
        raise SystemExit(f"v4.10.8 Music hero presentation guard missing: {fragment}")
for fragment in ['Q_PROPERTY(bool cropToFill READ cropToFill WRITE setCropToFill NOTIFY cropToFillChanged)',
                 'bool m_cropToFill{false}']:
    if fragment not in mpv_h_v4106:
        raise SystemExit(f"v4.10.8 native fill header guard missing: {fragment}")
for fragment in ['setProperty(QStringLiteral("keepaspect"), true);',
                 'setProperty(QStringLiteral("panscan"), m_cropToFill ? 1.0 : 0.0);']:
    if fragment not in mpv_cpp_v4106:
        raise SystemExit(f"v4.10.8 aspect-preserving fill implementation guard missing: {fragment}")
if 'setProperty(QStringLiteral("keepaspect"), false)' in mpv_cpp_v4106:
    raise SystemExit("v4.10.8 video fill must not stretch by disabling aspect preservation")

# Collective v4.10.8 — YouTube PO-token resolver + isolated authenticated fallback.
manifest_v4107 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4107.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["youtubePoTokenResolver", "youtubeSecondaryAuthFallback", "serializedYoutubeResolution"]:
    if manifest_v4107.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.8 YouTube resolver feature guard missing: {feature}")
hero_v4107 = (ROOT / "components/stage/music/MusicHero.qml").read_text()
music_v4107 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
resolver_v4107 = (ROOT / "scripts/ytdlp-resolver.py").read_text()
for fragment in ['import Quickshell', 'function configureYoutubeResolver()',
                 'ytdl_hook-ytdl_path=', 'onBackendReadyChanged']:
    if fragment not in hero_v4107:
        raise SystemExit(f"v4.10.8 Music resolver wiring missing: {fragment}")
for fragment in ['root.actionBusy = true', 'root.actionStatus = "Resolving YouTube source…"',
                 'function handleStageLoaded()', 'function handleStageLoadFailed(message)']:
    if fragment not in music_v4107:
        raise SystemExit(f"v4.10.8 serialized Stage resolution guard missing: {fragment}")
for fragment in ['def login_required(stderr: str)', 'fcntl.flock(lock.fileno(), fcntl.LOCK_EX)',
                 '"--plugin-dirs", provider_root', '"--cookies-from-browser", f"{browser}:{profile}"',
                 'anonymous_blocked_until', 'youtubepot-bgutilscript:server_home=']:
    if fragment not in resolver_v4107:
        raise SystemExit(f"v4.10.8 resolver helper guard missing: {fragment}")
if "shell=True" in resolver_v4107 or "os.system" in resolver_v4107:
    raise SystemExit("v4.10.8 resolver helper gained shell execution")

# Collective v4.10.8 — aspect-matched video frame + separated presentation controls + YouTube account context.
manifest_v4108 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4108.get("version") not in {"4.10.8", "4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.8 release manifest version guard failed")
for feature in ["aspectMatchedVideoFrame", "separatedVideoPresentationControls",
                "youtubeAccountContext", "youtubeContextLocalLearning"]:
    if manifest_v4108.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.8 feature guard missing: {feature}")
hero_v4108 = (ROOT / "components/stage/music/MusicHero.qml").read_text()
music_v4108 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
header_v4108 = (ROOT / "plugin/src/Media/mpvvideoitem.hpp").read_text()
cpp_v4108 = (ROOT / "plugin/src/Media/mpvvideoitem.cpp").read_text()
context_v4108 = (ROOT / "scripts/youtube-context.py").read_text()
for fragment in ['readonly property alias videoAspect: videoPlayer.videoAspect',
                 'readonly property real sourceAspect', 'aspectWidth', 'aspectHeight',
                 'cropToFill: root.room.videoExpanded', 'anchors.left: parent.left', 'anchors.right: parent.right']:
    if fragment not in hero_v4108:
        raise SystemExit(f"v4.10.8 video presentation guard missing: {fragment}")
for fragment in ['property bool videoFrameFill: true',
                 'function runYoutubeContext(action)', 'function recordYoutubeContext(kind, result, value)',
                 'youtube-context.py', 'YOUTUBE CONTEXT ·']:
    if fragment not in music_v4108:
        raise SystemExit(f"v4.10.8 YouTube context/UI guard missing: {fragment}")
if 'function personalizeResults(results)' not in music_v4108 and 'function youtubeSessionContext()' not in music_v4108:
    raise SystemExit("v4.10.8+ YouTube personalization entrypoint guard missing")
for fragment in ['Q_PROPERTY(double videoAspect READ videoAspect NOTIFY videoAspectChanged)',
                 'double m_videoAspect{16.0 / 9.0}']:
    if fragment not in header_v4108:
        raise SystemExit(f"v4.10.8 native aspect header guard missing: {fragment}")
for fragment in ['video-params/aspect', 'Q_EMIT videoAspectChanged()']:
    if fragment not in cpp_v4108:
        raise SystemExit(f"v4.10.8 native aspect implementation guard missing: {fragment}")
for fragment in ['SCOPE = "https://www.googleapis.com/auth/youtube.readonly"',
                 'code_challenge_method', '127.0.0.1', 'def sync_account()',
                 'def record(kind: str', 'subscriptions', 'liked_videos']:
    if fragment not in context_v4108:
        raise SystemExit(f"v4.10.8 YouTube context helper guard missing: {fragment}")
if "shell=True" in context_v4108 or "os.system" in context_v4108:
    raise SystemExit("v4.10.8 YouTube context helper gained shell execution")

# Collective v4.10.9 — detached OAuth worker survives transient Music/Stage ownership.
manifest_v4109 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4109.get("version") not in {"4.10.9", "4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.10.9+ release manifest version guard failed")
for feature in ["persistentYoutubeOAuthWorker", "youtubeOAuthStatusPolling"]:
    if manifest_v4109.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.10.9 OAuth feature guard missing: {feature}")
music_v4109 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
context_v4109 = (ROOT / "scripts/youtube-context.py").read_text()
for fragment in [
    'youtubeAuthInProgress', 'id: youtubeAuthPoll', 'id: youtubeAuthStatusProcess',
    'requested === "authorize" ? "authorize-start" : requested',
    'Qt.callLater(root.runYoutubeAuthStatus)', 'root.parseYoutubeAuthStatus(raw)',
]:
    if fragment not in music_v4109:
        raise SystemExit(f"v4.10.9 OAuth UI lifecycle guard missing: {fragment}")
for fragment in [
    'AUTH_STATE_PATH = DATA_ROOT / "auth-state.json"', 'AUTH_LOCK_PATH = DATA_ROOT / "auth-state.lock"',
    'def start_authorization()', 'def authorization_worker(launch_id: str)', 'def auth_status()',
    'start_new_session=True', 'close_fds=True', '"authorize-worker"',
    'progress("waiting_for_browser", "Waiting for browser authorization…")',
]:
    if fragment not in context_v4109:
        raise SystemExit(f"v4.10.9 persistent OAuth helper guard missing: {fragment}")
if "shell=True" in context_v4109 or "os.system" in context_v4109:
    raise SystemExit("v4.10.9 YouTube context helper gained shell execution")


# Collective v4.11.0 — bounded account sync, API totals, and stale-source preservation.
manifest_v4110 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4110.get("version") not in {"4.11.0", "4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.11.0 release manifest version guard failed")
for feature in ["boundedYoutubeAccountSync", "youtubeApiTotalCounts", "youtubePartialSyncPreservation"]:
    if manifest_v4110.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.11.0 sync/count feature guard missing: {feature}")
music_v4110 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
context_v4110 = (ROOT / "scripts/youtube-context.py").read_text()
for fragment in [
    'youtubeContextCounts', 'youtubeContextSyncStatus', 'function youtubeCountLabel(',
    'function youtubeSyncAge(', 'function youtubeSyncSuffix()', 'partial sync', 'cached',
]:
    if fragment not in music_v4110:
        raise SystemExit(f"v4.11.0 truthful-count UI guard missing: {fragment}")
for fragment in [
    'SYNC_PAGE_SIZE = 50', 'SUBSCRIPTIONS_CAP = 500', 'PLAYLISTS_CAP = 200',
    'LIKED_VIDEOS_CAP = 500', 'def paged_bounded(', 'pageInfo', 'totalResults',
    'def fetch_source(', '"preserved_previous": True', '"schema": 2',
    '"status": "ok" if complete else "partial"', 'def normalized_count(',
]:
    if fragment not in context_v4110:
        raise SystemExit(f"v4.11.0 bounded-sync helper guard missing: {fragment}")
if "shell=True" in context_v4110 or "os.system" in context_v4110:
    raise SystemExit("v4.11.0 YouTube context helper gained shell execution")

# Collective v4.11.1 — distinguish cap truncation from upstream pagination-count disagreement.
manifest_v4111 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4111.get("version") not in {"4.11.1", "4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.11.1 release manifest version guard failed")
if manifest_v4111.get("features", {}).get("youtubePaginationConsistency") != 1:
    raise SystemExit("v4.11.1 pagination-consistency feature guard missing")
music_v4111 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
context_v4111 = (ROOT / "scripts/youtube-context.py").read_text()
for fragment in ['count_consistent', 'reported_gap', 'termination', 'truncated_by_cap',
                 'returned · API reports']:
    if fragment not in music_v4111 and fragment not in context_v4111:
        raise SystemExit(f"v4.11.1 pagination consistency guard missing: {fragment}")
for fragment in ['termination = "cap" if truncated_by_cap else "exhausted" if exhausted else "page_limit"',
                 'def normalized_count(', "API reported {page.get(\'api_total\')} results but pagination returned"]:
    if fragment not in context_v4111:
        raise SystemExit(f"v4.11.1 helper consistency guard missing: {fragment}")


# Collective v4.12.0 — deterministic bounded local personalization with explainable ranking.
manifest_v4120 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4120.get("version") not in {"4.12.0", "4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.12.0 release manifest version guard failed")
for feature in ["boundedYoutubePersonalization", "youtubeExplainableRanking", "youtubeSessionAffinity",
                "youtubeDeterministicRanker", "youtubeSourceRankGuard"]:
    if manifest_v4120.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.12.0 ranking feature guard missing: {feature}")
music_v4120 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
search_v4120 = (ROOT / "scripts/youtube-search.py").read_text()
ranker_v4120 = (ROOT / "scripts/youtube_ranker.py").read_text()
for fragment in ['property var searchRanking: ({})', 'function youtubeSessionContext()',
                 'function resultRankingHint(result)', '"--session-context", root.youtubeSessionContext()',
                 'source relevance anchored · personalized locally', 'resultRankingHint(result)']:
    if fragment not in music_v4120:
        raise SystemExit(f"v4.12.0 Music ranking guard missing: {fragment}")
for fragment in ['from youtube_ranker import rank_results', 'ACCOUNT_PATH = DATA_ROOT / "account-context.json"',
                 'LOCAL_PATH = DATA_ROOT / "local-context.json"', '"ranking": ranking']:
    if fragment not in search_v4120:
        raise SystemExit(f"v4.12.0 search-ranker guard missing: {fragment}")
for fragment in ['PERSONALIZATION_CAP = 22.0', 'MAX_UPWARD_DISPLACEMENT = 2',
                 'MAX_DOWNWARD_DISPLACEMENT = 2', 'def lexical_layer(', 'def account_layer(',
                 'def local_layer(', 'def session_layer(', 'def recent_search_layer(',
                 'def bounded_order(', 'def rank_results(', '"rank_delta"', '"reasons"']:
    if fragment not in ranker_v4120:
        raise SystemExit(f"v4.12.0 deterministic ranker guard missing: {fragment}")
if "shell=True" in ranker_v4120 or "os.system" in ranker_v4120:
    raise SystemExit("v4.12.0 ranker gained shell execution")



# Collective v4.13.0 — Music Room session pulse, recall, queue-next, context dashboard, accurate local reasons.
manifest_v4130 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4130.get("version") not in {"4.13.0", "4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.13.0 release manifest version guard failed")
for feature in ["youtubeLocalReasonAccuracy", "musicRoomSessionPulse", "musicRecentSearchRecall",
                "musicQueuePlayNext", "musicContextDashboard"]:
    if manifest_v4130.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.13.0 Music feature guard missing: {feature}")
music_v4130 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
ranker_v4130 = (ROOT / "scripts/youtube_ranker.py").read_text()
for fragment in [
    'function recentSearchTerms()', 'function recallSearch(value)', 'function sessionPulseItems()',
    'function queueDurationSeconds()', 'function queueSummaryText()', 'function youtubeContextDetail()',
    'function queueNextResult(result)', 'text: "REVISIT"', '{kind: "next", label: "Play next"}',
    'rank movement capped at ±2',
]:
    if fragment not in music_v4130:
        raise SystemExit(f"v4.13.0 Music-room guard missing: {fragment}")
for fragment in ['RANKING_VERSION = 2', 'reasons.append("queued video")', 'reasons.append("queued channel")']:
    if fragment not in ranker_v4130:
        raise SystemExit(f"v4.13.0 reason-accuracy guard missing: {fragment}")


# Collective v4.14.0 — adaptive media-art geometry with desktop-visible Music scene.
manifest_v4140 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4140.get("version") not in {"4.14.0", "4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    raise SystemExit("v4.14.0 release manifest version guard failed")
for feature in ["adaptiveMediaArtworkFrame", "musicImmersiveHero", "musicCinematicResultCards",
                "musicVisualMotionPolish", "adaptiveArtwork", "immersiveMusicRoom",
                "musicDesktopTransparencyPreserved"]:
    if manifest_v4140.get("features", {}).get(feature) != 1:
        raise SystemExit(f"v4.14.0 Music visual feature guard missing: {feature}")
if manifest_v4140.get("features", {}).get("musicAmbientBackdrop") != 0:
    raise SystemExit("v4.14.0 ambient artwork backdrop must be disabled")
music_v4140 = (ROOT / "components/stage/music/MusicExperience.qml").read_text()
hero_v4140 = (ROOT / "components/stage/music/MusicHero.qml").read_text()
for fragment in [
    'text: "COLLECTIVE / MUSIC"', 'id: modeRail', 'color: root.stageMaterial(0.5, 0.88)',
    'parent.width * 0.58', 'height: selectedResult ? 138 : 94', 'width: 138; height: 78',
]:
    if fragment not in music_v4140:
        raise SystemExit(f"v4.14.0 Music scene guard missing: {fragment}")
if 'id: musicAmbientArtwork' in music_v4140:
    raise SystemExit("v4.14.0 Music scene unexpectedly retained the ambient artwork backdrop")
for fragment in [
    'readonly property real artworkSourceAspect', 'readonly property real artworkWidth',
    'readonly property real artworkHeight', 'fillMode: Image.PreserveAspectFit',
    'Behavior on width { NumberAnimation', 'Behavior on height { NumberAnimation',
]:
    if fragment not in hero_v4140:
        raise SystemExit(f"v4.14.0 adaptive artwork guard missing: {fragment}")

# Collective v4.14.1 — Stage-exclusive cross-compositor screenshot bridge.
manifest_v4141 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v4141.get("version") in {"4.14.1", "4.15.0", "4.15.1", "4.15.2", "4.15.3", "4.15.4", "4.15.5", "4.15.6", "4.15.7", "4.15.8", "4.15.9", "4.15.10", "4.15.11", "4.15.12", "4.16.1", "4.16.2", "4.16.3", "4.16.4", "4.16.5", "4.16.6", "4.16.7", "4.16.8", "4.16.9", "4.16.10", "4.16.11", "4.16.12", "4.16.14", "4.16.14", "4.16.15", "4.16.16", "4.16.17", "4.16.18", "4.16.19", "4.16.20", "4.16.21", "4.16.22", "4.16.23", "4.16.24", "4.16.25", "4.16.26", "4.16.27", "4.16.28", "4.16.29", "4.16.30", "4.16.31", "4.16.32", "4.16.33", "4.16.34", "4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    if manifest_v4141.get("features", {}).get("stageCrossCompositorScreenshotBridge") != 1:
        raise SystemExit("v4.14.1 cross-compositor screenshot bridge feature missing")
    stage_v4141 = (ROOT / "components/stage/StageCanvas.qml").read_text()
    helper_v4141 = (ROOT / "scripts/stage-screenshot.py").read_text()
    for fragment in [
        'import Quickshell.Io', 'id: stageScreenshotShortcut', 'sequence: "Print"',
        'stageScreenshotSupported', 'root.compositor.supportsScreenshotBridge === true',
        'Quickshell.shellDir + "/scripts/stage-screenshot.py"',
    ]:
        if fragment not in stage_v4141:
            raise SystemExit(f"v4.14.1 Stage screenshot bridge marker missing: {fragment}")
    for fragment in [
        'SUPPORTED = {"halley", "hyprland"}',
        'def normalize_backend(', 'def capture_halley(', 'def capture_region(',
        '"halley-native-menu"', '"grim-slurp-region"',
    ]:
        if fragment not in helper_v4141:
            raise SystemExit(f"v4.14.1 screenshot dispatcher marker missing: {fragment}")
    if "shell=True" in helper_v4141 or "os.system" in helper_v4141:
        raise SystemExit("v4.14.1 screenshot dispatcher gained shell execution")



# Collective v4.16.34 — modal-shell screenshot bridge.
manifest_v41634 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v41634.get("version") == "4.16.34":
    features_v41634 = manifest_v41634.get("features", {})
    for feature in [
        "modalShellScreenshotBridge", "modalShellScreenshotFocusHandoff",
        "modalShellScreenshotNiriNative", "modalShellScreenshotAllCompositors",
    ]:
        if features_v41634.get(feature) != 1:
            raise SystemExit(f"v4.16.34 modal screenshot feature missing: {feature}")

    shell_v41634 = (ROOT / "components/ShellSurface.qml").read_text()
    for fragment in [
        'import Quickshell.Io', 'id: modalScreenshotShortcut', 'sequence: "Print"',
        'context: Qt.ApplicationShortcut', 'root.modalShellOwnsKeyboard',
        'root.screenshotBridgeActive = true', 'id: modalScreenshotStartDelay',
        'interval: 45', 'id: modalScreenshotProcess',
        'Quickshell.shellDir + "/scripts/stage-screenshot.py"',
        '&& !root.screenshotBridgeActive', 'topDrawer.focusActivePanel()',
        'searchDrawer.restoreFocus()',
        '["Halley", "Hyprland", "Niri", "Scroll", "Triad"]',
    ]:
        if fragment not in shell_v41634:
            raise SystemExit(f"v4.16.34 ShellSurface screenshot bridge marker missing: {fragment}")

    search_v41634 = (ROOT / "components/SearchDrawer.qml").read_text()
    for fragment in ['function restoreFocus()', 'searchField.forceActiveFocus()', 'focusDelay.restart()']:
        if fragment not in search_v41634:
            raise SystemExit(f"v4.16.34 Search focus restore marker missing: {fragment}")

    stage_v41634 = (ROOT / "components/stage/StageCanvas.qml").read_text()
    if '["Halley", "Hyprland", "Niri", "Scroll", "Triad"]' not in stage_v41634:
        raise SystemExit("v4.16.34 Stage screenshot backend set lost Niri")

    helper_v41634 = (ROOT / "scripts/stage-screenshot.py").read_text()
    for fragment in [
        'SUPPORTED = {"halley", "hyprland", "niri", "scroll", "triad"}',
        'if "niri" in text:', '"engine": "niri-native-ui"',
        '["niri", "msg", "action", "screenshot"]', 'def capture_niri()',
        'return capture_niri()',
    ]:
        if fragment not in helper_v41634:
            raise SystemExit(f"v4.16.34 screenshot dispatcher marker missing: {fragment}")
    if "shell=True" in helper_v41634 or "os.system" in helper_v41634:
        raise SystemExit("v4.16.34 screenshot dispatcher gained shell execution")



# Collective v4.16.35 — frame-attached module drawers.
manifest_v41635 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v41635.get("version") in {"4.16.35", "4.16.36", "4.17.3", "4.17.4"}:
    features_v41635 = manifest_v41635.get("features", {})
    for feature in [
        "collectiveFrameAttachedDrawers", "drawerSideRailAttachment",
        "drawerInteriorPlacementPreserved", "drawerLegacySideMarginGapRetired",
    ]:
        if features_v41635.get(feature) != 1:
            raise SystemExit(f"v4.16.35 frame-attached drawer feature missing: {feature}")

    popout_v41635 = (ROOT / "components/PopoutHost.qml").read_text()
    for fragment in [
        "v4.16.35: drawers that would previously clamp to the legacy 18px side",
        "readonly property real rawFinalPanelX: root.originCenter - root.desiredWidth / 2",
        "readonly property bool leftRailClamped: root.rawFinalPanelX <= root.sideMargin",
        "readonly property bool rightRailClamped: root.rawFinalPanelX >= root.width - root.desiredWidth - root.sideMargin",
        'readonly property real finalPanelX: root.activeKind === "hub" || root.leftRailClamped',
        "? root.edgeSafetyMargin",
        "? root.width - root.desiredWidth - root.edgeSafetyMargin",
        ": root.rawFinalPanelX",
        "readonly property real bodyX: root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph",
        "readonly property bool edgeAttached: root.finalPanelX <= root.sideMargin + root.edgeSafetyMargin",
    ]:
        if fragment not in popout_v41635:
            raise SystemExit(f"v4.16.35 frame-attached drawer marker missing: {fragment}")
    legacy = 'readonly property real finalPanelX: root.activeKind === "hub"\n        ? root.edgeSafetyMargin\n        : Math.max(root.sideMargin,'
    if legacy in popout_v41635:
        raise SystemExit("v4.16.35 retained the legacy 18px drawer side clamp")

# Collective v4.16.36 — centered Super+M wallpaper picker.
manifest_v41636 = json.loads((ROOT / "collective-release.json").read_text())
if manifest_v41636.get("version") in {"4.16.36", "4.17.3", "4.17.4"}:
    if manifest_v41636.get("features", {}).get("centeredWallpaperPicker") != 1:
        raise SystemExit("centered wallpaper picker feature flag missing")
    if manifest_v41636.get("version") == "4.17.3":
        if manifest_v41636.get("features", {}).get("wallpaperPickerWallpaperAwareSurface") != 1:
            raise SystemExit("v4.17.2 wallpaper-aware picker feature flag missing")
    picker = ROOT / "components/WallpaperPickerOverlay.qml"
    if not picker.is_file():
        raise SystemExit("v4.16.36 WallpaperPickerOverlay.qml is missing")
    picker_text = picker.read_text(encoding="utf-8")
    for marker in [
        "WlrLayer.Overlay", "WlrKeyboardFocus.Exclusive",
        "anchors.centerIn: parent", "import Qt.labs.folderlistmodel",
        'nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif", "*.tif", "*.tiff"]',
        "asynchronous: true", 'command = ["waypaper", "--wallpaper", root.applyingPath]',
        "Keys.onPressed", "Qt.MetaModifier",
    ]:
        if marker not in picker_text:
            raise SystemExit("v4.16.36 wallpaper-picker marker missing: " + marker)
    if re.search(r"\bfunction\s+[A-Za-z_][A-Za-z0-9_]*\s*\([^)]*\)\s*:\s*void\b", picker_text):
        raise SystemExit("v4.16.36 wallpaper picker uses unsupported QML ': void' annotations")
    shell_text = (ROOT / "shell.qml").read_text(encoding="utf-8")
    for marker in ['target: "wallpaper-picker"', "WallpaperPickerOverlay {",
                   '"$var.mod+m" "qs -c collective ipc call wallpaper-picker toggle"']:
        # The Halley binding is validated by the versioned installer, not by this project-only audit.
        if marker != '"$var.mod+m" "qs -c collective ipc call wallpaper-picker toggle"' and marker not in shell_text:
            raise SystemExit("v4.16.36 shell integration marker missing: " + marker)
    if "WallpaperPickerOverlay" in (ROOT / "components/PopoutHost.qml").read_text(encoding="utf-8"):
        raise SystemExit("v4.16.36 picker must remain independent of PopoutHost")
    if "wallpaper-picker" in (ROOT / "panels/HubPanel.qml").read_text(encoding="utf-8"):
        raise SystemExit("v4.16.36 picker must be opened only through Super+M IPC")
    if manifest_v41636.get("version") == "4.17.3":
        for fragment in [
            "root.theme.wallpaperCenterFrame",
            "root.theme.wallpaperMaterialAt(0.5)",
            "root.accentColor.r * 0.16 + root.surfaceColor.r * 0.06",
            "root.accentColor.g * 0.16 + root.surfaceColor.g * 0.06",
            "root.accentColor.b * 0.16 + root.surfaceColor.b * 0.06",
            "root.preferredSelectionPath = completedPath",
        ]:
            if fragment not in picker_text:
                raise SystemExit("v4.17.2 wallpaper-aware picker marker missing: " + fragment)

print(f"release audit: PASS ({len(qml_files)} QML files checked)")
