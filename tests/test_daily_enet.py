#!/usr/bin/env python3
"""True ENet rooms in different host time zones, not a clock or time-zone setting change."""
from datetime import datetime, timezone
from hashlib import sha256
from pathlib import Path
from shutil import copy, which
from socket import socket, AF_INET, SOCK_DGRAM
from subprocess import Popen
from tempfile import TemporaryDirectory
from time import monotonic, sleep
import json
import os
import re

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.getenv("GODOT", which("godot4") or "godot")
PROJECT = """config_version=5
[application]
config/name="Boss Brothers Daily Network QA"
[autoload]
Lan="*res://autoload/lan_session.gd"
[rendering]
renderer/rendering_method="gl_compatibility"
"""

def pair(stage, west, east):
    with socket(AF_INET, SOCK_DGRAM) as bind:
        bind.bind(("127.0.0.1", 0))
        port = bind.getsockname()[1]
    clients = []

    def launch(role, identity, tz):
        path = stage / f"{role}.log"
        home = stage / identity
        home.mkdir(exist_ok=True)
        with path.open("wb") as log:
            p = Popen([GODOT, "--headless", "--path", str(stage), "--max-fps", "56",
                       "res://tests/daily_smoke.tscn", "--", role, str(port)],
                      stdout=log, stderr=log, env={**os.environ, "XDG_DATA_HOME": str(home), "TZ": tz})
        clients.append((p, path))
        return p, path

    def wait(child, word, seconds=12):
        proc, path = child
        end = monotonic() + seconds
        while monotonic() < end:
            msg = path.read_text(errors="replace")
            if "DAILY QA FAIL" in msg or "SCRIPT ERROR" in msg:
                raise AssertionError(msg)
            if word in msg:
                return msg
            if proc.poll() is not None:
                break
            sleep(.04)
        raise AssertionError(f"missing {word}:\n{path.read_text(errors='replace')}")

    try:
        host = launch("host", "host-profile", west)
        wait(host, "DAILY_HOST_OPEN")
        guest = launch("first", "guest-profile", east)
        wait(host, "DAILY_ROLLOVER_BEFORE_MATCH")
        htext = wait(host, "DAILY_CONFIG ")
        gtext = wait(guest, "DAILY_CONFIG ")
        guest[0].kill()
        guest[0].wait(timeout=4)
        wait(host, "DAILY_FROZEN_AFTER_DROP", 19)
        returning = launch("return", "guest-profile", "Asia/Tokyo")
        wait(returning, "DAILY_REJOIN_WORLD")
        rtext = wait(returning, "DAILY_RESULT_PASS return")
        wait(host, "DAILY_RESULT_PASS host")
        assert returning[0].wait(timeout=5) == 0 and host[0].wait(timeout=5) == 0
        rows = [json.loads(re.search(r"^DAILY_CONFIG (.*)$", txt, re.M).group(1)) for txt in [htext, gtext, rtext]]
        for row in rows:
            safe_seed = int.from_bytes(sha256(f"boss-brothers.daily.rules-1|{row['protocol']}|{row['day']}".encode()).digest()[:4], "big") & 0x7fffffff
            assert row["seed"] == max(1, safe_seed)
            assert (row["day"], row["seed"], row["arena"], row["match_id"]) == (
                rows[0]["day"], rows[0]["seed"], "citadel", rows[0]["match_id"])
        return rows[0]
    except Exception:
        for _, path in clients:
            print(f"\n{path.name}:\n{path.read_text(errors='replace')}", flush=True)
        raise
    finally:
        for p, _ in clients:
            if p.poll() is None:
                p.kill()
            p.wait(timeout=5)

if __name__ == "__main__":
    with TemporaryDirectory(prefix="boss-brothers-daily-utc-") as dest:
        root = Path(dest)
        rows = []
        for tag, a, b in (("west", "Pacific/Honolulu", "Pacific/Kiritimati"), ("east", "Pacific/Kiritimati", "Pacific/Honolulu")):
            stage = root / tag
            (stage / "autoload").mkdir(parents=True)
            (stage / "tests").mkdir()
            (stage / "arena").mkdir()
            copy(ROOT / "autoload/lan_session.gd", stage / "autoload/lan_session.gd")
            for file in ("daily_smoke.gd", "daily_smoke.tscn"):
                copy(ROOT / "tests" / file, stage / "tests" / file)
            (stage / "arena/frostkeep.tscn").write_text('[gd_scene format=3]\n[node name="TestArena" type="Node3D"]\n')
            (stage / "project.godot").write_text(PROJECT)
            rows.append(pair(stage, a, b))
        assert rows[0]["match_id"] != rows[1]["match_id"]
        assert rows[0]["local_day"] != rows[1]["local_day"], "fixture must actually straddle local calendar dates"
        assert rows[0]["utc"] == rows[1]["utc"] == datetime.now(timezone.utc).date().isoformat()
        assert (rows[0]["day"], rows[0]["seed"], rows[0]["arena"]) == (rows[1]["day"], rows[1]["seed"], rows[1]["arena"])
        print(f"PASS two distinct local calendar dates, same UTC daily seed/map {rows[0]['day']}/{rows[0]['seed']}/citadel,"
              " ready reset on simulated UTC rollover, ordinary Quick-15 result, same context after fresh-process guest rejoin.")
