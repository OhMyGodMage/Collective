from pathlib import Path
import unittest


ROOT = Path(__file__).parents[1]


class ThemeStudioTests(unittest.TestCase):
    def test_terminal_slot_is_replaced_by_theme_studio(self):
        bar = (ROOT / "Bar.qml").read_text()
        module = (ROOT / "modules/ThemeStudio.qml").read_text()
        popout = (ROOT / "components/PopoutHost.qml").read_text()
        self.assertIn("ThemeStudio { barTheme: root; popoutHost: root.popoutHost }", bar)
        self.assertNotIn("Terminal { barTheme: root; popoutHost: root.popoutHost }", bar)
        self.assertIn('drawerKind: "theme"', module)
        self.assertIn('toggle("theme", root)', module)
        self.assertIn('text: "󰔎"', module)
        self.assertIn("ThemeStudioPanel {", popout)
        self.assertIn('root.activeKind === "theme"', popout)

    def test_wallpaper_adjustments_remain_relative_and_persistent(self):
        palette = (ROOT / "services/WallpaperPalette.qml").read_text()
        panel = (ROOT / "panels/ThemeStudioPanel.qml").read_text()
        self.assertIn("function adjustColor(color, group)", palette)
        self.assertIn("root.baseHubColor", palette)
        self.assertIn("root.colorAdjustments", palette)
        self.assertIn("when: !adjustmentSlider.pressed", (ROOT / "components/RgbAdjustmentGroup.qml").read_text())
        self.assertIn("function resetAdjustments()", palette)
        self.assertIn("function persistConfig(values)", palette)
        self.assertIn("adjustments: next", palette)
        self.assertIn("root.palette.resetAdjustments()", panel)
        self.assertIn("root.palette.setEnabled(false)", panel)
        self.assertIn("root.palette.setEnabled(true)", panel)

    def test_default_theme_uses_plum_gold_and_white(self):
        settings = (ROOT / "services/Settings.qml").read_text()
        panel = (ROOT / "panels/ThemeStudioPanel.qml").read_text()
        for color in ["#130714", "#28102b", "#ffffff", "#f2c96d", "#bd8d36"]:
            self.assertIn(color, settings)
            self.assertIn(color, panel)
        self.assertIn('border: "#28102b"', panel)
        self.assertIn('property string borderColor: "#28102b"', settings)
        self.assertIn('root.borderColor = "#28102b"', settings)
        self.assertNotIn("Theme settings are stored locally.", panel)
        self.assertIn('iconText: "󰔎"\n            title: "Theme Studio"', panel)

    def test_system_hub_and_theme_menus_share_refined_scroll_treatment(self):
        drawer = (ROOT / "components/DrawerPage.qml").read_text()
        for path in ["panels/SystemPanel.qml", "panels/HubPanel.qml", "panels/ThemeStudioPanel.qml"]:
            panel = (ROOT / path).read_text()
            self.assertIn("scrollFadeEnabled: true", panel)
            self.assertIn("scrollIndicatorEnabled: true", panel)
        self.assertIn("root.scrollFadeEnabled", drawer)
        self.assertIn("root.scrollIndicatorEnabled", drawer)
        self.assertIn("GradientStop", drawer)
        self.assertIn("height: 34", drawer)
        self.assertIn("height: Math.max(24", drawer)
        self.assertIn('color: "#ffffff"', drawer)
        self.assertIn("ScrollBar.vertical: ScrollBar", drawer)
        self.assertIn("policy: root.scrollIndicatorEnabled ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded", drawer)
        self.assertLess(panel.index('label: "Wallpaper influence"'), panel.index('label: "Theme mode"'))


if __name__ == "__main__":
    unittest.main()
