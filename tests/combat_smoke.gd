extends SceneTree
## godot4 --headless --path . --fixed-fps 60 --script tests/combat_smoke.gd
const Combat = preload("res://scripts/combat/combat_world.gd")
class Target extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 240.0
	var max_hp: float = 240.0
	var blows: int = 0
	var status: String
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
	_send(0, "dash", Vector2(-1, 0))
	await _frames(4)
	_check(not host.damage_player(0, 30, Vector3.ZERO), "dash short i-frame consumes no HP")
	await _frames(44)

	var maximum: float = host.boss_stats(0).max_hp
	_check(host.damage_player(0, maximum * 0.56), "authority accepts damage")
	var stage2: Dictionary = host.boss_stats(0)
	_check(int(stage2.phase) == 2 and is_equal_approx(float(stage2.scale), 1.25), "50 percent phase scales by 25%")
	var phase_events: int = seen.count("phase")
	await _frames(100)
	_check(not host.damage_player(0, 100.0), "phase grants full two-second invulnerability")
	await _frames(25)
	host.damage_player(0, maximum * 0.31)
	var stage3: Dictionary = host.boss_stats(0)
	_check(int(stage3.phase) == 3 and is_equal_approx(float(stage3.scale), 1.50) and seen.count("phase") == phase_events + 1, "20 percent phase crosses into distinct stronger form")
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
