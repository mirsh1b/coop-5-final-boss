extends SceneTree
## Production CombatWorld smoke: the cards are not just labels. No user save or room is touched.
const Combat = preload("res://scripts/combat/combat_world.gd")
const Build = preload("res://scripts/progression/run_build.gd")

class Dummy extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 500.0
	var max_hp: float = 500.0
	var blows: int = 0
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(damage: float, _from: Vector3, _knock: float, seat: int, _effect: String) -> bool:
		if not is_alive():
			return false
		hp = maxf(0.0, hp - damage)
		blows += 1
		if hp <= 0.0:
			killed.emit(self, seat)
		return true

var arena: Node3D
var host: Node3D
var frames: Array[String] = []
var casts: Array[String] = []
var counters: Array[Dictionary] = [{}, {}]
var sequences: Array[int] = [0, 0]
var errors: Array[String] = []
const ROSTER: Dictionary = {0: {"boss": "vulkan", "nickname": "Тест Вулкан"}, 1: {"boss": "mortis", "nickname": "Тест Мортис"}}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(64, .8, 64)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	arena.add_child(floor_body)
	floor_body.position.y = -.4
	host = Combat.new()
	arena.add_child(host)
	host.combat_event.connect(func(e: Dictionary) -> void:
		frames.append(str(e.get("kind", "")))
		if e.get("kind") == "cast":
			casts.append(str(e.get("style", ""))))
	await _setup()

	var baseline: Dummy = _dummy(Vector3(-3, 0, 6.9))
	_send(0, "primary")
	await _steps(25)
	_check(baseline.blows == 1, "normal sword really hits an enemy")
	var base_damage: float = baseline.max_hp - baseline.hp
	baseline.queue_free()
	await _steps(90)
	var original_hp: float = float(host.boss_stats(0).max_hp)
	host.damage_player(0, original_hp * .17)
	var fraction: float = float(host.boss_stats(0).hp) / original_hp
	var fire: Build = Build.new("vulkan")
	_check(fire.apply_upgrade("forge_dance") and fire.apply_upgrade("hot_horizon") and fire.apply_upgrade("iron_heart"), "resonant and survival cards install")
	_check(fire.advance_evolution(5, 15), "visible awakening on real actor")
	host.set_player_build(0, fire.snapshot())
	var fresh: Dictionary = host.boss_stats(0)
	_check(float(fresh.max_hp) > original_hp and is_equal_approx(float(fresh.hp) / float(fresh.max_hp), fraction), "max HP rises without healing the same fractional wound")
	_check(bool(fresh.awakened) and float(fresh.scale) > 1.04, "actual actor grows before first full evolution")
	var stronger: Dummy = _dummy(Vector3(-3, 0, 6.9))
	_send(0, "primary")
	await _steps(27)
	var next_damage: float = stronger.max_hp - stronger.hp
	_check(next_damage > base_damage * 1.38, "equipped choices and awakened form visibly affect actual same sword hit")
	stronger.queue_free()
	_check(fire.advance_evolution(8, 15), "quick first evolution")
	host.set_player_build(0, fire.snapshot())
	_check(int(host.boss_stats(0).evolution) == 1 and float(host.boss_stats(0).scale) > float(fresh.scale), "full form drives production actor state")

	await _setup()
	var far_target: Dummy = _dummy(Vector3(-3, 0, 12.0))
	_send(0, "special")
	await _steps(75)
	_check(far_target.blows > 0 and "projectile" in frames, "unmodified right click reaches distant test enemy with travelling flame")
	far_target.queue_free()
	await _setup()
	var ring: Build = Build.new("vulkan")
	_check(ring.apply_upgrade("ember_ledger.crater_seal"), "close-range variant installed")
	host.set_player_build(0, ring.snapshot())
	var near_ring: Dummy = _dummy(Vector3(-3, 0, 5.8))
	var out_ring: Dummy = _dummy(Vector3(-3, 0, 12.5))
	_send(0, "special")
	await _steps(122)
	_check(near_ring.blows >= 2 and out_ring.blows == 0 and not "projectile" in frames, "same right click now pulses close, no projectile or damage at distance")
	near_ring.queue_free()
	out_ring.queue_free()

	await _setup()
	_send(1, "q")
	await _steps(35)
	_check(int(host.snapshot().minion_counts[1]) == 5, "unmodified Mortis Q summons five")
	await _setup()
	var bones: Build = Build.new("mortis")
	_check(bones.apply_upgrade("bone_registry.grave_warden"), "single-guardian variant installed")
	host.set_player_build(1, bones.snapshot())
	var in_arrival: Dummy = _dummy(Vector3(3, 0, 7.6))
	_send(1, "q")
	await _steps(40)
	_check(int(host.snapshot().minion_counts[1]) == 1 and str(host.minions[0].kind) == "titan" and in_arrival.blows > 0, "same Q now summons one guardian and delivers the real arrival hit")
	in_arrival.queue_free()
	await _assert_native_storm_ultimate()
	for variant: Array in [
		["vulkan", "forge_breath", "e", "breath", "cone"],
		["mortis", "borrowed_breath", "e", "drain", "heal"],
		["gromm", "siege_anchor", "e", "tail", "circle"],
		["gromm", "rolling_quarry", "q", "lava_ring", "pulses"],
		["zevron", "grounded_step", "q", "quake", "circle"],
		["zevron", "sky_needle", "special", "fire_wave", "line"],
		["drakar", "embers_nest", "e", "lava_ring", "pulses"],
		["drakar", "sun_spear", "special", "fire_wave", "line"],
		["glups", "silt_field", "q", "lava_ring", "pulses"],
		["glups", "borrowed_bubbles", "e", "drain", "heal"],
		["gromm", "storm_mason.lodestone_mill", "special", "tornado", "remote_pulse"],
		["zevron", "storm_mason.heart_storm", "e", "storm", "center_pulse"],
	]:
		await _exercise_swap(variant)
	if errors.is_empty():
		print("Combat progression PASS: selected cards %.1f→%.1f actual melee damage, HP proportion preserved, early growth + full form, right-click area vs projectile, five summons vs a real guardian; 12 further variants tested by movement, hit pattern and healing" % [base_damage, next_damage])
	else:
		for error: String in errors:
			push_error(error)
	quit(0 if errors.is_empty() else 1)

