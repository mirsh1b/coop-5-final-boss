extends SceneTree
## godot4 --headless --path . --fixed-fps 60 --script tests/combat_kit_smoke.gd
const Combat = preload("res://scripts/combat/combat_world.gd")
const Synergy = preload("res://scripts/combat/combat_synergy.gd")
const IDS: Array[String] = ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"]
const BUTTONS: Array[String] = ["primary", "special", "q", "e", "ultimate", "dash"]
class Grunt extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 10000
	var max_hp: float = 10000
	var knocks: int = 0
	var statuses: Array[String] = []
	func is_alive() -> bool:
		return hp > 0
	func receive_hit(amount: float, _origin: Vector3, _force: float, source: int, state: String) -> bool:
		hp = maxf(0, hp - amount)
		if not state.is_empty():
			statuses.append(state)
		if hp == 0:
			killed.emit(self, source)
		return true
	func receive_impulse(_pos: Vector3, force: float) -> bool:
		if force > 0:
			knocks += 1
		return true

class Prop extends Node3D:
	var absorbed: float = 0
	func receive_terrain_hit(amount: float, _origin: Vector3) -> void:
		absorbed += amount

var arena: Node3D
var world: Node3D
var inputs: Array[Dictionary] = [{}, {}]
var serials: Array[int] = [0, 0]
var events: Array[Dictionary] = []
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	world = Combat.new()
	arena.add_child(world)
	world.combat_event.connect(func(e: Dictionary) -> void: events.append(e))
	var targets: Array[Grunt] = []
	for loc: Vector3 in [Vector3(-3,0,6), Vector3(1,0,9), Vector3(-7,0,9), Vector3(-2,0,13)]:
		var target := Grunt.new()
		arena.add_child(target)
		target.global_position = loc
		target.add_to_group("combat_enemy")
		targets.append(target)
	var prop := Prop.new()
	arena.add_child(prop)
	prop.position = Vector3(-2, 0, 5.8)
	prop.add_to_group("arena_breakable")

	for id: String in IDS:
		_start(id, "mortis" if id != "mortis" else "vulkan")
		await _advance(4)
		_check(str(world.boss_stats(0).boss) == id, "actor loads %s" % id)
		var before: float = _total(targets)
		_push(0, "primary")
		await _advance(58)
		_check(_total(targets) < before and _found("hit"), "primary causes real damage for " + id)
		if id == "zevron":
			var count: int = int(world.players[0].blows)
			_push(0, "primary", PI)
			await _advance(44)
			_check(int(world.players[0].blows) == count, "a missed charge does not count toward the storm passive")
			for extra: int in range(4):
				_push(0, "primary")
				await _advance(44)
			_check(int(world.players[0].blows) == 5 and _found("beam"), "fifth landed electrical charge actually arcs into a chain")
		var hp: float = world.boss_stats(0).max_hp
		var prior_knocks: int = targets[0].knocks
		world.damage_player(0, hp * 0.59)
		_check(int(world.boss_stats(0).phase) == 2 and targets[0].knocks > prior_knocks, "phase two pushes without fake HP loss for " + id)
		await _advance(127)
		var event_count: int = events.size()
		world.damage_player(0, hp * 0.26)
		_check(int(world.boss_stats(0).phase) == 3 and events.size() > event_count and _found("phase"), "third form of " + id)
		await _advance(84)
		var faced: Vector3 = world.boss_stats(0).pos
		for slot: String in BUTTONS.slice(1):
			var start: int = events.size()
			var start_pos: Vector3 = world.boss_stats(0).pos
			_push(0, slot)
			await _advance(54 if slot != "ultimate" else 82)
			var raw: float = float(world.boss_stats(0).cooldown_seconds[slot])
			_check(raw > 0 or slot == "dash", "committed cooldown for %s:%s" % [id, slot])
			_check(events.size() > start or (slot == "dash" and Vector3(world.boss_stats(0).pos).distance_to(start_pos) > 1), "real actuator journal for %s:%s" % [id, slot])
			if id == "drakar" and slot == "ultimate":
				_check(Vector3(world.boss_stats(0).pos).y > 1.1, "aerial bombardment actually carries the dragon into the air")
		_check(Vector3(world.boss_stats(0).pos).distance_to(faced) > 1.2, "dash and mobility changed position of " + id)
		if id == "gromm" or id == "glups":
			_check(float(world.boss_stats(0).scale) > 1.85, "ultimate makes giant " + id)

	_check(prop.absorbed > 0.5, "fantasy swing or shock pulse reaches the arena prop API")
	# Set up the final hit explicitly to verify passive attribution, not to fake a production kill.
	_start("vulkan","mortis")
	await _advance(4)
	var marked := Grunt.new()
	marked.hp = 47.0
	marked.max_hp = 47.0
	arena.add_child(marked)
	marked.global_position = Vector3(-3,0,6.7)
	marked.add_to_group("combat_enemy")
	var valid_center: Vector3 = world.players[0].pos
	var health_before: float = _total(targets)
	world._hit_enemy(marked, 0, valid_center, 16.0, 0.0, "burn", "fire")
	world._hit_enemy(marked, 1, valid_center, 40.0, 0.0, "", "bone")
	await _advance(16)
	_check(int(world.players[1].stats.kills) == 1 and _total(targets) < health_before, "partner's final hit keeps the kill and releases Vulkan's fire passive into nearby enemies")
	_start("zevron", "vulkan")
	await _advance(4)
	var distant := Grunt.new()
	arena.add_child(distant)
	distant.global_position = Vector3(1,0,29.8)
	distant.add_to_group("combat_enemy")
	_push(0, "ultimate")
	await _advance(50)
	_check(distant.hp < distant.max_hp, "storm really reaches the edge of the arena, not just the local cone")
	var labels: Dictionary = {}
	var patterns: Dictionary = {}
	for a: int in range(IDS.size()):
		for b: int in range(a + 1, IDS.size()):
			var left: String = IDS[a]
			var right: String = IDS[b]
			var recipe: Dictionary = Synergy.recipe(left, right)
			_check(recipe == Synergy.recipe(right, left), "seat-independent recipe %s + %s" % [left, right])
			labels[recipe.label] = true
			patterns[recipe.pattern] = true
			_start(left, right)
			await _advance(4)
			world.destruction = 1.0
			var starting_hp: float = _total(targets)
			_push(1, "pair")
			await _advance(1)
			_push(0, "pair")
			await _advance(129)
			var pair_events: Array[Dictionary] = events.filter(func(e: Dictionary) -> bool: return e.kind == "pair_combo")
			_check(pair_events.size() == 1 and pair_events[0].get("pattern", "") == recipe.pattern and pair_events[0].get("label", "") == recipe.label, "true joint trigger " + str(recipe.pattern))
			_check(_total(targets) < starting_hp, "damage and world activity from " + str(recipe.pattern))
	_check(labels.size() == 15 and patterns.size() == 15 and not patterns.has("twin_blast"), "15 distinct mixed-pair recipes")
	await _forge_uses_both_cast_origins()
	print("Kits and synergies: %d passed / %d assertions (%d distinct complementary recipes)." % [checks - failures, checks, patterns.size()])
	quit(1 if failures > 0 else 0)


