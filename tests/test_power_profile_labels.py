from pathlib import Path
import unittest


ROOT = Path(__file__).parents[1]


class PowerProfileLabelTests(unittest.TestCase):
    def test_tuned_profile_names_are_used_consistently(self):
        module = (ROOT / "modules/PowerProfile.qml").read_text()
        panel = (ROOT / "panels/PowerProfilePanel.qml").read_text()

        self.assertIn('profile === "power-saver" ? "Desktop"', module)
        self.assertIn('profile === "balanced" ? "Gaming"', module)
        self.assertIn('profile === "performance" ? "Benchmark"', module)
        self.assertIn('root.profileLabel(stats.powerProfile)', module)
        self.assertIn('tooltipText: "Power profile: " + root.profileLabel(stats.powerProfile)', module)
        self.assertIn('root.profileLabel(root.stats.powerProfile)', module)

        self.assertIn('{key: "power-saver", label: "Desktop"', panel)
        self.assertIn('{key: "balanced", label: "Gaming"', panel)
        self.assertIn('{key: "performance", label: "Benchmark"', panel)

    def test_system_profile_ids_and_switching_contract_remain_unchanged(self):
        module = (ROOT / "modules/PowerProfile.qml").read_text()
        panel = (ROOT / "panels/PowerProfilePanel.qml").read_text()

        for profile in ('"power-saver"', '"balanced"', '"performance"'):
            self.assertIn(profile, module)
            self.assertIn(profile, panel)
        self.assertIn('"ActiveProfile"', module)
        self.assertIn('root.theme.setPowerProfile(modelData.key)', panel)


if __name__ == "__main__":
    unittest.main()
