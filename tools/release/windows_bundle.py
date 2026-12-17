#!/usr/bin/env python3
"""Build/verify the private player ZIP; never upload or change a Git ref."""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import re
import stat
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
PREFIX = 'BOSS-BROTHERS/'
EXE, PCK = 'BossBrothers.exe', 'BossBrothers.pck'
GUIDE, CARD = 'ПУСК.txt', 'BUILD-ID.txt'
# Unmodified official Godot 4.8-stable x86_64 GUI release template and notices.
PINNED = {
    EXE: '582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb',
    'LICENSES/Godot-LICENSE.txt': 'b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80',
    'LICENSES/Godot-COPYRIGHT.txt': '6acd88cfabbcdca0e435cb90b2f90145e06bdd84231b63a420a9ee3585f1a07a',
}
AUDIO_LICENSE = 'LICENSES/BossAudio-LICENSE.txt'
FILES = {EXE, PCK, GUIDE, CARD, AUDIO_LICENSE, *PINNED}
SKIP_ROOTS = {'tests', 'tools', 'docs', 'build', 'exports', 'qa-output', '.git'}
RESERVED = {'CON', 'PRN', 'AUX', 'NUL', *(f'COM{i}' for i in range(1, 10)), *(f'LPT{i}' for i in range(1, 10))}


