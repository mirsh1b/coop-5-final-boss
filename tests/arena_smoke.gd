extends SceneTree
const Arena = preload("res://arena/stronghold.tscn")
const Livery = preload("res://arena/encounter_livery.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
var _stage: Node3D
var _checks := 0
var _errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, why: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(why)

func _clear_at(p: Vector3, radius: float = 0.42) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), p + Vector3.UP * 0.69)
	query.collision_mask = 1
	return _stage.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _run() -> void:
	_stage = Arena.instantiate()
	root.add_child(_stage)
	await physics_frame
	await physics_frame
	var direct: PhysicsDirectSpaceState3D = _stage.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(3, 3, 2), Vector3(3, -2, 2), 1)
	var floor_hit := direct.intersect_ray(ray)
	_expect(not floor_hit.is_empty() and absf((floor_hit.get("position", Vector3.INF) as Vector3).y) < 0.01, "foot level is exactly y=0")
	_expect(_stage.player_spawn(0) == Vector3(-3, 0, 2) and _stage.player_spawn(1) == Vector3(3, 0, 2), "ordered player seats")
	for lane in 8:
		for slot in 8:
			var p: Vector3 = _stage.spawn_at(lane, slot, 8)
			_expect(_clear_at(p, 0.64), "large spawn shape clear in every ring lane")
	var builds: Array[Vector3] = _stage.build_spots()
	_expect(builds.size() == 6, "six build markers")
	for position3d in builds:
		_expect(position3d.y == 0 and _stage.is_clear_ground(position3d, 0.83), "marker clear of destructible geometry")
	var origin := Vector3(-9, 0, 7)
	var recover: Vector3 = _stage.recover_spawn_at(origin)
	_expect(recover != origin and _stage.is_clear_ground(recover), "unexpected reinforcement inside cover gets nearest legal point")
	_expect(not _clear_at(origin), "physical column cover before destruction")
	_expect(_stage.damage_at(origin, 0.7, 35).is_empty(), "weak hit not enough to destroy")
	_expect(_stage.impact_terrain(origin, 0.8, 1.0) == [1], "king strength destroys covered column")
	await physics_frame
	await physics_frame
	_expect(_clear_at(origin) and _stage.broken_prop_ids() == [1], "real collidable lane opens after break")
	_expect(_stage.impact_terrain(origin, 0.8, 1.0).is_empty(), "no duplicate prop consequence")
	_stage.reset_props()
	await physics_frame
	await physics_frame
	_expect(not _clear_at(origin) and _stage.broken_prop_ids().is_empty(), "arena reset restores cover for next run")
	_stage.set_host_mode(false)
	_expect(_stage.impact_terrain(origin, 1.2, 1.0).is_empty(), "guest cannot author destruction")
	_stage.apply_snapshot({"broken_props": [1], "milestone": 25})
	await physics_frame
	await physics_frame
	_expect(_clear_at(origin) and _stage.broken_prop_ids() == [1], "guest collision follows authoritative rubble")
	_expect(_stage.get_node("SkyGalleon").visible, "milestone ship has actual visible scene actor")
	var boat := _stage.get_node("SkyGalleon") as Node3D
	_expect(boat.visible and boat.global_position.y > 8.10 and boat.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"sky landmark is high and decorative, not a fight or a wall")
	if "--require-ship-art" in OS.get_cmdline_user_args():
		var objects: Array[Node] = boat.get_children()
		_expect(objects.size() == 1 and objects[0].scene_file_path == "res://assets/models/arena/citadel/sky_galleon.glb",
			"milestone25 uses the optional original Blender ship")
		if not objects.is_empty():
			var meshes := objects[0].find_children("*", "MeshInstance3D", true, false)
			if objects[0] is MeshInstance3D:
				meshes.push_front(objects[0])
			_expect(not meshes.is_empty() and meshes.all(func(item: Node) -> bool:
				return (item as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
				"the authored ship never casts a drifting shadow over telegraphs")
	_stage.apply_snapshot({"broken_props": [], "milestone": 30})
	await physics_frame
	await physics_frame
	_expect(not _clear_at(origin) and not _stage.get_node("SkyGalleon").visible, "snapshot restores stage and hides old landmark")
	_stage.set_host_mode(true)
	_check_liveries()
	await _check_walk()
	print("Stronghold: %d checks, %d failures" % [_checks, _errors])
	quit(1 if _errors else 0)


func _check_liveries() -> void:
	var emblem := _stage.get_node("EncounterLivery/DistantGateEmblems") as MultiMeshInstance3D
	var sky: WorldEnvironment = _stage.get("_sky")
	var sun: DirectionalLight3D = _stage.get("_sun")
	var original_energy: Vector2 = Vector2(sky.environment.ambient_light_energy, sun.light_energy)
	var stamps := {}
	for stage: int in [5, 10, 15, 20, 25, 30, 0]:
		_stage.set_encounter(stage)
		_stage._process(0.80)
		var expected: Dictionary = Livery.for_stage(stage)
		_expect(sky.environment.ambient_light_color == expected["ambient"] and sun.light_color == expected["sun"], "lighting settles into authoritative milestone palette")
		_expect(is_equal_approx(sky.environment.ambient_light_energy, original_energy.x) and is_equal_approx(sun.light_energy, original_energy.y), "stage does not cut floor and warning illumination")
		_expect(emblem.multimesh.instance_count >= 8 and Livery.tile_at(0, Vector2(0, -2)).origin.y > 4.50, "all emblems are above players, not telegraph-like floor marks")
		var previous: MultiMesh = emblem.multimesh
		_stage.set_encounter(stage)
		_expect(previous == emblem.multimesh, "duplicate snapshot does not rebuild landmark meshes")
		_expect(_stage.broken_prop_ids().is_empty() and not _clear_at(Vector3(-9, 0, 7)), "encounter atlas leaves cover collidable")
		for lane in 8:
			_expect(_clear_at(_stage.spawn_at(lane, 0, 1)), "each themed gate retains its free entrance")
		stamps[str(expected["emblem"])] = true
	_expect(stamps.size() == 7, "all boss themes have separate shaped gate symbols")
	_expect(_stage.get_node("EncounterLivery").find_children("*", "CollisionObject3D", true, false).is_empty(), "decorative atlas adds no physics or nav obstacle")


func _check_walk() -> void:
	var enemy = Enemy.new()
	var p := Vector3(-5, 0, 7)
	enemy.configure({"kind": "swordsman", "id": 9, "pos": Vector3(-14, 0, 7)},
		func() -> Array: return [{"id": 0, "position": p, "alive": true, "hp": 200, "max_hp": 200}],
		Callable())
	_stage.add_child(enemy)
	var visited_side := false
	for _i in 185:
		await physics_frame
		enemy.step_host(1.0 / 60.0)
		visited_side = visited_side or absf(enemy.position.z - 7.0) > 0.52
	_expect(visited_side, "enemy actually detours around a standing physical column")
	_expect(enemy.position.distance_to(p) < 2.65, "enemy reaches readable attack range after detour")
