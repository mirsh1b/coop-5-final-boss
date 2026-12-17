#!/usr/bin/env python3
"""Launch real Godot ENet processes in a temporary project, including an abrupt client restart."""
from pathlib import Path
from shutil import copy, which
from socket import socket, AF_INET, SOCK_DGRAM
from subprocess import Popen
from tempfile import TemporaryDirectory
from time import monotonic, sleep
import os

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.getenv("GODOT", which("godot4") or "godot")
PROJECT = """config_version=5
[application]
config/name="Boss Brothers LAN Smoke"
[autoload]
Lan="*res://autoload/lan_session.gd"
[rendering]
renderer/rendering_method="gl_compatibility"
"""

def main():
    with TemporaryDirectory(prefix="coop5-enet-") as stage:
        stage = Path(stage)
        for relative in ("autoload/lan_session.gd", "tests/lan_smoke.gd", "tests/lan_smoke.tscn"):
            out = stage / relative
            out.parent.mkdir(exist_ok=True)
            copy(ROOT / relative, out)
        (stage / "project.godot").write_text(PROJECT)
        # The transport fixture tests a whitelisted ID and file-presence gate only.
        # Actual Frostkeep geometry/physics is exercised by the packaged entry probe.
        arena = stage / "arena"
        arena.mkdir()
        (arena / "frostkeep.tscn").write_text('[gd_scene format=3]\n[node name="TemporaryLanArenaStub" type="Node3D"]\n')
        ip = os.getenv("LAN_TEST_BIND", "127.0.0.1")
        with socket(AF_INET, SOCK_DGRAM) as probe:
            probe.bind((ip, int(os.getenv("LAN_TEST_PORT", "0"))))
            port = probe.getsockname()[1]
        children = []

        def launch(role, seat):
            save = stage / f"profile-{seat}"
            save.mkdir(exist_ok=True)
            log = stage / f"{role}.log"
            with log.open("wb") as out:
                p = Popen([GODOT, "--headless", "--path", str(stage), "--max-fps", "55",
                           "res://tests/lan_smoke.tscn", "--", role, str(port), ip],
                          stdout=out, stderr=out,
                          env={**os.environ, "XDG_DATA_HOME": str(save), "GODOT_SILENCE_ROOT_WARNING": "1"})
            children.append((p, log))
            return p, log

        def wait(child, marker, timeout=14):
            p, path = child
            deadline = monotonic() + timeout
            while monotonic() < deadline:
                lines = path.read_text(errors="replace")
                if "LAN TEST FAIL" in lines or "SCRIPT ERROR" in lines or "above MTU" in lines:
                    raise AssertionError(lines)
                if marker in lines:
                    return
                if p.poll() is not None:
                    break
                sleep(.04)
            raise AssertionError(f"{path.name} missing {marker!r}:\n{path.read_text(errors='replace')}")

        try:
            host = launch("host", "host")
            wait(host, "HOST_OPEN")
            guest = launch("guest", "returning-seat")
            wait(host, "SLOW_WORLD_HELD")
            wait(host, "BOTH_WORLDS_READY 1")
            wait(guest, "FIRST_GUEST_LIVE")
            wait(host, "INPUT_CONFIRMED")
            wait(host, "ACTION_CONFIRMED")
            wait(guest, "AUTO_GUEST_RETURNED")
            wait(host, "SAME_SEAT_RETURNED 2")
            wait(host, "BOTH_WORLDS_READY 2")
            guest[0].kill()
            guest[0].wait(timeout=4)
            wait(host, "SEAT_RESERVED 2", 19)
            stranger = launch("stranger", "stranger")
            wait(stranger, "STRANGER_REJECTED")
            assert stranger[0].wait(timeout=4) == 0
            returning = launch("return", "returning-seat")
            wait(host, "SAME_SEAT_RETURNED 3")
            wait(host, "BOTH_WORLDS_READY 3")
            wait(returning, "RESUMED_CHOICE_AND_RESULT")
            wait(returning, "GUEST_PASS")
            wait(host, "HOST_PASS")
            assert host[0].wait(timeout=4) == 0 and returning[0].wait(timeout=4) == 0
            new_host = launch("new_host", "new-host")
            wait(new_host, "FRESH_ROOM_OPEN")
            stale = launch("stale", "returning-seat")
            wait(stale, "STALE_TICKET_REJECTED")
            assert stale[0].wait(timeout=4) == 0
            print(f"PASS real ENet UDP {ip}:{port}: separate processes, both ready; mode and arena reset; slow world gate; authoritative input,"
                  " 120 actors in sub-MTU chunks, missing fragment held, private offer, unauthorized replacement rejected,"
                  " both same-process automatic and fresh-process resume, draft selected once, result, rematch, and stale-room refusal.")
        except Exception:
            for _, log in children:
                print(f"\n{log.name}:\n{log.read_text(errors='replace')}", flush=True)
            raise
        finally:
            for proc, _ in children:
                if proc.poll() is None:
                    proc.kill()
                proc.wait(timeout=4)

if __name__ == "__main__":
    main()
