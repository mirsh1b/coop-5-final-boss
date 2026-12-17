# Boss Forge / Blender source

The original models are authored in this directory with Blender 4.3.2. There are
no downloaded meshes, templates, textures, or Python packages. Palette values
are converted from artist sRGB swatches to linear Principled materials. Separate
hard-surface plates are rigid-weighted; the undersuit, capes and wing fans use
real blended skin weights. Source coordinates are Blender Z-up/-Y forward;
the exported assets are glTF/Godot Y-up/+Z forward with the sole near Y=0.

```sh
blender -b --python-exit-code 2 -t 2 -P tools/blender/build_bosses.py -- \
  --actors vulkan,mortis,gromm,zevron --forms both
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
