from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


MODULE_PATH = Path(__file__).parents[1] / "scripts" / "dock-apps.py"
SPEC = importlib.util.spec_from_file_location("dock_apps", MODULE_PATH)
dock_apps = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(dock_apps)


class DockCatalogueTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.apps = self.root / "applications"
        self.apps.mkdir()
        self.env = patch.dict(os.environ, {
            "XDG_DATA_HOME": str(self.root),
            "XDG_DATA_DIRS": "",
            "XDG_CURRENT_DESKTOP": "Hyprland",
            "XDG_SESSION_DESKTOP": "Hyprland",
        })
        self.env.start()
        self.addCleanup(self.env.stop)

    def write(self, relative: str, body: str) -> None:
        path = self.apps / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body, encoding="utf-8")

    def test_catalogue_parses_metadata_and_nested_desktop_ids(self) -> None:
        self.write("Utilities/example.desktop", """[Desktop Entry]
Type=Application
Name=Example Utility
Exec=example --new-window %U
Icon=example-icon
Categories=Utility;System;
StartupWMClass=ExampleClass
""")
        items = dock_apps.catalogue()
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0]["id"], "Utilities-example.desktop")
        self.assertEqual(items[0]["name"], "Example Utility")
        self.assertIn("exampleclass", items[0]["aliases"])
        self.assertIn("example", items[0]["aliases"])
        self.assertEqual(items[0]["categories"], ["Utility", "System"])

    def test_firefox_display_name_matches_when_executable_is_a_wrapper(self) -> None:
        self.write("org.mozilla.firefox.desktop", """[Desktop Entry]
Type=Application
Name=Firefox
Exec=flatpak run org.mozilla.firefox %u
TryExec=flatpak
Categories=Network;WebBrowser;
""")
        item = dock_apps.catalogue()[0]
        self.assertEqual(item["id"], "org.mozilla.firefox.desktop")
        self.assertIn("firefox", item["aliases"])
        self.assertIn("org.mozilla.firefox", item["aliases"])
        self.assertIn("flatpak", item["aliases"])

    def test_hidden_nodisplay_and_desktop_visibility_are_filtered(self) -> None:
        self.write("hidden.desktop", "[Desktop Entry]\nType=Application\nName=Hidden\nHidden=true\n")
        self.write("nodisplay.desktop", "[Desktop Entry]\nType=Application\nName=No Display\nNoDisplay=true\n")
        self.write("other.desktop", "[Desktop Entry]\nType=Application\nName=Other\nOnlyShowIn=GNOME;\n")
        self.write("visible.desktop", "[Desktop Entry]\nType=Application\nName=Visible\n")
        self.assertEqual([item["id"] for item in dock_apps.catalogue()], ["visible.desktop"])

    def test_user_entry_wins_over_system_duplicate(self) -> None:
        system = self.root / "system" / "applications"
        system.mkdir(parents=True)
        (system / "same.desktop").write_text("[Desktop Entry]\nType=Application\nName=System\n", encoding="utf-8")
        self.write("same.desktop", "[Desktop Entry]\nType=Application\nName=User\n")
        with patch.dict(os.environ, {"XDG_DATA_DIRS": str(self.root / "system")}):
            items = dock_apps.catalogue()
        self.assertEqual(items[0]["name"], "User")

    def test_invalid_desktop_entry_does_not_abort_catalogue(self) -> None:
        self.write("bad.desktop", "[not a desktop entry")
        self.write("good.desktop", "[Desktop Entry]\nType=Application\nName=Good\n")
        self.assertEqual([item["name"] for item in dock_apps.catalogue()], ["Good"])

    def test_catalogue_command_emits_parseable_json_with_newline(self) -> None:
        self.write("visible.desktop", "[Desktop Entry]\nType=Application\nName=Visible\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            self.assertEqual(dock_apps.main(["dock-apps.py", "catalog"]), 0)
        self.assertTrue(output.getvalue().endswith("\n"))
        self.assertEqual(json.loads(output.getvalue())[0]["name"], "Visible")

    def test_launch_uses_argument_vector_without_shell(self) -> None:
        self.write("browser.desktop", "[Desktop Entry]\nType=Application\nName=Browser\nExec=browser %U\n")
        with patch.object(dock_apps.shutil, "which", side_effect=lambda name: "/usr/bin/gtk-launch" if name == "gtk-launch" else None), patch.object(dock_apps.subprocess, "Popen") as popen:
            self.assertEqual(dock_apps.launch("browser.desktop"), 0)
        popen.assert_called_once()
        args, kwargs = popen.call_args
        self.assertEqual(args[0], ["/usr/bin/gtk-launch", "browser"])
        self.assertNotIn("shell", kwargs)

    def test_launch_rejects_unknown_application(self) -> None:
        with patch.object(dock_apps.subprocess, "Popen") as popen:
            self.assertEqual(dock_apps.launch("not-installed"), 2)
        popen.assert_not_called()


if __name__ == "__main__":
    unittest.main()
