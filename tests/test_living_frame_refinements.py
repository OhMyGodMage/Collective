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
