# Arena art and release checks

## Sky Terrace

`tools/blender/build_sky_terrace.py` is the original Blender source for the seven opaque vertex-painted meshes. No texture, asset library, particle effect, navigation bake or off-map collision is required. The raised island's three actual decks and shallow streambeds are clipped from the same polygons as the visible terrain. Only the authoritative breakable-prop IDs decide which local water courses run; they are restored on reconnect. Reduced motion freezes the water shader without hiding the openings.

From the repository root:

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_sky_terrace.py --
python3 tools/blender/check_props.py assets/models/arena/sky_terrace/*.glb
godot --headless --path . --script tests/sky_terrace_world.gd
godot --headless --path . --script tests/max_avatar_arena_route.gd
godot --headless --path . --script tests/arena_routing_smoke.gd
godot --headless --path . --script tests/combat_arena_contract.gd
GODOT=godot python3 tests/test_sun_palace_entry.py --arena sky_terrace --pack /absolute/path/to/BossBrothers.pck
```

The last test uses two independent native processes and a third returning guest via the actual main-menu UI, restores the physical opening on both displays, and checks the host's last choice survives a restart. It is not a two-PC Windows/Radmin test.

## Astral Borough

Original city architecture and the carriage are authored by `tools/blender/build_astral_borough.py`. The layout has two connected street shutters. Each brass ground line connects one lamp to one shutter. Hitting either end damages the same cover, and a single area attack touching both ends is never counted twice. On opening, the physical shutter disappears, but its flanking counters remain usable as cover. The wire protocol only carries the existing broken-prop id. The two overhead trams and roof-mounted armillary are non-interactive. Both park when reduced motion or low graphics disables ambient effects. Four sector batches share each of the two facade meshes to keep city-block geometry independent of actor count.

```sh
python3 tools/blender/check_props.py assets/models/arena/astral_borough/*.glb
godot --headless --path . --script tests/astral_borough_smoke.gd
godot --headless --fixed-fps 60 --path . --script tests/astral_ward_routes_test.gd
GODOT=godot python3 tests/test_sun_palace_entry.py --arena astral_borough --pack /absolute/path/to/BossBrothers.pck
GODOT=godot python3 tests/test_sun_palace_entry.py --arena astral_borough --shutter --pack /absolute/path/to/BossBrothers.pck
```

### Astral Borough: opening readability

The low dry-stone curbs make a central avenue and two quieter street approaches. The two wordless, non-emissive civic sign meshes stand **behind** the hard perimeter, while matching plaques sit on the old side counters. No new collider, point light, process loop, spawn, workshop anchor, shortened camera or input is involved. Both signed paths approach the unchanged shutters, whose paired switches still control the same cover. The lowest ground inlays sit under the existing combat warning fills.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_borough_wayfinding.py --
python3 tools/blender/check_borough_wayfinding.py
godot --headless --path /immutable/prior-source --script /absolute/tests/astral_opening_world.gd
godot --headless --main-pack /absolute/BossBrothers.pck --script /absolute/tests/astral_opening_world.gd -- --expect-wayfinding
```

Compare the two `ASTRAL COLLISION SHA256` records. The digest includes the real 49 bodies in all four shutter states, both player starts, all workshop and gate markers, 624 spawn slots, deterministic pursuit corners and same-world collision rays. The visual panel uses the actual orbit at both default player starts, then repeats one shutter view before and after the normal terrain opening. A separate local danger/support image renders the actual unmodified telegraph materials.

The standalone offline check samples at ≤2 cm and independently reports ordinary obstacle clearance, actual exported vertex setback, mesh budget and non-emissive single-surface material per landmark. It is not a substitute for the native physics digest.

For the private WebGL equivalent, make the unchanged `tests/astral_street_web_eye.tscn` the starting scene of an isolated copy. Capture in a fixed 1280×720 viewport after matching browser marker `window.bossR4SkySample` (`1:0` host, `2:0` guest, `3:0` danger/support, `3:1` sealed, `3:2` open, respectively keys 1/W, 2/W, 3/W, 3/I, 3/R). Browser field `bossAstralSample` reports the precise native camera position, framing direction and seven fixed world projections.

## Frostkeep: pressure-ice side passage

The existing six workshop anchors, every deployment lane, both player starts and all 14 original cover objects remain in place. The peripheral cut at `(12,0,17)` reuses the ordinary broken-prop contract with ID 15. Two separate fixed moraine bodies always remain; only the ice curtain changes on damage, resets and reconnects. Both outside sled trails are open even with a fully grown hero. There is no speed bonus or navigation teleport, no new input, and no synced particle emitter. A live break sheds nine small opaque flakes in one local draw for 0.44 seconds. Rejoins restore only the final state; low graphics and reduced motion skip the effect entirely.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_frost_pass.py --
python3 tools/blender/check_frost_pass_alignment.py
godot --headless --fixed-fps 60 --path . --script tests/frost_pressure_routes_test.gd
godot --headless --fixed-fps 60 --path . --script tests/frost_soft_bolts_test.gd
GODOT=godot python3 tests/test_frost_pass_entry.py --pack /absolute/path/to/BossBrothers.pck
GODOT=godot python3 tests/test_frost_pass_entry.py --frost-walk --frost-attacker mortis --pack /absolute/path/to/BossBrothers.pck
```

The peer driver confirms the actual sealed collider and both flank routes in the host and guest physics worlds. It kills the guest, rejoins with a new process while the ice is still closed, opens the curtain through that returning player's ordinary combat input, kills that process and returns once more from a fresh process. Old lanterns, snow and the open centre are unchanged. The five-map `max_avatar_arena_route.gd` and `arena_routing_smoke.gd` remain independent checks.

The two soft primary bolts chip only a direct hit on this fragile ice. Ordinary stone, old ice pillars and both permanent banks still stop those bolts without damage. The native peer driver records the real server-side cast direction and the projectile ending on the welded face. On a pre-fix R4 pack, add `--frost-attacker mortis --frost-expect-solid` to reproduce the five confirmed impacts that did not change its HP; this is a negative control, not a successful ordinary-gate run.
