"""Exercise the real Fish transaction using explicit qs doubles and native-build tripwires.

Set COLLECTIVE_BASE to a complete v3.6.0 tree and COLLECTIVE_FISH to Fish.
This does not build native code or launch a compositor.
"""
import hashlib
import pytest
import json
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
import runpy

PATCH = Path(__file__).resolve().parents[1]
INSTALLER = Path(os.environ.get('COLLECTIVE_INSTALLER', PATCH.parent / 'install-collective-v3.7.0.fish')).expanduser()
BASE_VALUE = os.environ.get('COLLECTIVE_BASE')
if not BASE_VALUE:
    pytest.skip('legacy installer test requires COLLECTIVE_BASE pointing to a v3.6.0 tree', allow_module_level=True)
BASE = Path(BASE_VALUE).expanduser().resolve()
if not BASE.is_dir():
    pytest.skip(f'legacy installer baseline is unavailable: {BASE}', allow_module_level=True)
if not INSTALLER.is_file():
    pytest.skip(f'legacy installer script is unavailable: {INSTALLER}', allow_module_level=True)
FISH = str(Path(os.environ.get('COLLECTIVE_FISH', '/usr/bin/fish')).resolve())

MOCK = '''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
root=Path(os.environ['COLLECTIVE_TEST_STATE']); root.mkdir(exist_ok=True)
a=sys.argv[1:]; name=Path(sys.argv[0]).name
if name=='cmake':
 if any(s.startswith('-DCMAKE_INSTALL_PREFIX=') for s in a):
  (root/'prefix').write_text(next(s.split('=',1)[1] for s in a if s.startswith('-DCMAKE_INSTALL_PREFIX=')))
 elif '--install' in a:
  p=Path((root/'prefix').read_text())/'Caelestia'
  (p/'Blobs').mkdir(parents=True); (p/'lib').mkdir()
  (p/'Blobs/qmldir').write_text('module Caelestia.Blobs')
  (p/'Blobs/mock.so').touch(); (p/'lib/mock.so').touch()
elif name=='setsid':
 os.execvp(a[1],a[1:])
elif name=='qs':
 running=root/'running'; launches=root/'launches'
 if a[0]=='kill': running.unlink(missing_ok=True)
 elif a[0]=='list':
  if running.exists(): print('Instance test: Collective')
 else:
  count=int(launches.read_text())+1 if launches.exists() else 1
  launches.write_text(str(count))
  if os.environ.get('COLLECTIVE_TEST_FAIL')=='startup' and count==1:
   print('TypeError: injected startup failure')
  else:
   running.touch(); print('INFO: Configuration Loaded')
'''

