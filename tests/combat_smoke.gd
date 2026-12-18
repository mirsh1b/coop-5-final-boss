extends SceneTree
## godot4 --headless --path . --fixed-fps 60 --script tests/combat_smoke.gd
const Combat = preload("res://scripts/combat/combat_world.gd")
class Target extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 240.0
	var max_hp: float = 240.0
	var blows: int = 0
	var status: String
	var impulse_origin: Vector3 = Vector3.ZERO
	func receive_impulse(origin: Vector3, force: float) -> bool:
		impulse_origin = origin if force > 0 else Vector3.ZERO
		return force > 0.0
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(damage: float, _from: Vector3, _knock: float, seat: int, effect: String) -> bool:
		if hp <= 0.0:
			return false
		hp = maxf(0.0, hp - damage)
		blows += 1
		status = effect
		if hp <= 0.0:
			killed.emit(self, seat)
		return true

class RelicHooks extends RefCounted:
	# This isolated observer implements the same positive-direct-contact and
	# suspend protocol as the actual BattleRelics, without installing effects.
	var tracks_duet_hits := true
	var direct_targets: Dictionary = {}
	var interruptions := 0
	var ticks: int = 0
	var seats: Array[int] = []
	var sources: Array[String] = []
	func reset() -> void:
		ticks = 0
		seats.clear()
		sources.clear()
		direct_targets.clear()
		interruptions = 0
	func direct_hit(_world: Node3D, _seat: int, enemy: Node3D, _at: Vector3) -> void:
		var id := enemy.get_instance_id()
		direct_targets[id] = int(direct_targets.get(id,0))+1
	func interrupt_duets() -> void:
		interruptions += 1
	func set_build(seat: int, _stats: Dictionary) -> void:
		seats.append(seat)
	func step(_world: Node3D, _dt: float) -> void:
		ticks += 1
	func on_kill(_world: Node3D, _seat: int, _at: Vector3, source: String) -> void:
		sources.append(source)
	func hit_status(_world: Node3D, _seat: int, prior: String) -> String:
		return "slow" if prior.is_empty() else prior

