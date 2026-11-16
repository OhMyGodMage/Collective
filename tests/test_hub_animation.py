from pathlib import Path
import unittest


ROOT = Path(__file__).parents[1]


class HubAnimationTests(unittest.TestCase):
    def test_hub_picker_opens_in_the_user_gif_folder(self):
        panel = (ROOT / "panels/HubPanel.qml").read_text()
        self.assertIn("import QtQuick.Dialogs", panel)
        self.assertIn("FileDialog {", panel)
        self.assertIn('fileMode: FileDialog.OpenFile', panel)
        self.assertIn('currentFolder: "file://" + Quickshell.env("HOME") + "/Pictures/Gifs"', panel)
        self.assertLess(panel.index('text: root.hubAnimationPath.length > 0 ? "Change Hub GIF" : "Choose Hub GIF"'), panel.index('label: "At a glance"'))
        self.assertIn('nameFilters: ["GIF animations (*.gif)"]', panel)
        self.assertIn('writeGlobalSetting("hub", "animationPath", path)', panel)

    def test_hub_animation_is_scaled_without_distortion_and_falls_back(self):
        hub = (ROOT / "modules/CornerHub.qml").read_text()
        self.assertIn("AnimatedImage {", hub)
        self.assertIn("sourceSize: Qt.size(96, 96)", hub)
        self.assertIn("fillMode: Image.PreserveAspectFit", hub)
        self.assertIn("visible: root.customAnimationPath.length > 0 && status === Image.Ready", hub)
        self.assertIn("playing: visible && root.motionEnabled", hub)
        self.assertIn("visible: !customHubAnimation.visible", hub)
        self.assertEqual(hub.count("!customHubAnimation.visible"), 4)

    def test_active_hub_gif_path_is_persisted_globally(self):
        settings = (ROOT / "services/Settings.qml").read_text()
        panel = (ROOT / "panels/HubPanel.qml").read_text()
        self.assertIn('property string hubAnimationPath: ""', settings)
        self.assertIn("data.hub.animationPath", settings)
        self.assertIn('section === "hub"', settings)
        self.assertIn('writeGlobalSetting("hub", "animationPath", "")', panel)
        self.assertIn("root.hubAnimationPath = animationPath", settings)

    def test_hub_menu_replaces_stage_shortcut_and_removes_quick_controls(self):
        panel = (ROOT / "panels/HubPanel.qml").read_text()
        self.assertIn("Choose Hub GIF", panel)
        self.assertIn('text: root.hubAnimationPath.length > 0 ? "Change Hub GIF" : "Choose Hub GIF"', panel)
        self.assertIn('text: "↻"', panel)
        self.assertIn('Accessible.name: "Restore default planet"', panel)
        self.assertIn('text: ""', panel)
        self.assertIn("anchors.leftMargin: 14", panel)
        self.assertIn("anchors.leftMargin: 42", panel)
        self.assertIn("anchors.rightMargin: 46", panel)
        self.assertIn("horizontalAlignment: Text.AlignLeft", panel)
        self.assertIn("verticalAlignment: Text.AlignVCenter", panel)
        self.assertNotIn('iconText: "󰈔"', panel)
        self.assertNotIn("Enter Collective Stage", panel)
        self.assertNotIn('label: "Quick controls"', panel)
        self.assertIn('label: "Session"', panel)
        self.assertIn("depthIndex: 1", panel)
        self.assertNotIn('text: "Wi-Fi"', panel)
        self.assertNotIn('text: "Bluetooth"', panel)
        self.assertNotIn("signal profileRequested()", panel)
        self.assertNotIn("signal mediaRequested()", panel)


if __name__ == "__main__":
    unittest.main()
