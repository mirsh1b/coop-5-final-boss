#!/usr/bin/env python3
"""Dedicated two-seat Nordic side-passage/reconnect QA, with exact production --pack support."""
import sys
from test_sun_palace_entry import main

if __name__ == '__main__':
    if '--arena' in sys.argv:
        raise SystemExit('this driver always traverses Frostkeep; pass --pack, --host-fps or --guest-fps')
    sys.argv[1:1]=['--arena','frostkeep']
    main()
