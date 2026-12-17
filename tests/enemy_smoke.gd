extends SceneTree
const Enemy = preload("res://enemies/enemy_agent.gd")
const Pattern = preload("res://enemies/attack_pattern.gd")
const Deploy = preload("res://enemies/deploy_position.gd")
const Plan = preload("res://waves/wave_plan.gd")
const Director = preload("res://waves/wave_director.gd")
var _world: Node3D
var _player: Vector3 = Vector3(0, 0, 1.65)
var _hits: Array[Dictionary] = []
var _events: Array[Dictionary] = []
var _deaths: Array[Dictionary] = []
var _checks := 0
var _errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(why)


func _targets() -> Array[Dictionary]:
	return [{"id": 0, "position": _player, "alive": true, "hp": 250.0, "max_hp": 290.0}]


func _hurt(seat: int, damage: float, at: Vector3, flavor: String) -> void:
	_hits.append({"seat": seat, "damage": damage, "at": at, "flavor": flavor})


func _on_death(enemy: Node3D, by: int) -> void:
	_deaths.append({"id": enemy.get("entity_id"), "by": by})


func _create(kind: String, id: int, position3d: Vector3 = Vector3.ZERO, slot: int = 0) -> CharacterBody3D:
	var enemy = Enemy.new()
	enemy.configure({"kind": kind, "id": id, "pos": position3d, "boss_slot": slot, "yaw": 0.0, "wave": 15 if kind == "twins" else 1}, _targets, _hurt)
	enemy.killed.connect(_on_death)
	enemy.enemy_event.connect(func(e: Dictionary) -> void: _events.append(e))
	_world.add_child(enemy)
	return enemy


func _reset() -> void:
	for previous in _world.get_children():
		_world.remove_child(previous)
		previous.queue_free()
	_events.clear()
	_hits.clear()
	_deaths.clear()


func _step(actor: CharacterBody3D, frames: int, delta: float = 0.1) -> void:
	for _i in frames:
		actor.call("step_host", delta)


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	await physics_frame
	_test_geometry()
	_test_damage()
	_test_telegraph()
	_test_twins()
	_test_king()
	await _test_summon_clearance()
	_test_proxy()
	_test_endless()
	print("Enemies: %d checks, %d failures" % [_checks, _errors])
	quit(1 if _errors else 0)


func _test_geometry() -> void:
	var forms := {}
	for i in 4:
		var intent: Dictionary = Pattern.make("elements", Vector3.ZERO, Vector3(8, 0, 0), i, 1, 0, 1.1, 22, 12)
		forms[str(intent["flavor"])] = true
	_expect(forms.size() == 4, "archmage has four telegraphed disciplines")
	var circle: Dictionary = Pattern.make("fire", Vector3.ZERO, Vector3(8, 0, 0), 0, 1, 0, 1.1, 22, 12)
	_expect(Pattern.contains(circle, Vector3(8, 0, 0)) and not Pattern.contains(circle, Vector3(12, 0, 0)), "warning is actionable")
	var stripe: Dictionary = Pattern.make("bolt", Vector3.ZERO, Vector3(0, 0, 12), 0, 1, 0, 1.1, 22, 12)
	_expect(Pattern.contains(stripe, Vector3(0, 0, 5)) and not Pattern.contains(stripe, Vector3(1.9, 0, 5)), "line has a dodgeable width")


func _test_damage() -> void:
	var shield = _create("shieldbearer", 3)
	var full: float = shield.hp
	shield.receive_hit(30.0, Vector3(0, 0, 4), 0.0, 0)
	var guarded: float = full - shield.hp
	shield.receive_hit(30.0, Vector3(0, 0, -4), 0.0, 0)
	_expect(is_equal_approx(guarded, 14.7) and is_equal_approx(full - shield.hp - guarded, 30), "gameplay shield facing and side openings")
	var hp: float = shield.hp
	_expect(shield.receive_impulse(Vector3(0, 0, -3), 4) and is_equal_approx(hp, shield.hp), "evolution roar can push without damage")
	_reset()
	var ember = _create("swordsman", 4)
	ember.receive_hit(49, Vector3.ZERO, 0, 1, "burn")
	_step(ember, 6)
	_expect(not ember.is_alive() and _deaths.size() == 1 and _deaths[0]["by"] == 1, "burn defeat credits original seat exactly once")
	_expect(not ember.receive_hit(99, Vector3.ZERO, 0, 0), "no hit after death")
	_reset()


func _test_telegraph() -> void:
	var enemy = _create("swordsman", 51)
	_player = Vector3(0, 0, 1.65)
	for i in 20:
		enemy.step_host(0.10)
		if _events.any(func(e: Dictionary) -> bool: return e["type"] == "attack_warning"):
			break
	_expect(_events.any(func(e: Dictionary) -> bool: return e["type"] == "attack_warning") and _hits.is_empty(), "warning precedes damage")
	_player = Vector3(11, 0, 1.65)
	_step(enemy, 8)
	_expect(_hits.is_empty(), "player can dodge the fixed shape")
	_player = Vector3(0, 0, 1.65)
	_step(enemy, 25)
	_expect(not _hits.is_empty() and _hits.front()["seat"] == 0, "actual host callback for an occupied marked area")
	_reset()