def need(ok: bool, message: str) -> None:
    if not ok:
        raise ValueError(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def git(*args: str) -> str:
    return subprocess.check_output(['git', '-C', str(ROOT), *args], text=True).strip()


def safe_path(name: str) -> bool:
    parts = name.split('/')
    return all(p not in ('', '.', '..') and p[-1] not in ' .' and p.split('.')[0].upper() not in RESERVED
               and not any(ord(c) < 32 or c in '<>:"\\|?*' for c in p) for p in parts)


def check_pe(data: bytes) -> None:
    need(len(data) > 1024 and data[:2] == b'MZ', 'missing Windows executable')
    start, = struct.unpack_from('<I', data, 0x3c)
    need(start + 24 + 70 <= len(data) and data[start:start + 4] == b'PE\0\0', 'invalid PE header')
    machine, = struct.unpack_from('<H', data, start + 4)
    fmt, = struct.unpack_from('<H', data, start + 24)
    subsystem, = struct.unpack_from('<H', data, start + 24 + 68)
    need((machine, fmt, subsystem) == (0x8664, 0x20b, 2), 'not a Windows x64 graphical executable')


def check_pack(data: bytes, expected_arena_scenes: set[str] | None = None) -> int:
    """Check every entry of the unencrypted, separate Godot 4.8 PCK v4."""
    need(len(data) > 112, 'truncated pack')
    magic, version, major, minor, _, flags, base, index = struct.unpack_from('<4s5I2Q', data)
    need((magic, version, major, minor, flags) == (b'GDPC', 4, 4, 8, 2), 'unexpected engine or pack flags')
    need(40 <= base <= index <= len(data) - 4, 'invalid pack offsets')
    count, = struct.unpack_from('<I', data, index)
    need(1 <= count <= 100_000, 'invalid resource count')
    pos = index + 4
    view = memoryview(data)
    names = set()
    ranges = []
    for _ in range(count):
        need(pos + 4 <= len(data), 'truncated directory')
        length, = struct.unpack_from('<I', data, pos)
        pos += 4
        need(0 < length <= 4096 and pos + length + 36 <= len(data), 'invalid resource name length')
        name = data[pos:pos + length].rstrip(b'\0').decode('utf-8')
        pos += length
        key = name.casefold()
        need(safe_path(name) and key not in names, 'duplicate or invalid resource path')
        need(key.split('/')[0] not in SKIP_ROOTS and not key.startswith('assets/source/'), 'development file in pack: ' + name)
        need(not any(part.startswith('.') and part != '.godot' for part in key.split('/')), 'private resource path: ' + name)
        names.add(key)
        offset, size, checksum, entry_flags = struct.unpack_from('<QQ16sI', data, pos)
        pos += 36
        begin, end = base + offset, base + offset + size
        need(entry_flags == 0 and base <= begin <= end <= index, 'resource outside data area: ' + name)
        # PCK stores MD5 per resource. SHA-256 below identifies the complete file.
        need(hashlib.md5(view[begin:end], usedforsecurity=False).digest() == checksum, 'resource checksum mismatch: ' + name)
        if size:
            ranges.append((begin, end))
    need(pos == len(data), 'unexpected directory trailer')
    unique = sorted(set(ranges))
    need(all(a[1] <= b[0] for a, b in zip(unique, unique[1:])), 'partially overlapping resources')
    required = {'project.binary', 'main.tscn.remap', 'autoload/lan_session.gdc', 'data/characters.json', 'data/achievements.json'}
    required |= {name.casefold() + ".remap" for name in (expected_arena_scenes or ())}
    need(required <= names, 'missing startup, LAN, arena or progression resource: ' + str(sorted(required - names)))
    return count


def bundle_card(tree: str, pack_sha: str) -> bytes:
    return (f'BOSS BROTHERS | Windows x64\r\nGit-Tree: {tree}\r\n'
            f'{EXE} SHA-256: {PINNED[EXE]}\r\n{PCK} SHA-256: {pack_sha}\r\n').encode('ascii')


def verify(path: Path, expected_tree: str | None = None) -> dict:
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        need(len(entries) == len(FILES) and {i.filename for i in entries} == {PREFIX + f for f in FILES}, 'wrong player file list')
        need(all(safe_path(i.filename) and stat.S_ISREG(i.external_attr >> 16) and i.file_size < 200_000_000 for i in entries), 'invalid archive entry')
        need(archive.testzip() is None, 'ZIP CRC mismatch')
        def read(name: str) -> bytes:
            return archive.read(PREFIX + name)
        for name, sha in PINNED.items():
            raw = read(name)
            if name == EXE:
                check_pe(raw)
            need(digest(raw) == sha, 'unexpected official file: ' + name)
            del raw
        pack = read(PCK)
        count, pack_sha = check_pack(pack), digest(pack)
        card = read(CARD)
        tree_row = re.search(rb'^Git-Tree: ([a-f0-9]{40})\r$', card, re.M)
        need(tree_row is not None, 'missing build identity')
        tree = tree_row.group(1).decode('ascii')
        need(card == bundle_card(tree, pack_sha), 'build identity does not match package')
        need(expected_tree is None or expected_tree == tree, 'unexpected source tree')
        helptext = read(GUIDE).decode('utf-8-sig')
        need('\r\n' in helptext and tree[:12] in helptext and EXE in helptext and PCK in helptext, 'bad launch guide')
        need(len(read(AUDIO_LICENSE)) > 200, 'missing project audio license')
    with path.open('rb') as f:
        checksum = hashlib.file_digest(f, 'sha256').hexdigest()
    return {'source_tree': tree, 'archive': path.name, 'bytes': path.stat().st_size, 'sha256': checksum,
            'pck_sha256': pack_sha, 'exe_sha256': PINNED[EXE], 'resources_verified': count,
            'entries': len(entries), 'windows_x64_gui_pe': True, 'crc_and_content_verified': True}


def engine(godot: str, *args: str, cwd: Path, env: dict | None = None) -> str:
    p = subprocess.run([godot, '--headless', *args], cwd=cwd, env=env, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, errors='replace', timeout=240, check=False)
    need(p.returncode == 0 and not re.search(r'^\s*ERROR:|SCRIPT ERROR|Parse Error|ObjectDB instances leaked|resources still in use', p.stdout, re.M),
         'Godot failed: ' + p.stdout[-5000:])
    return p.stdout


def build(output: Path, licenses: Path, godot: str, commit: str) -> dict:
    output = output.resolve()
    need(output.suffix.lower() == '.zip' and not output.exists(), 'choose a new .zip file')
    sha = git('rev-parse', '--verify', commit + '^{commit}')
    tree = git('rev-parse', sha + '^{tree}')
    need(re.fullmatch('[a-f0-9]{40}', tree) is not None, 'unknown source tree')
    need(subprocess.check_output([godot, '--version'], text=True).strip().startswith('4.8.stable.'), 'Godot 4.8-stable required')
    timestamp = datetime.fromtimestamp(int(os.environ.get('SOURCE_DATE_EPOCH', git('show', '-s', '--format=%ct', sha))), timezone.utc)
    stamp = (timestamp.year, timestamp.month, timestamp.day, timestamp.hour, timestamp.minute, timestamp.second)
    need(1980 <= stamp[0] <= 2107, 'unsupported ZIP timestamp')
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='Boss Brothers build ', dir=output.parent) as tmp:
        stage = Path(tmp)
        project = stage / 'source'
        project.mkdir()
        # A fresh Git archive prevents editor caches, working-tree changes and local player saves from entering the game.
        with io.BytesIO(subprocess.check_output(['git', '-C', str(ROOT), 'archive', '--format=tar', sha])) as src:
            with tarfile.open(fileobj=src) as tar:
                for item in tar:
                    need(safe_path(item.name) and (item.isfile() or item.isdir()), 'unsupported Git entry: ' + item.name)
                    tar.extract(item, project, filter='data')
        exported = stage / 'export'; exported.mkdir()
        engine(godot, '--path', str(project), '--editor', '--import', '--quit', cwd=stage)
        engine(godot, '--path', str(project), '--export-release', 'Windows', str(exported / EXE), cwd=stage)
        need({p.name for p in exported.iterdir()} == {EXE, PCK}, 'unexpected Windows runtime files')
        exported_pack = (exported / PCK).read_bytes()
        arena_scenes = {f.relative_to(project).as_posix() for f in (project / "arena").rglob("*.tscn")}
        need(len(arena_scenes) >= 2, 'missing source arenas')
        check_pack(exported_pack, arena_scenes)
        pack_hash = digest(exported_pack)
        del exported_pack
        files = {EXE: exported / EXE, PCK: exported / PCK, AUDIO_LICENSE: project / 'addons/boss_audio/LICENSE.txt'}
        for name in PINNED:
            if name != EXE:
                base = PurePosixPath(name).name
                official = licenses / base.removeprefix('Godot-')
                files[name] = official if official.is_file() else licenses / base
        readme = (project / 'tools/release/start.ru.txt').read_text(encoding='utf-8').replace('{BUILD}', tree[:12])
        archive_file = stage / 'candidate.zip'
        with zipfile.ZipFile(archive_file, 'x') as out:
            for name in sorted(FILES):
                entry = zipfile.ZipInfo(PREFIX + name, stamp)
                entry.create_system = 3
                entry.external_attr = (stat.S_IFREG | 0o644) << 16
                if name == CARD:
                    data = bundle_card(tree, pack_hash)
                elif name == GUIDE:
                    data = readme.replace('\n', '\r\n').encode('utf-8-sig')
                else:
                    data = files[name].read_bytes()
                out.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=7)
        result = verify(archive_file, tree)
        # Test from a clean unpack, including a space and non-Latin characters in the player's path.
        location = stage / 'Игра на двоих'; location.mkdir()
        with zipfile.ZipFile(archive_file) as artifact:
            artifact.extractall(location)
        player = location / PREFIX.rstrip('/')
        user_env = {**os.environ, 'BB_REQUIRE_AUDIO': '1', 'XDG_DATA_HOME': str(stage / 'profile'),
                    'APPDATA': str(stage / 'profile'), 'LOCALAPPDATA': str(stage / 'profile')}
        p = engine(godot, '--main-pack', str(player / PCK), '--max-fps', '60', '--script',
                   str(project / 'tools/release/packed_entry.gd'), cwd=player, env=user_env)
        for marker in ('BOSS BROTHERS: project entry loaded', 'RELEASE ENTRY: menu stream playing', 'RELEASE ENTRY: normal close'):
            need(marker in p, 'missing exported entry signal: ' + marker)
        # An exclusive final copy protects an earlier deliverable, including in simultaneous builds.
        with archive_file.open('rb') as src:
            out = output.open('xb')
            try:
                with out:
                    shutil.copyfileobj(src, out, length=1024 * 1024)
                    out.flush()
                    os.fsync(out.fileno())
                with output.open('rb') as saved:
                    need(hashlib.file_digest(saved, 'sha256').hexdigest() == result['sha256'], 'final ZIP copy changed')
            except BaseException:
                output.unlink(missing_ok=True)
                raise
        result.update(archive=output.name, source_commit=sha, packed_entry_menu_audio_and_quit=True)
        return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest='operation', required=True)
    pack = subs.add_parser('build', help='fresh export of a Git revision, then verify the exact player package')
    pack.add_argument('output', type=Path)
    pack.add_argument('--licenses', type=Path, required=True, help='official Godot 4.8 LICENSE.txt and COPYRIGHT.txt directory')
    pack.add_argument('--godot', default='godot')
    pack.add_argument('--commit', default='HEAD')
    check = subs.add_parser('verify', help='offline integrity and source identity check; no engine needed')
    check.add_argument('archive', type=Path)
    check.add_argument('--tree', help='expected full Git tree SHA')
    args = parser.parse_args()
    result = build(args.output, args.licenses, args.godot, args.commit) if args.operation == 'build' else verify(args.archive, args.tree)
    print(json.dumps(result, sort_keys=True))


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, struct.error, zipfile.BadZipFile, subprocess.SubprocessError) as err:
        print('Release check failed:', err, file=sys.stderr)
        sys.exit(1)
