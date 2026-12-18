#!/usr/bin/env python3
"""Run two actual peers while complete guest frames fall progressively behind the authority."""
import os
import sys

sys.dont_write_bytecode = True
from test_lan_resume_choice import run_entry_pair

if __name__ == "__main__":
    os.environ["BB_FRAME_BACKLOG"] = "1"
    run_entry_pair("res://tests/frame_stall_entry.tscn", "FRAME STALL PASS",
                   "same-link continuously advancing replay, no inter-frame gap over 1.6s, old post-hold receipt rejected, "
                   "authoritative clocks frozen until a fresh battlefield and shared countdown", "bb-frame-backlog-")