func _test_twins() -> void:
	var sun = _create("twins", 111, Vector3(-1, 0, 0), 0)
	var moon = _create("twins", 112, Vector3(1, 0, 0), 1)
	sun.receive_hit(9999, Vector3.ZERO, 0, 0)
	_expect(sun.twin_down and sun.is_alive() and _deaths.is_empty(), "first down does not clear the wave")
	_step(sun, 100, 0.12)
	_expect(not sun.twin_down and sun.hp > 0 and sun.revives == 1, "visible timed restoration if other twin lives")
	sun.receive_hit(9999, Vector3.ZERO, 0, 1)
	moon.receive_hit(9999, Vector3.ZERO, 0, 0)
	_expect(not sun.is_alive() and not moon.is_alive() and _deaths.size() == 2, "two downs end the pair with two credits")
	_reset()


func _test_king() -> void:
	var king = _create("king", 200)
	king.receive_hit(999999, Vector3.ZERO, 0, 0)
	_expect(king.boss_phase == 2 and king.hp > 0, "king cannot skip phase 2")
	_expect(not king.receive_hit(999999, Vector3.ZERO, 0, 0), "transition has visible breathing room")
	_step(king, 19)
	var support: Array = _events.filter(func(e: Dictionary) -> bool: return e["type"] == "summon")
	_expect(support.size() == 1 and support[0]["units"].size() == 3, "phase 2 requests three announced reinforcements")
	king.receive_hit(999999, Vector3.ZERO, 0, 1)
	_expect(king.boss_phase == 3 and king.hp > 0, "king cannot skip final phase")
	_step(king, 19)
	king.receive_hit(999999, Vector3.ZERO, 0, 1)
	_expect(not king.is_alive() and _deaths.size() == 1, "king has finite three-phase clear")
	_expect(_events.filter(func(e: Dictionary) -> bool: return e["type"] == "terrain_impact").size() >= 2, "visible terrain events on transitions")
	_expect(_events.filter(func(e: Dictionary) -> bool: return e["type"] == "summon").size() == 2, "both phase summons survive heavy burst")
	_reset()


func _test_summon_clearance() -> void:
	_player = Vector3(15, 0, 0)
	var first_point := Vector3(sin(0.82), 0, cos(0.82)) * 3.2
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = 1
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 1.8, 2.6)
	collision.shape = box
	obstacle.add_child(collision)
	_world.add_child(obstacle)
	obstacle.position = first_point + Vector3.UP * 0.90
	await physics_frame
	await physics_frame
	var king = _create("king", 202)
	king.receive_hit(9999, Vector3.ZERO, 0, 0)
	var warnings: Array = _events.filter(func(e: Dictionary) -> bool: return e["type"] == "summon_warning")
	_expect(warnings.size() == 1 and warnings[0]["positions"].size() == 3, "phase announces 3 usable points even by an obstacle")
	if warnings.is_empty() or warnings[0]["positions"].size() < 3:
		_reset()
		return
	var points: Array = warnings[0]["positions"]
	_expect(points[0].distance_to(first_point) > 1.30, "first support has moved to clear floor before warning")
	_step(king, 19)
	var summons: Array = _events.filter(func(e: Dictionary) -> bool: return e["type"] == "summon")
	_expect(summons.size() == 1 and summons[0]["units"].size() == points.size(), "warning and spawn have the same count")
	if not summons.is_empty():
		for i in points.size():
			var live: Vector3 = summons[0]["units"][i]["pos"]
			_expect(live == points[i], "host does not move an announced spawn")
			_expect(Deploy.find_open(_world.get_world_3d(), live, 0.59) == live, "summon has direct static clearance")
	_reset()


func _test_proxy() -> void:
	var host = _create("archer", 77)
	_player = Vector3(0, 0, 6)
	_step(host, 14)
	var state: Dictionary = host.snapshot()
	var ghost = Enemy.new()
	_world.add_child(ghost)
	ghost.apply_snapshot(state)
	_expect(ghost.hp == state["hp"] and ghost.kind == "archer" and ghost.collision_layer == 0, "guest consumes snapshot, no physical fighter")
	_expect(not ghost.receive_hit(99, Vector3.ZERO, 0, 0), "guest cannot modify authoritative damage")
	_step(ghost, 10)
	_expect(ghost.hp == state["hp"] and ghost.snapshot()["telegraph"] == state["telegraph"], "guest cannot advance enemy AI")
	_reset()


func _test_endless() -> void:
	var d = Director.new()
	d.configure(5, 2, 41)
	_expect(d.start_endless() and not d.start_endless(), "clean lobby Endless start")
	var premature := false
	for i in 3000:
		for e: Dictionary in d.advance(0.25, 0):
			if e["type"] == "run_won":
				premature = true
		if d.wave > 5:
			break
	_expect(d.wave > 5 and d.endless and not premature, "direct Endless never awards campaign victory")
	_expect(d.fail_run(), "Endless exits only on defeat")
