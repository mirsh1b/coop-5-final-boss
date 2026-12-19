#!/usr/bin/env python3
"""Verify two independently exported, compatible releases really enter each other's LAN room."""
from argparse import ArgumentParser
from pathlib import Path
from shutil import which
from test_release_version_gate import pair

def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--current', type=Path, required=True)
    parser.add_argument('--compatible', type=Path, required=True)
    parser.add_argument('--godot', default=which('godot4') or 'godot4')
    args = parser.parse_args()
    new, old = (x.resolve(strict=True) for x in (args.current, args.compatible))
    if new == old:
        parser.error('two independently exported player packs are required')
    pair(new, old, True, args.godot)
    pair(old, new, True, args.godot)
    print('PASS two distinct independently exported compatible releases joined in both native ENet host/guest directions.')

if __name__ == '__main__':
    main()
