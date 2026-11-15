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
        self.assertIn('text: ""', module)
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
        self.assertIn('settings.writeMonitorSettings("appearance", {border: appearance.border})', panel)
        self.assertIn("function writeMonitorSettings(section, values)", settings)
        self.assertIn('property string borderColor: "#28102b"', settings)
        self.assertIn('root.borderColor = "#28102b"', settings)
        self.assertNotIn("Theme settings are stored locally.", panel)
        self.assertIn('iconText: ""\n            title: "Theme Studio"', panel)

    def test_system_hub_and_theme_menus_share_refined_scroll_treatment(self):
        drawer = (ROOT / "components/DrawerPage.qml").read_text()
        for path in ["panels/SystemPanel.qml", "panels/HubPanel.qml", "panels/ThemeStudioPanel.qml"]:
            panel = (ROOT / path).read_text()
            self.assertIn("scrollFadeEnabled: true", panel)
            self.assertIn("scrollIndicatorEnabled: true", panel)
        self.assertIn("root.scrollFadeEnabled", drawer)
        self.assertIn("root.scrollIndicatorEnabled", drawer)
        self.assertIn("function updateTextOpacity(item)", drawer)
        self.assertIn("item.mapToItem(root, 0, 0)", drawer)
        self.assertIn("item.contentItem", drawer)
        self.assertIn("(centerY + root.textFadeHeight / 2)", drawer)
        self.assertIn("progress * progress * (3 - 2 * progress)", drawer)
        self.assertIn("onSceneProgressChanged: root.refreshTextOpacity()", drawer)
        self.assertIn("property real textFadeHeight: 42", drawer)
        self.assertIn("item.opacity = root.textOpacityBase.get(item) * factor", drawer)
        self.assertNotIn("GradientStop", drawer)
        self.assertNotIn("height: 34", drawer)
        self.assertIn("height: Math.max(16", drawer)
        self.assertIn("anchors.horizontalCenter: parent.horizontalCenter", drawer)
        self.assertIn("anchors.rightMargin: -(root.theme && root.theme.drawer", drawer)
        self.assertIn("property bool scrollIndicatorEnabled: true", drawer)
        self.assertIn("opacity: 0.14", drawer)
        self.assertIn('color: "#ffffff"', drawer)
        self.assertIn("ScrollBar.vertical: ScrollBar", drawer)
        self.assertIn("policy: root.scrollIndicatorEnabled ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded", drawer)
        self.assertLess(panel.index('label: "Wallpaper influence"'), panel.index('label: "Theme mode"'))

    def test_all_module_drawers_use_compact_geometry_and_clean_attachment_corners(self):
        host = (ROOT / "components/PopoutHost.qml").read_text()
        surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn("Math.round(value * scale)", host)
        self.assertIn("return root.compactDimension(value, 0.82, 260)", host)
        self.assertIn("return root.compactDimension(value, 0.78, 190)", host)
        self.assertIn("root.theme.motion.spatial * 0.30", host)
        self.assertIn("theme.settings.frameThickness - 5", host)
        self.assertIn("theme.settings.frameOutlineWidth", host)
        self.assertIn("settings.frameThickness - 5", surface)
        power = (ROOT / "panels/PowerProfilePanel.qml").read_text()
        self.assertNotIn("Gold marks the active system policy", power)
        self.assertIn("visible: !!root.theme.profileError || root.theme.profileBusy", power)
        self.assertIn("root.palette.resetAdjustments()", (ROOT / "panels/ThemeStudioPanel.qml").read_text())
        outline_drawer = surface[surface.index("id: outlineTopBlob"):surface.index("id: outlineSearchBlob")]
        material_drawer = surface[surface.index("id: topBlob"):surface.index("id: searchBlob")]
        for blob in [outline_drawer, material_drawer]:
            self.assertIn("topLeftRadius: 0", blob)
            self.assertIn("topRightRadius: 0", blob)


if __name__ == "__main__":
    unittest.main()
