# Boss Forge / Blender source

The original models are authored in this directory with Blender 4.3.2. There are
no downloaded meshes, templates, textures, or Python packages. Palette values
are converted from artist sRGB swatches to linear Principled materials. Separate
hard-surface plates are rigid-weighted; the undersuit, capes and wing fans use
real blended skin weights. Source coordinates are Blender Z-up/-Y forward;
the exported assets are glTF/Godot Y-up/+Z forward with the sole near Y=0.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_bosses.py -- \
  --actors vulkan,mortis,gromm,zevron,drakar,glups --forms both
python3 tools/blender/check_glb.py assets/actors/*.glb
godot4 --headless --path . --script tools/blender/check_godot.gd
```

`--source /path/outside/repo` also writes editable `.blend` files. `--preview
/path/outside/repo` can write internal Cycles inspection frames; pass
`--output /path/outside/repo` when a preview should not overwrite game assets.
The denoiser is optional: some Blender packages do not include OIDN.
Preview stages, lamps and cameras are never exported with game characters.

## Godot binding

- Assets are `res://assets/actors/{id}.glb` and `{id}_evo.glb`;
  optional `{id}_apex.glb` is a permanent **second run evolution** only.
  Low-health phase 3 retains the first evolved body and existing visual effects.
- Each form uses the same named deform rig for its actor. An `AnimationPlayer`
  is imported with `idle`, `walk`, `run`, `attack_1`, `attack_2`, `attack_3`,
  `special`, `cast`, `jump`, `land`, `dash`, `hurt`, `death`, `transform`,
  `revive`, and `ultimate`.
- Loop idle/walk/run; the other actions are one-shots. Game code drives the
  actor root position, yaw, impact timing, vertical clearance and phase scale.
  The hero's world origin never moves in a clip. The rig uses bone-level IK
  samples and continuous ground-contact arcs. Loop bakes finish on the last
  frame retained by two-frame glTF sampling, so the exported loop length
  stays stable and no terminal pose is dropped. Strides are adjusted for the
  retained frame count to keep planted-foot speed. At time matching game
  travel, the authored gait approximates 3.84 m/s walking and 6.98 m/s running.
- Marker nodes are `Hand_R`, `Hand_L`, `Cast`, `Head`, `FX_Chest`. These are
  actual children of the corresponding imported joints, not fixed world points.
- The cinematic/aesthetic sizes include decorative props; use the game capsule
  for collision. No attack geometry, hitboxes, or game authority lives in an
  art asset. For both initial characters, elite form changes include new parts,
  not merely a material override or scale.

Approximate visible contact beats in `assets/actors/animation_timing.json`
are seconds from the start of the named action. The game can align playback
with its own authoritative cast without changing combat timing. `check_godot.gd`
reports real imported contact drift and speed. For regeneration QA,
`check_gait_delta.py <previous glb directory> <regenerated glb directory>`
checks exact mesh, skin, non-loop actions, exported lengths and gait closure.
Imported walk/run have loop mode 0; set Godot `Animation.LOOP_LINEAR` for locomotion.

Gromm and Zevron share the rig naming contract but have their own geometry,
materials, gesture vocabulary, contact beats, and expanded silhouettes. Their
selection is independently gated by the game until their kits are verified.

Drakar and Glups use separate skeletons while retaining the same runtime names.
Drakar has independently animated front/rear legs, jaw, tail, and wings; casting
origin follows the jaw. The planted foot gait measures 3.79/6.60 m/s. Glups has
a squash-and-stretch footless gait (3.63/6.99 m/s nominals), independent eyes,
side lobes, and an evolved crown on its own joint. Keyed jumps and locomotion
bounce move the skinned body only; the world-facing origin remains fixed.

The 320×320 portrait cutouts are original Cycles renders of the same actual
base models. Rebuild `assets/actors/portraits/*.webp` with Blender and
ImageMagick (WebP support):

```sh
blender -b --python-exit-code 2 -t 3 -P tools/blender/build_portraits.py --
```

## Citadel enemies

Eleven original fantasy enemy costumes use a separate 23-joint light rig
and seven in-place clips, exported to `assets/models/enemies/{kind}.glb`.
The king's costume has a ceremonial staff; his crown and the captain's crest
extend above the approximate physical gameplay height. Throwing/spell origins,
hit decisions, and capsule dimensions remain entirely in the game.

```sh
blender -b --python-exit-code 2 -t 3 -P tools/blender/build_legion.py --
python3 tools/blender/check_legion.py assets/models/enemies/*.glb
godot4 --headless --path . --script tools/blender/check_legion.gd
```

`--source` saves editable Blender files and `--preview` writes studio renders.
Authored contact offset in either `cast` or `attack_1` and actual measured
planted-foot backward travel in Godot (world forward is +Z):

| Visual | Contact (s) | Walk (m/s) | Run (m/s) |
| --- | ---: | ---: | ---: |
| swordsman | 0.633 | 1.685 | 4.254 |
| shieldbearer | 0.767 | 1.799 | 3.498 |
| archer | 0.900 | 1.628 | 3.973 |
| captain | 1.100 | 1.978 | 4.161 |
| king | 1.433 | 2.330 | 4.118 |
| archmage | 1.233 | 1.897 | 3.602 |
| frost_mage | 1.100 | 1.769 | 3.474 |
| fire_mage | 1.133 | 1.769 | 3.550 |
| healer | 1.067 | 1.712 | 3.602 |
| paladin | 1.267 | 2.098 | 4.070 |
| golem | 1.133 | 1.813 | 2.881 |

The source timeline runs at 30 fps and the GLB export samples spaced two frames
apart. In Godot configure
`idle`, `walk`, `run` to loop; the other actions play once. Imported planted
foot height drift across a stance is below 3 cm for the listed models.


## Permanent second evolution

Vulkan's armored, individually weighted forge vanes and helmet crest replace
his first form's wing membranes. Mortis carries a visibly open aureole,
multiple distinct orbiting relics and a mirrored shoulder harness instead
of the small detached crown. Gromm takes on geode-covered fists and a
cavern ridge, Zevron lightning sails and an enlarged independent focus,
Drakar gilded swept wing fans and an articulated forked tail, and Glups
a bluer body, full orbit crown, and gel moons. All retain their actual
skeletons and animation contract. The existing earlier forms remain unchanged.

```sh
blender -b --python-exit-code 2 -t 3 -P tools/blender/build_bosses.py --   --actors vulkan,mortis,gromm,zevron,drakar,glups --forms apex
```

## Frostkeep perimeter

The three optional scenic props under `assets/models/arena/frostkeep` are
original static meshes. They carry only two opaque vertex-colored surfaces,
no texture files, collision, camera, light, animation, or script. Their
world facing is +Z, with a floor-aligned pivot. The arena owner places them
outside the playable circle; they must not replace spawn/cover/navigation
or alter the authoritative props and floor telegraphs.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_frostkeep.py --
python3 tools/blender/check_props.py assets/models/arena/frostkeep/*.glb
godot4 --headless --path . --script tools/blender/check_frostkeep.gd
```

Measured XYZ bounds in meters: arch 4.781 × 5.435 × 1.351, monolith
1.643 × 3.364 × 1.357, and bell 0.621 × 2.096 × 0.567. Use optional
`--source` and `--preview` paths outside the game for editable projects and
internal review renders. Lighting and studio blocking are not exported.

## Workshop architecture

Optional original Citadel models in `assets/models/workshop/{id}.glb` share
a carved graphite plinth, then readable separate silhouettes and purpose
colors. Each is limited to one static mesh with at most two opaque
vertex-colored surfaces, +Z forward, floor aligned, radius ≤1.35 m,
and no external textures, collision, animation, lights, or effects.
The Godot view owns stage/upgrade cues and fallback; gameplay treats all
models identically to their former visual-only stand-ins.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_workshop.py --
python3 tools/blender/check_props.py assets/models/workshop/*.glb
godot4 --headless --path . --script tools/blender/check_frostkeep.gd -- workshop portal forge altar barracks tower trap mine throne
```

## Citadel skyline ornament

`assets/models/arena/citadel/sky_galleon.glb` is an original silent cameo,
not a simulation actor or a collider. It has one opaque vertex-colored
mesh (two surfaces), +Z facing and its pivot inside the hull near Y=0.
Reuse the existing visual orbit and turn off its shadows in the scene;
the file contains only the decorative boat and does not act during combat.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_sky_galleon.py --
python3 tools/blender/check_props.py assets/models/arena/citadel/sky_galleon.glb
godot4 --headless --path . --script tools/blender/check_frostkeep.gd -- citadel sky_galleon
```

## Court of Noon

The eight original static meshes in `assets/models/arena/sun_palace/` dress the
new courtyard and its real destructible cover. All eight together are under 400 KB.
Each has one opaque vertex-colored surface, no texture bundle, skeleton or baked
physics. Placement, room authority, collision and flat traversable paving belong
to the Godot arena. Build and validate the originals with:

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_sun_palace.py --
python3 tools/blender/check_props.py assets/models/arena/sun_palace/*.glb
```

### Cavalry mount
`blender -b -P tools/blender/build_cavalry_mount.py` rebuilds the original vertex-painted
`assets/models/enemies/details/cavalry_mount.glb`: one bay horse and saddle mesh plus
four rigid hoof pivots. The rider's game rig drives them from actual distance travelled.
There are no textures, external models, lights, physics bodies, or gameplay tracks.

The fire mage carries an open ember brazier and gathers to one side before the
cast. The frost mage braces an asymmetric ice fork and thrusts low. The healer
raises a circular bell and opens both hands toward the recipient. These field orders share the 23-joint rig but have distinct costume geometry and
contact poses. Each uses two mesh surfaces (solid vertex paint and a small glyph).
Their ordinary primitive skins remain the fallback when the optional models are missing.

### Fantasy field specialists
The herald lifts a two-joint folded pennon, then opens the free hand. The
mechanic braces down and brings a short shop mallet onto the marked point.
Each mesh is vertex-painted with two surfaces, including the small highlight
surface. Their presentation consumes the existing host cast, including pause,
cancel and recovery. No new gameplay event or extra collider is needed.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_legion.py -- --enemies banner,engineer
python3 tools/blender/check_legion.py assets/models/enemies/banner.glb assets/models/enemies/engineer.glb
godot4 --headless --path . --script tools/blender/check_legion.gd -- banner engineer
godot4 --headless --path . --script tests/enemy_rig_playback.gd -- --require-imported
```

### Celestial duet
The two encounter slots have separate sunburst and crescent silhouettes.
Both keep the shared host timing; when one is down but can still return,
its eighth clip settles on one knee instead of playing its death. Paired
defeat switches to a separate, final pose. Rebuild them with
`build_legion.py -- --enemies twins,twins_moon`. The two sculpted props,
costumes, masks and performances are original geometry and animation.

### Sky vanguard major rig
The storm-catcher has a weighted wind dial, a beaked mask, three nested breastplates and two hinged four-feather back panels. Three windup/contact/recoil clips are sampled against the host's *existing* attack progress. Each newly observed health threshold also has a short, interruptible hand-and-mantle gesture. Joining an existing phase only applies the correct armor; it does not replay the gesture. Its phase silhouette persists while moving or idle: both panels folded, one panel deployed, then both. It reuses the real warning shape, collider, damage, release event and recovery timer; no impact event is emitted by the animation.

Rebuild and audit the original GLB with `build_legion.py -- --enemies dragon_slayer` and `python3 tools/blender/check_legion.py assets/models/enemies/dragon_slayer.glb`. The external/native `tests/sky_vanguard_rig_smoke.gd` drives all three real authoritative casts alongside a replica, including held and duplicate snapshots.

### Court marshal roles
The four existing encounter slots share one 27-joint uniform and 2,136-triangle, two-surface mesh rather than four copies. The original implements have independent weighted pivots: tower shield, suspended censer, three-point prism and a split standard. Unused geometry nests inside the opaque hand; slot selection never alters the collider or AI. Four separate looping neutral stances make the jobs legible even before the warning: shield up, brazier low, prism across the coat, standard at the flank. Four original cast preparations follow the host clock; the standard has a fifth, separate hostile command. A support standard rises above the head, while its hostile line points toward the threat. The shape/damage/status, ward and actual hit still belong to ordinary host combat.

Regenerate with `build_legion.py -- --enemies general`; verify in an imported game with `tests/court_roles_rig_smoke.gd`, which exercises all five real host actions with paused/returning guests.

The two checked-in editable Blender files live under `assets/source/enemy_rigs/`. Godot ignores that directory, and the player export excludes it. Verify the actual saved rigs without allowing Python autorun using `blender -b --disable-autoexec --python-exit-code 2 -P tools/blender/check_major_editables.py -- assets/source/enemy_rigs`.

For either of the two major rigs, `--source /path/outside/repo` produces an editable, compressed `.blend` with its named actions and an artist-only viewport selector on the selected armature: **Object Properties → Custom Properties → review_phase** (1–3) or **review_slot** (1–4). The selectors use simple local Blender drivers and require no addon or script autorun. They are installed only after the GLB has been exported; they never become game scripts, extra animation tracks, colliders or VFX. The studio `--preview` command uses those same controls.
