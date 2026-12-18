#!/usr/bin/env python3
"""Two real seats: a fallen player watches a partner approach around a real solid column."""
import sys

sys.dont_write_bytecode = True
from test_lan_resume_choice import run_entry_pair

if __name__ == "__main__":
    run_entry_pair("res://tests/rescue_guidance_entry.tscn", "RESCUE FLOW PASS",
                   "real pillar occlusion, directional help before G, walk around, real hit interrupt, four-second "
                   "revive, opt-in partner camera and original aim restored", "bb-rescue-guidance-")
