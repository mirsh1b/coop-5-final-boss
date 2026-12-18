#!/usr/bin/env python3
"""A real guest dies as a process just before the run ends; recover after host's lobby return."""
import os
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", shutil.which("godot4") or "godot")


def main():
    with tempfile.TemporaryDirectory(prefix="bb-owed-result-") as work:
        stage = Path(work)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        cases = {}

        def start(role, seat):
            saves = stage / f"profile-{seat}"
            saves.mkdir(exist_ok=True)
            out = stage / f"{role}.log"
            with out.open("w") as stream:
                p = subprocess.Popen([GODOT, "--headless", "--path", str(ROOT), "--max-fps", "55",
                                      "res://tests/late_result_entry.tscn", "--", role, str(port), str(stage)],
                                     stdout=stream, stderr=stream, env={**os.environ, "XDG_DATA_HOME": str(saves)})
            cases[role] = (p, out)

        def until(key, limit=22):
            end = time.monotonic() + limit
            while time.monotonic() < end:
                for role, (p, out) in cases.items():
                    log = out.read_text(errors="replace")
                    assert "ERROR:" not in log and "WARNING:" not in log, f"{role} runtime issue"
                if (stage / key).exists():
                    return
                time.sleep(.04)
            raise AssertionError(f"missing stage: {key}")

        def cut(role):
            p = cases[role][0]
            p.kill()
            p.wait(timeout=4)

        try:
            start("host", "host")
            until("host-open")
            start("guest", "original")
            until("guest-eligible")
            cut("guest")
            (stage / "guest-killed").touch()
            until("host-back")
            start("return", "original")
            until("return-read")
            cut("return")
            until("again-allowed")
            start("again", "original")
            until("replacement-allowed")
            start("replacement", "new")
            until("replacement-done")
            for role in ("again", "host", "replacement"):
                p, out = cases[role]
                assert p.wait(timeout=5) == 0 and f"LATE RESULT PASS {role}" in out.read_text()
            print(f"PASS real entry / UDP {port}: genuine failed run after a guest crash, host already rematched to lobby, "
                  "old seat recovered exactly one local credit; repeat and replacement did not double-pay or leak it.")
        except BaseException:
            for role, (_, out) in cases.items():
                print(f"--- {role}\n{out.read_text(errors='replace')}")
            raise
        finally:
            for p, _out in cases.values():
                if p.poll() is None:
                    p.kill()
                p.wait(timeout=5)


if __name__ == "__main__":
    main()
