#!/usr/bin/env python3
"""A genuine queued ability meets a real LAN wait; imported hero clips must follow the combat clock."""
import os
import sys

sys.dont_write_bytecode = True
from test_lan_resume_choice import run_entry_pair

if __name__ == "__main__":
    os.environ["BB_STALL_POSE"] = "1"
    run_entry_pair("res://tests/frame_stall_entry.tscn", "FRAME STALL PASS",
                   "real queued cast just before receipt loss, both actual imported animation cursors stay pre-impact "
                   "through protected rejoin, effect releases only after the pair resumes", "bb-frame-pose-")