class Installer(unittest.TestCase):
    def run_case(self, mode):
        with tempfile.TemporaryDirectory(prefix='collective-transaction-qa-') as temp:
            temp=Path(temp); home=temp/'home'; target=home/'.config/quickshell/collective'
            target.parent.mkdir(parents=True)
            shutil.copytree(BASE,target,symlinks=True)
            native=target/'qml/Caelestia'
            (native/'Blobs').mkdir(parents=True,exist_ok=True)
            (native/'lib').mkdir(parents=True,exist_ok=True)
            (native/'Blobs/qmldir').write_text('module Caelestia.Blobs')
            (native/'Blobs/mock.so').write_bytes(b'original plugin')
            (native/'lib/mock.so').write_bytes(b'original backing library')
            marker=target/'qa-original.txt'; marker.write_text('rollback sentinel\n')
            config=home/'.config/collective'; config.mkdir(parents=True)
            settings=config/'bar.json'; settings.write_text(json.dumps({'appearance':{'material':'#18212b'},'custom':{'preserve':True}})+'\n')
            snapshot=runpy.run_path(str(PATCH/'scripts/verify-backup.py'))['snapshot']
            original_tree=snapshot(target)
            original_settings=settings.read_bytes()
            if mode=='settings': settings.write_text('{"layout": false}')
            state=temp/'state'; state.mkdir(); (state/'running').touch()
            bin_dir=temp/'bin'; bin_dir.mkdir()
            for name in ['cmake','qs','setsid','ninja','walker','elephant']:
                path=bin_dir/name; path.write_text(MOCK); path.chmod(0o755)
            archive=temp/'patch.tar.gz'
            with tarfile.open(archive,'w:gz') as tf:
                tf.add(PATCH,arcname='collective-v3.7.0-patch',filter=lambda info: None if '__pycache__' in info.name else info)
            digest=hashlib.sha256(archive.read_bytes()).hexdigest()
            script=temp/'install.fish'
            text=INSTALLER.read_text()
            # Rewrite only the expected archive digest for this exact QA archive.
            import re
            text=re.sub(r'set -g expected_archive_sha .*', 'set -g expected_archive_sha '+digest,text)
            script.write_text(text)
            if mode=='checksum': archive.write_bytes(archive.read_bytes()+b'tampered')
            env=dict(os.environ,HOME=str(home),PATH=str(bin_dir)+':'+os.environ['PATH'],COLLECTIVE_TEST_STATE=str(state),COLLECTIVE_TEST_FAIL=mode)
            result=subprocess.run([FISH,str(script),str(archive)],env=env,capture_output=True,text=True,timeout=40)
            if mode=='success':
                self.assertEqual(result.returncode,0,result.stdout+result.stderr)
                self.assertTrue((target/'modules/CornerHub.qml').exists())
                self.assertIn('DevicePicker {',(target/'panels/AudioPanel.qml').read_text())
                self.assertIn('function cycleNode(output)',(target/'panels/AudioPanel.qml').read_text())
                self.assertIn('outlined: false',(target/'modules/Media.qml').read_text())
                self.assertIn('property bool closeVisible: false',(target/'components/DrawerHeader.qml').read_text())
                self.assertIn('id: drawerDismissArea',(target/'components/ShellSurface.qml').read_text())
                self.assertIn('Behavior on animatedValue',(target/'components/StatCard.qml').read_text())
                self.assertTrue((target/'panels/MediaPanel.qml').exists())
                for rel in ['services/QuickSettingsState.qml','services/NetworkBackend.qml','services/BluetoothBackend.qml','panels/ConnectivityPanel.qml','scripts/quick-settings.py']:
                    self.assertEqual((target/rel).read_bytes(),(PATCH/rel).read_bytes())
                self.assertIn('activeText: barTheme.goldLight',(target/'modules/PowerProfile.qml').read_text())
                self.assertTrue((target/'components/LivingFrame.qml').exists())
                self.assertIn('property real sceneProgress',(target/'components/DrawerPage.qml').read_text())
                self.assertIn('function setScene(mode)',(target/'services/SceneController.qml').read_text())
                self.assertIn('label: "Applications"',(target/'panels/AudioPanel.qml').read_text())
                self.assertIn('label: "Microphone use"',(target/'panels/AudioPanel.qml').read_text())
                self.assertTrue((target/'panels/WindowPanel.qml').exists())
                self.assertIn('toggle-window-floating',(target/'panels/WindowPanel.qml').read_text())
                self.assertIn('function localActionResults(query)',(target/'components/SearchDrawer.qml').read_text())
                self.assertIn('property bool playerPinned: false',(target/'panels/MediaPanel.qml').read_text())
                self.assertIn('Preview 20s',(target/'components/ConfigurationLab.qml').read_text())
                self.assertIn('contextVisible',(target/'modules/Media.qml').read_text())
                self.assertTrue(json.loads(settings.read_text())['custom']['preserve'])
                self.assertEqual(json.loads(settings.read_text())['appearance']['material'],'#18212b')
                self.assertEqual((native/'Blobs/mock.so').read_bytes(),b'original plugin')
                self.assertFalse((state/'prefix').exists(), 'must not invoke native build')
                self.assertEqual(json.loads(settings.read_text())['workspaces']['labels']['main'],'1')
                self.assertTrue(list(target.parent.glob('collective-pre-v3.7.0-*')))
            else:
                self.assertNotEqual(result.returncode,0,result.stdout)
                self.assertEqual(snapshot(target),original_tree)
                self.assertEqual(marker.read_text(),'rollback sentinel\n')
                self.assertEqual((target/'Bar.qml').read_bytes(),(BASE/'Bar.qml').read_bytes())
                self.assertTrue((state/'running').exists())
                if mode=='startup':
                    self.assertEqual(settings.read_bytes(),original_settings)
                    self.assertIn('rolled back automatically',result.stdout)
                else:
                    self.assertFalse((state/'launches').exists())
                    self.assertIn('checksum mismatch' if mode=='checksum' else 'could not migrate/merge',result.stdout)

    def test_success(self): self.run_case('success')
    def test_startup_failure_restores_exact_tree_and_settings(self): self.run_case('startup')
    def test_bad_settings_preserve_running_shell(self): self.run_case('settings')
    def test_checksum_failure_preserves_running_shell(self): self.run_case('checksum')

if __name__=='__main__': unittest.main(verbosity=2)
