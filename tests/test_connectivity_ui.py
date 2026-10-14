"""Actual Collective QML with explicit native-service and Process doubles.

No NetworkManager, BlueZ, shader, compositor or hardware claims are made here.
"""
import os
from pathlib import Path
import unittest
import test_ui as base
from PySide6.QtCore import QObject
from PySide6.QtTest import QTest

CONNECTIVITY_DOUBLES = base.WORK / "connectivity-qml-doubles"
CONNECTIVITY_DOUBLES.mkdir(parents=True, exist_ok=True)

base.module('Quickshell.Networking', {
 'NetworkBackendType': 'import QtQuick\nQtObject { enum Kind { None, NetworkManager } }',
 'DeviceType': 'import QtQuick\nQtObject { enum Kind { None, Wifi, Wired } }',
 'NetworkConnectivity': 'import QtQuick\nQtObject { enum Kind { Unknown, None, Portal, Limited, Full } }',
 'Networking': '''pragma Singleton
import QtQuick
QtObject {
 id: net
 property int backend: 1
 property bool wifiEnabled: true
 property bool wifiHardwareEnabled: true
 property int connectivity: 4
 property var devices: ({values:[ethernet, wifi]})
 property QtObject ethernet: QtObject {
  property int type: 2
  property string name: "enp5s0"
  property var networks: ({values:[net.wiredNetwork]})
 }
 property QtObject wifi: QtObject {
  property int type: 1
  property string name: "wlan0"
  property var networks: ({values:[net.wirelessNetwork]})
 }
 property QtObject wiredNetwork: QtObject {
  property string name: "Collective Ethernet"
  property bool connected: true
  property var device: net.ethernet
 }
 property QtObject wirelessNetwork: QtObject {
  property string name: "Collective Studio"
  property bool connected: true
  property real signalStrength: 0.82
  property var device: net.wifi
 }
}'''
}, directory=CONNECTIVITY_DOUBLES)
base.module('Quickshell.Bluetooth', {
 'BluetoothAdapterState':'import QtQuick\nQtObject { enum State { Disabled, Enabled, Enabling, Disabling, Blocked } }',
 'BluetoothDeviceState':'import QtQuick\nQtObject { enum State { Disconnected, Connected, Disconnecting, Connecting } }',
 'Bluetooth':'''pragma Singleton
import QtQuick
QtObject {
 id: bt
 property var defaultAdapter: adapter
 property QtObject adapter: QtObject {
  property bool enabled: true
  property int state: 1
  property string dbusPath: "/org/bluez/hci0"
  property var devices: ({values:[bt.headphones, bt.keyboard]})
 }
 property QtObject headphones: QtObject {
  property string name: "Studio headphones"
  property bool connected: true
  property bool paired: true
  property bool bonded: true
  property bool blocked: false
  property int state: connected ? 1 : 0
  property bool batteryAvailable: true
  property real battery: 0.78
 }
 property QtObject keyboard: QtObject {
  property string name: "Wireless keyboard"
  property bool connected: false
  property bool paired: true
  property bool bonded: true
  property bool blocked: false
  property int state: connected ? 1 : 0
  property bool batteryAvailable: false
  property real battery: 0
 }
}'''
}, directory=CONNECTIVITY_DOUBLES)
CONNECTIVITY_HARNESS = base.HARNESS.replace('import Quickshell\n', 'import Quickshell\nimport Quickshell.Networking\nimport Quickshell.Bluetooth\n',1)
CONNECTIVITY_HARNESS = CONNECTIVITY_HARNESS.replace('    Settings {', '''    property var nativeNetwork: Networking
    property var nativeBluetooth: Bluetooth
    QuickSettingsState { id: quickSettings; objectName: "quickSettings" }
    Settings {''',1)
CONNECTIVITY_HARNESS = CONNECTIVITY_HARNESS.replace('settings: settings; stats: stats;', 'quickSettings: quickSettings; settings: settings; stats: stats;',1)

