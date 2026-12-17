extends SceneTree
## Native CombatWorld/physics, no live profile, save, network or instrumentation in the game entry.
## godot4 --headless --path . --fixed-fps 60 --script res://tests/progression_relic_combat_test.gd
const Combat = preload("res://scripts/combat/combat_world.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const LINEUP := {0: {"boss": "gromm"}, 1: {"boss": "zevron"}}

class Target extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 600.0
	var max_hp: float = 600.0
	var status: String = ""
	var touches: int = 0
	var pull_count: int = 0
	var pull_origin := Vector3.ZERO
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(amount: float, _origin: Vector3, _force: float, seat: int, new_status: String) -> bool:
		if hp <= 0.0:
			return false
		touches += 1
		status = new_status
		hp = maxf(0.0, hp - amount)
		if hp <= 0.0:
			killed.emit(self, seat)
		return true
	func receive_impulse(origin: Vector3, _force: float) -> bool:
		pull_count += 1
		pull_origin = origin
		return true

var arena: Node3D
var world: Variant
var cues: Array[Dictionary] = []
var targets: Array[Target] = []
var checked: int = 0
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(64, .8, 64)
	shape.shape = box
	floor_body.add_child(shape)
	arena.add_child(floor_body)
	floor_body.position.y = -.4
	world = Combat.new()
	arena.add_child(world)
	world.combat_event.connect(func(event: Dictionary) -> void: cues.append(event.duplicate(true)))
	await _setup()
	_check(is_instance_valid(world.battle_relics), "actual native bridge loads the real battle relic module")
	var relics: Build = Build.new("gromm")
	for id: String in ["frost_heart", "funeral_knell", "crimson_harvest"]:
		_check(not relics.can_apply_upgrade("relic." + id, 2), id + " unavailable before intended wave")
		_check(not str(relics.preview_upgrade("relic." + id).effect_text).is_empty(), id + " genuine marginal preview")
		_check(relics.apply_upgrade("relic." + id, 8) and not relics.apply_upgrade("relic." + id, 8), id + " can install exactly once")
	_check(relics.snapshot().relics.size() == 3, "3 trusted relic IDs exported with build")
	_check(not Build.new("vulkan").can_apply_upgrade("relic.frost_heart", 8), "frost doesn't appear for a boss with no eligible attacks")
	_check(Catalog.get_relic("unknown").is_empty(), "unknown content cannot instantiate a relic")
	world.set_player_build(0, relics.snapshot())
	var near: Target = _target(Vector3(-3, 0, 7))
	world._hit_enemy(near, 0, near.position, 12.0, 0.0, "", "stone")
	_check(near.status == "slow", "real neutral melee hit chills")
	world._hit_enemy(near, 0, near.position, 12.0, 0.0, "burn", "fire")
	_check(near.status == "burn", "existing elemental status is never overwritten")
	world._hit_enemy(near, 1, near.position, 12.0, 0.0, "", "storm")
	_check(near.status.is_empty(), "other seat does not receive this player's upgrade")
	var stat: Dictionary = world.boss_stats(0)
	world.damage_player(0, 54)
	var injured: Dictionary = world.boss_stats(0)
	var fraction: float = float(injured.hp) / float(injured.max_hp)

	for i: int in range(19):
		_kill()
	_check(is_equal_approx(float(world.boss_stats(0).max_hp), float(stat.max_hp)), "does not grow before 20 direct kills")
	var first_pass: Array = world.schedule.filter(func(item: Dictionary) -> bool: return item.get("source") == "relic")
	_check(first_pass.size() == 1, "mass defeat can schedule only a single funeral burst in the same part of a second")
	var collateral: Target = _target(Vector3(-2.6, 0, 10.1), 1.0)
	await _steps(20)
	_check(not collateral.is_alive(), "real delayed relic splash kills a nearby enemy")
	_check(is_equal_approx(float(world.boss_stats(0).max_hp), float(stat.max_hp)), "collateral / recursive attribution didn't mint a growth")
	_check(world.schedule.filter(func(item: Dictionary) -> bool: return item.get("source") == "relic").is_empty(), "secondary kill didn't schedule another explosion")
	_kill()
	var grown: Dictionary = world.boss_stats(0)
	_check(is_equal_approx(float(grown.max_hp), float(stat.max_hp) + 18.0), "20 real kills grow the native actor's max health")
	_check(is_equal_approx(float(grown.hp) / float(grown.max_hp), fraction), "harvest preserves health ratio")
	world.set_player_build(0, relics.snapshot())
	_check(is_equal_approx(float(world.boss_stats(0).max_hp), float(grown.max_hp)), "re-applying the same build cannot lose or duplicate earned health")
	for _i: int in range(141):
		_kill()
	_check(is_equal_approx(float(world.boss_stats(0).max_hp), float(stat.max_hp) + 126.0), "harvest has a strict cap even when kills continue")

	await _setup()
	var periodic: Build = Build.new("gromm")
	for id: String in ["black_hole", "apocalypse"]:
		_check(periodic.apply_upgrade("relic." + id, 8), id + " unlocked before test timing")
	world.set_player_build(0, periodic.snapshot())
	var nearest: Target = _target(Vector3(-3, 0, 5.0))
	var distant: Array[Target] = [
		_target(Vector3(-2,0,16.3)),
		_target(Vector3(-4,0,17.0)),
		_target(Vector3(-3,0,18.2))
	]
	await _steps(840)
	_check(nearest.pull_count == 0 and _count("meteor_visual", "apocalypse") == 0, "timed cards never fire ahead of selected dwell")
	world.set_active(false)
	var before_pause: float = float(world.clock)
	await _steps(240)
	_check(float(world.clock) == before_pause and nearest.pull_count == 0, "intermission/pause does not advance relics")
	world.set_active(true)
	await _steps(64)
	_check(nearest.pull_count == 1 and nearest.pull_origin.z > nearest.position.z, "15 battle-second vortex applies a real inward impulse")
	_check(distant[0].pull_count == 0 and _count("pulse", "black_hole") == 1, "vortex is local and publishes one cue")
	world.set_player_build(0, periodic.snapshot())
	await _steps(895)
	_check(_count("meteor_visual", "apocalypse") == 0, "repeat update does not prematurely fire or reset chosen clocks")
	await _steps(55)
	_check(_count("meteor_visual", "apocalypse") == 1 and _count("warning", "apocalypse") == 1, "30-second meteor telegraphs one actual impact")
	_check(nearest.touches == 0 and distant.all(func(t: Target): return t.touches >= 1), "one actual meteor selects the dense group, not the nearest single target")
	_check(nearest.pull_count == 2, "bounded cadence resumes for a second vortex")

	await _setup()
	var rage: Build = Build.new("gromm")
	_check(rage.apply_upgrade("relic.berserker", 3), "conditional berserk installed")
	world.set_player_build(0, rage.snapshot())
	var sample: Target = _target(Vector3(-3,0,6.0))
	var baseline: float = world._hit_enemy(sample, 0, sample.position, 100.0, 0, "", "stone")
	var total: float = float(world.boss_stats(0).max_hp)
	world.damage_player(0, total * .5)
	var boosted: float = world._hit_enemy(sample, 0, sample.position, 100.0, 0, "", "stone")
	_check(is_equal_approx(baseline, 100.0) and is_equal_approx(boosted, 120.0), "half-HP berserk is a real bounded 20% damage boost")
	if errors.is_empty():
		print("Battle relics PASS: %d native assertions, five genuine relics plus conditional berserk." % checked)
	else:
		for message: String in errors:
			push_error(message)
	quit(0 if errors.is_empty() else 1)

func _setup() -> void:
	for unit: Target in targets:
		unit.queue_free()
	targets.clear()
	world.setup(LINEUP, true, 0)
	cues.clear()
	world.configure_seed(9189)
	world.set_active(true)
	await _steps(3)

func _target(at: Vector3, health: float = 600.0) -> Target:
	var specimen := Target.new()
	arena.add_child(specimen)
	specimen.global_position = at
	specimen.hp = health
	specimen.max_hp = health
	specimen.add_to_group("combat_enemy")
	targets.append(specimen)
	return specimen

func _kill() -> void:
	var unit: Target = _target(Vector3(-2.7, 0, 10.0), 1.0)
	world._hit_enemy(unit, 0, unit.position, 10.0, 0.0, "", "stone")

func _steps(n: int) -> void:
	for _i: int in range(n):
		await physics_frame

func _count(kind: String, id: String) -> int:
	return cues.filter(func(event: Dictionary) -> bool: return event.get("kind") == kind and event.get("relic") == id).size()

func _check(value: bool, message: String) -> void:
	checked += 1
	if not value:
		errors.append(message)
