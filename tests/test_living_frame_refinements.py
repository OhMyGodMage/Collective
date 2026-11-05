from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


class LivingFrameRefinementTests(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text(encoding="utf-8")

    def test_drawer_outline_joins_the_shared_frame_field_during_the_morph(self):
        shell = self.read("components/ShellSurface.qml")
        self.assertIn("id: outlineBlobGroup", shell)
        self.assertIn("id: outlineTopBlob", shell)
        self.assertIn("group: root.outlineEnabled && topDrawer.windowVisible", shell)
        self.assertIn("? outlineBlobGroup : null", shell)
        self.assertIn("topDrawer.surfaceX - root.outlineWidth", shell)
        self.assertIn("topDrawer.surfaceY - root.outlineWidth", shell)
        self.assertNotIn("topDrawerOutlineStable", shell)
        self.assertNotIn("settledTopDrawerOutlineGroup", shell)
        self.assertNotIn("settledTopDrawerOutline", shell)

    def test_corner_hub_uses_the_same_drawer_attachment_path(self):
        bar = self.read("Bar.qml")
        hub = self.read("modules/CornerHub.qml")
        self.assertIn('popoutHost: root.popoutHost', bar)
        self.assertIn('popoutHost.toggle("hub", root)', hub)
        self.assertIn('kind === "hub" ? 380', self.read("components/PopoutHost.qml"))
        # Hub and ordinary module drawers are painted by the same topDrawer BlobRect.
        self.assertIn("id: outlineTopBlob", self.read("components/ShellSurface.qml"))

    def test_corner_hub_uses_two_counter_rotating_3d_gimbal_hoops(self):
        hub = self.read("modules/CornerHub.qml")
        self.assertIn("function orbitalHoop(ctx, phase, radius, tilt", hub)
        self.assertIn("const orbitA = root.portalPhase", hub)
        self.assertIn("const orbitB = -root.portalPhase + 1.35", hub)
        self.assertIn("orbitalHoop(ctx, orbitA, 9.25, 0.98", hub)
        self.assertIn("orbitalHoop(ctx, orbitB, 8.75, 0.78", hub)
        self.assertEqual(hub.count("orbitalHoop(ctx, orbitA,"), 2)
        self.assertEqual(hub.count("orbitalHoop(ctx, orbitB,"), 2)
        self.assertIn("front: z2 >= 0", hub)
        self.assertNotIn("pointInsideAperture", hub)
        self.assertNotIn("ctx.ellipse(0, 0, radiusX, radiusY", hub)
        self.assertIn("contour(ctx, cx - 0.28, cy + 0.42, 6.05 + open * 0.74", hub)
        self.assertIn("root.alpha(plasma, (0.38 + glow * 0.30) * innerAlpha), 0.72)", hub)
        self.assertIn("contour(ctx, cx + 0.38, cy - 0.32, 7.25 + open * 0.32", hub)
        self.assertIn("root.alpha(copper, 0.82 * innerAlpha), 0.78)", hub)
        self.assertIn("contour(ctx, cx, cy, 8.25,\n                    -7, 0.45,", hub)
        self.assertIn("root.alpha(hotTone, 0.32 + glow * 0.18), 0.48)", hub)
        self.assertIn("contour(ctx, cx, cy, 8.9, -7, 0.45,", hub)
        self.assertIn("root.alpha(copper, 0.92), 0.92)", hub)
        aperture = hub.split("ctx.ellipse(0, 0, 2.65, 4.15", 1)[1].split(
            "// Keep the aperture uncluttered", 1
        )[0]
        self.assertIn("ctx.fill()", aperture)
        self.assertNotIn("ctx.stroke()", aperture)
        self.assertNotIn("-7 - root.portalPhase * 180 / Math.PI", hub)
        self.assertIn("orbitalSpark(ctx, orbitA, 2.15, 3.15", hub)
        self.assertIn("orbitalSpark(ctx, orbitB, 1.85, 2.85", hub)
        self.assertIn("const sparkA = root.portalPhase * 3 + 0.35", hub)
        self.assertIn("const sparkB = -root.portalPhase * 3 + 2.1", hub)

    def test_corner_hub_animation_respects_visibility_and_motion_settings(self):
        hub = self.read("modules/CornerHub.qml")

        for animation, duration, property_name in (
            ("portalDrift", "18000", "portalPhase"),
            ("portalShimmer", "3200", "shimmerPhase"),
            ("portalBreath", "4400", "breathPhase"),
        ):
            block = hub.split(f"id: {animation}", 1)[1].split("\n    }", 1)[0]
            self.assertIn('target: root', block)
            self.assertIn(f'property: "{property_name}"', block)
            self.assertIn(f'duration: {duration}', block)
            self.assertIn("loops: Animation.Infinite", block)
            self.assertIn("running: root.visible && root.motionEnabled", block)

        self.assertIn("readonly property bool motionEnabled: !root.quietMotion", hub)
        self.assertIn("root.barTheme.settings.animationsEnabled !== false", hub)

    def test_corner_hub_preserves_click_and_stage_long_hold_interactions(self):
        hub = self.read("modules/CornerHub.qml")

        self.assertIn("id: stageHold", hub)
        self.assertIn("onTriggered: if (root.barTheme) root.barTheme.openStage", hub)
        self.assertIn('root.barTheme.openStage("home", "hub", ({}))', hub)
        self.assertIn("onPressed: stageHold.begin()", hub)
        self.assertIn("onReleased: stageHold.release()", hub)
        self.assertIn("onCanceled: stageHold.cancel()", hub)
        self.assertIn("if (stageHold.consumed) return", hub)
        self.assertIn('popoutHost.toggle("hub", root)', hub)

    def test_shelves_hug_the_module_rows(self):
        shell = self.read("components/ShellSurface.qml")
        self.assertIn("bar.zoneModuleHeight + 2", shell)
        self.assertIn("settings.moduleHeight + 2 : 28", shell)

    def test_frame_visual_and_input_corners_are_square(self):
        shell = self.read("components/ShellSurface.qml")
        self.assertIn("readonly property int innerRadius: 0", shell)
        self.assertIn("readonly property real visualInnerRadius: 0", shell)
        self.assertIn("readonly property real outlineInnerRadius: 0", shell)
        self.assertIn("radius: root.innerRadius", shell)
        self.assertEqual(shell.count("readonly property real visualInnerRadius:"), 1)
        self.assertNotIn("niriBorderOuterRadius", shell)

    def test_module_rows_reveal_from_behind_the_frame(self):
        bar = self.read("Bar.qml")
        for zone in ("left", "center", "right"):
            self.assertIn(
                f"y: (root.{zone}ZoneRevealed || root.{zone}ZonePinned) ? 0 : -4",
                bar,
            )
            self.assertIn("Behavior on y {", bar)

    def test_drawer_content_waits_for_the_surface_and_enters_subtly(self):
        host = self.read("components/PopoutHost.qml")
        self.assertIn("root.theme.motion.spatial * 0.64", host)
        self.assertEqual(host.count("PauseAnimation { duration: root.contentRevealDelayMs }"), 2)
        self.assertIn("y: padding + (1 - root.contentOpacity) * 8", host)
        self.assertGreaterEqual(host.count("easing.type: Easing.OutCubic"), 3)

    def test_dock_is_smaller_shadowless_and_bottom_aligned(self):
        dock = self.read("components/Dock.qml")
        self.assertIn("property real baseIconSize: 38", dock)
        self.assertIn("property real dockHeight: 64", dock)
        self.assertIn("property real dockY: root.height - 16 - root.dockHeight", dock)
        self.assertIn("width: 46\n                        height: 52", dock)
        self.assertNotIn("color: Qt.rgba(0, 0, 0, 0.34)", dock)
        self.assertNotIn("root.dockY + 8", dock)
        self.assertIn("root.compositor.focusWindow(focused.id)", dock)
        self.assertIn("root.movePin(modelData.id, target.modelData.id)", dock)
        self.assertIn("width: root.basePitch + 12 * influence", dock)
        self.assertIn("property real iconScale: 1 + 0.68 * influence", dock)


if __name__ == "__main__":
    unittest.main()