var host: Node3D
var guest: Node3D
var arena: Node3D
var seen: Array[String] = []
var replica: Array[String] = []
var sequences: Array[int] = [0, 0]
var buttons: Array[Dictionary] = [{}, {}]
var checks: int = 0
var failed: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	var other := Node3D.new()
	root.add_child(other)
	_block(arena, Vector3(0, -0.4, 0), Vector3(69, 0.8, 69))
	host = Combat.new()
	arena.add_child(host)
	guest = Combat.new()
	other.add_child(guest)
	var roster: Dictionary = {0: {"boss": "vulkan", "nickname": "А"}, 1: {"boss": "mortis", "nickname": "Б"}}
	host.setup(roster, true, 0)
	guest.setup(roster, false, 1)
	host.combat_event.connect(func(event: Dictionary) -> void: seen.append(str(event.kind)))
	guest.combat_event.connect(func(event: Dictionary) -> void: replica.append(str(event.kind)))
	host.configure_seed(10987)
	host.set_active(true)
	guest.set_active(true)
	_sync()
	await _frames(3)
	_check(host.get_targets().size() == 2 and guest.boss_stats(1).boss == "mortis", "both named seats exported")
	_check(not guest.damage_player(0, 100, Vector3.ZERO), "guest cannot mutate health")

	var front := _target(Vector3(-3, 0, 6.8))
	var back := _target(Vector3(-3, 0, -3.8))
	_send(0, "primary")
	await _frames(25)
	_check(front.blows == 1 and back.blows == 0 and "slash" in seen, "melee impacts once in the facing arc")
	_sync()
	var previous_events: int = replica.size()
	_sync()
	_check(previous_events >= 2 and previous_events == replica.size(), "snapshot replay discards already presented events")
	_check(float(guest.boss_stats(0).stats.damage) > 0.0, "health and scores come from authority")
	await _frames(30)

	var arcane := _target(Vector3(3, 0, 9.6))
	var arcane_start: float = arcane.hp
	_send(1, "primary")
	await _frames(68)
	_check(arcane.hp < arcane_start and "projectile" in seen, "Mortis has traveling ranged impact distinct from sword")
	var cover := _block(arena, Vector3(3, 1.5, 5.0), Vector3(3.6, 3.0, 0.8))
	var blocked_start: float = arcane.hp
	_send(1, "primary")
	await _frames(57)
	_check(is_equal_approx(arcane.hp, blocked_start), "thrown spell does not reach through static cover")
	cover.queue_free()
	_send(1, "q")
	await _frames(36)
	_check(int(host.snapshot().minion_counts[1]) == 5, "five actual summons are replicated")
	_sync()

	var initial_position: Vector3 = host.boss_stats(0).pos
	for step: int in range(7):
		_send(0, "", Vector2(-1, 0))
		await _frames(4)
	_check(float(host.boss_stats(0).pos.x) < initial_position.x - 1.0, "validated move drives the host body")
	_send(0, "jump")
	await _frames(18)
	_check(float(host.boss_stats(0).pos.y) > 0.75, "jump leaves the floor")
	await _frames(46)
	_check(float(host.boss_stats(0).pos.y) < 0.12, "lands on the shared arena surface")
	var pre_dash: Vector3 = host.boss_stats(0).pos
	_send(0, "dash")
	await _frames(4)
	_check(not host.damage_player(0, 30, Vector3.ZERO), "dash short i-frame consumes no HP")
	await _frames(44)
	var dash_distance: float = pre_dash.distance_to(Vector3(host.boss_stats(0).pos))
	_check(dash_distance > 4.2 and dash_distance < 8.7, "dash stops instead of skating after the authored burst (distance %.2f)" % dash_distance)

	var maximum: float = host.boss_stats(0).max_hp
	_check(host.damage_player(0, maximum * 0.56), "authority accepts damage")
	var stage2: Dictionary = host.boss_stats(0)
	_check(int(stage2.phase) == 2 and is_equal_approx(float(stage2.scale), 1.25), "50 percent phase scales by 25%")
	var phase_events: int = seen.count("phase")
	await _frames(100)
	_check(not host.damage_player(0, 100.0), "phase grants full two-second invulnerability")
	await _frames(25)
	var tracked: Dictionary = host.players[0]
	tracked.cooldowns.ultimate = 10.0
	tracked.lengths.ultimate = 20.0
	host.damage_player(0, maximum * 0.31)
	var stage3: Dictionary = host.boss_stats(0)
	_check(int(stage3.phase) == 3 and is_equal_approx(float(stage3.scale), 1.50) and seen.count("phase") == phase_events + 1, "20 percent phase crosses into distinct stronger form")
	_check(is_equal_approx(float(stage3.cooldown_seconds.ultimate), 6.0) and is_equal_approx(float(stage3.cooldowns.ultimate), 0.50),
		"third form accelerates even an already recharging ultimate without jumping its completion bar")
	await _frames(125)
	host.heal_player(0, maximum)
	host.damage_player(0, maximum * 0.56)
	_check(seen.count("phase") == phase_events + 1 and not bool(host.boss_stats(0).invulnerable), "same phase transition cannot be farmed within a wave")
	host.set_wave(2)
	host.heal_player(0, maximum)
	host.damage_player(0, maximum * 0.56)
	_check(seen.count("phase") == phase_events + 2, "new wave resets the transformation ledger")
	await _frames(125)

	_position(0, Vector3(-2.4, 0, -8))
	_position(1, Vector3(2.4, 0, -8))
	host.damage_player(0, maximum)
	_check(bool(host.boss_stats(0).down), "one boss can be downed without erasing the run")
	for step: int in range(25):
		_send(1, "", Vector2.ZERO, 1)
		await _frames(4)
	_check(float(host.boss_stats(0).revive_progress) > 0.38 and bool(host.boss_stats(0).down), "holding nearby F advances but cannot revive early")
	_send(1)
	await _frames(3)
	_check(is_zero_approx(float(host.boss_stats(0).revive_progress)), "releasing F interrupts the four-second hold")
	for step: int in range(61):
		_send(1, "", Vector2.ZERO, 1)
		await _frames(4)
	_check(not bool(host.boss_stats(0).down) and int(host.boss_stats(1).stats.revives) == 1 and "revive" in seen, "partner is revived after four seconds by seat 1")
	_send(1)
	for index: int in range(14):
		var dummy := _target(Vector3(-24, 0, 11), 1.0)
		dummy.hp = 0.0
		host.on_enemy_killed(dummy, index % 2)
		host.on_enemy_killed(dummy, index % 2)
	_check(bool(host.snapshot().pair_ready) and float(host.snapshot().destruction) == 1.0, "alternating kills charge one shared gauge with deduplicated credits")
	_send(0, "pair")
	await _frames(4)
	_check(int(host.snapshot().pair_armed) == 0 and seen.count("pair_combo") == 0, "one T cannot unleash a pair ultimate")
	await _frames(184)
	_check(int(host.snapshot().pair_armed) == -1 and seen.count("pair_combo") == 0, "three-second window expires without spending")
	_send(0, "pair")
	await _frames(3)
	_send(1, "pair")
	await _frames(4)
	_check(seen.count("pair_combo") == 1 and is_zero_approx(float(host.snapshot().destruction)), "two different seats trigger and spend one shared ultimate")
	_check(int(host.snapshot().minion_counts[1]) >= 5, "joint eruption summons fiery allied skeletons")
	_sync()
	_check("pair_combo" in replica, "guest observes the same completed event from packet")
	_check(not bool(guest.boss_stats(0).down), "guest reproduces host revival without running own combat")

	# Fresh transport and same-process resume both install an edge baseline before accepting presses.
	await _frames(49)
	host.set_connected(1, false)
	host.set_connected(1, true)
	var start: int = seen.count("cast")
	sequences[1] = 0
	buttons[1] = {"primary": 331}
	_send(1)
	await _frames(5)
	_check(seen.count("cast") == start, "reconnect baseline is not a surprise attack")
	_send(1, "primary")
	await _frames(6)
	_check(seen.count("cast") == start + 1, "new seat input works immediately after reconnect")
	_check(not guest.structure_summon(0, Vector3.ZERO, false, 1) and guest.structure_heal(0, 35, Vector3.ZERO) == 0, "guest cannot run building helpers")
	_check(host.structure_summon(0, Vector3.ZERO, false, 1) and host.structure_summon(1, Vector3.ZERO, true, 2), "shared workshop site can support two friendly units")
	_check(not host.structure_summon(0, Vector3.ZERO, false, 5), "same workshop site is capped independent of owner")
	_check(host.structure_summon(0, Vector3(6,0,0), false, 1) and host.structure_summon(0, Vector3(6,0,0), false, 1), "second workshop site has independent cap")
	_check(host.structure_summon(0, Vector3(-6,0,0), true, 4) and host.structure_summon(0, Vector3(-6,0,0), true, 4) and not host.structure_summon(0, Vector3(-9,0,0), true, 5), "team workshop cap and pad restrictions")
	var healed: float = host.structure_heal(0, 18.0, Vector3.ZERO)
	_check(healed > 0.0 and healed <= 18.0001, "workshop healer credits only actual host recovery")
	var relics := RelicHooks.new()
	host.battle_relics = relics
	host.set_player_build(0, {"damage": 1.2, "health": 1.3})
	_check(relics.seats == [0], "build observer installs relics only through authority")
	var h: Dictionary = host.boss_stats(0)
	var past: float = float(h.hp) / float(h.max_hp)
	host._relic_growth(0, 21.0)
	var now: Dictionary = host.boss_stats(0)
	_check(float(now.max_hp) > float(h.max_hp) and is_equal_approx(float(now.hp) / float(now.max_hp), past), "health relic grows max HP without inventing a heal")
	var from := Vector3(14,0,-10)
	var sacrificed := _target(from + Vector3(1.7,0,0), 20.0)
	host._relic_pull(from, 5.0, 4.0)
	_check(sacrificed.impulse_origin.x > sacrificed.global_position.x, "pull pushes toward the well but never through a wall")
	var victim := sacrificed.get_instance_id()
	_check(float(host._hit_enemy(sacrificed, 0, from, 5.0, 0.0, "", "fire")) > 0.0 and sacrificed.status == "slow", "actual eligible hits consult on-hit relic modifiers")
	_check(int(relics.direct_targets.get(victim,0)) == 1, "one real positive direct hit reaches the observer")
	host._relic_burst(0.03, 0, sacrificed.global_position, 2.5, 38.0, "burn", "fire", 2.0, "relic")
	await _frames(5)
	_check(not sacrificed.is_alive() and relics.sources == ["relic"], "lethal relic splash has explicit nonrecursive source")
	_check(int(relics.direct_targets.get(victim,0)) == 1, "secondary damage does not count as another direct contact")
	_check(relics.ticks > 0, "integrated combat ticks relic effects")
	var live_ticks: int = relics.ticks
	var cuts: int = relics.interruptions
	host.set_active(false)
	_check(relics.interruptions == cuts+1,"pausing interrupts pending cooperative contacts before combat resumes")
	await _frames(9)
	_check(relics.ticks == live_ticks, "leaving battle pauses the relic cooldown")
	host.set_active(true)
	await _frames(132)
	var app_wipes: Array[bool] = []
	host.all_players_down.connect(func() -> void: app_wipes.append(true))
	host.damage_player(0, float(host.boss_stats(0).max_hp)*2.0)
	_check(app_wipes.is_empty(), "one down cannot end the run")
	host.damage_player(1, float(host.boss_stats(1).max_hp)*2.0)
	host.damage_player(1, 9999.0)
	_sync()
	_check(app_wipes.size() == 1 and bool(host.snapshot().all_down) and bool(guest.snapshot().all_down),
		"two down are a single defeat, shared identically with the guest")
	print("Combat smoke: %d passed; %d failed (host simulation, two bosses, staged hits, snapshot playback, phase gates, revival, joint attack)." % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _frames(count: int) -> void:
	for _frame: int in range(count):
		await physics_frame

func _sync() -> void:
	var snap: Dictionary = host.snapshot()
	var bytes: PackedByteArray = var_to_bytes(snap)
	guest.apply_snapshot(bytes_to_var(bytes))
	guest.apply_snapshot(bytes_to_var(bytes))

func _send(seat: int, action: String = "", move: Vector2 = Vector2.ZERO, held: int = 0) -> void:
	sequences[seat] += 1
	if not action.is_empty():
		buttons[seat][action] = int(buttons[seat].get(action, 0)) + 1
	var data: Dictionary = {"seq": sequences[seat], "move": move, "yaw": 0.0, "pitch": 0.0, "held": held}
	data.merge(buttons[seat])
	host.handle_input(seat, data)

func _position(seat: int, at: Vector3) -> void:
	var p: Dictionary = host.players[seat]
	p.body.global_position = at
	p.body.velocity = Vector3.ZERO
	p.horizontal = Vector3.ZERO
	p.pos = at
	p.motion_serial += 1

func _target(at: Vector3, hp: float = 240.0) -> Target:
	var enemy := Target.new()
	enemy.hp = hp
	enemy.max_hp = hp
	arena.add_child(enemy)
	enemy.global_position = at
	enemy.add_to_group("combat_enemy")
	return enemy

func _block(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mesh := BoxShape3D.new()
	mesh.size = size
	var c := CollisionShape3D.new()
	c.shape = mesh
	body.add_child(c)
	parent.add_child(body)
	body.global_position = at
	return body

func _check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failed += 1
		push_error("Combat smoke: " + label)