func _forge_uses_both_cast_origins() -> void:
	# Far enough apart that a pulse cast at the wrong seat won't hit the same enemy.
	var anchors: Array[Vector3] = [Vector3(-11, 0, 5), Vector3(11, 0, 5)]
	for necro: int in [0, 1]:
		var fire: int = 1 - necro
		_start("mortis" if necro == 0 else "vulkan", "vulkan" if necro == 0 else "mortis")
		await _advance(4)
		var near: Array[Grunt] = []
		for seat: int in [0, 1]:
			world.players[seat].body.global_position = anchors[seat]
			world.players[seat].pos = anchors[seat]
			var enemy := Grunt.new()
			arena.add_child(enemy)
			enemy.global_position = anchors[seat] + Vector3(0, 0, 2)
			enemy.add_to_group("combat_enemy")
			near.append(enemy)
		world.destruction = 1.0
		_push(0, "pair")
		await _advance(1)
		_push(1, "pair")
		await _advance(80)
		for role: Array in [[necro, "bone"], [fire, "fire"]]:
			var caster: int = role[0]
			var element: String = role[1]
			var pulses: Array[Dictionary] = events.filter(
				func(e: Dictionary) -> bool: return e.kind == "pulse" and e.element == element)
			_check(pulses.size() == 1 and int(pulses[0].seat) == caster
				and Vector3(pulses[0].position).distance_to(anchors[caster]) < 0.05,
				"%s duo pulse originates from its credited boss (Mortis seat %d)" % [element, necro])
		_check(near[necro].statuses.has("mark") and near[fire].statuses.has("burn"),
			"actual duo statuses reach the proper separated local targets (Mortis seat %d)" % necro)
		for enemy: Grunt in near:
			enemy.queue_free()

func _start(a: String, b: String) -> void:
	world.setup({0: {"boss": a}, 1: {"boss": b}}, true, 0)
	world.set_active(true)
	events.clear()
	inputs = [{}, {}]
	serials = [0, 0]

func _push(seat: int, action: String, yaw: float = 0.0) -> void:
	serials[seat] += 1
	inputs[seat][action] = int(inputs[seat].get(action, 0)) + 1
	var sample: Dictionary = {"seq": serials[seat], "move": Vector2.ZERO, "yaw": yaw, "pitch": 0.0, "held": 0}
	sample.merge(inputs[seat])
	world.handle_input(seat, sample)

func _advance(frames: int) -> void:
	for i: int in range(frames):
		await physics_frame

func _total(targets: Array[Grunt]) -> float:
	var total: float = 0
	for target: Grunt in targets:
		total += target.hp
	return total

func _found(kind: String) -> bool:
	return events.any(func(e: Dictionary) -> bool: return e.kind == kind)

func _check(good: bool, description: String) -> void:
	checks += 1
	if not good:
		failures += 1
		push_error(description)
