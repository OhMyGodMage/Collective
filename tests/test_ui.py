"""Qt Quick regression harness. Quickshell/desktop services are explicit test doubles.

Runs the actual Bar, panels, drawer controller and settings with desktop doubles.
Does not validate native shaders, layer-shell, DBus, or live Elephant.
Requires PySide6 for this development test only.
"""
import faulthandler
import json
import os
from pathlib import Path
import re
import shutil
import tempfile
import unittest

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
os.environ.setdefault('QT_QUICK_BACKEND', 'software')
from PySide6.QtCore import QUrl, QObject, Qt, QPoint, QMetaObject
from PySide6.QtGui import QGuiApplication, QFontDatabase
from PySide6.QtQml import QQmlComponent
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest

ROOT = Path(os.environ.get("COLLECTIVE_SOURCE", Path(__file__).resolve().parents[1])).resolve()
TEMP = tempfile.TemporaryDirectory()
WORK = Path(TEMP.name)
DOUBLES = WORK / "qml-doubles"
DOUBLES.mkdir(parents=True, exist_ok=True)
TEST_ROOT = WORK / "collective-source"
# The UI suite exercises Bar/panels/drawers, not wallpaper extraction. Mirror the
# staged source and replace the whole WallpaperPalette service with an explicit
# deterministic double. This keeps the plain PySide QQmlEngine away from native
# Quickshell ColorQuantizer/FileView service behavior while the later `qs --path`
# smoke still loads the untouched staged source and real native types.
shutil.copytree(ROOT, TEST_ROOT, symlinks=True)
(TEST_ROOT / "services" / "WallpaperPalette.qml").write_text(r'''import QtQuick
QtObject {
    property string screenName: ""
    property bool passive: false
    readonly property bool enabled: false
    readonly property int gradientMode: 0
    readonly property color hubColor: "#ffffff"
    readonly property color centerColor: "#ffffff"
    readonly property color statusColor: "#ffffff"
    readonly property color materialHubColor: "#130714"
    readonly property color materialCenterColor: "#130714"
    readonly property color materialStatusColor: "#130714"
    readonly property real frameStrength: 0
    readonly property real materialStrength: 0
    readonly property bool configWriting: false

    // Match the production WallpaperPalette public API. The UI harness disables
    // wallpaper extraction, but Theme Studio still binds to these members.
    function adjustmentValue(group, channel) { return 0 }
    function setAdjustment(group, channel, value, persist) { return true }
    function setStrength(group, value, persist) { return true }
    function setEnabled(value) { return true }
    function resetAdjustments() { return true }
}
''')
errors = []

def collect_qml_warnings(warnings):
    # QQmlEngine delivers warnings through its own thread-affine signal.
    # A Python qInstallMessageHandler callback is process-global and may be
    # invoked from Qt worker/render threads while Python is blocked in
    # QQuickView.setSource(), creating a GIL deadlock.
    for warning in warnings:
        message = warning.toString()
        if re.search(r'ReferenceError|TypeError|Cannot assign|Cannot read|is not a function|Binding loop|Unable to assign', message):
            errors.append(message)
        elif 'failed' in message.lower():
            print(message)

app = QGuiApplication.instance() or QGuiApplication([])


def module(name, files, directory=None):
    path = (directory or DOUBLES) / name.replace('.', '/')
    path.mkdir(parents=True, exist_ok=True)
    entries = ['module ' + name]
    for typename, text in files.items():
        (path / (typename + '.qml')).write_text(text)
        entries.append(('singleton ' if text.startswith('pragma Singleton') else '') + typename + ' 1.0 ' + typename + '.qml')
    (path / 'qmldir').write_text('\n'.join(entries) + '\n')

