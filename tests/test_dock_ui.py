from pathlib import Path
import unittest


ROOT = Path(__file__).parents[1]


class DockIntegrationTests(unittest.TestCase):
    def test_dock_is_hyprland_only_and_uses_collective_compositor_state(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn("root.compositor.isHyprland", dock)
        self.assertIn("root.compositor.windows", dock)
        self.assertIn('this.WlrLayershell.namespace = "collective-dock"', dock)
        self.assertIn("root.compositor.focusWindow(focused.id)", dock)
        self.assertIn('Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/dock-apps.py", "launch", app.id])', dock)
        self.assertNotIn("elephant", dock.lower())
        deploy = (ROOT / "collective-deploy.json").read_text()
        self.assertIn('"scripts/dock-apps.py"', deploy)
        self.assertIn("Dock {", shell)
        self.assertIn("settings: globalSettings", shell)

    def test_dock_yields_to_search_drawers_and_stage(self):
        shell_surface = (ROOT / "components/ShellSurface.qml").read_text()
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("readonly property bool dockSuppressed", shell_surface)
        self.assertIn("root.stageOwnsInput || root.windowSwitcherActive || searchDrawer.windowVisible || topDrawer.windowVisible", shell_surface)
        self.assertIn("suppressed: shellSurface.dockSuppressed", (ROOT / "shell.qml").read_text())
        self.assertIn("x: root.dockX", dock)
        self.assertIn("y: root.dockY", dock)
        self.assertIn("height: Math.max(0, root.height - root.dockY)", dock)
        self.assertNotIn("id: edgeReveal", dock)

    def test_pins_are_sanitized_and_persisted_globally(self):
        settings = (ROOT / "services/Settings.qml").read_text()
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("root.dockPinnedApps = pinned", settings)
        self.assertIn('writeGlobalSettings("dock", {pinned:', dock)
        self.assertIn("root.movePin(modelData.id, target.modelData.id)", dock)

    def test_dock_builds_catalogue_and_window_indexes(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("property var catalogueById", dock)
        self.assertIn("property var catalogueByIdentity", dock)
        self.assertIn("property var windowsByIdentity", dock)
        self.assertIn("property var windowsByAppId", dock)
        self.assertNotIn("root.catalogue.find(item => item && item.id === pins[i])", dock)
        self.assertNotIn("root.windowsOnScreen.filter(win => {", dock)

    def test_app_menu_follows_the_app_row_and_uses_a_nine_dot_grid(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertGreater(dock.index("id: appMenuButton"), dock.index("id: appRepeater"))
        self.assertIn("width: 40", dock)
        self.assertIn("property real visualOffset: -4", dock)
        self.assertIn("anchors.centerIn: parent", dock)
        self.assertIn("columns: 3", dock)
        self.assertIn("model: 9", dock)
        self.assertNotIn('text: "⌄"', dock)

    def test_hover_magnification_and_category_groups_are_present(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("property real influence:", dock)
        self.assertIn("property real iconScale:", dock)
        self.assertIn("root.groupedCatalogue", dock)
        self.assertIn("root.selectedCategory", dock)
        self.assertIn("DragHandler", dock)

    def test_app_menu_button_magnifies_and_dock_hides_quickly(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("property real distance: Math.abs((dockRow.x + x + width / 2 + visualOffset) - root.pointerX)", dock)
        self.assertIn("property real iconScale: 1 + 0.62 * influence", dock)
        self.assertIn("scale: appMenuButton.iconScale", dock)
        self.assertIn("interval: 320", dock)
        self.assertIn("root.pointerOverDock", dock)
        self.assertIn("distance / Math.max(16, root.basePitch * 0.62)", dock)
        self.assertIn("visible: appDelegate.directlyHovered", dock)
        self.assertNotIn("interval: 650", dock)

    def test_hover_distance_uses_stable_center_without_width_feedback(self):
        dock = (ROOT / "components/Dock.qml").read_text()
        self.assertIn("dockRow.x + appDelegate.x + root.basePitch / 2", dock)
        self.assertNotIn("appDelegate.width / 2) - root.pointerX", dock)


if __name__ == "__main__":
    unittest.main()
