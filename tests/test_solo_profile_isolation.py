#!/usr/bin/env python3
"""One serialized old ticket handshake, then actual offline practice using its same disposable profile."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / 'tests' / 'solo_profile_isolation_entry.gd'
ERRORS = ('ERROR:', 'WARNING:', 'Parse Error:', 'SOLO ISOLATION FAIL')


def run(engine, final, prior):
    with tempfile.TemporaryDirectory(prefix='bb-unpaid-practice-') as name, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        scratch = Path(name)
        probe.bind(('127.0.0.1', 0)); port = probe.getsockname()[1]; probe.close()
        players = {}

        def start(role, pack, layout):
            home = scratch / layout
            home.mkdir(exist_ok=True)
            log = scratch / f'{role}.log'
            args = ['--main-pack', str(pack)] if pack else ['--path', str(ROOT)]
            env = dict(os.environ, XDG_DATA_HOME=str(home), XDG_CONFIG_HOME=str(home), XDG_CACHE_HOME=str(home), GODOT_SILENCE_ROOT_WARNING='1')
            with log.open('wb') as stream:
                job = subprocess.Popen([engine, '--headless', *args, '--max-fps', '64', '--script', str(ENTRY), '--', role, str(port), str(scratch)], cwd=home, stdout=stream, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, env=env)
            players[role] = (job, log)
            return job

        def guard(role):
            job, log = players[role]
            output = log.read_text(errors='replace')
            if job.poll() not in (0, None) or any(x in output for x in ERRORS):
                raise AssertionError(f'{role}: {output[-4000:]}')
            return output

        def wait(role, marker, seconds):
            job, _ = players[role]
            until = time.monotonic() + seconds
            while time.monotonic() < until:
                output = guard(role)
                if marker in output:
                    return
                if job.poll() is not None:
                    break
                time.sleep(.04)
            raise AssertionError(f'{role}: did not produce {marker}; {guard(role)[-3200:]}')

        def digest(layout):
            return {file.name: hashlib.sha256(file.read_bytes()).hexdigest()
                    for file in (scratch / layout).rglob('*') if file.name in ('boss_profile.json', 'boss_menu.cfg', 'lan-seat.cfg')}

        try:
            start('host', prior, 'host'); wait('host', 'ISOLATION HOST OPEN', 15)
            client = start('prepare', prior, 'career'); wait('prepare', 'ISOLATION PRIOR PASS', 18)
            assert client.wait(timeout=5) == 0
            (scratch / 'host-end').touch(); wait('host', 'ISOLATION HOST PASS', 8)
            assert players['host'][0].wait(timeout=5) == 0
            before = digest('career'); assert len(before) == 3, sorted(before)
            solo = start('solo', final, 'career'); wait('solo', 'SOLO PROFILE ISOLATION PASS', 42)
            assert solo.wait(timeout=8) == 0 and digest('career') == before
            for role in players:
                guard(role)
        finally:
            for role, (job, log) in players.items():
                print(role, log.read_text(errors='replace')[-3300:], flush=True)
                if job.poll() is None:
                    job.terminate()
                    try:
                        job.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        job.kill(); job.wait(timeout=3)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.getenv('GODOT') or shutil.which('godot4') or 'godot')
    parser.add_argument('--pack', type=Path)
    parser.add_argument('--prior-pack', type=Path)
    args = parser.parse_args()
    pack = args.pack.resolve(strict=True) if args.pack else None
    run(args.godot, pack, args.prior_pack.resolve(strict=True) if args.prior_pack else pack)