module('Quickshell', {
    'Scope': 'import QtQuick\nItem {}',
    'Quickshell': '''pragma Singleton
import QtQuick
QtObject {
    property var commands: []
    function env(name) { return name === "HOME" ? "/tmp/collective-ui-test" : "" }
    function execDetached(args) { commands = commands.concat([args]) }
    function iconPath(name, fallback) { return "" }
}''',
    'SystemClock': 'import QtQuick\nQtObject { enum Precision { Minutes } property int precision: 0; property date date: new Date(2026, 8, 14, 18, 34) }',
    'PopupWindow': '''import QtQuick
Item {
    visible: false
    property bool grabFocus: false
    property color color: "transparent"
    property Anchor anchor: Anchor {}
}''',
    'Anchor': 'import QtQuick\nQtObject { property Item item; property int edges: 0; property int gravity: 0; property int adjustment: 0; property rect rect: Qt.rect(0,0,0,0); property Margins margins: Margins {} }',
    'Margins': 'import QtQuick\nQtObject { property real top: 0 }',
    'PopupAdjustment': 'import QtQuick\nQtObject { enum Adjustment { Slide, SlideX, FlipY } }',
    'Edges': 'import QtQuick\nQtObject { enum Edge { Bottom, Left, Right } }'
})
module('Quickshell.Io', {
    'Process': '''import QtQuick
QtObject {
    property var command: []
    property bool running: false
    property bool stdinEnabled: false
    property QtObject stdout
    property QtObject stderr
    property string written: ""
    signal started()
    signal exited(int code, int status)
    onRunningChanged: { if (running) Qt.callLater(started) }
    function write(data) { written = data }
    function exec(args) { command = args; running = true }
    function finish(text, code) { if (stdout) stdout.text = text; running = false; exited(code, 0) }
}''',
    'StdioCollector': 'import QtQuick\nQtObject { property string text: "" }',
    'SplitParser': 'import QtQuick\nQtObject { signal read(string data) }',
    'FileView': '''import QtQuick
QtObject {
    property string path: ""
    property bool printErrors: false
    property bool watchChanges: false
    property bool atomicWrites: true
    property bool blockLoading: false
    property bool loaded: true
    property string stored: "{}"
    property bool failSaving: false
    signal loaded()
    signal fileChanged()
    signal saved()
    signal saveFailed(int error)
    function reload() {}
    function text() { return stored }
    function setText(value) { if (failSaving) { saveFailed(1); return }; stored = value; saved(); fileChanged() }
}''',
    'IpcHandler': 'import QtQuick\nQtObject { property string target: "" }'
})
module('Quickshell.Widgets', {
    'IconImage': 'import QtQuick\nImage { property int implicitSize: 24; width: implicitSize; height: implicitSize }'
})
module('Quickshell.Services.Pipewire', {
    'Pipewire': '''pragma Singleton
import QtQuick
QtObject {
    property var defaultAudioSink: null
    property var defaultAudioSource: null
    property var preferredDefaultAudioSink: null
    property var preferredDefaultAudioSource: null
    // AudioPanel attaches Connections directly to Pipewire.nodes/linkGroups, so
    // the test doubles must be QObject-backed models rather than JS objects.
    // Their .values payload remains a normal array of QObject-backed test nodes.
    property QtObject nodes: QtObject { property var values: [] }
    property QtObject linkGroups: QtObject { property var values: [] }
}''',
    'PwObjectTracker': 'import QtQuick\nQtObject { property var objects: [] }',
    'PwLinkState': 'import QtQuick\nQtObject { enum State { Active } }'
})

module('Quickshell.Services.Mpris', {
    'Mpris': '''pragma Singleton
import QtQuick
QtObject { property var players: ({values: []}) }''',
    'MprisLoopState': 'import QtQuick\nQtObject { enum State { None, Track, Playlist } }'
})

module('Quickshell.Services.SystemTray', {
    'SystemTray': 'pragma Singleton\nimport QtQuick\nQtObject { property var items: [] }',
    'Status': 'import QtQuick\nQtObject { enum State { Passive } }'
})


