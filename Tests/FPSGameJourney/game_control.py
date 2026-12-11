#!/usr/bin/env python3
"""Observe/setup OpenArena only in the marked disposable AVD; no gameplay input."""
import argparse
import json
from pathlib import Path
import shlex
import subprocess


class Game:
    def __init__(self, root):
        self.root = root.resolve()
        if (self.root / '.fps-game-test-root').read_text() != 'disposable':
            raise ValueError('Not a marked disposable root')
        profiles = json.loads((self.root / 'devices.json').read_text())
        if len(profiles) != 1:
            raise ValueError('Expected exactly one disposable profile')
        name = 'mandroide_' + profiles[0]['id'].lower().replace('-', '')
        self.adb = str(self.root / 'sdk/platform-tools/adb')
        self.serial = None
        devices = subprocess.check_output([self.adb, 'devices'], text=True, timeout=8)
        for line in devices.splitlines():
            if not line.startswith('emulator-') or not line.endswith('\tdevice'):
                continue
            serial = line.split()[0]
            actual = subprocess.check_output([self.adb, '-s', serial, 'emu', 'avd', 'name'], text=True, timeout=5)
            if actual.splitlines()[0] == name:
                self.serial = serial
                break
        if not self.serial:
            raise RuntimeError('Disposable AVD is not ready')
        (self.root.parent / 'serial.txt').write_text(self.serial)

    def run(self, *args, timeout=10, binary=False):
        return subprocess.check_output([self.adb, '-s', self.serial, *args], text=not binary,
                                       stdin=subprocess.DEVNULL, timeout=timeout)

    def console(self, command):
        shell = 'CLASSPATH=/data/local/tmp/mandroide-openarena-rcon.jar ' + shlex.join(
            ['app_process', '/', 'RconClient', 'mandroide-game-test', command])
        return self.run('shell', shell, timeout=8)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[2] / '.research/fps-game/data')
    parser.add_argument('action', choices=['start', 'start-valu', 'console', 'capture', 'log'])
    parser.add_argument('value', nargs='?', default='status')
    args = parser.parse_args()
    game = Game(args.root)
    if args.action == 'start':
        print(game.run('shell', 'am force-stop ws.openarena.sdl; am start -W -n ws.openarena.sdl/.MainActivity', timeout=20), flush=True)
    elif args.action == 'start-valu':
        if 'uid=0(' not in game.run('shell', 'id'):
            raise RuntimeError('Valu OpenGL fixture requires the disposable AOSP root profile')
        print(game.run('shell', 'am force-stop io.github.daksh_mor.valu; '
                       'am start -W -n io.github.daksh_mor.valu/com.godot.game.GodotApp '
                       '--esa command_line_params --rendering-method,gl_compatibility', timeout=20), flush=True)
    elif args.action == 'console':
        print(game.console(args.value), flush=True)
    elif args.action == 'capture':
        if Path(args.value).name != args.value or not args.value.endswith('.png'):
            raise ValueError('Use a plain PNG filename')
        path = game.root.parent / args.value
        path.write_bytes(game.run('exec-out', 'screencap', '-p', binary=True, timeout=8))
        print(path, flush=True)
    else:
        print(game.run('shell', 'tail -n 55 /sdcard/Android/data/ws.openarena.sdl/files/.openarena/baseoa/qconsole.log'), flush=True)


if __name__ == '__main__':
    main()
