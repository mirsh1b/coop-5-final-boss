# Replaying the LAN release checks

The game archive is for players. These checks are optional for maintainers with Godot 4.8 on Linux or WSL. Use a disposable checkout at the exact source tree named by the ZIP’s BUILD-ID.

* `python3 tests/check_game.py --jobs 1` checks native scripts and game systems with temporary profiles. A compile error stops the isolated failing process group rather than holding all later checks.
* `python3 tools/release/check_player_zip.py GAME.zip --previous-pck PREVIOUS.pck --report report.json` validates the archive, extracts its actual PCK, and drives its players. The previous pack is used only for the two-way version test. `--only team_default team_split team_agree team_lapse team_menu paid_relic frost_pass` selects the optional team activity, two perspectives of the compact controls, conditional gear, and physical side-pass recovery. A report path is never overwritten.
* `python3 tests/test_default_route_regression.py --old PREVIOUS.pck --new CURRENT.pck` is for the v5-to-v6 optional-route update. It compares all emitted stock wave events and sampled clocks for identical synthetic living counts across 640 seeded waves; 24 deliberately selected positive controls must add exactly three marked actors each. It is not a two-player, Windows, VPN, FPS or playtime measurement.

The two ENet peers in each network case live on the same machine and have separate temporary careers. This is not a test of two physical Windows machines or of Radmin VPN itself. The standalone HUD fixture tests a local perspective; the accompanying real two-process cases verify the authority and network path.

The four team-route entries also end the real two-seat match and check the visible receipt on both result panels, including the absence of a bonus on the default route or a split vote.

The solo_start archive case uses the ordinary first-screen control, a one-controller world, real input and a personal draft, and returns after a genuine defeat without banking. The solo_quick case is deliberately accelerated for 15-wave native coverage, not a human pacing claim. Check a compatible prior version in both actual ENet host/guest directions with tests/test_compatible_lan_releases.py; use --previous-pck for an incompatible version.
