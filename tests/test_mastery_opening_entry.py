#!/usr/bin/env python3
"""Exercise native two-seat matches and real UI across four isolated process restarts.

Two terminal Quick earnings fixtures accelerate the host clock and neutralize native
waves; they are not timed playthroughs. Subsequent opening casts use normal input
at real-time speed. --pack loads the exact exported game without adding test files.
"""
from pathlib import Path
import argparse
import os
import shutil
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / 'tests/mastery_opening_entry.gd'


def run(bin_path, pack=None):
    with tempfile.TemporaryDirectory(prefix='bb-mastery-entry-') as tmp:
        scratch = Path(tmp)
        for phase in ('earn1', 'earn2', 'host_alt', 'guest_alt'):
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
                probe.bind(('127.0.0.1', 0))
                port = probe.getsockname()[1]
            peers = {}
            def launch(role):
                folder = scratch / role
                folder.mkdir(exist_ok=True)
                log = scratch / (phase + '-' + role + '.log')
                where = ['--main-pack', str(pack)] if pack else ['--path', str(ROOT)]
                with log.open('w') as stream:
                    p = subprocess.Popen([bin_path, '--headless', *where, '--max-fps','65', '-s', str(ENTRY), '--', role, str(port), phase],
                        cwd=folder, stdout=stream, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                        env={**os.environ,'XDG_DATA_HOME':str(folder),'XDG_CONFIG_HOME':str(folder),'XDG_CACHE_HOME':str(folder)})
                peers[role] = (p,log)
            def wait(role, marker, seconds):
                until = time.monotonic() + seconds
                while time.monotonic() < until:
                    for who,(p,log) in peers.items():
                        text = log.read_text(errors='replace')
                        if 'MASTERY ENTRY FAIL' in text or 'SCRIPT ERROR:' in text or 'Parse Error:' in text or p.poll() is not None:
                            raise AssertionError(f'{phase} {who} failed: {text[-4000:]}')
                    for line in peers[role][1].read_text(errors='replace').splitlines():
                        if line.startswith(marker):
                            return line
                    time.sleep(.075)
                raise AssertionError(f'{phase} never saw {marker}')
            try:
                launch('host'); wait('host','MASTERY OPEN',20); launch('guest')
                if phase.startswith('earn'):
                    for role in ('host','guest'):
                        print(wait(role, f'MASTERY EARNED {phase} {role}', 100), flush=True)
                else:
                    print(wait('host','MASTERY MENU host',12),flush=True)
                    print(wait('guest','MASTERY MENU guest',12),flush=True)
                    print(wait('guest',f'MASTERY VIEW guest {phase}',30),flush=True)
                    print(wait('host',f'MASTERY CASTS {phase}',30),flush=True)
            except BaseException:
                for role, (_,log) in peers.items():
                    print(f'--- {phase} {role}\n{log.read_text(errors="replace")[-4000:]}', flush=True)
                raise
            finally:
                for p, _ in peers.values():
                    if p.poll() is None: p.terminate()
                    try: p.wait(timeout=4)
                    except subprocess.TimeoutExpired: p.kill(); p.wait(timeout=4)
    print('PASS: two production victories per seat, persistent earned start selected through actual menus; base/earned next-wave casts swapped correctly between host and guest.')

if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--godot',default=os.getenv('GODOT') or shutil.which('godot4') or 'godot')
    cli.add_argument('--pack',type=Path,help='Exact exported game PCK (tests stay external)')
    args = cli.parse_args()
    run(args.godot,args.pack.resolve() if args.pack else None)
