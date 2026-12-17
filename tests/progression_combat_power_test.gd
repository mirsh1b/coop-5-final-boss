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
	host.combat_event.connect(func(e: Dictionary) -> void: frames.append(str(e.get("kind", ""))))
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
	if errors.is_empty():
		print("Combat progression PASS: selected cards %.1f→%.1f actual melee damage, HP proportion preserved, early growth + full form, right-click area vs projectile, five summons vs a real guardian" % [base_damage, next_damage])
	else:
		for error: String in errors:
			push_error(error)
	quit(0 if errors.is_empty() else 1)

func _setup() -> void:
	host.setup(ROSTER, true, 0)
	host.configure_seed(404)
	host.set_active(true)
	frames.clear()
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
