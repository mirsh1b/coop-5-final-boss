"""Offline pack-audit regressions; no game, private save or downloaded file is required."""
import hashlib
import importlib.util
import struct
import unittest
from pathlib import Path


MODULE = Path(__file__).resolve().parents[1] / 'tools/release/windows_bundle.py'
spec = importlib.util.spec_from_file_location('windows_bundle', MODULE)
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)
MIN = ['project.binary', 'main.tscn.remap', 'autoload/lan_session.gdc', 'data/characters.json', 'data/achievements.json']


def pck(names):
    body, index = bytearray(), bytearray(struct.pack('<I', len(names)))
    for i, name in enumerate(names):
        blob = f'test resource {i}'.encode('ascii')
        filename = name.encode('utf-8')
        filename += bytes((-len(filename)) % 4)
        index += struct.pack('<I', len(filename)) + filename
        index += struct.pack('<QQ16sI', len(body), len(blob), hashlib.md5(blob, usedforsecurity=False).digest(), 0)
        body += blob
    header = struct.pack('<4s5I2Q', b'GDPC', 4, 4, 8, 0, 2, 112, 112 + len(body))
    return header.ljust(112, b'\0') + body + index


class BundleTest(unittest.TestCase):
    def test_exact_pack(self):
        self.assertEqual(release.check_pack(pck(MIN)), len(MIN))

    def test_tampered_resource(self):
        changed = bytearray(pck(MIN))
        changed[112] ^= 0x10
        with self.assertRaisesRegex(ValueError, 'checksum mismatch'):
            release.check_pack(bytes(changed))

    def test_fixture_and_private_files_never_ship(self):
        for path in ('tests/bot.gdc', 'tools/release.gdc', '.git/config', 'assets/.env', 'assets/source/original.blend'):
            with self.subTest(path=path), self.assertRaises(ValueError):
                release.check_pack(pck(MIN + [path]))

    def test_windows_path_aliases(self):
        for path in ('../outside.txt', '/root', 'assets/LPT1.txt', 'assets/road. ', 'assets/CON', 'A\\B', 'D:escape'):
            with self.subTest(path=path):
                self.assertFalse(release.safe_path(path))
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            release.check_pack(pck(MIN + ['Project.binary']))

    def test_every_registered_arena_must_reach_the_export(self):
        scene = 'arena/example.tscn'
        self.assertEqual(release.check_pack(pck(MIN + [scene + '.remap']), {scene}), len(MIN) + 1)
        with self.assertRaisesRegex(ValueError, 'arena'):
            release.check_pack(pck(MIN), {scene})

    def test_truncated_or_extended_resources_are_rejected(self):
        for data in (pck(MIN)[:24], pck(MIN)[:-1], pck(MIN) + b'trailer', pck(MIN[:-1])):
            with self.subTest(length=len(data)), self.assertRaises(ValueError):
                release.check_pack(data)


if __name__ == '__main__':
    unittest.main()
