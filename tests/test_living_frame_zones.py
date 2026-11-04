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

    def test_shared_material_uses_a_thin_rail_and_local_zone_surfaces(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        bar = (ROOT / "Bar.qml").read_text()
        self.assertIn("borderTop: root.visualFrameThickness - anchors.margins", shell_surface)
        self.assertIn("borderTop: root.visualFrameThickness + root.outlineWidth - anchors.margins", shell_surface)
        for zone in ("left", "center", "right"):
            self.assertIn(f"bar.{zone}ZoneActive ? root.visualZoneHeight", shell_surface)
            self.assertIn(f"readonly property bool {zone}ZoneActive:", bar)
            self.assertIn(f"readonly property real {zone}ZoneX:", bar)
            self.assertIn(f"readonly property real {zone}ZoneWidth:", bar)
        self.assertNotIn("borderTop: root.visualBarHeight - anchors.margins", shell_surface)
        self.assertIn("id: zoneMaterialBlobGroup", shell_surface)
        self.assertIn("color: root.shellColor", shell_surface)
        self.assertIn("gradientStart: wallpaperPalette.materialHubColor", shell_surface)
        self.assertEqual(shell_surface.count("group: height > 0 ? zoneMaterialBlobGroup : null"), 3)
        self.assertIn("Local shelf material overlays the enclosure rail.", shell_surface)
        self.assertIn("readonly property real zoneModuleHeight: Math.max(", bar)

    def test_expanded_zone_fill_matches_module_height_and_outline_is_stable(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn(
            "readonly property real visualBarHeight: Math.max(0, root.barHeight - root.visualNiriOffset)",
            shell_surface,
        )
        self.assertIn(
            "readonly property real visualZoneHeight: Math.max(0, bar ? bar.zoneModuleHeight + 8 : (settings ? settings.moduleHeight + 8 : 34))",
            shell_surface,
        )
        self.assertIn("settings.frameThickness - 6", shell_surface)
        self.assertIn("readonly property real visualFrameThickness: root.frameThickness", shell_surface)
        self.assertIn("readonly property real outlineWidth: settings ? settings.frameOutlineWidth : 1", shell_surface)

        outline_block = shell_surface.split(
            "// Each zone outline is a solid SDF silhouette", 1
        )[1].split("// Local shelf material overlays the enclosure rail.", 1)[0]
        self.assertEqual(outline_block.count("BlobGroup {"), 3)
        self.assertEqual(outline_block.count("BlobRect {"), 3)
        self.assertNotIn("BlobInvertedRect {", outline_block)
        self.assertEqual(outline_block.count("deformScale: 0"), 3)
        self.assertEqual(outline_block.count("topLeftRadius: 0"), 3)
        self.assertEqual(outline_block.count("topRightRadius: 0"), 3)
        for zone in ("left", "center", "right"):
            self.assertIn(f"id: {zone}ZoneOutlineGroup", outline_block)
            self.assertIn(
                f"group: root.outlineEnabled && {zone}ZoneMaterial.height > 0 ? {zone}ZoneOutlineGroup : null",
                outline_block,
            )
        self.assertLess(
            shell_surface.index("// Each zone outline is a solid SDF silhouette"),
            shell_surface.index("// Local shelf material overlays the enclosure rail."),
        )
        self.assertEqual(shell_surface.count("group: height > 0 ? zoneMaterialBlobGroup : null"), 3)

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
        self.assertIn('["terminal", "storage", "system", "connectivity", "profile"]', bar)
        self.assertIn('["calendar", "window"]', bar)
        self.assertIn('["media", "audio"]', bar)
        self.assertIn("onActiveDrawerKindChanged:", bar)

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
