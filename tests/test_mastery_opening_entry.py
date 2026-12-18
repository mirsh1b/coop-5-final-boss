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


def run(bin_path, pack=None, teamwork=False, opening_difficulty=2, lobby_rematch=False, roster_rematch=False, roster_only=False, school_only=False):
    roster_rematch = roster_rematch or roster_only
    with tempfile.TemporaryDirectory(prefix='bb-mastery-entry-') as tmp:
        scratch = Path(tmp)
        for phase in (('earn1',) if roster_only or school_only else ('earn1', 'earn2', 'host_alt', 'guest_alt')):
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
                        env={**os.environ,'BB_TEST_TEAMWORK':'1' if teamwork else '0','BB_TEST_SCHOOL':'1' if school_only else '0','BB_TEST_ROSTER_REMATCH':'1' if roster_rematch else '0','BB_TEST_LOBBY_REMATCH':'1' if lobby_rematch else '0','BB_TEST_SYNC_ROOT':str(scratch),'BB_TEST_OPENING_DIFFICULTY':str(opening_difficulty),'XDG_DATA_HOME':str(folder),'XDG_CONFIG_HOME':str(folder),'XDG_CACHE_HOME':str(folder)})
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
                        if teamwork and phase == 'earn1': print(wait(role, 'TEAMWORK CREDIT ', 5), flush=True)
                    if (lobby_rematch and phase == 'earn2') or ((roster_rematch or school_only) and phase == 'earn1'):
                        (scratch/('go-' + phase)).touch()
                        for role in ('host','guest'):
                            print(wait(role, ('ROSTER MENU ' if phase == 'earn1' and roster_rematch else 'REMATCH MENU ') + role,30),flush=True)
                        print(wait('guest','REMATCH VIEW guest ',30),flush=True)
                        print(wait('host','REMATCH CASTS ',30),flush=True)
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
    if school_only:
        print('PASS: 15 prior profile fixtures, real 16th terminal result on both seats, actual school banner, selection in same room, native rematch casts from below-rank heroes.')
    elif roster_only:
        print('PASS: both seats earned a real result; guest spent once, host cancelled, new guest kit cast in the same room.')
    else:
        print('PASS: two production victories per seat, persistent earned start selected through actual menus; base/earned next-wave casts swapped correctly between host and guest.')

if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--godot',default=os.getenv('GODOT') or shutil.which('godot4') or 'godot')
    cli.add_argument('--pack',type=Path,help='Exact exported game PCK (tests stay external)')
    cli.add_argument('--teamwork',action='store_true',help='Also exercise genuine manual rescue and both-seat T credit in the first earned run')
    cli.add_argument('--opening-difficulty', type=int, choices=(2,3,4), default=2, help='Normal/Hard/Nightmare for the subsequent wave-one casts; prior progression runs remain Normal')
    cli.add_argument('--lobby-rematch',action='store_true',help='After the actual second win, equip newly earned moves in the same room and play a real rematch wave before restarting')
    cli.add_argument('--roster-rematch',action='store_true',help='After the actual first 39-crystal victory, preview/cancel on both seats, buy a new hero on the guest only, and use its real kit in the next wave in the same room')
    single = cli.add_mutually_exclusive_group()
    single.add_argument('--roster-only',action='store_true',help='Only the first earned result and its same-room hero-purchase rematch')
    single.add_argument('--school-only',action='store_true',help='Use 15 prior result fixtures; both native peers cross the roster-school threshold together on a real result, reselect, and cast the second moves')
    args = cli.parse_args()
    if args.school_only and (args.teamwork or args.roster_rematch):
        cli.error('--school-only is independent of --teamwork and --roster-rematch')
    run(args.godot,args.pack.resolve() if args.pack else None,args.teamwork,args.opening_difficulty,args.lobby_rematch,args.roster_rematch,args.roster_only,args.school_only)
