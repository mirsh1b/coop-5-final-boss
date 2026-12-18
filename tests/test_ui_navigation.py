#!/usr/bin/env python3
"""Run the shipping menu at compact and stock logical sizes without modifying its PCK.

Native clipboard checks require an isolated X11 display (xvfb-run -a ... --native)
so the fixture can write only its own throwaway clipboard. Default is headless.
"""
import argparse
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / "tests/ui_navigation_entry.gd"


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--pack", type=Path)
    p.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot4") or "godot4"))
    p.add_argument("--native", action="store_true", help="use a dedicated disposable X11 display")
    p.add_argument("--size", choices=("compact", "wide", "both"), default="both")
    args = p.parse_args()
    where = ["--main-pack", str(args.pack.resolve(strict=True))] if args.pack else ["--path", str(ROOT)]
    rendering = ["--display-driver", "x11", "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy"] if args.native else ["--headless"]
    if args.native and not os.getenv("DISPLAY"):
        p.error("--native expects a dedicated X11 display (use xvfb-run -a)")
    for size in (["compact", "wide"] if args.size == "both" else [args.size]):
        with tempfile.TemporaryDirectory(prefix="bb-ui-navigation-") as temp:
            env = dict(os.environ, XDG_DATA_HOME=temp, XDG_CONFIG_HOME=temp, XDG_CACHE_HOME=temp, GODOT_SILENCE_ROOT_WARNING="1")
            c = subprocess.run([args.godot, *rendering, *where, "--max-fps", "100", "-s", str(ENTRY), "--", size],
                               cwd=temp, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
            log = c.stdout + c.stderr
            print(log.strip())
            if c.returncode or "PASS real menu input" not in log or re.search(r"SCRIPT ERROR|UI NAV FAIL|^\s*ERROR:|instances.*leaked|resources still in use", log, re.M):
                raise SystemExit(1)


if __name__ == "__main__":
    main()
