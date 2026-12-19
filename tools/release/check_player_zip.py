#!/usr/bin/env python3
"""Replay real local two-seat sessions against the exact Windows ZIP, one session at a time (Linux/WSL)."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import zipfile

from windows_bundle import PCK, PREFIX, ROOT, verify

HERE = Path(__file__).resolve()
TESTS = ROOT / 'tests'
BAD = re.compile(r'^\s*ERROR:|^SCRIPT ERROR|Parse Error|Traceback \(most recent call last\)|ObjectDB instances.*leaked|resources still in use', re.M)
BOOT = '''extends SceneTree
func _initialize() -> void: call_deferred("_attach")
func _attach() -> void:
    var fixture := load(OS.get_environment("BB_PACK_FIXTURE")) as GDScript
    if fixture == null or not fixture.can_instantiate():
        quit(2)
        return
    root.add_child(fixture.new())
'''


def packed_binary():
    # Entry fixtures drive normal menus/controls. Only the external driver comes from the source checkout;
    # all application scenes, scripts, imports, fonts, sound and models resolve to the one exported PCK.
    argv = sys.argv[1:]
    pos = argv.index('--path')
    if Path(argv[pos + 1]).resolve() != ROOT:
        raise ValueError('This fixture is not launching the selected game checkout')
    argv[pos:pos + 2] = ['--main-pack', os.environ['BB_PACK_ARCHIVE_DATA']]
    scenes = [i for i, item in enumerate(argv) if re.fullmatch(r'res://tests/[a-z_0-9]+\.tscn', item)]
    if len(scenes) != 1:
        raise ValueError('Expected exactly one external scene fixture')
    i = scenes[0]
    fixture = TESTS / (Path(argv[i]).stem + '.gd')
    if not fixture.is_file():
        raise ValueError('Missing external test driver: ' + fixture.name)
    argv[i:i + 1] = ['--script', os.environ['BB_PACK_BOOT']]
    role = argv[argv.index('--') + 1]
    argv[argv.index('--max-fps') + 1] = os.environ['BB_PACK_HOST_FPS' if role in ('host', 'leader') else 'BB_PACK_GUEST_FPS']
    os.environ['BB_PACK_FIXTURE'] = str(fixture)
    native = os.environ['BB_PACK_ENGINE']
    os.execv(native, [native, *argv])


def run():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('archive', type=Path)
    cli.add_argument('--godot', default=shutil.which('godot4') or shutil.which('godot'))
    cli.add_argument('--host-fps', type=int, default=44)
    cli.add_argument('--guest-fps', type=int, default=69)
    cli.add_argument('--previous-pck', type=Path, help='optional incompatible prior game pack; checks rejection in both directions')
    cli.add_argument('--only', nargs='+', help='choose named cases; default: all that apply')
    cli.add_argument('--report', type=Path, help='write results to a new JSON file; never overwritten')
    args = cli.parse_args()
    if not sys.platform.startswith('linux') or not args.godot or not shutil.which(args.godot):
        cli.error('Linux/WSL with the Godot 4.8 Linux binary is required')
    if not all(12 <= n <= 240 for n in (args.host_fps, args.guest_fps)):
        cli.error('use FPS caps from 12 to 240')
    previous = args.previous_pck.resolve(strict=True) if args.previous_pck else None
    if args.report and args.report.exists():
        cli.error('report path already exists')
    godot = str(Path(shutil.which(args.godot)).resolve())
    archive = args.archive.resolve(strict=True)
    tree = subprocess.check_output(['git', '-C', str(ROOT), 'rev-parse', 'HEAD^{tree}'], text=True).strip()
    package = verify(archive, tree)
    if not subprocess.check_output([godot, '--version'], text=True).startswith('4.8.stable.'):
        cli.error('Godot 4.8-stable required')
    with tempfile.TemporaryDirectory(prefix='BOSS BROTHERS — ZIP QA ') as name:
        work = Path(name)
        pack = work / PCK
        with zipfile.ZipFile(archive) as source, source.open(PREFIX + PCK) as data, pack.open('xb') as dest:
            shutil.copyfileobj(data, dest)
        with pack.open('rb') as f:
            if hashlib.file_digest(f, 'sha256').hexdigest() != package['pck_sha256']:
                raise ValueError('unpacked PCK does not match the verified ZIP')
        boot = work / 'start_fixture.gd'
        boot.write_text(BOOT, encoding='utf-8')
        base_env = {**os.environ, 'BB_PACK_BOOT': str(boot), 'BB_PACK_ENGINE': godot, 'BB_PACK_ARCHIVE_DATA': str(pack),
                    'BB_PACK_HOST_FPS': str(args.host_fps), 'BB_PACK_GUEST_FPS': str(args.guest_fps),
                    'BB_LAN_PORT': '0', 'LAN_TEST_PORT': '0', 'PYTHONDONTWRITEBYTECODE': '1'}
        # name, external runner, its options, whether its headless game processes use the pack adapter
        cases = [('wire', 'test_release_version_gate', ['--godot', godot, '--new', pack] + (['--old', previous] if previous else []), False),
                 ('entry', 'test_entry_battle', [], True), ('choice', 'test_lan_resume_choice', [], True),
                 ('rally', 'test_rally_entry', [], True), ('stall', 'test_frame_stall_entry', [], True),
                 ('backlog', 'test_frame_backlog_entry', [], True), ('rescue', 'test_rescue_guidance_entry', [], True),
                 ('pose', 'test_frame_stall_pose_entry', [], True),
                 ('duo', 'test_duo_stance_entry', ['--pack', pack, '--godot', godot], False),
                 ('school', 'test_mastery_opening_entry', ['--pack', pack, '--godot', godot, '--school-only', '--opening-difficulty', 4], False), ('endless', 'test_endless_entry', [], True),
                 ('late', 'test_late_result_entry', [], True), ('menu', 'test_ui_navigation', ['--pack', pack, '--godot', godot], False),
                 ('ready', 'test_ui_ready_room', ['--pack', pack], False),
                 ('mastery', 'test_mastery_opening_entry', ['--pack', pack, '--godot', godot, '--teamwork', '--lobby-rematch',
                                    '--roster-rematch', '--opening-difficulty', 4], False)]
        # Separate receipts preserve the distinction between an ordinary run,
        # dissent, earned consent/return, and an expired optional objective.
        for route in ('default', 'split', 'agree', 'lapse'):
            cases.append(('team_' + route, 'test_team_route_entry',
                          ['--pack', pack, '--godot', godot, '--case', route, '--recap-ui'], False))
        cases.extend([
            ('team_menu', 'test_team_route_ui', ['--pack', pack, '--godot', godot], False),
            ('paid_relic', 'test_duet_relic_entry', ['--pack', pack, '--godot', godot], False),
            ('frost_pass', 'test_frost_pass_entry', ['--pack', pack, '--host-fps', args.host_fps,
                                                     '--guest-fps', args.guest_fps], False),
        ])
        cases.extend([
            ('solo_start', 'test_solo_practice', ['--pack', pack, '--godot', godot, '--case', 'defeat'], False),
            ('solo_quick', 'test_solo_practice', ['--pack', pack, '--godot', godot, '--case', 'campaign'], False),
        ])
        arena_source = (TESTS / 'test_sun_palace_entry.py').read_text(encoding='utf-8')
        for arena in ('sun_palace', 'sky_terrace', 'astral_borough'):
            if repr(arena) in arena_source:
                cases.append((arena, 'test_sun_palace_entry', ['--pack', pack, '--arena', arena,
                              '--host-fps', args.host_fps, '--guest-fps', args.guest_fps], False))
        if args.only:
            missing = set(args.only) - {row[0] for row in cases}
            if missing:
                cli.error('unknown cases: ' + ', '.join(sorted(missing)))
            cases = [row for row in cases if row[0] in args.only]
        rows = []
        for key, script, options, adapter in cases:
            home = work / ('profile-' + key)
            home.mkdir()
            env = {**base_env, 'GODOT': str(HERE) if adapter else godot, 'XDG_DATA_HOME': str(home),
                   'XDG_CONFIG_HOME': str(home / 'config'), 'XDG_CACHE_HOME': str(home / 'cache'),
                   'BB_FRAME_STALL_EXTENDED': '1', 'BB_EXPECT_SHOP': '1', 'BB_TEST_COMFORT': '1'}
            started = time.monotonic()
            cmd = [sys.executable, '-u', str(TESTS / (script + '.py')), *map(str, options)]
            with tempfile.TemporaryFile(mode='w+b') as log:
                p = subprocess.Popen(cmd, cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                try:
                    code = p.wait(timeout=240)
                except subprocess.TimeoutExpired:
                    os.killpg(p.pid, signal.SIGKILL)
                    p.wait()
                    code = 124
                log.seek(0)
                data = log.read().decode('utf-8', errors='replace')
            ok = code == 0 and not BAD.search(data) and 'PASS' in data
            print(('PASS' if ok else 'FAIL'), key, f'{time.monotonic()-started:.1f}s', flush=True)
            if not ok:
                print(data[-4000:], flush=True)
            rows.append({'test': key, 'success': bool(ok), 'exit': code})
        result = {k: package[k] for k in ('source_tree', 'sha256', 'pck_sha256', 'resources_verified')}
        result.update(native_windows=False, physical_radmin=False, peer_transport='native Linux ENet loopback', tests=rows)
        if args.report:
            with args.report.open('x', encoding='utf-8') as f:
                json.dump(result, f, ensure_ascii=False, indent=2)
                f.write('\n')
        return 0 if all(row['success'] for row in rows) else 1


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == '--headless' and os.environ.get('BB_PACK_ARCHIVE_DATA'):
        packed_binary()
    else:
        sys.exit(run())
