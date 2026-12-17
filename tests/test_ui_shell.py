#!/usr/bin/env python3
"""Click production Godot menu/HUD controls through a real two-process loopback room."""
from pathlib import Path
from shutil import copy, copytree, which
from socket import socket, AF_INET, SOCK_DGRAM
from subprocess import Popen
from tempfile import TemporaryDirectory
from time import monotonic, sleep
from argparse import ArgumentParser
import os

ROOT = Path(__file__).resolve().parents[1]
parser = ArgumentParser()
parser.add_argument("--viewport", default="1280x720", help="Logical game size, for example 800x550")
parser.add_argument("--daily", action="store_true", help="enable and verify the host-only UTC daily option")
parser.add_argument("--native-captures", type=Path,
                    help="Run real OpenGL under an existing X/Xvfb display and save internal QA screenshots here")
args = parser.parse_args()

PROJECT = """config_version=5
[application]
config/name="Boss Brothers UI Smoke"
[autoload]
Lan="*res://autoload/lan_session.gd"
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/size/window_width_override=1280
window/size/window_height_override=720
window/stretch/mode="canvas_items"
[rendering]
renderer/rendering_method="gl_compatibility"
environment/defaults/default_clear_color=Color(0.035, 0.027, 0.054, 1)
"""

def main():
    with socket(AF_INET, SOCK_DGRAM) as listener:
        listener.bind(("127.0.0.1", 7777))
    with TemporaryDirectory(prefix="coop5-ui-") as temp:
        stage = Path(temp)
        copytree(ROOT / "autoload", stage / "autoload")
        copytree(ROOT / "ui", stage / "ui")
        # The production menu depends on the small cosmetic policy, not the battle scene.
        regalia = Path("scripts/combat/local_regalia.gd")
        if (ROOT / regalia).is_file():
            (stage / regalia.parent).mkdir(parents=True)
            copy(ROOT / regalia, stage / regalia)
        (stage / "tests").mkdir()
        for name in ("ui_smoke.gd", "ui_smoke.tscn"):
            copy(ROOT / "tests" / name, stage / "tests" / name)
        width, height = map(int, args.viewport.lower().split("x", 1))
        if not (640 <= width <= 2560 and 420 <= height <= 1440):
            raise ValueError("viewport outside QA sizes")
        config = PROJECT.replace("=1280", f"={width}").replace("=720", f"={height}")
        (stage / "project.godot").write_text(config)
        processes = []

        def launch(role):
            save = stage / role
            save.mkdir()
            opts = ["--headless"] if not args.native_captures else ["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--position", "0,0"]
            log = stage / f"{role}.log"
            with log.open("wb") as out:
                proc = Popen([os.getenv("GODOT", which("godot4") or "godot"), *opts, "--path", str(stage),
                              "--max-fps", "48", "res://tests/ui_smoke.tscn", "--", role] + (["--capture"] if args.native_captures else []) + (["--daily"] if args.daily else []),
                             stdout=out, stderr=out, env={**os.environ, "XDG_DATA_HOME": str(save)})
            processes.append((proc, log))
            return proc, log

        def wait(child, marker, wait_s=16):
            proc, log = child
            timeout = monotonic() + wait_s
            while monotonic() < timeout:
                output = log.read_text(errors="replace")
                if "UI TEST FAIL" in output or "SCRIPT ERROR" in output or "ERROR:" in output:
                    raise AssertionError(output)
                if marker in output:
                    return
                if proc.poll() is not None:
                    break
                sleep(.04)
            raise AssertionError(f"{log.name} did not reach {marker}:\n{log.read_text(errors='replace')}")

        try:
            host = launch("host")
            wait(host, "UI_HOST_READY")
            guest = launch("guest")
            wait(guest, "UI_GUEST_READY")
            wait(host, "UI_PASS host")
            wait(guest, "UI_PASS guest")
            assert host[0].wait(timeout=4) == 0 and guest[0].wait(timeout=4) == 0
            for child, log in processes:
                output = log.read_text(errors="replace")
                assert "SCRIPT ERROR" not in output and "ERROR:" not in output, output
            if args.native_captures:
                args.native_captures.mkdir(parents=True, exist_ok=True)
                for image in stage.glob("*/godot/app_userdata/*/*.png"):
                    copy(image, args.native_captures / image.name)
            print("PASS actual menu mouse input with two Godot processes, settings entry, character selection, "
                  "LAN invite, ready/start, health/wave/co-op HUD, quoted shop, per-seat keyboard draft, shared stats result and rematch.")
        except Exception:
            for _, log in processes:
                print(f"\n{log.name}:\n{log.read_text(errors='replace')}")
            raise
        finally:
            for child, _ in processes:
                if child.poll() is None:
                    child.kill()
                child.wait(timeout=4)

if __name__ == "__main__":
    main()
