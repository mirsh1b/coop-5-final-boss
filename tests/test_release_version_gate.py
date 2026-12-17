#!/usr/bin/env python3
"""Exercise same-build and both mixed-build LAN directions on the exact player PCKs."""
import argparse
import os
import re
import shutil
import socket
import subprocess
import tempfile
import time
from contextlib import ExitStack
from pathlib import Path


FIXTURE = Path(__file__).with_name('release_version_gate.gd').resolve()
BAD = re.compile(r'^\s*ERROR:|SCRIPT ERROR|Parse Error|ObjectDB instances.*leaked|resources still in use', re.M)


def pair(host_pack, guest_pack, accept, godot):
    with tempfile.TemporaryDirectory(prefix='Boss version gate ') as temp, ExitStack() as stack:
        scratch = Path(temp)
        stop = scratch / 'guest-finished'
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(('127.0.0.1', 0))
            port = sock.getsockname()[1]
        def start(role, pack):
            home = scratch / role
            home.mkdir()
            log = home / 'output.log'
            out = stack.enter_context(log.open('wb'))
            process = subprocess.Popen([godot, '--headless', '--main-pack', str(pack), '--max-fps', '60',
                                        '--script', str(FIXTURE), '--', role, str(port),
                                        'accept' if accept else 'refuse', str(stop)], cwd=home,
                                       env={**os.environ, 'XDG_DATA_HOME': str(home), 'XDG_CACHE_HOME': str(home / 'cache'),
                                            'XDG_CONFIG_HOME': str(home / 'config')}, stdout=out, stderr=subprocess.STDOUT)
            def close():
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=5)
            stack.callback(close)
            return process, log
        def wait_marker(peer, marker):
            process, log = peer
            deadline = time.monotonic() + 22
            while True:
                output = log.read_text(errors='replace')
                if BAD.search(output):
                    raise RuntimeError(output)
                if marker in output:
                    return output
                if process.poll() is not None or time.monotonic() >= deadline:
                    raise RuntimeError('Missing ' + marker + ':\n' + output)
                time.sleep(.04)
        host = start('host', host_pack)
        host_log = wait_marker(host, 'GATE HOST OPEN')
        guest = start('guest', guest_pack)
        guest_log = wait_marker(guest, 'GATE GUEST ACCEPTED' if accept else 'GATE GUEST REFUSED')
        protocols = [int(re.search(r'^GATE PROTOCOL (\d+)$', output, re.M)[1]) for output in (host_log, guest_log)]
        if (protocols[0] == protocols[1]) != accept:
            raise RuntimeError(f'unexpected protocol pair {protocols}')
        stop.touch()
        wait_marker(host, 'GATE HOST CLOSED CLEANLY')
        for process, log in (host, guest):
            code = process.wait(timeout=8)
            output = log.read_text(errors='replace')
            if code or BAD.search(output):
                raise RuntimeError(output)
        print('PASS host protocol %d / guest %d: %s' % (*protocols, 'joined' if accept else 'friendly rejection; seat stayed free'), flush=True)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--new', type=Path, required=True)
    p.add_argument('--old', type=Path, help='a known incompatible, previously delivered PCK')
    p.add_argument('--godot', default=shutil.which('godot4') or 'godot')
    args = p.parse_args()
    new = args.new.resolve(strict=True)
    pair(new, new, True, args.godot)
    if args.old:
        old = args.old.resolve(strict=True)
        pair(new, old, False, args.godot)
        pair(old, new, False, args.godot)
