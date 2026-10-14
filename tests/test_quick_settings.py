"""Bounded helpers, radio acknowledgements, escaped VPN names and migration."""
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
def load(name, path):
 spec=importlib.util.spec_from_file_location(name,path)
 module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module
helper=load('helper',ROOT/'scripts/quick-settings.py')
migration=load('migration',ROOT/'scripts/merge-settings.py')

class Helpers(unittest.TestCase):
 def test_unsupported_backlight(self):
  with tempfile.TemporaryDirectory() as path:
   self.assertFalse(helper.brightness(root=Path(path))['available'])
 def test_backlight_read_write_and_device_validation(self):
  with tempfile.TemporaryDirectory() as path:
   root=Path(path); device=root/'panel';device.mkdir()
   (device/'max_brightness').write_text('1000');(device/'brightness').write_text('420')
   with patch.object(helper.shutil,'which',return_value=None):
    self.assertEqual(helper.brightness(root=root)['percent'],42)
    self.assertEqual(helper.brightness(67,'panel',root)['percent'],67)
    self.assertFalse(helper.brightness(50,'../panel',root)['available'])
    for value in [0,101,float('nan')]:
     with self.assertRaises(ValueError): helper.brightness(value,'panel',root)
    with patch.object(helper.os,'access',return_value=False):
     self.assertFalse(helper.brightness(root=root)['controllable'])
     with self.assertRaises(ValueError): helper.brightness(50,'panel',root)
 def test_vpn_escaped_names_and_no_shell(self):
  fake=subprocess.CompletedProcess([],0,'Work\\: VPN:vpn\nwg-home:wireguard\nEthernet:802-3-ethernet\n')
  with patch.object(helper.shutil,'which',return_value='/usr/bin/nmcli'), patch.object(helper.subprocess,'run',return_value=fake) as run:
   self.assertEqual(helper.vpn()['names'],['Work: VPN','wg-home'])
   self.assertEqual(run.call_args.kwargs['timeout'],3)
   self.assertNotIn('shell',run.call_args.kwargs)
 def test_radio_ack_and_permissions(self):
  with patch.object(helper.shutil,'which',return_value='/usr/bin/busctl'), patch.object(helper.subprocess,'run',side_effect=[subprocess.CompletedProcess([],0,''),subprocess.CompletedProcess([],0,'b true\n')]) as run:
   self.assertTrue(helper.radio('wifi',True)['ok'])
   self.assertIn('set-property',run.call_args_list[0].args[0])
   self.assertIn('get-property',run.call_args_list[1].args[0])
  with patch.object(helper.shutil,'which',return_value='/usr/bin/busctl'), patch.object(helper.subprocess,'run',side_effect=subprocess.CalledProcessError(1,[])):
   with self.assertRaises(subprocess.CalledProcessError): helper.radio('wifi',False)
  with self.assertRaises(ValueError): helper.radio('bluetooth',True,'/org/bluez/hci0/dev_bad')
 def test_settings_preserve_all_existing_values_and_reject_types(self):
  defaults={
   'appearance':{'material':'#130714'},
   'interface':{'scene':'normal'},
   'layout':{'barHeight':30},
   'animations':{'enabled':True},
  }
  current=json.loads(json.dumps(defaults));current['appearance']['material']='#221133'
  current['interface']['scene']='gaming';current['custom']={'preserve':[1,2,3]}
  migration.validate(current,defaults)
  self.assertEqual(migration.merge(defaults,current),current)
  with self.assertRaises(ValueError): migration.validate({'layout':False},defaults)
  with self.assertRaises(ValueError): migration.validate({'animations':{'enabled':1}},defaults)

if __name__=='__main__': unittest.main(verbosity=2)
