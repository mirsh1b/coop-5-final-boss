#!/usr/bin/env python3
"""Exercise genuine pregame readiness, ENet timeout and reserved-seat recovery in an unchanged PCK."""
import argparse
import os
import re
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / "tests/ui_ready_room_entry.gd"


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--pack", type=Path)
    p.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot4") or "godot4"))
    args = p.parse_args()
    where = ["--main-pack", str(args.pack.resolve(strict=True))] if args.pack else ["--path", str(ROOT)]
    with tempfile.TemporaryDirectory(prefix="bb-ready-room-") as temp, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        work = Path(temp)
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
        probe.close()
        children = []

        def start(role):
            home = work / role
            home.mkdir()
            log = work / (role + ".log")
            env = dict(os.environ, XDG_DATA_HOME=str(home), XDG_CONFIG_HOME=str(home), XDG_CACHE_HOME=str(home), GODOT_SILENCE_ROOT_WARNING="1")
            with log.open("w") as f:
                child = subprocess.Popen([args.godot, "--headless", *where, "--max-fps", "75", "-s", str(ENTRY), "--", role, str(port), str(work)],
                                         cwd=home, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, env=env)
            children.append((role, child, log))
            return child

        try:
            h = start("host")
            until = time.monotonic() + 12
            while not (work / "opened").exists() and time.monotonic() < until and h.poll() is None:
                time.sleep(.04)
            assert (work / "opened").exists(), "host did not open compact real menu"
            start("guest")
            end = time.monotonic() + 45
            while any(ch.poll() is None for _, ch, _ in children) and time.monotonic() < end:
                if any(ch.poll() not in (0, None) for _, ch, _ in children): break
                time.sleep(.08)
            for role, child, log in children:
                data = log.read_text(errors="replace")
                assert child.poll() == 0 and ("PASS real compact ready-room " + role) in data, role
                assert not re.search(r"SCRIPT ERROR|^\s*ERROR:|instances.*leaked|resources still in use", data, re.M), role
            print(f"PASS two actual compact menus, UDP {port}: opening visibility, distinct 0/1/2 readiness, real reservation and automatic return without stale ready, intentional exit.")
        finally:
            for role, child, log in children:
                if child.poll() is None: child.kill()
                child.wait(timeout=5)
                print(f"{role}: {log.read_text(errors='replace').strip()}")


if __name__ == "__main__":
    main()
