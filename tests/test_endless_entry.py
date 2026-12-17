#!/usr/bin/env python3
import os, re, shutil, socket, subprocess, tempfile, time
from pathlib import Path

project = Path(__file__).resolve().parents[1]
godot = os.getenv("GODOT", shutil.which("godot4") or "godot4")

with tempfile.TemporaryDirectory(prefix="boss brothers endless qa ") as name:
    scratch = Path(name)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    session = []

    def launch(role):
        log = scratch / f"{role}.log"
        with log.open("w") as output:
            game = subprocess.Popen(
                [godot, "--headless", "--path", str(project), "--max-fps", "70", "res://tests/endless_entry.tscn",
                 "--", role, str(port)], cwd=scratch, stdout=output, stderr=output,
                env={**os.environ, "XDG_DATA_HOME": str(scratch / role)})
        line = game, log
        session.append(line)
        return line

    def marker(unit, wanted, seconds):
        game, log = unit
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            body = log.read_text(errors="replace")
            if any(word in body for word in ("SCRIPT ERROR", "Parse Error", "ENDLESS TEST FAIL")):
                raise AssertionError(body)
            if wanted in body:
                return body
            if game.poll() is not None:
                break
            time.sleep(.08)
        raise AssertionError(log.read_text(errors="replace"))

    try:
        leader = launch("leader")
        marker(leader, "ENDLESS OPEN", 9)
        guest = launch("guest")
        marker(guest, "ENDLESS LIVE", 22)
        marker(leader, "ENDLESS ONE STILL STANDING", 110)
        host_result = marker(leader, "ENDLESS DEFEAT", 45)
        guest_result = marker(guest, "ENDLESS DEFEAT", 12)
        def receipt(text):
            return re.search(r"ENDLESS DEFEAT ([0-9a-f]{32})", text).group(1)
        assert receipt(host_result) == receipt(guest_result)
        assert leader[0].wait(timeout=7) == 0 and guest[0].wait(timeout=7) == 0
        print(f"PASS actual Endless via two local ENet peers ({port}): earlier win unlocked mode, live enemy attacks, one down continues, true double down shares defeat.")
    except BaseException:
        for _, log in session:
            print("---", log.name, "\n", log.read_text(errors="replace"))
        raise
    finally:
        for game, _ in session:
            if game.poll() is None:
                game.kill()
            game.wait(timeout=5)
