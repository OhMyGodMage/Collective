from pathlib import Path
import unittest


ROOT = Path(__file__).parents[1]


class LivingFrameZoneTests(unittest.TestCase):
    def test_three_zones_have_independent_reveal_and_close_state(self):
        bar = (ROOT / "Bar.qml").read_text()
        for zone in ("left", "center", "right"):
            self.assertIn(f"property bool {zone}ZoneRevealed", bar)
            self.assertIn(f"id: {zone}ZoneReveal", bar)
            self.assertIn(f"id: {zone}ZoneClose", bar)
            self.assertIn(f"enabled: root.{zone}ZoneRevealed || root.{zone}ZonePinned", bar)

    def test_hidden_modules_are_disabled_until_their_zone_is_revealed(self):
        bar = (ROOT / "Bar.qml").read_text()
        self.assertIn("HoverHandler {\n        id: zonePointer", bar)
        self.assertIn("onPointChanged: root.updateZoneHover(point.position.x, point.position.y)", bar)
        self.assertIn("interval: 65", bar)
        self.assertIn("interval: 180", bar)
        self.assertIn("opacity: (root.leftZoneRevealed || root.leftZonePinned)", bar)
        self.assertIn("opacity: (root.centerZoneRevealed || root.centerZonePinned) ? 1 : 0", bar)
        self.assertIn("opacity: (root.rightZoneRevealed || root.rightZonePinned) ? 1 : 0", bar)

    def test_zone_surfaces_join_the_enclosure_material_and_outline_fields(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        bar = (ROOT / "Bar.qml").read_text()

        self.assertIn("id: outlineBlobGroup", shell_surface)
        self.assertIn("id: blobGroup", shell_surface)
        self.assertLess(shell_surface.index("id: rightZoneOutline"), shell_surface.index("id: blobGroup"))
        self.assertLess(shell_surface.index("id: blobGroup"), shell_surface.index("id: desktopEnvelope"))
        self.assertLess(shell_surface.index("id: desktopEnvelope"), shell_surface.index("id: leftZoneMaterial"))
        self.assertIn("readonly property real zoneAttachmentY: Math.max(0, root.visualFrameThickness - 1)", shell_surface)
        self.assertEqual(shell_surface.count("y: root.zoneAttachmentY"), 3)
        self.assertNotIn("zoneMaterialBlobGroup", shell_surface)
        self.assertNotIn("leftZoneOutlineGroup", shell_surface)
        self.assertNotIn("centerZoneOutlineGroup", shell_surface)
        self.assertNotIn("rightZoneOutlineGroup", shell_surface)

        for zone in ("left", "center", "right"):
            self.assertIn(f"id: {zone}ZoneMaterial", shell_surface)
            self.assertIn(f"id: {zone}ZoneOutline", shell_surface)
            if zone == "center":
                self.assertIn("height: bar.centerZoneActive", shell_surface)
                self.assertIn('topDrawer.activeKind === "window"', shell_surface)
                self.assertIn("Math.max(root.visualZoneHeight, topDrawer.bodyY + topDrawer.bodyHeight - y)", shell_surface)
            else:
                self.assertIn(f"height: bar.{zone}ZoneActive ? root.visualZoneHeight : 0", shell_surface)
            self.assertIn(f"readonly property bool {zone}ZoneActive:", bar)
            self.assertIn(f"readonly property real {zone}ZoneX:", bar)
            self.assertIn(f"readonly property real {zone}ZoneWidth:", bar)
            self.assertIn("group: height > 0 ? blobGroup : null", shell_surface)
            self.assertIn(
                f"group: root.outlineEnabled && {zone}ZoneMaterial.height > 0\n"
                "                ? outlineBlobGroup : null",
                shell_surface,
            )
        self.assertEqual(shell_surface.count("group: height > 0 ? blobGroup : null"), 3)
        self.assertIn("gradientStart: wallpaperPalette.materialHubColor", shell_surface)
        self.assertIn("readonly property real zoneModuleHeight: Math.max(", bar)

    def test_zone_outline_overlaps_frame_and_expands_material_by_stroke_width(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        for zone in ("left", "center", "right"):
            self.assertIn(f"x: {zone}ZoneMaterial.x - root.outlineWidth", shell_surface)
            self.assertIn(f"y: {zone}ZoneMaterial.y - root.outlineWidth", shell_surface)
            self.assertIn(
                f"width: {zone}ZoneMaterial.width + root.outlineWidth * 2",
                shell_surface,
            )
            self.assertIn(
                f"{zone}ZoneMaterial.height + root.outlineWidth * 2 : 0",
                shell_surface,
            )
            self.assertIn(f"topLeftRadius: 0", shell_surface)
            self.assertIn(f"topRightRadius: 0", shell_surface)

    def test_expanded_zone_fill_matches_module_height(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn(
            "readonly property real visualBarHeight: Math.max(0, root.barHeight - root.visualBarInset)",
            shell_surface,
        )
        self.assertIn(
            "readonly property real visualZoneHeight: Math.max(0, bar ? bar.zoneModuleHeight + 2 : (settings ? settings.moduleHeight + 2 : 28))",
            shell_surface,
        )
        self.assertIn("settings.frameThickness - 6", shell_surface)
        self.assertIn("readonly property real visualFrameThickness: root.frameThickness", shell_surface)
        self.assertIn("readonly property real outlineWidth: settings ? settings.frameOutlineWidth : 1", shell_surface)

    def test_subpixel_size_animation_invalidates_native_sdf_geometry(self):
        blob_shape = (ROOT / "plugin/src/Blobs/blobshape.cpp").read_text()
        self.assertIn("const bool sizeChanged = dw > 0.001 || dh > 0.001;", blob_shape)
        self.assertIn("|| sizeChanged)", blob_shape)
        self.assertNotIn("dw > 0.5 || dh > 0.5", blob_shape)

    def test_frame_is_two_pixels_and_outline_stroke_remains_independent(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn("settings.frameThickness - 6", shell_surface)
        self.assertIn("readonly property real visualFrameThickness: root.frameThickness", shell_surface)
        self.assertIn("readonly property real outlineWidth: settings ? settings.frameOutlineWidth : 1", shell_surface)

    def test_enclosure_uses_one_uniform_visual_thickness_on_all_edges(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        for edge in ("borderLeft", "borderRight", "borderTop", "borderBottom"):
            self.assertIn(
                f"{edge}: root.visualFrameThickness - anchors.margins",
                shell_surface,
            )
            self.assertIn(
                f"{edge}: root.visualFrameThickness + root.outlineWidth - anchors.margins",
                shell_surface,
            )

    def test_existing_drawer_categories_keep_their_origin_zone_visible(self):
        bar = (ROOT / "Bar.qml").read_text()
        self.assertIn('["theme", "storage", "system", "connectivity", "profile"]', bar)
        self.assertIn('["calendar", "window"]', bar)
        self.assertIn('["media", "audio"]', bar)
        self.assertIn("onActiveDrawerKindChanged:", bar)

    def test_window_actions_dismiss_hovered_zone_until_pointer_leaves(self):
        bar = (ROOT / "Bar.qml").read_text()
        self.assertIn("property string dismissedZone", bar)
        self.assertIn("if (selected === root.dismissedZone)", bar)
        self.assertIn("function dismissModuleZone(zone)", bar)
        self.assertIn("function dismissHoveredModuleZone()", bar)
        self.assertIn("onWindowOpenedEvent(id, appId, title)", bar)
        self.assertIn("onWindowFocusEvent(id, appId, title)", bar)
        self.assertIn('root.dismissModuleZone("right")', bar)
        self.assertIn("function toggleFullMixer()", bar)

    def test_zone_hover_timers_are_not_restarted_for_every_pointer_motion(self):
        bar = (ROOT / "Bar.qml").read_text()
        self.assertIn("!leftZoneReveal.running) leftZoneReveal.start()", bar)
        self.assertIn("!centerZoneReveal.running) centerZoneReveal.start()", bar)
        self.assertIn("!rightZoneReveal.running) rightZoneReveal.start()", bar)
        self.assertNotIn("leftZoneReveal.restart()", bar)
        self.assertNotIn("centerZoneReveal.restart()", bar)
        self.assertNotIn("rightZoneReveal.restart()", bar)


if __name__ == "__main__":
    unittest.main()