func _assert_native_storm_ultimate() -> void:
	await _setup({0: {"boss": "zevron"}, 1: {"boss": "mortis"}})
	_place_storm_caster()
	var cover: StaticBody3D = _storm_cover()
	var center: Dummy = _dummy(Vector3.ZERO)
	var rim: Dummy = _dummy(Vector3(-26.0, 0.0, 0.0))
	await _steps(3)
	_send(0, "ultimate")
	await _steps(270)
	_check(casts.has("storm") and center.blows >= 2 and rim.blows >= 2,
		"Zevron's original R retains arena-scale rain from above, including targets behind cover")
	center.queue_free()
	rim.queue_free()
	cover.queue_free()

func _place_storm_caster() -> void:
	var player: Dictionary = host.players[0]
	player.body.global_position = Vector3(-25.0, 0.0, 0.0)
	player.pos = player.body.global_position

func _storm_cover() -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 4.0, 8.0)
	collider.shape = box
	wall.add_child(collider)
	arena.add_child(wall)
	wall.position = Vector3(-10.0, 2.0, 0.0)
	return wall

func _exercise_swap(row: Array) -> void:
	var hero: String = row[0]
	var id: String = str(row[1]) if "." in str(row[1]) else "mutation." + str(row[1])
	var slot: String = row[2]
	var style: String = row[3]
	var outcome: String = row[4]
	await _setup({0: {"boss": hero}, 1: {"boss": "vulkan" if hero != "vulkan" else "mortis"}})
	var build: Build = Build.new(hero)
	_check(build.apply_upgrade(id, 8), id + " applied")
	host.set_player_build(0, build.snapshot())
	var storm_cover: StaticBody3D
	var in_storm_behind_cover: Dummy
	if outcome == "center_pulse":
		_place_storm_caster()
		storm_cover = _storm_cover()
		in_storm_behind_cover = _dummy(Vector3(-16.0, 0.0, 0.0))
		await _steps(3)
	var before: Dictionary = host.boss_stats(0)
	if outcome == "heal":
		host.damage_player(0, 64)
		before = host.boss_stats(0)
	var front_distance: float = 18.0 if outcome == "line" else (12.0 if outcome == "cone" or outcome == "heal" else 10.0)
	var front: Dummy = _dummy(Vector3.ZERO if outcome == "center_pulse" else Vector3(-3, 0, 2.0 + front_distance))
	var back: Dummy = _dummy(Vector3(-26.0, 0.0, 0.0) if outcome == "center_pulse" else Vector3(-3, 0, -1.6))
	_send(0, slot)
	await _steps(225)
	var after: Dictionary = host.boss_stats(0)
	_check(casts.has(style), id + " production ability style reached")
	_check(Vector3(after.pos).distance_to(Vector3(before.pos)) < .25, id + " no unintended lunge/flight")
	match outcome:
		"line", "cone":
			_check(front.blows > 0 and back.blows == 0, id + " forward damage, no hits behind")
		"heal":
			_check(front.blows > 0 and float(after.hp) > float(before.hp) + 2.0, id + " selected spell heals after doing actual damage")
		"circle":
			_check(back.blows == 1 and front.blows == 0, id + " immediate local circle, no remote hit")
		"pulses":
			_check(back.blows >= 3 and front.blows == 0, id + " persistent local pulses")
		"remote_pulse":
			_check(front.blows >= 2 and back.blows == 0 and not "projectile" in frames, id + " stationary forward shock pulses, no projectile")
		"center_pulse":
			_check(front.blows >= 2 and in_storm_behind_cover.blows >= 2 and back.blows == 0,
				id + " near-center area rains through cover without inheriting R's arena span")
			in_storm_behind_cover.queue_free()
			storm_cover.queue_free()
	front.queue_free()
	back.queue_free()

func _setup(lineup: Dictionary = ROSTER) -> void:
	host.setup(lineup, true, 0)
	host.configure_seed(404)
	host.set_active(true)
	frames.clear()
	casts.clear()
	counters = [{}, {}]
	sequences = [0, 0]
	await _steps(3)

func _steps(n: int) -> void:
	for _i: int in range(n):
		await physics_frame

func _send(seat: int, action: String) -> void:
	sequences[seat] += 1
	counters[seat][action] = int(counters[seat].get(action, 0)) + 1
	var frame: Dictionary = {"seq": sequences[seat], "move": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0, "held": 0}
	frame.merge(counters[seat])
	host.handle_input(seat, frame)

func _dummy(at: Vector3) -> Dummy:
	var result := Dummy.new()
	arena.add_child(result)
	result.global_position = at
	result.add_to_group("combat_enemy")
	return result

func _check(ok: bool, reason: String) -> void:
	if not ok:
		errors.append(reason)
