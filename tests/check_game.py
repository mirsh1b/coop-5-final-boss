#!/usr/bin/env python3
"""Run the game's source smoke tests with temporary save directories (Linux/WSL, Godot 4.8)."""
from __future__ import annotations

import argparse
import concurrent.futures
import os
import re
import shutil
import sys
import tempfile
import time
from pathlib import Path

from native_check_process import run_native_check


ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / 'tests'
EXPLICIT = {'enemy_rig_playback', 'enemy_warning_geometry', 'max_avatar_arena_route', 'local_impact_bearing', 'sky_terrace_world', 'sun_palace_world'}
STRICT = {
    'arena_smoke': ['--require-ship-art'], 'combat_arena_contract': ['--require-maps'],
    'combat_enemy_contract': ['--require-enemy'], 'combat_rig_smoke': ['--require-assets', '--all-heroes', '--require-apex'],
    'enemy_rig_playback': ['--require-imported'], 'frostkeep_smoke': ['--require-art'], 'workshop_smoke': ['--require-art'],
}
PEERS = ['test_lan_enet', 'test_daily_enet', 'test_ui_shell', 'test_entry_battle', 'test_endless_entry',
         'test_profile_receipt_entry', 'test_lan_resume_choice', 'test_rally_entry', 'test_coop_checkpoints',
         'test_mastery_opening_entry', 'test_late_result_entry', 'test_sun_palace_entry', 'test_frame_stall_entry', 'test_rescue_guidance_entry', 'test_frame_backlog_entry', 'test_frame_stall_pose_entry', 'test_team_route_entry',
         'test_team_route_ui', 'test_duet_relic_entry', 'test_frost_pass_entry']
ERROR = re.compile(r'^\s*ERROR:|^SCRIPT ERROR|\bParse Error\b|\bSMOKE FAIL\b|Traceback \(most recent call last\)|ObjectDB instances.*leaked|resources still in use', re.M)


def cases():
    for path in sorted(TESTS.glob('*.gd')):
        name = path.stem
        if (name.endswith(('_test', '_smoke', '_contract')) or name in EXPLICIT) and re.search(r'^extends SceneTree\s*$', path.read_text(encoding='utf-8'), re.M):
            yield name


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('GODOT') or shutil.which('godot4') or 'godot')
    parser.add_argument('--network', action='store_true', help='also run normal two-process localhost/UDP scenarios')
    parser.add_argument('--jobs', choices=range(1, 5), type=int, default=2, help='parallel isolated source checks (default: 2)')
    parser.add_argument('--only', nargs='+', help='one or more exact test names, without extensions')
    parser.add_argument('--logs', type=Path, help='retain diagnostics in this new directory; saves are always temporary')
    args = parser.parse_args()
    if not sys.platform.startswith('linux'):
        parser.error('run under Linux or WSL with the Linux Godot binary; game profiles are isolated using XDG')
    standalone = list(cases())
    all_names = standalone + (PEERS if args.network else [])
    if args.only:
        unknown = set(args.only) - set(all_names)
        if unknown:
            parser.error('unknown or excluded cases: ' + ', '.join(sorted(unknown)))
        all_names = [name for name in all_names if name in args.only]
    with tempfile.TemporaryDirectory(prefix='Boss Brothers checks ') as scratch:
        stage = Path(scratch)
        logs = args.logs.resolve() if args.logs else stage / 'logs'
        logs.mkdir(exist_ok=False, parents=True)
        def check(name, command, timeout):
            home = stage / ('save-' + name)
            home.mkdir()
            log = logs / (name + '.log')
            env = {**os.environ, 'GODOT': args.godot, 'XDG_DATA_HOME': str(home), 'XDG_CACHE_HOME': str(home / 'cache'),
                   'XDG_CONFIG_HOME': str(home / 'config'), 'BB_LAN_PORT': '0', 'LAN_TEST_PORT': '0',
                   'GODOT_SILENCE_ROOT_WARNING': '1', 'BB_REQUIRE_AUDIO': '1', 'BB_TEST_COMFORT': '1', 'BB_EXPECT_SHOP': '1'}
            started = time.monotonic()
            code, stopped = run_native_check(command, cwd=ROOT, env=env, log=log, timeout=timeout)
            if stopped:
                print(f'{name}: {stopped}; only this test process group was stopped.', flush=True)
            output = log.read_text(encoding='utf-8', errors='replace')
            ok = code == 0 and not ERROR.search(output)
            print(f'{"PASS" if ok else "FAIL"} {name} ({time.monotonic()-started:.1f}s)', flush=True)
            if not ok:
                print(output[-3500:], flush=True)
            return ok
        if not check('import', [args.godot, '--headless', '--path', str(ROOT), '--editor', '--import', '--quit'], 150):
            return 1
        def test(name):
            if name in PEERS:
                extra = ['--recap-ui'] if name == 'test_team_route_entry' else []
                return check(name, [sys.executable, '-u', str(TESTS / (name + '.py')), *extra], 260)
            cadence = '--max-fps' if name == 'boss_audio_smoke' else '--fixed-fps'
            args2 = [args.godot, '--headless', '--path', str(ROOT), cadence, '60', '--script', f'res://tests/{name}.gd']
            if name in STRICT:
                args2 += ['--', *STRICT[name]]
            return check(name, args2, 110)
        # Mixer timing is intentionally measured without competing tests, not with a fast fake audio clock.
        parallel = [name for name in all_names if name != 'boss_audio_smoke']
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
            results = list(pool.map(test, parallel))
        if 'boss_audio_smoke' in all_names:
            results.append(test('boss_audio_smoke'))
        print(f'{sum(results)}/{len(results)} gameplay checks passed; production sources and player saves are separate.', flush=True)
        return 0 if all(results) else 1


if __name__ == '__main__':
    sys.exit(run())
