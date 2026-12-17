extends SceneTree
const Agent = preload("res://enemies/enemy_agent.gd")
const Frostkeep = preload("res://arena/frostkeep.tscn")


class WatchedAgent extends Agent:
	var cover_queries := 0
	var last_clear := false

	func _cover_clear(from: Vector3, to: Vector3) -> bool:
		cover_queries += 1
		last_clear = super._cover_clear(from, to)
		return last_clear


func _initialize() -> void:
	call_deferred("_probe")


func _probe() -> void:
	var frost := Frostkeep.instantiate()
	root.add_child(frost)
	var holder := Node3D.new()
	frost.add_child(holder)
	var enemy := WatchedAgent.new()
	enemy.configure({"kind": "archer", "id": 16, "pos": Vector3(-4.5, 0, -14.55)}, func() -> Array:
		return [{"id": 0, "position": Vector3(-4.5, 0, -10.65), "hp": 180.0, "max_hp": 320.0}])
	holder.add_child(enemy)
	var warnings: Array[Dictionary] = []
	enemy.enemy_event.connect(func(event: Dictionary) -> void:
		if event["type"] == "attack_warning":
			warnings.append(event))
	await physics_frame
	await physics_frame
	enemy._cooldown = 0.0
	enemy.step_host(1.0 / 60.0)
	var blocked := enemy.cover_queries == 1 and not enemy.last_clear and warnings.is_empty()
	var broken: Array[int] = frost.impact_terrain(Vector3(-4.5, 0, -12.6), 1.3, 5.0)
	await physics_frame
	await physics_frame
	enemy.step_host(1.0 / 60.0)
	var rechecked := enemy.cover_queries == 2 and enemy.last_clear and warnings.size() == 1
	if not blocked or broken != [1] or not rechecked:
		push_error("Frostkeep cover reuse: blocked=%s prop=%s rechecked=%s rays=%d warnings=%d"
			% [blocked, broken, rechecked, enemy.cover_queries, warnings.size()])
		quit(1)
		return
	print("Frostkeep cover reuse: 1 ray behind intact ice, 1 fresh ray and warning after actual shatter")
	quit(0)
