"""Missing optional Quickshell modules must not make the shell unloadable."""
import unittest
import test_ui as base
from PySide6.QtCore import QObject

UNAVAILABLE_HARNESS = base.HARNESS.replace('    Settings {', '    QuickSettingsState { id: quickSettings; objectName: "quickSettings" }\n    Settings {',1).replace('settings: settings; stats: stats;', 'quickSettings: quickSettings; settings: settings; stats: stats;',1)

class Unavailable(base.UI):
 def harness_source(self):
  return UNAVAILABLE_HARNESS

 def test_missing_optional_modules(self):
  obj=self.view.rootObject().findChild(QObject,'quickSettings')
  self.assertIsNotNone(obj)
  self.engine.globalObject().setProperty('quickSettings',self.engine.newQObject(obj))
  self.assertTrue(self.js('quickSettings.network === null && quickSettings.bluetooth === null'))
  self.assertFalse(self.js('quickSettings.wifiAvailable || quickSettings.bluetoothAvailable'))
  self.js('quickSettings.toggleWifi(bar); quickSettings.toggleBluetooth(bar); bar.openConnectivity()')

if __name__=='__main__':
 result=unittest.TextTestRunner(verbosity=2).run(unittest.TestSuite([Unavailable('test_missing_optional_modules')]))
 raise SystemExit(not result.wasSuccessful())
