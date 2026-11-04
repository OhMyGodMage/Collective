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
        self.assertIn("borderTop: root.visualSideThickness - anchors.margins", shell_surface)
        self.assertIn("borderTop: root.visualSideThickness + root.outlineWidth - anchors.margins", shell_surface)
        for zone in ("left", "center", "right"):
            self.assertIn(f"bar.{zone}ZoneActive ? root.visualBarHeight", shell_surface)
            self.assertIn(f"readonly property bool {zone}ZoneActive:", bar)
            self.assertIn(f"readonly property real {zone}ZoneX:", bar)
            self.assertIn(f"readonly property real {zone}ZoneWidth:", bar)
        self.assertNotIn("borderTop: root.visualBarHeight - anchors.margins", shell_surface)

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
