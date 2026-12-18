#!/usr/bin/env python3
"""Run actual public-route HUD controls at 680x440 on a supplied game archive's extracted PCK.

This compact two-perspective UI contract captures the action edge and injects
known host snapshots. The actual two-PC-process ENet route suite is separate.
"""
import argparse
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / "tests/team_route_hud_test.gd"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pack", type=Path)
    parser.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot4") or "godot4"))
    args = parser.parse_args()
    where = ["--main-pack", str(args.pack.resolve(strict=True))] if args.pack else ["--path", str(ROOT)]
    with tempfile.TemporaryDirectory(prefix="bb-route-hud-") as home:
        env = dict(os.environ, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home, XDG_CACHE_HOME=home, GODOT_SILENCE_ROOT_WARNING="1")
        proc = subprocess.run([args.godot, "--headless", *where, "--max-fps", "100", "-s", str(ENTRY)],
                              cwd=home, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
        log = proc.stdout + proc.stderr
        print(log.strip())
        if proc.returncode or "TEAM ROUTE HUD PASS:" not in log or re.search(r"SCRIPT ERROR|^\s*ERROR:|instances.*leaked|resources still in use", log, re.M):
            raise SystemExit(1)


if __name__ == "__main__":
    main()