font_path = os.environ.get("COLLECTIVE_QA_FONT")
if font_path: QFontDatabase.addApplicationFont(font_path)
HARNESS = '''import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "ROOT" as Collective
import "ROOT/components"
import "ROOT/services"
Item {
    width: 1280; height: 720
    property var recordedCommands: Quickshell.commands
    Rectangle { anchors.fill: parent; color: "#242630" }
    Settings { id: settings; objectName: "settings" }
    Settings {
        id: monitorSettings; objectName: "monitorSettings"
        globalSettingsOwner: settings
        screenName: "DP-2"
    }
    QtObject {
        id: stats; objectName: "stats"
        property real cpuUsage: 19
        property string cpuTemp: "48.0"
        property real gpuUsage: 24
        property string gpuTemp: "52.0"
        property double ramTotalBytes: 34359738368
        property real ramPercent: 32
        property string ramUsage: "10.2 / 32 GiB"
        property double vramTotalBytes: 17179869184
        property real vramPercent: 20
        property string vramUsage: "3.2 / 16 GiB"
        property double storageTotalBytes: 4000000000000
        property real storagePercent: 42
        property string storageUsed: "1.4 TiB"
        property string storageTotal: "3.6 TiB"
        property string storageFree: "2.2 TiB"
        property string powerProfile: "balanced"
        function runProfileProbe() {}
    }
    QtObject { id: compositor; objectName: "compositorState"; property int focusedWindowId: -1; property var windows: []; property var workspaces: []; property string focusedTitle: "Desktop" }
    QtObject { id: win; function itemPosition(item) {return {x: item ? item.mapToItem(null,0,0).x : 180, y: 4}} }
    Rectangle { width: parent.width; height: 30; color: bar.background }
    Collective.Bar {
        id: bar; objectName: "bar"
        width: parent.width; height: 30
        settings: settings; stats: stats; compositor: compositor; barWindow: win; popoutHost: drawer; screenName: "DP-1"
    }
    LivingFrame { theme: bar; popoutHost: drawer; anchors.fill: parent }
    ContextOsd { bar: bar; theme: bar; z: 3 }
    // Geometry stand-in ONLY: this test does not render the native SDF.
    Rectangle { x: drawer.surfaceX; y: drawer.surfaceY; width: drawer.surfaceWidth; height: drawer.surfaceHeight;
        color: bar.background; radius: drawer.bodyRadius; visible: drawer.windowVisible }
    PopoutHost { id: drawer; objectName: "drawer"; theme: bar; stats: stats; barWindow: win;
        deformationMatrix: Qt.matrix4x4(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1) }
    QtObject {
        id: outputAudio
        property real volume: 0.52
        property bool muted: false
    }
    QtObject {
        id: outputNode
        property string name: "output-main"
        property string description: "Speakers · Built-in audio"
        property bool ready: true
        property bool isStream: false
        property bool isSink: true
        property var audio: outputAudio
    }
    QtObject {
        id: inputAudio
        property real volume: 0.7
        property bool muted: false
    }
    QtObject {
        id: inputNode
        property string name: "input-main"
        property string description: "USB microphone"
        property bool ready: true
        property bool isStream: false
        property bool isSink: false
        property var audio: inputAudio
    }
    QtObject {
        id: alternateOutput
        property string name: "output-alternate"
        property string description: "USB headphones"
        property bool ready: false
        property bool isStream: false
        property bool isSink: true
        property var audio: outputAudio
    }
    QtObject {
        id: alternateInput
        property string name: "input-alternate"
        property string description: "Headset microphone"
        property bool ready: false
        property bool isStream: false
        property bool isSink: false
        property var audio: inputAudio
    }
    QtObject {
        id: videoNode
        property bool ready: true
        property bool isStream: false
        property bool isSink: true
        property var audio: null
    }
    QtObject {
        id: applicationStream
        property bool ready: true
        property bool isStream: true
        property bool isSink: true
        property var audio: outputAudio
    }
    property var requestedSink: Pipewire.preferredDefaultAudioSink
    property var requestedSource: Pipewire.preferredDefaultAudioSource
    function multipleDevices() {
        alternateOutput.ready=false
        alternateInput.ready=false
        Pipewire.nodes.values=[outputNode,inputNode,alternateOutput,alternateInput,videoNode,applicationStream]
    }
    function confirmDevice(output) {
        const node=output ? Pipewire.preferredDefaultAudioSink : Pipewire.preferredDefaultAudioSource
        if (!node) return
        node.ready=true
        if (output) Pipewire.defaultAudioSink=node
        else Pipewire.defaultAudioSource=node
    }
    function removeAlternates() { Pipewire.nodes.values=[outputNode,inputNode] }
    function singleDeviceWithoutDefault() {
        Pipewire.defaultAudioSink=null
        Pipewire.nodes.values=[alternateOutput]
    }
    Component.onCompleted: {
        Pipewire.defaultAudioSink = outputNode
        Pipewire.defaultAudioSource = inputNode
        Pipewire.nodes.values = [outputNode,inputNode]
    }
}'''.replace('ROOT', TEST_ROOT.as_uri())
path = DOUBLES / 'Harness.qml'
path.write_text(HARNESS)

