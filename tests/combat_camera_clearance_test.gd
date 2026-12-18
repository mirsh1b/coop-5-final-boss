extends SceneTree
## Concrete former defect: a real solid edge touches a near-plane corner but
## never intersects the centre sightline. Run with the player CombatWorld.
const Combat := preload("res://scripts/combat/combat_world.gd")
var checks := 0
var failures: Array[String] = []
var stage: Node3D
var world: Node3D
var view: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	world = Combat.new()
	stage.add_child(world)
	world.setup({0: {"boss": "vulkan"}, 1: {"boss": "mortis"}}, true, 0)
	world.set_active(false)
	world.set_physics_process(false) # step only the actual camera; independent of display FPS
	world.set_camera_settings(0.00275, false, false, true)
	view = world.camera
	world.players[0].body.global_position = Vector3.ZERO
	world.players[0].pos = Vector3.ZERO
	await physics_frame
	await physics_frame
	await _corner_case(1.0, 7.4, 0.04, 0.0)
	await _corner_case(1.85, 15.0, 0.39, 0.33)
	await _corner_case(2.4, 26.0, 0.90, -0.81)
	_check(Vector3(world.players[0].pos) == Vector3.ZERO and int(world.players[0].stats.downs) == 0, "camera sweeps never change position or combat state")
	stage.queue_free()
	for _i: int in 3:
		await process_frame
	if failures.is_empty():
		print("CAMERA CLEARANCE PASS: %d checks; near-plane edges, shake containment and smooth clearance at three zooms/scales" % checks)
	else:
		for failure: String in failures:
			push_error("CAMERA CLEARANCE FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)

func _corner_case(scale_factor: float, zoom: float, pitch: float, yaw: float) -> void:
	world.players[0].rig.scale = Vector3.ONE * scale_factor
	world.camera_yaw = yaw
	world.camera_pitch = pitch
	world.camera_zoom = zoom
	world.camera_initialized = false
	world.effects.shake = 0.0
	world._update_camera(1.0 / 60.0)
	var nominal := view.global_position
	var picture := view.get_viewport().get_visible_rect().size
	var near_edge := view.project_position(Vector2(picture.x * 0.018, picture.y * 0.50), view.near)
	var probe_radius := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2(picture.x, 0), Vector2(0, picture.y), picture]:
		probe_radius = maxf(probe_radius, nominal.distance_to(view.project_position(corner, view.near)))
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var sliver := BoxShape3D.new()
	sliver.size = Vector3(0.09, 0.48, 0.14)
	shape.shape = sliver
	block.add_child(shape)
	stage.add_child(block)
	block.global_transform = Transform3D(view.global_basis, near_edge)
	await physics_frame
	await physics_frame
	var space := stage.get_world_3d().direct_space_state
	var focus := Vector3.UP * (1.71 * scale_factor + 0.51)
	var centre := PhysicsRayQueryParameters3D.create(focus, nominal, 1)
	_check(space.intersect_ray(centre).is_empty(), "fixture leaves former centreline completely clear")
	var spot := PhysicsPointQueryParameters3D.new()
	spot.position = near_edge
	spot.collision_mask = 1
	_check(not space.intersect_point(spot, 1).is_empty(), "a visible point on former near plane is physically inside cover")
	var sphere := SphereShape3D.new()
	sphere.radius = probe_radius - 0.002 # independently measured through Camera3D.project_position
	var overlap := PhysicsShapeQueryParameters3D.new()
	overlap.shape = sphere
	overlap.collision_mask = 1
	overlap.margin = 0.0
	overlap.transform = Transform3D(Basis.IDENTITY, nominal)
	_check(not space.intersect_shape(overlap, 1).is_empty(), "the former camera's near-plane volume intersects the sliver")
	world._update_camera(1.0 / 60.0)
	_check(view.global_position.distance_to(nominal) > 0.07, "edge-only obstruction pulls camera forward")
	for i: int in 55:
		if i % 8 == 0:
			world.effects.shake = 0.57 # largest real effect kick; the whole final eye must remain safe
		world._update_camera(1.0 / 60.0)
		overlap.transform = Transform3D(Basis.IDENTITY, view.global_position)
		_check(space.intersect_shape(overlap, 1).is_empty(), "no corner goes into cover under camera impact %d, tier %.2f" % [i, scale_factor])
	world.effects.shake = 0.0
	for _i: int in 48:
		world._update_camera(1.0 / 60.0)
	var obstructed := view.global_position
	block.queue_free()
	await physics_frame
	await physics_frame
	world._update_camera(1.0 / 60.0)
	_check(view.global_position.distance_to(nominal) < obstructed.distance_to(nominal) and view.global_position.distance_to(nominal) > 0.02, "retreats smoothly instead of jumping to previous zoom")
	for _i: int in 44:
		world._update_camera(1.0 / 60.0)
	_check(view.global_position.distance_to(nominal) < 0.006, "original unobstructed view recovered exactly")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
