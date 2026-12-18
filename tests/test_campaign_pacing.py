#!/usr/bin/env python3
"""Play normal Godot LAN input in two isolated loopback processes; not human QA."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def _options() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("quick", "classic"), default="quick")
    parser.add_argument("--arena", choices=("citadel", "frostkeep", "sun_palace", "sky_terrace", "astral_borough"), default="citadel")
    parser.add_argument("--difficulty", type=int, choices=(1, 2, 3), default=2)
    parser.add_argument("--speed", type=float, choices=(1.0, 2.0, 3.0), default=1.0)
    parser.add_argument("--target-wave", type=int, help="Optional shorter gameplay checkpoint")
    parser.add_argument("--timeout", type=float, help="Maximum wall seconds after starting both players")
    parser.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot4") or "godot4"))
    opts = parser.parse_args()
    if not sys.platform.startswith("linux"):
        parser.error("use Linux or WSL with a Linux Godot executable (the probe isolates XDG game profiles)")
    length = 15 if opts.mode == "quick" else 30
    opts.target_wave = opts.target_wave if opts.target_wave is not None else length
    if not (1 <= opts.target_wave <= length):
        parser.error(f"target wave must be 1–{length} in {opts.mode}")
    opts.timeout = opts.timeout if opts.timeout is not None else 55 + 94 * opts.target_wave / opts.speed
    if opts.timeout <= 5:
        parser.error("timeout must be greater than 5s")
    return opts


def run(opts: argparse.Namespace) -> None:
    with tempfile.TemporaryDirectory(prefix="boss-campaign-pacing-") as tmp:
        root = Path(tmp)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
        peers: dict[str, tuple[subprocess.Popen, Path]] = {}

        def launch(role: str) -> tuple[subprocess.Popen, Path]:
            profile = root / role
            profile.mkdir()
            trace = profile / "entry.log"
            env = {**os.environ, "XDG_DATA_HOME": str(profile), "XDG_CONFIG_HOME": str(profile),
                   "XDG_CACHE_HOME": str(profile), "BB_TEST_ARENA": opts.arena,
                   "BB_TEST_SPEED": str(opts.speed), "GODOT_SILENCE_ROOT_WARNING": "1"}
            cmd = [opts.godot, "--headless", "--path", str(ROOT), "--max-fps", "70",
                   "res://tests/campaign_pacing_entry.tscn", "--", role, str(port),
                   opts.mode, str(opts.target_wave), str(opts.difficulty)]
            with trace.open("w", encoding="utf-8") as output:
                proc = subprocess.Popen(cmd, cwd=profile, env=env, stdin=subprocess.DEVNULL,
                                        stdout=output, stderr=subprocess.STDOUT)
            peers[role] = (proc, trace)
            return proc, trace

        def log(path: Path) -> str:
            return path.read_text(encoding="utf-8", errors="replace")

        try:
            host, trace = launch("host")
            available_until = time.monotonic() + 42
            while "PACER OPEN" not in log(trace):
                if host.poll() is not None or time.monotonic() >= available_until:
                    raise AssertionError("native host never opened its private loopback match")
                time.sleep(0.12)
            launch("guest")
            until = time.monotonic() + opts.timeout
            line_count = 0
            receipt = None
            while time.monotonic() < until:
                displays = {role: log(path) for role, (_, path) in peers.items()}
                if any(problem in out for out in displays.values()
                       for problem in ("SCRIPT ERROR", "Parse Error", "Failed to load script")):
                    raise AssertionError("a participant logged a GDScript error")
                lines = displays["host"].splitlines()
                for line in lines[line_count:]:
                    if line.startswith(("PACER_", "PACER START", "PACER LEGEND")):
                        print(line, flush=True)
                    if line.startswith("PACER_RESULT "):
                        receipt = json.loads(line.removeprefix("PACER_RESULT "))
                line_count = len(lines)
                if receipt is not None:
                    break
                if any(proc.poll() is not None for proc, _ in peers.values()):
                    raise AssertionError("a participant quit before the receipt")
                time.sleep(0.16)
            if receipt is None:
                raise AssertionError("two-seat pacing test timed out")
            for role, (_, path) in peers.items():
                details = log(path)
                if f"PACER_ENTRY {role} {opts.arena} " not in details:
                    raise AssertionError(f"{role} did not mount the requested match scene")
                if f"PACER_LIVE_DUO {role} {opts.arena}" not in details:
                    raise AssertionError(f"{role} did not see both bosses and real wave enemies")
                if opts.target_wave > 1 and f"PACER_DRAFT_INPUT {role} " not in details:
                    raise AssertionError(f"{role} did not submit an independent real draft choice")
            if receipt.get("verified_arena") != opts.arena or not receipt.get("victory"):
                raise AssertionError("incorrect arena or defeated scripted controllers")
            if receipt.get("stage") == "checkpoint":
                if receipt.get("checkpoint") != opts.target_wave:
                    raise AssertionError("incorrect partial checkpoint")
                outcome = f"checkpoint {opts.target_wave} (not campaign victory)"
            else:
                if int(receipt.get("completed_waves", 0)) != opts.target_wave:
                    raise AssertionError("incomplete campaign victory")
                outcome = f"campaign victory {opts.target_wave}/{opts.target_wave}"
            print(f"PASS {opts.arena} · {opts.mode} · {outcome} · headless ENet loopback.")
        except BaseException:
            for role, (_, path) in peers.items():
                print(f"--- {role} entry tail", "\n".join(log(path).splitlines()[-55:]), flush=True)
            raise
        finally:
            for proc, _ in peers.values():
                if proc.poll() is None:
                    proc.terminate()
                try:
                    proc.wait(timeout=4)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait(timeout=4)


if __name__ == "__main__":
    run(_options())
