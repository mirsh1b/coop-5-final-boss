extends SceneTree
const Stronghold = preload("res://arena/stronghold.tscn")
const Frostkeep = preload("res://arena/frostkeep.tscn")
const SunPalace = preload("res://arena/sun_palace.tscn")
const SkyTerrace = preload("res://arena/sky_terrace.tscn")
const AstralBorough = preload("res://arena/astral_borough.tscn")
const Actor = preload("res://enemies/enemy_agent.gd")
const DESTINATIONS := [Vector3(-3, 0, 2), Vector3(7, 0, -7), Vector3(-7, 0, 7)]
const ACTORS := ["swordsman", "shieldbearer", "golem", "archer", "healer", "siege"]
var _cases: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var baseline_ok: bool = await _probe_layout(Stronghold)
	var frost_ok: bool = await _probe_layout(Frostkeep)
	var palace_ok: bool = await _probe_layout(SunPalace)
	var terrace_ok: bool = await _probe_layout(SkyTerrace)
	var borough_ok: bool = await _probe_layout(AstralBorough)
	quit(0 if baseline_ok and frost_ok and palace_ok and terrace_ok and borough_ok else 1)


func _probe_layout(scene: PackedScene) -> bool:
	_cases.clear()
	var court := scene.instantiate()
	root.add_child(court)
	await physics_frame
	await physics_frame
	for lane in 8:
		for kind: String in ACTORS:
			for target: Vector3 in DESTINATIONS:
				var holder := Node3D.new()
				court.add_child(holder)
				var actor = Actor.new()
				var key: int = _cases.size()
				var start: Vector3 = court.call("spawn_at", lane, key % 3, 3)
				actor.configure({"id": 5000 + key, "kind": kind, "pos": start},
					func() -> Array: return [{"id": 0, "position": target, "hp": 285.0, "max_hp": 285.0}],
					Callable())
				actor.enemy_event.connect(func(e: Dictionary) -> void:
					if e["type"] == "attack_warning":
						_cases[key]["first_telegraph"] = true
				)
				_cases.append({"actor": actor, "lane": lane, "kind": kind, "target": target, "first_telegraph": false})
				holder.add_child(actor)
	var complete: int = 0
	var frames_spent: int = 0
	# A camped seat beyond one or more columns should not cause an endless
	# remainder. Each case uses the actual physics walls and a real actor.
	for frame in 1020:
		await physics_frame
		complete = 0
		frames_spent = frame + 1
		for row: Dictionary in _cases:
			if bool(row["first_telegraph"]):
				complete += 1
			else:
				row["actor"].call("step_host", 1.0 / 60.0)
		if complete == _cases.size():
			break
	for row: Dictionary in _cases:
		if not bool(row["first_telegraph"]):
			push_error("%s from gate %s could not reach %s (at %s)" % [row["kind"], row["lane"], row["target"], row["actor"].position])
	print("Arena routing %s: %d/%d real actors reached attack range; max %.2f game seconds" % [
		court.call("arena_id"), complete, _cases.size(), float(frames_spent) / 60.0])
	var ok: bool = complete == _cases.size()
	root.remove_child(court)
	court.queue_free()
	return ok
