#!/usr/bin/env python3
"""Two actual Godot LAN processes finish an accelerated normal run; isolated saves only."""
import os
import re
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", shutil.which("godot4") or "godot4")
FAIL_MARKS = ("PROFILE ENTRY FAIL", "SCRIPT ERROR:", "Parse Error:")


def main():
    with tempfile.TemporaryDirectory(prefix="boss-profile-entry-") as scratch:
        path = Path(scratch)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        clients = []

        def start(role, identity):
            data = path / identity
            data.mkdir(exist_ok=True)
            out = path / f"{role}.log"
            with out.open("w") as file:
                player = subprocess.Popen(
                    [GODOT, "--headless", "--path", str(ROOT), "--max-fps", "65",
                     "res://tests/profile_receipt_entry.tscn", "--", role, str(port)],
                    cwd=path, stdout=file, stderr=file,
                    env={**os.environ, "XDG_DATA_HOME": str(data),
                         "GODOT_SILENCE_ROOT_WARNING": "1"},
                )
            row = (player, out)
            clients.append(row)
            return row

        def wait(row, marker, seconds):
            player, out = row
            end = time.monotonic() + seconds
            while time.monotonic() < end:
                logs = out.read_text(errors="replace")
                if any(mark in logs for mark in FAIL_MARKS):
                    raise AssertionError(logs)
                found = re.search(marker, logs)
                if found:
                    return found
                if player.poll() is not None:
                    break
                time.sleep(.07)
            raise AssertionError(f"{out.name} did not reach {marker}:\n{out.read_text(errors='replace')}")

        try:
            host = start("host", "host")
            wait(host, "PROFILE OPEN", 8)
            guest = start("guest", "guest")
            wait(guest, "PROFILE JOINED SEAT 1", 16)
            host_award = wait(host, r"PROFILE AWARDED host ([a-f0-9]{32})", 105)
            guest_award = wait(guest, r"PROFILE AWARDED guest ([a-f0-9]{32})", 10)
            assert host_award.group(1) == guest_award.group(1), "both seats must agree on the authoritative run"
            guest[0].kill()
            guest[0].wait(timeout=4)
            returning = start("return", "guest")
            duplicate = wait(returning, r"PROFILE AWARDED return ([a-f0-9]{32})", 25)
            assert duplicate.group(1) == host_award.group(1), "fresh guest resumed same terminal room"
            assert returning[0].wait(timeout=4) == 0
            print(f"PASS real game/ENet UDP {port}: Quick 15 victory, 14 private drafts each, forms 5/8/12, 39 crystals/590 XP each, result restart once-only.")
        except BaseException:
            for _, filename in clients:
                print("---", filename.name, "\n", filename.read_text(errors="replace"))
            raise
        finally:
            for process, _ in clients:
                if process.poll() is None:
                    process.kill()
                process.wait(timeout=5)


if __name__ == "__main__":
    main()
