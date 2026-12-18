#!/usr/bin/env python3
"""Real two-player entry: a live ENet socket with a guest temporarily not polling frames."""
import sys

sys.dont_write_bytecode = True
from test_lan_resume_choice import run_entry_pair

if __name__ == "__main__":
    run_entry_pair("res://tests/frame_stall_entry.tscn", "FRAME STALL PASS",
                   "healthy menu use, one same-socket snapshot outage, both actors' clocks/HUDs, incomplete recovery "
                   "ack ignored, bounded reliable baseline, fair countdown and normal control on both seats", "bb-frame-stall-")
