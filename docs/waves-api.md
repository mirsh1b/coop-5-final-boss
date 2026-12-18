# Host wave clock

`waves/wave_director.gd` is a RefCounted, stepped by the authoritative match only. It does not
read wall time, scenes, or transport. Do not call `advance` while a seat is missing or the match is paused.
Pass the number of living enemies, including kneeling but revivable milestone actors and reinforcements.
Materialize all returned spawn requests before the next advance.

- `configure(limit, difficulty, seed)`: 15 Quick, 30 Classic; 5 rehearsal. Difficulty number 1–4
  is accepted alongside `story/normal/hard/nightmare`. Configure then `start_run()`.
- `advance(delta, live_count)`: returns events in order. `wave_started`, `wave_cleared`,
  `break_started`, `break_timeout`, `break_finished`, `run_won`, and `run_failed` are lifecycle events.
- `spawn_warning`: `wave, batch_id, token, label, lane, group, pos, positions, duration`. Render
  before spawning. `spawn`: `kind, pos, spawn_id, hp_scale, damage_scale, elite, gold, legend`
  plus context fields `wave, lane, batch_id, group, token, encounter/boss_slot/label` when relevant.
  Unit IDs are deterministic and unique across waves in one run.
- From wave 6, Hard replaces one regular formation, Nightmare two, with complementary
  existing roles (protected healer or frost/ranged crossfire). They replace, not add,
  bodies. The standard tactical warning lasts `1.35s`. Nightmare’s crossfire divides its existing
  actors across two marked safe gates with a longer `1.7s` warning. `positions` contains the exact
  footprints of both wings; `lane` is the primary one. `tactic_hint` names the counterplay on
  both HUDs until 3.2 seconds after arrival. Story/Normal remain unchanged.
- `snapshot()` is read-only. `phase` is `idle/wave/break/win/endless/defeat`. `remaining` and
  `enemies_remaining` include enemies still scheduled; `live_remaining` is the separate physical count.
  `seconds_left` is next spawn/draft timing, not a mandatory combat clock.
- Player choices remain independent; call `accept_break()` when both have confirmed. An announced
  `break_timeout` gives the owner time to resolve any default choices before bounded auto-continue.
- `choose_endless()` is allowed once after finishing Quick or Classic, continues the same wave numbering
  and rotates milestone actors beyond wave 30. It never forces another run when players decline.

Headless deterministic recipe, pressure and completion probe:

```sh
godot4 --headless --path . -s tests/wave_plan_smoke.gd
```

Its synthetic time-to-kill is a pacing proxy, not human playtest time.

`start_endless()` is the other entry: from idle it opens Wave 1 as an Endless match and never
emits campaign victory before defeat. `choose_endless()` after victory still carries the same build.

## Enemy actor adapter

`enemies/enemy_agent.gd` extends CharacterBody3D. For each spawn request, instantiate the script,
then `enemy.configure(request, combat.get_targets, combat.damage_player)` and add it under the host
enemy container. `configure` accepts explicit `id` then falls back to `spawn_id`; both seats remain 0/1.
Use `step_host(delta)` from the match physics step, never autonomous _physics_process actions;
count only `is_alive()` units (a kneeling twin remains alive until the window resolves).

- Targets are dictionaries `{id,position,alive,hp,max_hp}`; `pos` is accepted in place of `position`.
  A down/dead/disconnected target is never struck. The callback is `damage_player(seat, damage,
  origin, flavor_or_status)` and runs only when the indicated shape actually contains the player.
- `receive_hit(amount, origin, knockback, source_seat, status)` and `receive_impulse(origin,strength)`
  are authority only. `killed(enemy,killer_id)` is emitted once, with source retained through burn.
- `snapshot()` includes `id,kind,pos,hp,max_hp,yaw,windup,telegraph,boss_phase,mode,dead,twin_down,
  twin_wait,elite,legend,gold,label,wave,encounter,boss_slot`. For guest proxies instantiate the
  same script and call `apply_snapshot(packet)`; no Physics/AI runs and collision layers are zero.
  A proxy interpolates body pose and redraws the same fixed footprint from snapshot.
- `enemy_event(data)` has `type,enemy_id,kind,pos,wave`. `attack_warning` and `enemy_attack` include
  the actual footprint in `telegraph`. The latter carries a hit count, **not** a second damage command.
  `enemy_phase`, `twin_down`, `twin_revived`, `enemy_block`, `enemy_defeated` are presentation events.
  `summon_warning` carries positions/duration; `summon` includes `units` for the host to instantiate
  under its pressure cap with their own unique IDs. `terrain_impact` includes radius/strength for
  decorative/arbitrary arena destructibles. Late warnings and damage never target disconnected seats.
- Static world bit 1; hero bit 2; enemy bit 4 / mask 1. Enemy bodies do not physically jam each other.
  Read-only pose stage is `idle/walk/retreat/screen/flank/windup/recover/kneel/dead`; the rig steers feet by traveled distance.
  If present, a matching `assets/models/enemies/{kind}.glb` replaces the procedural visual only.

```sh
godot4 --headless --path . -s tests/enemy_smoke.gd
```

## Arena adapter

