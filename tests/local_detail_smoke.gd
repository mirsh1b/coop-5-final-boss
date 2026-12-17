extends SceneTree
## Actual arena scene graphs under the local graphics preferences. No GPU benchmark.
const Match := preload("res://scripts/network_match.gd")
const Combat := preload("res://scripts/combat/combat_world.gd")
const Vista := preload("res://scripts/menu_vista.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var preview := Vista.new()
	root.add_child(preview)
	var preview_sun: DirectionalLight3D = preview.find_children("*", "DirectionalLight3D", false, false)[0]
	preview.set_low_detail(true)
	assert(not preview_sun.shadow_enabled)
	preview.set_low_detail(false)
	assert(preview_sun.shadow_enabled)
	preview.queue_free()
	for id: String in ["citadel", "frostkeep"]:
		var arena_test := Match.new()
		root.add_child(arena_test)
		arena_test.apply_preferences({"quality":"low", "reduced_motion":false})
		assert(arena_test._build_arena(id))
		var arena: Node3D = arena_test._arena
		var terrain: Array = arena.call("build_spots")
		var props: Array = arena.call("broken_prop_ids")
		var sun: DirectionalLight3D = arena.find_children("*", "DirectionalLight3D", false, false)[0]
		var weather := arena.get_node_or_null("FrostWind") as CPUParticles3D
		assert(is_instance_valid(weather) == (id == "frostkeep"))
		if weather:
			assert(not weather.emitting and not weather.visible and not bool(weather.get("_enabled")))
		arena_test.apply_preferences({"quality":"low", "reduced_motion":false})
		assert(not sun.shadow_enabled)
		arena_test.apply_preferences({"quality":"balanced", "reduced_motion":true})
		assert(sun.shadow_enabled)
		if weather:
			assert(not bool(weather.get("_enabled")))
		arena_test.apply_preferences({"quality":"high", "reduced_motion":false})
		assert(sun.shadow_enabled and (!weather or bool(weather.get("_enabled"))))
		assert(arena.call("build_spots") == terrain and arena.call("broken_prop_ids") == props)
		arena_test.queue_free()
		await process_frame
	_check_motion_preferences()
	print("Local details PASS: menu and both arenas, cold Frost weather opt-out, restore, no geometry mutation, independent shake and motion.")
	quit()

func _check_motion_preferences() -> void:
	var arena_test := Match.new()
	root.add_child(arena_test)
	var world := Combat.new()
	arena_test.add_child(world)
	arena_test.combat = world
	world.setup({0:{"boss":"vulkan"},1:{"boss":"mortis"}}, true, 0)
	arena_test.apply_preferences({"quality":"balanced","shake":false,"reduced_motion":false})
	world.effects.legend_pause = 0.25
	world.effects.shake = 0.42
	assert(not world.effects.reduced_motion and not world.effects.camera_shake_enabled)
	assert(world.effects.camera_offset(1.0/60.0) == Vector3.ZERO)
	assert(world.effects.camera_cadence() < 0.98)
	arena_test.apply_preferences({"quality":"balanced","shake":true,"reduced_motion":true,"damage_numbers":false})
	assert(world.effects.reduced_motion and world.effects.camera_shake_enabled and not world.effects.damage_numbers)
	assert(world.effects.shake == 0.0)
	assert(world.effects.camera_offset(1.0/60.0) == Vector3.ZERO)
	assert(world.effects.camera_cadence() == 1.0)
	arena_test.apply_preferences({"quality":"balanced","shake":true,"reduced_motion":false})
	world.effects.shake = 0.42
	assert(not world.effects.reduced_motion and world.effects.camera_shake_enabled and world.effects.damage_numbers)
	assert(world.effects.camera_offset(1.0/60.0).length() > 0.01)
	arena_test.queue_free()
