#!/usr/bin/env python3
"""Run the actual Godot entry and send real ENet action samples on loopback."""
import os
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", shutil.which("godot4") or "godot4")


def main():
    with tempfile.TemporaryDirectory(prefix="boss duo entry ") as directory:
        scratch = Path(directory)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as bind:
            bind.bind(("127.0.0.1", int(os.environ.get("BB_LAN_PORT", "0"))))
            port = bind.getsockname()[1]
        clients = []

        def launch(role, identity):
            data = scratch / identity
            data.mkdir(exist_ok=True)
            log = scratch / (role + ".log")
            with log.open("w") as f:
                command = [GODOT, "--headless", "--path", str(ROOT), "--max-fps", "70",
                           "res://tests/entry_battle_smoke.tscn", "--", role, str(port)]
                proc = subprocess.Popen(command, cwd=scratch, stdout=f, stderr=f, env={
                    **os.environ, "XDG_DATA_HOME": str(data), "BB_TEST_SPEED": os.environ.get("BB_TEST_SPEED", "1.65")
                })
            clients.append((proc, log))
            return clients[-1]

        def wait(chosen, marker, seconds=85):
            proc, log = chosen
            until = time.monotonic() + seconds
            while time.monotonic() < until:
                contents = log.read_text(errors="replace")
                if any(x in contents for x in ("SCRIPT ERROR", "ENTRY SMOKE FAIL", "Parse Error")):
                    raise AssertionError(contents)
                if marker in contents:
                    return
                if proc.poll() is not None:
                    break
                time.sleep(.09)
            raise AssertionError(f"Missing {marker} in {log.name}:\n{log.read_text(errors='replace')}")

        try:
            host = launch("host", "host")
            wait(host, "ENTRY OPEN", 8)
            guest = launch("guest", "guest")
            wait(guest, "ENTRY MATCH SEAT 1", 18)
            wait(host, "ENTRY LIVE ENEMIES", 15)
            wait(guest, "ENTRY LIVE ENEMIES", 15)
            wait(host, "ENTRY WAVE TWO")
            wait(guest, "ENTRY WAVE TWO")
            guest[0].kill()
            guest[0].wait(timeout=4)
            wait(host, "ENTRY PAUSED ON DISCONNECT", 20)
            resumed = launch("return", "guest")
            wait(host, "ENTRY EXACT SEAT REJOIN", 18)
            wait(resumed, "ENTRY RETURN SAW SAME WAVE", 18)
            wait(host, "ENTRY SHARED RESUME host", 12)
            wait(resumed, "ENTRY SHARED RESUME return", 12)
            assert resumed[0].wait(timeout=8) == 0 and host[0].wait(timeout=8) == 0
            print(f"PASS real game entry and LAN UDP {port}: two bosses, enemies, ability input, private build drafts, wave advancement, fresh-process resume and synchronized countdown on both HUDs.")
        except BaseException:
            for _, log in clients:
                print("---", log.name, "\n", log.read_text(errors="replace"))
            raise
        finally:
            for proc, _ in clients:
                if proc.poll() is None:
                    proc.kill()
                proc.wait(timeout=5)


if __name__ == "__main__":
    main()
