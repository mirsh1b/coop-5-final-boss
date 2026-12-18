#!/usr/bin/env python3
"""Restart one of two actual Godot processes in the lobby, draft (unpicked and picked), and wave.

Linux/WSL, Godot 4.8. With --pack, only application code/resources in the exported PCK run;
the external test is attached after startup. --prior-pack earns a Quick result on an older
build first, then reads both unchanged local careers/preferences through the candidate.
If --nightmare-waves is given, those actually earned profiles also start a separate highest-difficulty
run, playing regular input on both seats. No Radmin route, second PC or native Windows is implied.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
TEST = ROOT / "tests/coop_checkpoint_entry.gd"
PRIOR = ROOT / "tests/profile_receipt_entry.gd"
STARTER = '''extends SceneTree

func _initialize() -> void:
    call_deferred("_attach")

func _attach() -> void:
    var s := load(OS.get_environment("BB_QA_CHECKPOINT_FIXTURE")) as GDScript
    if s == null or not s.can_instantiate():
        quit(2)
        return
    root.add_child(s.new())
'''
PROBLEM = re.compile(r"^(?:ERROR:|SCRIPT ERROR:|.*Parse Error:|.*ObjectDB instances were leaked|.*resources still in use)", re.M)


def unused_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pack", type=Path, help="Use this exact game PCK instead of source")
    parser.add_argument("--prior-pack", type=Path, help="Use this older PCK to earn an actual persisted victory first")
    parser.add_argument("--prior-fixture", type=Path, default=PRIOR,
                        help="Receipt fixture matched to the older PCK (defaults to tests/profile_receipt_entry.gd)")
    parser.add_argument("--host-fps", type=int, default=23)
    parser.add_argument("--guest-fps", type=int, default=72)
    parser.add_argument("--mode", choices=("quick", "classic"), default="quick")
    parser.add_argument("--arena", choices=("citadel", "frostkeep", "sun_palace", "sky_terrace", "astral_borough"), default="citadel")
    parser.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot4") or "godot"))
    parser.add_argument("--log-dir", type=Path, help="Copy per-process logs here; temporary game saves are not kept")
    parser.add_argument("--nightmare-waves", type=int, choices=range(1, 15), metavar="1..14",
                        help="after the restart checks, play this many Nightmare waves with the previously earned careers")
    opts = parser.parse_args()
    if opts.nightmare_waves and not opts.prior_pack:
        parser.error("--nightmare-waves requires --prior-pack to earn, not inject, the difficulty unlock")
    if not sys.platform.startswith("linux"):
        parser.error("requires a Linux/WSL Godot binary so profiles are isolated using XDG directories")
    for value in (opts.pack, opts.prior_pack):
        if value and not value.is_file():
            parser.error(f"not an installed game PCK: {value}")
    if not all(12 <= n <= 240 for n in (opts.host_fps, opts.guest_fps)):
        parser.error("choose FPS caps between 12 and 240")
    if opts.prior_pack and not opts.prior_fixture.is_file():
        parser.error("prior receipt fixture not found")
    with tempfile.TemporaryDirectory(prefix="BOSS BROTHERS — кооператив ") as name:
        stage = Path(name)
        bootstrap = stage / "launch.gd"
        bootstrap.write_text(STARTER, encoding="utf-8")
        processes = []
        port = unused_port()

        def start(role, seat, pack=opts.pack, fixture=TEST, prior=False, extra_args=None, extra_env=None):
            index = len(processes)
            home = stage / seat
            home.mkdir(exist_ok=True)
            log = stage / f"{index:02d}-{role}.log"
            game = [opts.godot, "--headless", "--max-fps", str(opts.host_fps if seat == "host" else opts.guest_fps)]
            game += ["--main-pack", str(pack.resolve())] if pack else ["--path", str(ROOT)]
            game += ["--script", str(bootstrap), "--", role, str(port)]
            if extra_args is not None:
                game += extra_args
            elif not prior:
                game += [opts.mode, opts.arena]
            with log.open("wb") as out:
                proc = subprocess.Popen(game, cwd=stage, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                        env={**os.environ, "XDG_DATA_HOME": str(home), "XDG_CACHE_HOME": str(home / "cache"),
                                             "XDG_CONFIG_HOME": str(home / "config"), "GODOT_SILENCE_ROOT_WARNING": "1",
                                             "BB_QA_CHECKPOINT_FIXTURE": str(fixture.resolve()), **(extra_env or {})})
            processes.append((proc, log))
            return proc, log

        def wait(peer, regex, seconds=20):
            proc, path = peer
            deadline = time.monotonic() + seconds
            while True:
                text = path.read_text(errors="replace")
                if PROBLEM.search(text):
                    raise AssertionError(f"engine error in {path.name}:\n{text[-5000:]}")
                match = re.search(regex, text, re.M)
                if match:
                    return match
                if proc.poll() is not None or time.monotonic() >= deadline:
                    raise AssertionError(f"{path.name} did not reach {regex}")
                time.sleep(0.055)

        def checkpoint(peer, label, seconds=20):
            return json.loads(wait(peer, rf"^CHECKPOINT {label} (.+)$", seconds)[1])

        def drop(peer):
            if peer[0].poll() is not None:
                raise AssertionError(f"{peer[1].name} unexpectedly stopped before the test disconnected it")
            peer[0].kill()
            peer[0].wait(timeout=5)

        def stopped(peer):
            if peer[0].wait(timeout=9) != 0:
                raise AssertionError(f"{peer[1].name} exited with error")
            text = peer[1].read_text(errors="replace")
            if PROBLEM.search(text):
                raise AssertionError(f"errors on shutdown for {peer[1].name}:\n{text[-5000:]}")

        previous_profiles = {}
        pulse = lambda label: print(f"PASS {label}", flush=True)
        try:
            if opts.prior_pack:
                # This old-release fixture shortens enemy life/clock, not network, profile, draft,
                # receipt, or disk writes. Both old processes are stopped before either new one starts.
                old_host = start("host", "host", opts.prior_pack, opts.prior_fixture, True)
                wait(old_host, "PROFILE OPEN")
                old_guest = start("guest", "guest", opts.prior_pack, opts.prior_fixture, True)
                award = wait(old_host, r"PROFILE AWARDED host ([a-f0-9]{32})", 130)[1]
                assert wait(old_guest, r"PROFILE AWARDED guest ([a-f0-9]{32})")[1] == award
                drop(old_guest)
                returned = start("return", "guest", opts.prior_pack, opts.prior_fixture, True)
                assert wait(returned, r"PROFILE AWARDED return ([a-f0-9]{32})", 40)[1] == award
                stopped(returned)
                drop(old_host)
                for seat in ("host", "guest"):
                    prefs = start("prefs_" + seat, seat, opts.prior_pack)
                    checkpoint(prefs, "PREFERENCES")
                    stopped(prefs)
                    files = list((stage / seat).rglob("boss_profile.json"))
                    assert len(files) == 1, f"expected one real local career for {seat}"
                    data = json.loads(files[0].read_text())
                    assert award in data["receipts"], "old build must persist the actual earned receipt"
                    previous_profiles[seat] = files[0], data
                old_port = port
                while port == old_port:
                    port = unused_port()
                pulse("prior-build real Quick receipt on both seats, fresh-process result replay, personal preferences")

            def begin(role, seat):
                peer = start(role, seat)
                profile = checkpoint(peer, "PROFILE")
                assert profile["error"] == "", (seat, profile)
                if opts.prior_pack:
                    assert (profile["runs"], profile["wins"], profile["crystals"], profile["xp"], profile["nightmare"]) == (1, 1, 39, 590, True), profile
                    assert bool(profile["shake"]) == (seat == "guest"), profile
                    assert abs(profile["music"] - (0.35 if seat == "host" else 0.7)) < .01, profile
                else:
                    assert profile["runs"] == profile["wins"] == 0, "fresh isolated save expected"
                return peer

            host = begin("host", "host")
            checkpoint(host, "OPEN")
            first = begin("lobby", "guest")
            room = checkpoint(first, "ADMITTED")["room"]
            assert checkpoint(host, "FIRST_READY")["room"] == room
            drop(first)
            assert checkpoint(host, "GAP_1", 27)["phase"] == "lobby"
            play = begin("play", "guest")
            match = checkpoint(host, "MATCH")
            assert match == checkpoint(play, "MATCH") and str(match["id"]).startswith(room)
            session = checkpoint(host, "LIVE_1", 36)["run"]
            assert session == checkpoint(play, "LIVE_1", 32)["run"]
            pulse("before-start restart restored the same reserved seat/room with fresh Ready consent")
            opening = checkpoint(play, "OFFER", 98)
            assert opening["run"] == session and len(set(opening["cards"])) == 3
            drop(play)
            gap = checkpoint(host, "GAP_2", 27)
            assert (gap["phase"], gap["wave"], gap["guest_picks"]) == ("break", 1, 0), gap
            pick = begin("pick", "guest")
            assert checkpoint(pick, "MATCH") == match
            assert checkpoint(pick, "OFFER") == opening, "previously visible private offer or card order changed"
            ack = checkpoint(pick, "ACK")
            assert (ack["id"], ack["card"]) == (opening["id"], opening["cards"][1])
            truth = checkpoint(host, "GUEST_PICK")
            assert (truth["id"], truth["card"], truth["run"]) == (ack["id"], ack["card"], session)
            drop(pick)
            gap = checkpoint(host, "GAP_3", 27)
            assert (gap["phase"], gap["wave"], gap["guest_picks"]) == ("break", 1, 1), gap
            settled = begin("settled", "guest")
            assert checkpoint(settled, "MATCH") == match
            assert checkpoint(settled, "SETTLED") == {"picks": 1, "run": session}
            assert checkpoint(host, "LIVE_2")["run"] == checkpoint(settled, "LIVE_2")["run"] == session
            pulse("same 3 private cards before choosing, keyboard pick accepted once, confirmed pick preserved on second restart")
            drop(settled)
            gap = checkpoint(host, "GAP_4", 27)
            assert (gap["phase"], gap["wave"], gap["guest_picks"]) == ("wave", 2, 1), gap
            final_guest = begin("wave", "guest")
            assert checkpoint(final_guest, "MATCH") == match
            assert checkpoint(final_guest, "FINISHED", 32)["run"] == session
            checkpoint(host, "FINISHED", 27)
            stopped(final_guest)
            stopped(host)
            for path, before in previous_profiles.values():
                after = json.loads(path.read_text())
                for key in ("crystals", "mastery", "receipts", "wins", "total_runs", "unlocks", "equipped_packs"):
                    assert before.get(key) == after.get(key), f"update changed earned career field {key}"
            pulse(f"unattended clock frozen; same real wave resumes and advances; {opts.mode}/{opts.arena}, "
                  f"caps {opts.host_fps}/{opts.guest_fps} FPS; clean seat/host exits" +
                  ("; prior careers and per-seat preferences preserved" if opts.prior_pack else ""))
            if opts.nightmare_waves:
                # Real earned disk saves, and no fabricated roster, gear, HP, room or terminal result.
                port = unused_port()
                pacing = ROOT / "tests/campaign_pacing_entry.gd"
                params = ["quick", str(opts.nightmare_waves), "4"]
                env = {"BB_TEST_ARENA": opts.arena, "BB_TEST_SPEED": "3.0"}
                hard_host = start("host", "host", fixture=pacing, extra_args=params, extra_env=env)
                wait(hard_host, r"^PACER OPEN$")
                hard_guest = start("guest", "guest", fixture=pacing, extra_args=params, extra_env=env)
                wait(hard_host, r"^PACER START quick 4$")
                for peer in (hard_host, hard_guest):
                    wait(peer, rf"^PACER_LIVE_DUO (?:host|guest) {re.escape(opts.arena)}$")
                until = max(80, 42 * opts.nightmare_waves)
                report = json.loads(wait(hard_host, r"^PACER_RESULT (.+)$", until)[1])
                if not report.get("victory") or report.get("checkpoint") != opts.nightmare_waves:
                    raise AssertionError(f"Nightmare run did not reach the requested checkpoint: {report}")
                assert report["verified_arena"] == opts.arena and report["time_scale"] == 3.0
                assert report["host_submitted_drafts"] >= opts.nightmare_waves
                pulse(f"earned Nightmare, normal two-seat controls, {opts.nightmare_waves} completed waves "
                      f"on {opts.arena} (3x engine clock; not a timed human campaign)")
        except BaseException:
            for _, path in processes:
                print(f"--- {path.name}\n" + "\n".join(path.read_text(errors="replace").splitlines()[-24:]), flush=True)
            raise
        finally:
            for proc, log in processes:
                if proc.poll() is None:
                    proc.kill()
                proc.wait(timeout=5)
                if opts.log_dir:
                    opts.log_dir.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(log, opts.log_dir / log.name)


if __name__ == "__main__":
    main()