class Connectivity(base.UI):
 def harness_source(self):
  return CONNECTIVITY_HARNESS

 def double_import_paths(self):
  return [base.DOUBLES, CONNECTIVITY_DOUBLES]

 def setUp(self):
  super().setUp()
  for name in ['quickSettings', 'brightnessProbe', 'vpnProbe', 'wifiWriter', 'bluetoothWriter']:
   obj=self.view.rootObject().findChild(QObject,name)
   self.assertIsNotNone(obj,name)
   self.engine.globalObject().setProperty(name,self.engine.newQObject(obj))
  self.js('brightnessProbe.finish(JSON.stringify({available:false,controllable:false,message:"No supported system backlight"}),0)')

 def test_network_hotplug_and_silent_background(self):
  before=self.js('bar.osdSerial')
  self.assertEqual(self.js('quickSettings.connectionType'),'Ethernet')
  self.js('scene.nativeNetwork.wiredNetwork.connected=false')
  self.assertEqual(self.js('quickSettings.connectionType'),'Wi-Fi')
  self.assertEqual(self.js('quickSettings.network.signalPercent'),82)
  self.js('scene.nativeNetwork.wirelessNetwork.signalStrength=0.29')
  self.assertEqual(self.js('quickSettings.network.signalPercent'),29)
  self.js('scene.nativeNetwork.devices={values:[]}')
  self.assertFalse(self.js('quickSettings.wifiAvailable'))
  self.assertEqual(self.js('quickSettings.connectionType'),'Disconnected')
  self.assertEqual(self.js('bar.osdSerial'),before)

 def test_wifi_ack_failure_and_rfkill(self):
  before=self.js('bar.osdSerial')
  self.js('quickSettings.toggleWifi(bar)')
  self.assertTrue(self.js('quickSettings.wifiBusy'))
  self.assertEqual(self.js('bar.osdSerial'),before)
  self.assertEqual(self.js('wifiWriter.command.slice(-2)'),['set-wifi','0'])
  self.js('wifiWriter.finish(JSON.stringify({error:true}),0)')
  self.assertFalse(self.js('quickSettings.wifiBusy'))
  self.assertIn('failed',self.js('bar.osdLabel'))
  self.assertTrue(self.js('quickSettings.wifiEnabled'))
  self.js('quickSettings.toggleWifi(bar); scene.nativeNetwork.wifiEnabled=false; wifiWriter.finish(JSON.stringify({ok:true}),0)')
  self.assertEqual(self.js('bar.osdLabel'),'Wi-Fi disabled')
  self.js('scene.nativeNetwork.wifiHardwareEnabled=false; quickSettings.toggleWifi(bar)')
  self.assertFalse(self.js('quickSettings.wifiBusy'))

 def test_bluetooth_power_known_device_and_removal(self):
  self.js('quickSettings.toggleBluetooth(bar)')
  self.assertTrue(self.js('quickSettings.bluetoothBusy'))
  self.js('scene.nativeBluetooth.adapter.enabled=false; bluetoothWriter.finish(JSON.stringify({ok:true}),0)')
  self.assertEqual(self.js('bar.osdLabel'),'Bluetooth disabled')
  self.js('scene.nativeBluetooth.adapter.enabled=true; quickSettings.toggleDevice(scene.nativeBluetooth.keyboard,bar)')
  self.assertEqual(self.js('bar.osdLabel'),'Wireless keyboard connected')
  self.js('scene.nativeBluetooth.defaultAdapter=null')
  self.assertFalse(self.js('quickSettings.bluetoothAvailable'))
  self.js('quickSettings.toggleBluetooth(bar)')
  self.assertFalse(self.js('quickSettings.bluetoothBusy'))

 def test_brightness_and_vpn_only_on_demand(self):
  self.assertFalse(self.js('quickSettings.brightness.available'))
  self.assertFalse(self.js('vpnProbe.running'))
  self.js('quickSettings.refresh()')
  self.assertTrue(self.js('vpnProbe.running'))
  self.js('brightnessProbe.finish(JSON.stringify({available:true,controllable:true,device:"intel_backlight",percent:52,message:""}),0); vpnProbe.finish(JSON.stringify({known:true,names:["Work VPN"]}),0)')
  self.assertTrue(self.js('quickSettings.vpnKnown'))
  before=self.js('bar.osdSerial')
  self.js('quickSettings.setBrightness(70,bar)')
  self.assertEqual(self.js('bar.osdSerial'),before)
  self.js('brightnessProbe.finish(JSON.stringify({available:true,controllable:true,device:"intel_backlight",percent:70,message:""}),0)')
  self.assertEqual(self.js('bar.osdValue'),0.7)
  self.assertEqual(self.js('bar.osdLabel'),'Brightness 70%')
  self.js('quickSettings.refreshBrightness(); brightnessProbe.finish(JSON.stringify({available:false,controllable:false,message:"No supported system backlight"}),0)')
  self.assertFalse(self.js('quickSettings.brightness.available'))

 def test_connectivity_presentation(self):
  self.js('bar.openConnectivity()')
  QTest.qWait(720)
  self.assertEqual(self.js('drawer.activeKind'),'connectivity')
  self.js('brightnessProbe.finish(JSON.stringify({available:true,controllable:true,device:"intel_backlight",percent:62,message:""}),0); vpnProbe.finish(JSON.stringify({known:true,names:["Work VPN"]}),0); scene.nativeNetwork.wiredNetwork.connected=false')
  QTest.qWait(60)
  if os.environ.get('COLLECTIVE_QA_IMAGES'):
   dest=Path(os.environ['COLLECTIVE_QA_IMAGES']);dest.mkdir(parents=True,exist_ok=True)
   self.view.grabWindow().save(str(dest/'connectivity.png'))
  self.view.resize(360,420)
  QTest.qWait(100)
  self.assertTrue(self.js('drawer.bodyWidth <= drawer.width && drawer.bodyHeight + drawer.panelTop <= drawer.height'))

if __name__=='__main__':
 # Run new tests only here; the inherited suite is run separately.
 suite=unittest.TestSuite(Connectivity(name) for name in Connectivity.__dict__ if name.startswith('test_'))
 result=unittest.TextTestRunner(verbosity=2).run(suite)
 raise SystemExit(not result.wasSuccessful())
