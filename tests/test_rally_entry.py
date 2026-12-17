#!/usr/bin/env python3
"""Exercise G on an actual host and guest, including an authoritative fall and real F rescue."""
import sys

sys.dont_write_bytecode = True
from test_lan_resume_choice import run_entry_pair


if __name__ == "__main__":
    run_entry_pair("res://tests/rally_entry.tscn", "RALLY PASS",
                   "real-key rally in both directions, compass, personal cooldown, two-way acknowledgment, actual rescue call, "
                   "revival clearing, timed expiry and modal input isolation", "bb-rally-")