class UI(unittest.TestCase):
    def harness_source(self):
        return HARNESS

    def double_import_paths(self):
        return [DOUBLES]

    def setUp(self):
        path.write_text(self.harness_source(), encoding="utf-8")
        errors.clear()
        self.view = QQuickView()
        self.view.engine().warnings.connect(collect_qml_warnings)
        self.view.setResizeMode(QQuickView.SizeRootObjectToView)
        for import_path in self.double_import_paths():
            self.view.engine().addImportPath(str(import_path))
        self.view.setSource(QUrl.fromLocalFile(str(path)))
        self.assertEqual(self.view.status(), QQuickView.Ready, str(self.view.errors()))
        self.view.resize(1280,720)
        self.view.show()
        QTest.qWait(30)
        self.engine = self.view.engine()
        for name in ['drawer', 'settings', 'bar', 'stats', 'profileSwitcher', 'audioPanel', 'audioOutput', 'audioInput', 'systemCpuCard', 'systemRamCard', 'systemGpuCard', 'systemVramCard', 'collectiveRuntime', 'compositorState', 'windowContext', 'configurationLab', 'workspaceRail', 'workspaceEnhancer', 'globalSettingsFile', 'monitorSettings']:
            obj = self.view.rootObject().findChild(QObject, name)
            self.assertIsNotNone(obj, name)
            self.engine.globalObject().setProperty(name, self.engine.newQObject(obj))
        self.engine.globalObject().setProperty('scene', self.engine.newQObject(self.view.rootObject()))

    def js(self, code):
        result = self.engine.evaluate(code)
        self.assertFalse(result.isError(), result.toString())
        return result.toVariant()

    def tearDown(self):
        self.view.close()
        self.view.deleteLater()
        QTest.qWait(10)
        self.assertEqual(errors, [])

    def test_monitor_settings_reuse_the_single_global_file_watcher(self):
        global_files = self.view.rootObject().findChildren(QObject, "globalSettingsFile")
        shared_files = self.view.rootObject().findChildren(QObject, "sharedGlobalSettingsFile")
        self.assertEqual(len(global_files), 1)
        self.assertEqual(len(shared_files), 1)
        self.assertTrue(bool(global_files[0].property("watchChanges")))
        self.assertFalse(bool(shared_files[0].property("watchChanges")))
        self.assertTrue(self.js("monitorSettings.globalSettingsOwner === settings"))

    def test_monitor_settings_inherit_global_values_and_override_locally(self):
        global_files = self.view.rootObject().findChildren(QObject, "globalSettingsFile")
        global_file = next(item for item in global_files if bool(item.property("watchChanges")))
        monitor_files = self.view.rootObject().findChildren(QObject, "monitorSettingsFile")
        monitor_file = next(item for item in monitor_files if "DP-2" in str(item.property("path")))

        global_file.setProperty("stored", json.dumps({"interface": {"scene": "gaming"}}))
        monitor_file.setProperty("stored", "{}")
        self.js("settings.reloadSettings()")
        QTest.qWait(10)
        self.assertEqual(self.js("settings.sceneMode"), "gaming")
        self.assertEqual(self.js("monitorSettings.sceneMode"), "gaming")

        monitor_file.setProperty("stored", json.dumps({"interface": {"scene": "media"}}))
        self.js("monitorSettings.reloadSettings()")
        self.assertEqual(self.js("settings.sceneMode"), "gaming")
        self.assertEqual(self.js("monitorSettings.sceneMode"), "media")

    def test_per_output_settings_writes_delegate_to_global_owner(self):
        global_files = self.view.rootObject().findChildren(QObject, "globalSettingsFile")
        global_file = next(item for item in global_files if bool(item.property("watchChanges")))
        global_file.setProperty("stored", "{}")

        self.js('monitorSettings.writeGlobalSetting("stage", "enabled", false)')
        stored = json.loads(global_file.property("stored"))
        self.assertIs(stored["stage"]["enabled"], False)
        self.assertFalse(self.js("settings.settingsWriting || monitorSettings.settingsWriting"))
        self.assertEqual(self.js("monitorSettings.settingsWriteError"), "")

    def test_all_drawers_and_small_output(self):
        for kind in ['hub', 'storage', 'system', 'audio', 'media', 'profile', 'calendar', 'connectivity', 'lab']:
            self.js('drawer.open("' + kind + '", null)')
            QTest.qWait(750)
            self.assertEqual(self.js('drawer.activeKind'),kind)
            self.assertFalse(self.js('drawer.busy'))
            self.assertAlmostEqual(self.js('drawer.morph'),1)
            self.assertTrue(self.js('drawer.bodyX >= 0 && drawer.bodyX + drawer.bodyWidth <= drawer.width'))
            folder=os.environ.get('COLLECTIVE_QA_IMAGES')
            if folder:
                Path(folder).mkdir(parents=True,exist_ok=True)
                self.view.grabWindow().save(str(Path(folder)/(kind+'.png')))
        self.view.resize(320,240)
        QTest.qWait(30)
        self.assertTrue(self.js('drawer.bodyWidth <= drawer.width && drawer.bodyHeight + drawer.panelTop <= drawer.height'))

    def test_click_during_close_opens_latest_drawer(self):
        self.js('drawer.open("hub", null)')
        QTest.qWait(360)
        self.js('drawer.closeHost()')
        QTest.qWait(45)
        self.js('drawer.toggle("audio", null); drawer.toggle("storage", null)')
        QTest.qWait(800)
        self.assertEqual(self.js('drawer.activeKind'), 'storage')
        self.assertTrue(self.js('drawer.windowVisible && !drawer.busy'))

    def test_corner_first_and_contained(self):
        # Hit the dedicated hub at the far left, then verify its drawer opens.
        QTest.mouseClick(self.view,Qt.LeftButton,Qt.NoModifier,QPoint(25,17))
        QTest.qWait(380)
        self.assertEqual(self.js('drawer.activeKind'), 'hub')
        self.assertEqual(self.js('bar.height'), 30)

    def test_profile_command_validation(self):
        self.js('bar.setPowerProfile("invalid")')
        self.assertFalse(self.js('bar.profileBusy'))
        self.js('bar.setPowerProfile("performance")')
        self.assertTrue(self.js('bar.profileBusy'))
        command=self.js('profileSwitcher.command')
        self.assertEqual(command[-3:], ['ActiveProfile','s','performance'])
        self.js('profileSwitcher.finish("",1)')
        self.assertIn('Could not apply',self.js('bar.profileError'))
        QTest.qWait(270)
        self.assertFalse(self.js('bar.profileBusy'))

    def find_item(self, name):
        def find(item):
            if item.objectName() == name:
                return item
            for child in item.childItems():
                result = find(child)
                if result is not None:
                    return result
            return None
        item = find(self.view.rootObject())
        self.assertIsNotNone(item, name)
        return item

    def click_item(self, name):
        item = self.find_item(name)
        point=item.mapToScene(__import__('PySide6.QtCore',fromlist=['QPointF']).QPointF(item.width()/2,item.height()/2))
        QTest.mouseClick(self.view,Qt.LeftButton,Qt.NoModifier,point.toPoint())

    def activate_item(self, name):
        # Command-mapping tests should exercise the button's semantic click,
        # not depend on whether a deep drawer row is physically in the current
        # viewport. Pointer geometry is covered separately by interaction tests.
        item = self.find_item(name)
        self.assertTrue(QMetaObject.invokeMethod(item, 'click'), name)

    def test_hub_command_and_profile_tile(self):
        actions=[('lock',['loginctl','lock-session']),('suspend',['systemctl','suspend']),
                 ('logout',['/tmp/collective-ui-test/.local/bin/collective-logout']),
                 ('reboot',['systemctl','reboot']),('shutdown',['systemctl','poweroff']),('search',['walker'])]
        for name,command in actions:
            self.js('drawer.open("hub",null)')
            QTest.qWait(370)
            self.activate_item('hub-'+name)
            self.assertEqual(self.js('scene.recordedCommands[scene.recordedCommands.length-1]'),command)
            QTest.qWait(350)
        self.js('drawer.open("profile",null)')
        QTest.qWait(370)
        self.activate_item('profile-performance')
        self.assertEqual(self.js('profileSwitcher.command[profileSwitcher.command.length-1]'),'performance')

    def test_audio_controls_write_through_and_clamp(self):
        self.js('drawer.open("audio",null)')
        QTest.qWait(370)
        self.js('audioOutput.muteToggled()')
        self.assertTrue(self.js('audioOutput.muted'))
        self.js('audioInput.valueEdited(1.25)')
        self.assertAlmostEqual(self.js('audioInput.value'),1.25)
        slider=self.view.rootObject().findChild(QObject,'audioOutput').findChild(QObject,'volumeSlider')
        self.assertIsNotNone(slider)
        point=slider.mapToScene(__import__('PySide6.QtCore',fromlist=['QPointF']).QPointF(slider.width()*0.75,slider.height()/2))
        QTest.mouseClick(self.view,Qt.LeftButton,Qt.NoModifier,point.toPoint())
        self.assertGreater(self.js('audioOutput.value'),1.0)
        self.assertLessEqual(self.js('audioOutput.value'),1.5)

    def test_unbound_alternates_are_discovered(self):
        self.js('scene.multipleDevices()')
        self.assertEqual(self.js('audioOutput.deviceCount'),2)
        self.assertEqual(self.js('audioInput.deviceCount'),2)

    def test_named_picker_selects_both_directions(self):
        self.js('scene.multipleDevices(); drawer.open("audio",null)')
        QTest.qWait(370)
        self.js('audioPanel.selectNode(audioPanel.hardwareNodes(true)[1], true)')
        self.js('audioPanel.selectNode(audioPanel.hardwareNodes(false)[1], false)')
        self.assertIn('alternate',self.js('scene.requestedSink.name'))
        self.assertIn('alternate',self.js('scene.requestedSource.name'))

    def test_device_list_tracks_hotplug(self):
        self.js('scene.multipleDevices()')
        self.assertEqual(self.js('audioOutput.deviceCount'),2)
        self.js('scene.removeAlternates()')
        self.assertEqual(self.js('audioOutput.deviceCount'),1)
        self.assertEqual(self.js('audioInput.deviceCount'),1)
        self.js('scene.multipleDevices()')
        self.assertEqual(self.js('audioInput.deviceCount'),2)

    def test_single_device_recovery_without_default(self):
        self.js('scene.singleDeviceWithoutDefault()')
        self.assertEqual(self.js('audioOutput.deviceCount'),1)
        self.js('audioPanel.selectNode(audioPanel.hardwareNodes(true)[0], true)')
        self.assertEqual(self.js('scene.requestedSink.name'),'output-alternate')

    def test_audio_title_cycles_devices_and_picker_remains_available(self):
        self.js('scene.multipleDevices(); drawer.open("audio",null)')
        QTest.qWait(370)
        self.js('audioOutput.cycleRequested()')
        self.assertEqual(self.js('scene.requestedSink.name'),'output-alternate')
        self.js('audioInput.cycleRequested()')
        self.assertEqual(self.js('scene.requestedSource.name'),'input-alternate')
        self.assertTrue(self.js('audioOutput.canSelectDevice && audioInput.canSelectDevice'))

    def test_system_cards_expand(self):
        self.js('drawer.open("system",null)')
        QTest.qWait(370)
        self.assertTrue(self.js('systemCpuCard.expandable'))
        before=self.js('systemCpuCard.implicitHeight')
        self.js('systemCpuCard.expanded=true')
        QTest.qWait(220)
        self.assertTrue(self.js('systemCpuCard.expanded'))
        self.assertGreater(self.js('systemCpuCard.implicitHeight'),before)

    def test_unavailable_metrics(self):
        self.js('stats.storageTotalBytes=0; stats.vramTotalBytes=0; stats.gpuTemp="--"; stats.ramTotalBytes=0; drawer.open("system",null)')
        QTest.qWait(360)
        self.assertEqual(errors, [])

    def test_context_tracks_actual_focus_id_and_has_one_surface(self):
        self.js('compositorState.windows=[{id:10,app_id:"org.mozilla.firefox",title:"Docs",is_focused:true},{id:20,app_id:"foot",title:"Terminal",is_focused:false}]; compositorState.focusedWindowId=20')
        self.assertEqual(self.js('bar.contextTitle'),'Terminal')
        self.assertEqual(self.js('bar.contextApp'),'foot')
        self.assertEqual(self.js('windowContext.appLabel'),'foot')
        self.js('compositorState.focusedWindowId=10')
        self.assertEqual(self.js('bar.contextTitle'),'Docs')
        self.view.resize(1920,1080)
        QTest.qWait(50)
        self.assertTrue(self.js('windowContext.visible && windowContext.width > 0'))
        self.assertEqual(len(self.view.rootObject().findChildren(QObject,'windowContext')),1)

    def test_workspace_mapping_direction_and_settling(self):
        self.assertEqual(self.js('workspaceRail.displayLabel({name:"MAIN",idx:7})'),'I')
        self.assertEqual(self.js('workspaceRail.displayLabel({name:"",idx:3})'),'III')
        self.js('settings.workspaceIcons={work:"X"}')
        self.assertEqual(self.js('workspaceRail.displayLabel({name:"work",idx:2})'),'X')
        self.assertEqual(self.js('workspaceRail.displayLabel({name:"personal",idx:4})'),'personal')
        self.js('compositorState.workspaces=[{id:1,idx:1,name:"main",is_focused:true},{id:2,idx:2,is_focused:false}]')
        self.js('compositorState.workspaces=[{id:1,idx:1,name:"main",is_focused:false},{id:2,idx:2,is_focused:true}]')
        self.assertEqual(self.js('workspaceEnhancer.direction'),1)
        QTest.qWait(580)
        self.assertEqual(self.js('workspaceEnhancer.trail'),0)
        self.js('settings.sceneMode="gaming"; compositorState.workspaces=[{id:1,idx:1,is_focused:true},{id:2,idx:2,is_focused:false}]')
        self.assertEqual(self.js('workspaceEnhancer.direction'),-1)
        self.assertEqual(self.js('workspaceEnhancer.trail'),0)

    def test_attention_routes_before_osd_and_coalesces(self):
        self.js('settings.sceneMode="focus"; bar.osdPriorityUntil=0')
        serial=self.js('bar.osdSerial')
        self.js('bar.publishCollectiveAttention("test","informational","Background update","","background","")')
        self.assertEqual(self.js('bar.osdSerial'),serial)
        self.js('bar.publishCollectiveAssistant("approval","Review required","Check evidence")')
        self.assertEqual(self.js('bar.osdSerial'),serial+1)
        self.assertEqual(self.js('bar.osdDetail'),'Check evidence')
        self.js('bar.publishCollectiveAssistant("approval","Review required","Check evidence")')
        self.assertEqual(self.js('bar.osdSerial'),serial+1)
        self.js('bar.showOsd("volume","","Volume 50%",0.5,50)')
        self.assertEqual(self.js('bar.osdSerial'),serial+1)
        self.js('bar.osdPriorityUntil=0; bar.showOsd("volume","","Volume 51%",0.51,50)')
        self.assertEqual(self.js('bar.osdSerial'),serial+2)
        self.assertAlmostEqual(self.js('bar.osdValue'),0.51)

    def test_lab_persistence_revert_and_async_failure(self):
        self.js('drawer.open("lab",null)')
        QTest.qWait(360)
        self.js('configurationLab.toggle("reduceMotion"); configurationLab.applyCandidate()')
        QTest.qWait(20)
        self.assertTrue(self.js('settings.attentionPolicy.reduceMotion'))
        self.assertFalse(self.js('configurationLab.dirty || configurationLab.pending'))
        self.assertTrue(self.js('JSON.parse(globalSettingsFile.stored).attention.reduceMotion'))
        self.js('configurationLab.toggle("gamingVrrIntent"); configurationLab.resetCandidate()')
        self.assertFalse(self.js('configurationLab.candidate.gamingVrrIntent'))
        self.js('globalSettingsFile.failSaving=true; configurationLab.toggle("gamingVrrIntent"); configurationLab.applyCandidate()')
        self.assertFalse(self.js('settings.attentionPolicy.gamingVrrIntent'))
        self.assertTrue(self.js('configurationLab.dirty'))
        self.assertFalse(self.js('configurationLab.pending'))
        self.assertIn('Could not save',self.js('configurationLab.message'))

    def test_lab_rejects_stale_candidate(self):
        self.js('drawer.open("lab",null)')
        QTest.qWait(360)
        self.js('configurationLab.toggle("reduceMotion"); settings.attentionPolicy={suppressLowPriority:true}')
        self.assertTrue(self.js('configurationLab.conflicted'))
        self.js('configurationLab.applyCandidate()')
        self.assertFalse(self.js('configurationLab.pending'))

if __name__ == '__main__':
    faulthandler.enable()
    # The full suite normally completes in well under 20 seconds. If Qt/QML
    # deadlocks, emit the Python stack while the installer still streams output.
    faulthandler.dump_traceback_later(45, repeat=False)
    unittest.main(verbosity=2, buffer=False)
