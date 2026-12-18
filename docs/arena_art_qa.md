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