Instantiate `res://arena/stronghold.tscn` on either seat. Flat Y=0 collision layer 1,
play radius 32 with invisible safe boundary; scenery remains outside that boundary.
Use `player_spawn(seat)` for the initial seats and `spawn_at(lane,slot,count)` for the same
gate anchors as the plan. All 64 positions in a full-width ring pass physical clearance.
The two paths across the central courtyard stay open as optional props break.

`impact_terrain(pos,radius,strength)` maps the attack's normalised strength to prop HP;
`damage_at(pos,radius,amount_hp)` is the direct world-damage interface.
`prop_broken(id,pos,kind)` emits once. Direct props are `arena_breakable`, not `combat_enemy`.
Only call authoritative damage on the host. `snapshot()` contains `broken_props,milestone`;
guest instances with `set_host_mode(false)` consume that via `apply_snapshot(data)` and
restore the same physical blockers. `reset_props()` prepares a fresh run. `set_encounter(25)`
makes the high sky silhouette visible; it is a visual source for the matching ground spells,
not another invulnerable entity to find at the end of a wave.

The first draft now gives 17 seconds for reading; both players can finish sooner. Subsequent
drafts keep 9–10.5 seconds so the run is not mostly menus.

```sh
godot4 --headless --fixed-fps 60 --path . -s tests/arena_smoke.gd
```

Every third wave may have one announced gameplay modifier. Seeded six-step rotation changes
golden rewards, gate orientation, spacing, actual shields/healers or the elite itself.
`wave_started.event` is the complete metadata; `snapshot.event_id/event_label/event_hint` can
be displayed unobtrusively. It never swaps or hides that wave's milestone opponent. The
first two waves have no modifier, and the five-wave rehearsal still uses only the starting roster.

`build_spots()` gives six clear XZ points at y=0 for non-blocking workshop visuals.
`recover_spawn_at(pos,radius)` resolves a decorative obstacle only for exceptional
reinforcements, not normal gate spawns. If callers adjust a reinforcement, use the same
resolved points for its warning and spawn. Snapshot `minimum_break_left` reflects
the shared 4.2-second minimum window even if both upgrade picks arrive immediately.


Pacing is combat-paced, not a mandatory timer. Waves use a widening recipe of 10 to 20
smaller squads, with the same maximum live headcount. A new warning can start early after
a fast clear, and a wave never ends until its last scheduled squad and living actors are gone.
Major opponents arrive in the second half, so a great boss kill leaves little generic cleanup.

The host reuses nearby allies at its normal thinking cadence. Wounded mobile units can
briefly retreat to an actual healer without pausing the wave. A shield can screen one nearby
ranged ally from a frontal strike, never from the exposed side. Sly actors prefer a wounded
seat within a small distance margin. With the optional target forward/yaw, the assassin can
move around that seat briefly before its fixed, avoidable blink windup. None of these rules
add a packet or advance an enemy's decisions on the guest.

### Regional layouts

The default **citadel** still loads res://arena/stronghold.tscn. The allowlisted
**frostkeep** selection loads res://arena/frostkeep.tscn: a lighter ice palette,
fourteen different shatterable ice objects and two open north/south courtyard routes.
Both keep the same six nonblocking shop pedestals, player feet at Y=0, eight spawn
lanes, boundary and damage API. Selecting ice does **not** impose hidden slipping
or change a hero's movement speed. An arena snapshot states its arena_id; a
replica does not apply another layout's prop IDs. Older frames without a map field
are read as the replica's own map. Imported gate sculptures are decoration only;
a procedural gallery covers a missing optional art import.

Verification of floor physics, break/rejoin and ordinary actors approaching through
both distinct cover layouts:

~~~sh
godot4 --headless --fixed-fps 60 --path . -s tests/arena_smoke.gd
godot4 --headless --fixed-fps 60 --path . -s tests/frostkeep_smoke.gd
godot4 --headless --fixed-fps 60 --path . -s tests/arena_routing_smoke.gd
godot4 --headless --path . -s tests/endless_pressure_smoke.gd
~~~

### Repeatable entry pacing probe

After Godot imports the project, run this from the source checkout on Linux/WSL
with a Linux Godot 4 and Python 3. The probe uses isolated XDG profiles, and is
not included in the Windows export:

~~~sh
python3 tests/test_campaign_pacing.py --arena citadel --mode quick --speed 1
python3 tests/test_campaign_pacing.py --arena frostkeep --mode classic --speed 3
~~~

Two fresh headless processes enter the normal match over an ephemeral UDP loopback
socket. Both must load the selected map, see two avatars and real enemies, submit
movement/aim/ability samples and make their own draft selections. The controllers
can lose. In that case the probe fails rather than inventing a verdict. Temporary
profiles do not touch a player's real profile. Use --target-wave for a short
checkpoint, which is not a campaign victory.

The receipt reports benchmark_elapsed (game seconds), wall_elapsed and time_scale
separately and attests only phases and mechanics seen in replicated snapshots.
Speed 1 is unaccelerated ordinary game time; speed 3 accelerates the test wall clock
without changing the selected mode, boss health or normal input path. These are
native gameplay checks, not people playing or a physical Windows/VPN connection.
