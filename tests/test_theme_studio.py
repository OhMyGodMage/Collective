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
        self.assertIn('text: "󰁨"', module)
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
        self.assertIn('iconText: "󰁨"\n        title: "Theme Studio"', panel)

    def test_drawers_share_full_content_fade_and_animated_position_marker(self):
        drawer = (ROOT / "components/DrawerPage.qml").read_text()
        self.assertIn("interactive: root.visible && contentHeight > height", drawer)
        self.assertIn("visible: root.visible && root.enabled && root.scrollIndicatorEnabled && root.interactive", drawer)
        self.assertIn("property bool scrollFadeEnabled: true", drawer)
        self.assertIn("property bool scrollIndicatorEnabled: true", drawer)
        self.assertNotIn("scrollEnabled", drawer)
        self.assertIn("property real textFadeHeight: 72", drawer)
        self.assertIn("root.theme.popupBg", drawer)
        self.assertIn('GradientStop { position: 1; color: "transparent" }', drawer)
        self.assertIn("visible: root.scrollFadeEnabled && root.contentY > 0", drawer)
        self.assertIn("opacity: Math.min(1, root.contentY / 18)", drawer)
        self.assertIn("width: 3", drawer)
        self.assertIn("height: 18", drawer)
        self.assertIn("parent: root.parent", drawer)
        self.assertIn("x: root.x + root.width + 12", drawer)
        self.assertIn("bodyClip still clips it to the actual drawer silhouette", drawer)
        self.assertIn("Behavior on y", drawer)
        self.assertIn("NumberAnimation { duration: 90; easing.type: Easing.OutCubic }", drawer)
        self.assertNotIn("function updateTextOpacity(item)", drawer)
        self.assertNotIn("ScrollBar.vertical: ScrollBar", drawer)

    def test_window_drawer_anchors_to_the_complete_center_module_group(self):
        bar = (ROOT / "Bar.qml").read_text()
        title = (ROOT / "modules/WindowTitle.qml").read_text()
        host = (ROOT / "components/PopoutHost.qml").read_text()
        surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn('function openWindow() { if (popoutHost) popoutHost.toggle("window", centerModules) }', bar)
        self.assertIn("id: centerModules", bar)
        self.assertIn("root.theme.centerZoneX - 4", host)
        self.assertIn("root.theme.centerZoneWidth + 8", host)
        self.assertIn('root.activeKind === "window"\n        ? root.windowShelfX\n        : root.collapsedX + (root.finalPanelX - root.collapsedX) * root.morph', host)
        self.assertIn('root.activeKind === "window"\n        ? root.windowShelfWidth\n        : root.collapsedWidth + (root.desiredWidth - root.collapsedWidth) * root.morph', host)
        self.assertIn('readonly property real bodyWidth: root.activeKind === "window"', host)
        self.assertIn('topDrawer.activeKind === "window"', surface)
        self.assertIn("topDrawer.bodyY + topDrawer.bodyHeight - y", surface)
        self.assertIn('group: topDrawer.windowVisible && topDrawer.activeKind !== "window" ? blobGroup : null', surface)
        self.assertIn('group: root.outlineEnabled && topDrawer.windowVisible && topDrawer.activeKind !== "window"\n                ? outlineBlobGroup : null', surface)
        self.assertIn('width: topDrawer.windowVisible ? topDrawer.surfaceWidth : 0', surface)
        self.assertIn("width: implicitWidth", bar)
        self.assertIn("height: implicitHeight", bar)
        self.assertIn("Clock { id: centerClock", bar)
        self.assertIn("WindowTitle {", bar)
        self.assertIn("root.barTheme.openWindow()", title)
        self.assertNotIn('toggle("window", root)', title)

    def test_all_module_drawers_use_compact_geometry_and_clean_attachment_corners(self):
        host = (ROOT / "components/PopoutHost.qml").read_text()
        surface = (ROOT / "components/ShellSurface.qml").read_text()
        self.assertIn("Math.round(value * scale)", host)
        self.assertIn("return kind === \"window\" ? value : root.compactDimension(value, 0.82, 260)", host)
        self.assertIn("return kind === \"window\" ? value : root.compactDimension(value, 0.78, 190)", host)
        self.assertIn(': kind === "connectivity" ? 390', host)
        self.assertIn(': kind === "audio" ? 390', host)
        self.assertIn(': kind === "media" ? 420', host)
        self.assertIn(': kind === "theme" ? 400', host)
        self.assertIn(': kind === "window" ? 440', host)
        self.assertIn(': kind === "connectivity" ? 640', host)
        self.assertIn(': kind === "audio" ? 640', host)
        self.assertIn(': kind === "media" ? 620', host)
        self.assertIn(': kind === "theme" ? 640', host)
        self.assertIn('root.activeKind === "window" && windowPanel.implicitHeight > 0', host)
        self.assertIn("Math.ceil(windowPanel.implicitHeight + contentHost.padding * 2)", host)
        self.assertIn("id: windowPanel", host)
        self.assertIn('return kind === "window" ? value : root.compactDimension(value, 0.82, 260)', host)
        self.assertIn('return kind === "window" ? value : root.compactDimension(value, 0.78, 190)', host)
        self.assertIn('root.activeKind === "media"\n        ? root.originCenter >= root.width / 2', host)
        self.assertIn("root.theme.motion.spatial * 0.30", host)
        self.assertIn("theme.settings.frameThickness - 6", host)
        self.assertIn("theme.settings.frameOutlineWidth", host)
        self.assertIn("settings.frameThickness - 6", surface)
        center_shelf = surface[surface.index("id: centerZoneMaterial"):surface.index("id: rightZoneMaterial")]
        self.assertIn("Behavior on height", center_shelf)
        self.assertIn("Behavior on x", center_shelf)
        self.assertIn("Behavior on width", center_shelf)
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
