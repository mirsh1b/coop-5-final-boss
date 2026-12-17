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

- Assets are `res://assets/actors/{id}.glb` and `{id}_evo.glb`.
- Each form uses the same named deform rig for its actor. An `AnimationPlayer`
  is imported with `idle`, `walk`, `run`, `attack_1`, `attack_2`, `attack_3`,
  `special`, `cast`, `jump`, `land`, `dash`, `hurt`, `death`, `transform`,
  `revive`, and `ultimate`.
- Loop idle/walk/run; the other actions are one-shots. Game code drives the
  actor root position, yaw, impact timing, vertical clearance and phase scale.
  The hero's world origin never moves in a clip. The rig uses bone-level IK
  samples and continuous ground-contact arcs. At elapsed time matching game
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
reports real imported contact drift and speed (3.84 / 6.90 m/s). Imported
walk/run have loop mode 0; set Godot `Animation.LOOP_LINEAR` for locomotion.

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

Five original fantasy enemy costumes use a separate 23-joint light rig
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

The source timeline runs at 30 fps and the GLB export samples spaced two frames
apart. In Godot configure
`idle`, `walk`, `run` to loop; the other actions play once. Imported planted
foot height drift across a stance is below 3 cm for all five models.
