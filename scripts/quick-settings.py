#!/usr/bin/env python3
"""Bounded, optional backlight and VPN integration. No daemon, scan or shell calls."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess

BACKLIGHT = Path('/sys/class/backlight')


def backlights(root=BACKLIGHT):
    try:
        devices = list(root.iterdir())
    except OSError:
        return []
    result = []
    for device in devices:
        try:
            maximum = int((device / 'max_brightness').read_text())
            current = int((device / 'brightness').read_text())
            if maximum > 0 and 0 <= current <= maximum:
                result.append((device, maximum, current))
        except (OSError, ValueError):
            continue
    # One unambiguous system backlight; never enumerate keyboard LEDs or DDC.
    return sorted(result, key=lambda d: (not d[0].name.startswith('intel'), d[0].name))


def brightness(value=None, name=None, root=BACKLIGHT):
    devices = backlights(root)
    if name is not None:
        devices = [d for d in devices if d[0].name == name]
    if not devices:
        return {'available': False, 'controllable': False, 'message': 'No supported system backlight'}
    device, maximum, current = devices[0]
    tool = shutil.which('brightnessctl')
    writable = os.access(device / 'brightness', os.W_OK)
    if value is not None:
        if not math.isfinite(value) or not 1 <= value <= 100:
            raise ValueError('Brightness must be between 1 and 100 percent')
        target = max(1, round(maximum * value / 100))
        if tool:
            subprocess.run([tool, '--device', device.name, 'set', str(target)],
                           check=True, capture_output=True, text=True, timeout=3)
        elif writable:
            (device / 'brightness').write_text(str(target))
        else:
            raise ValueError('Backlight control requires brightnessctl or write permission')
        current = int((device / 'brightness').read_text())
    return {'available': True, 'controllable': bool(tool or writable), 'device': device.name,
            'percent': round(current * 100 / maximum),
            'message': '' if tool or writable else 'Backlight detected; brightnessctl or write permission needed'}


def split_nmcli(line):
    fields, buf, escaped = [], '', False
    for char in line:
        if escaped:
            buf += char
            escaped = False
        elif char == '\\':
            escaped = True
        elif char == ':':
            fields.append(buf)
            buf = ''
        else:
            buf += char
    fields.append(buf)
    return fields


def vpn():
    tool = shutil.which('nmcli')
    if not tool:
        return {'known': False, 'names': []}
    result = subprocess.run([tool, '--wait', '2', '--terse', '--escape', 'yes',
                             '--fields', 'NAME,TYPE', 'connection', 'show', '--active'],
                            capture_output=True, text=True, check=True, timeout=3,
                            env={**os.environ, 'LC_ALL': 'C'})
    names = []
    for line in result.stdout.splitlines():
        fields = split_nmcli(line)
        if len(fields) == 2 and fields[1] in ('vpn', 'wireguard'):
            names.append(fields[0])
    return {'known': True, 'names': names}


def radio(kind, enabled, adapter=None):
    tool = shutil.which('busctl')
    if not tool:
        raise ValueError('systemd busctl is unavailable')
    if kind == 'wifi':
        service, path, interface, prop = ('org.freedesktop.NetworkManager',
            '/org/freedesktop/NetworkManager', 'org.freedesktop.NetworkManager', 'WirelessEnabled')
    else:
        # BlueZ adapter paths only. Never allow a supplied path to target devices.
        import re
        if not adapter or not re.fullmatch(r'/org/bluez/hci[0-9]+', adapter):
            raise ValueError('Invalid Bluetooth adapter')
        service, path, interface, prop = 'org.bluez', adapter, 'org.bluez.Adapter1', 'Powered'
    base = [tool, '--system', '--timeout=3']
    subprocess.run(base + ['set-property', service, path, interface, prop, 'b', 'true' if enabled else 'false'],
                   check=True, capture_output=True, text=True, timeout=4)
    result = subprocess.run(base + ['get-property', service, path, interface, prop],
                            check=True, capture_output=True, text=True, timeout=4)
    if result.stdout.strip() != ('b true' if enabled else 'b false'):
        raise ValueError('Radio did not reach requested state')
    return {'ok': True}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['brightness', 'set-brightness', 'vpn', 'set-wifi', 'set-bluetooth'])
    parser.add_argument('value', nargs='?', type=float)
    parser.add_argument('device', nargs='?')
    args = parser.parse_args()
    try:
        if args.action in ('set-wifi', 'set-bluetooth'):
            if args.value not in (0, 1):
                raise ValueError('Radio state must be 0 or 1')
            result = radio('wifi' if args.action == 'set-wifi' else 'bluetooth', bool(args.value), args.device)
        elif args.action == 'vpn':
            result = vpn()
        elif args.action == 'set-brightness':
            if args.value is None or args.device is None:
                raise ValueError('A value and current device are required')
            result = brightness(args.value, args.device)
        else:
            result = brightness()
    except (OSError, ValueError, subprocess.SubprocessError):
        # Useful UI state, no stderr spam, and no false successful state commit.
        result = {'error': True, 'message': 'Control unavailable or permission denied'}
    print(json.dumps(result, ensure_ascii=True))


if __name__ == '__main__':
    main()
