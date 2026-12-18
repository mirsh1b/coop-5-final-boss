extends SceneTree
const Frost = preload("res://arena/frostkeep.tscn")
const Citadel = preload("res://arena/stronghold.tscn")
var _tests := 0
var _fail := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, reason: String) -> void:
	_tests += 1
	if not ok:
		_fail += 1
		push_error(reason)


func _run() -> void:
	var court = Frost.instantiate()
	court.set_ambient_effects(false)
	root.add_child(court)
	await physics_frame
	await physics_frame
	var snapshot: Dictionary = court.snapshot()
	_check(court.arena_id() == "frostkeep" and snapshot["arena_id"] == "frostkeep", "Frostkeep has a stable authoritative id")
	var known = Citadel.instantiate()
	var props: Node = court.get_node("Breakables")
	_check(court.build_spots() == known.build_spots(), "six shared workshop positions remain in reach")
	_check(court.player_spawn(0) == known.player_spawn(0) and court.player_spawn(1) == known.player_spawn(1), "both seats keep their named safe spawns")
	_check(known.arena_id() == "citadel" and known.snapshot()["arena_id"] == "citadel", "the default scene still identifies as citadel")
	known.free()
	_check(props.get_child_count() == 15, "the fourteen original ice props plus one optional side-cut curtain")
	var ice: Vector3 = props.get_node("Prop1").position
	_check(ice.is_equal_approx(Vector3(-4.5, 0, -12.6)) and not court.is_clear_ground(ice), "north glacier has a working collider")
	_check(court.is_clear_ground(Vector3(-9, 0, 7)), "the old stone layout does not live under the ice map")
	for i in range(14):
		var actual: Node3D = props.get_child(i)
		_check(actual.position.y == 0.0 and not court.is_clear_ground(actual.position, 0.45), "every authored ice object blocks real floor movement")
	for lane in 8:
		for slot in 8:
			_check(court.is_clear_ground(court.spawn_at(lane, slot, 8), 0.63), "ice never intersects a full enemy gate marker")
	for position3d in court.build_spots():
		_check(court.is_clear_ground(position3d, 0.88), "every cool workshop spot is physically clear")
	for x: float in [-2.0, 2.0]:
		var nav := court.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 2, 3), Vector3(x, -2, 3), 1)
		var ground: Dictionary = nav.intersect_ray(ray)
		_check(not ground.is_empty() and absf((ground.get("position", Vector3.INF) as Vector3).y) < 0.01, "both heads of the central plaza have level floor")
		for z: float in [-12.6, 0.0, 12.6]:
			_check(court.is_clear_ground(Vector3(x, 0, z), 0.96), "two wide routes through the north and south courtyards")
	var scenery: Node = court.get_node("FrostLandmarks")
	_check(scenery.get_child_count() >= 16 and scenery.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"perimeter arch and monolith artwork is visual-only")
	if "--require-art" in OS.get_cmdline_user_args():
		_check_imported_sculptures(scenery)
	var redirected: Vector3 = court.recover_spawn_at(ice, 0.65)
	_check(not ice.is_equal_approx(redirected) and court.is_clear_ground(redirected, 0.65), "reinforcements pick clear floor near live ice")
	_check(court.damage_at(ice, 0.43, 33).is_empty(), "ice does not shatter from weak contact")
	_check(court.impact_terrain(ice, 0.43, 1.0) == [1] and props.get_node("Prop1").get("prop_kind") == "ice_pillar",
		"normal strong terrain attack actually shatters ice once")
	await physics_frame
	await physics_frame
	_check(court.is_clear_ground(ice) and court.broken_prop_ids() == [1], "shattering opens a different real route")
	court.set_host_mode(false)
	court.apply_snapshot({"arena_id": "citadel", "broken_props": [3], "milestone": 30})
	_check(court.broken_prop_ids() == [1] and court.snapshot()["milestone"] == 0, "citadel snapshots cannot alter the frost layout")
	court.apply_snapshot({"arena_id": "frostkeep", "broken_props": [2], "milestone": 25})
	await physics_frame
	await physics_frame
	var second: Vector3 = props.get_node("Prop2").position
	_check(not court.is_clear_ground(ice) and court.is_clear_ground(second) and court.broken_prop_ids() == [2],
		"joining frost peer restores the same shatterable floor")
	_check(court.get_node("SkyGalleon").visible, "sky milestone art works in both worlds")
	var snow := court.get_node("FrostWind") as CPUParticles3D
	_check(not snow.emitting and not snow.visible and not bool(snow.get("_enabled")),
		"low/reduced preference applied before attachment never starts the ambient emitter")
	court.set_ambient_effects(true)
	_check(bool(snow.get("_enabled")), "live higher quality preference reaches the frost scene")
	court.set_ambient_effects(false)
	_check(not snow.emitting and not snow.visible, "live disable removes existing flakes and prevents new particles")
	_check(snow.amount > 0 and snow.amount <= 60 and snow.position.y > 6.0 and snow.initial_velocity_min >= 0.60,
		"frost gust is sparse, above the floor and visually changes in the sky stage")
	court.apply_snapshot({"arena_id": "frostkeep", "broken_props": [], "milestone": 30})
	await physics_frame
	await physics_frame
	_check(not court.get_node("SkyGalleon").visible and not court.is_clear_ground(second),
		"continuing the frost milestone updates imagery and collision independently")
	_check(snow.direction.x < 0.0 and snow.initial_velocity_max < 0.5
		and not court.get_node("FrostWind") is CollisionObject3D, "the last stage calms the artwork without changing physics")
	court.set_host_mode(true)
	court.reset_props()
	print("Frostkeep: %d checks, %d failures" % [_tests, _fail])
	quit(1 if _fail else 0)



func _check_imported_sculptures(scenery: Node) -> void:
	var counts: Dictionary = {"crystal_arch": 0, "ice_monolith": 0, "wind_bell": 0}
	for part in scenery.find_children("*", "Node3D", true, false):
		var path: String = part.scene_file_path
		if not path.begins_with("res://assets/models/arena/frostkeep/"):
			continue
		var object: Node3D = part
		var key: String = path.get_file().get_basename()
		if key not in counts:
			continue
		counts[key] += 1
		var lowest: float = INF
		for shape in object.find_children("*", "MeshInstance3D", true, false):
			var visible_mesh := shape as MeshInstance3D
			var box: AABB = visible_mesh.global_transform * visible_mesh.get_aabb()
			for i in 8:
				var p: Vector3 = box.get_endpoint(i)
				lowest = minf(lowest, Vector2(p.x, p.z).length())
		_check(lowest >= 32.5 and lowest < INF, key + " imported geometry stays behind the walkable rim")
	_check(counts == {"crystal_arch": 4, "ice_monolith": 4, "wind_bell": 2},
		"all ten imported Blender sculptures mount in their real arena slots")
