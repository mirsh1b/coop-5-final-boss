#!/usr/bin/env python3
"""Real main scene and two loopback processes: a choice races the ordinary disconnect notice."""
import os
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", shutil.which("godot4") or "godot")


def run_entry_pair(scene, passed, description, prefix="bb-resume-choice-"):
    """Start an actual host/guest on an ephemeral port with separate private saves."""
    with tempfile.TemporaryDirectory(prefix=prefix) as work:
        stage = Path(work)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        children = []

        def start(role):
            data = stage / f"save-{role}"
            data.mkdir()
            path = stage / f"{role}.log"
            with path.open("w") as out:
                p = subprocess.Popen([GODOT, "--headless", "--path", str(ROOT), "--max-fps", "55",
                                      scene, "--", role, str(port), str(stage)],
                                     stdout=out, stderr=out, env={**os.environ, "XDG_DATA_HOME": str(data)})
            children.append((role, p, path))

        try:
            start("host")
            deadline = time.monotonic() + 10
            while not (stage / "host-open").is_file() and time.monotonic() < deadline and children[0][1].poll() is None:
                time.sleep(.04)
            assert (stage / "host-open").is_file(), "host room did not open"
            start("guest")
            deadline = time.monotonic() + 42
            while any(p.poll() is None for _, p, _ in children) and time.monotonic() < deadline:
                for role, p, log in children:
                    assert p.poll() in (None, 0), f"{role} exited with {p.returncode}"
                    assert "ERROR:" not in log.read_text(errors="replace"), f"{role} runtime error"
                time.sleep(.07)
            for role, p, log in children:
                output = log.read_text(errors="replace")
                assert p.poll() == 0 and f"{passed} {role}" in output, f"{role} did not finish"
                assert all(x not in output for x in ("ERROR:", "WARNING:", "above MTU")), output
            print(f"PASS real entry / UDP {port}: {description}.")
        except BaseException:
            for role, _, path in children:
                print(f"--- {role}\n{path.read_text(errors='replace')}")
            raise
        finally:
            for _, p, _ in children:
                if p.poll() is None:
                    p.kill()
                p.wait(timeout=5)


if __name__ == "__main__":
    run_entry_pair("res://tests/lan_resume_choice.tscn", "RECOVERY CHOICE PASS",
                   "interrupted keyboard draft request, same-process reconnect, restored exact choices, "
                   "one different confirmed pick, and normal next wave")
