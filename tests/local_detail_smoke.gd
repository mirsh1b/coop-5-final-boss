extends SceneTree
## Actual arena scene graphs under the local graphics preferences. No GPU benchmark.
const Match := preload("res://scripts/network_match.gd")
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
	print("Local details PASS: menu and both arenas, cold Frost weather opt-out, restore, no geometry mutation.")
	quit()
