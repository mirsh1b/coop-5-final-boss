extends SceneTree
## The local preference and original Blender materials do not change the save format or network.
const Regalia := preload("res://scripts/combat/local_regalia.gd")
const Combat := preload("res://scripts/combat/combat_world.gd")
const Avatar := preload("res://scripts/combat/boss_avatar.gd")
const Profile := preload("res://scripts/progression/profile_store.gd")
const Catalog := preload("res://scripts/progression/boss_catalog.gd")

func _initialize() -> void:
	call_deferred("_run")

func _trim_count(rig: Node3D) -> int:
	var total := 0
	for view: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if not view.has_meta("bb_local_silver_surfaces"):
			continue
		var marked: PackedInt32Array = view.get_meta("bb_local_silver_surfaces")
		for surface: int in marked:
			var before := view.mesh.surface_get_material(surface) as StandardMaterial3D
			var active := view.get_surface_override_material(surface) as StandardMaterial3D
			assert(active != before and not active.emission_enabled and not before.emission_enabled)
			assert(not active.albedo_color.is_equal_approx(before.albedo_color))
			total += 1
	return total

func _palette(menu: Control) -> OptionButton:
	for node: Node in menu.find_children("*", "OptionButton", true, false):
		var choice := node as OptionButton
		if choice.item_count == 2 and choice.get_item_metadata(1) == Regalia.SILVER:
			return choice
	return null

func _run() -> void:
	assert(Regalia.allowed({"wins":1, "read_error":"unsupported_profile"}, Regalia.SILVER) == Regalia.ORIGINAL)
	assert(Regalia.allowed({"wins":12}, "bad-id") == Regalia.ORIGINAL)
	var file := "user://regalia-profile-fixture.json"
	var profile := Profile.new(file)
	var menu_scene := load("res://ui/main_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate() as Control
	menu.call("bind_profile", profile)
	root.add_child(menu)
	menu.call("_show_page", "profile")
	if _palette(menu)==null:
		# The recovered hub moved the same local-only selector to Mastery.
		for child: Node in menu.find_children("*","Button",true,false):
			var launch:=child as Button
			if launch.is_visible_in_tree() and str(launch.get_meta(&"menu_anchor", ""))=="page:mastery":
				launch.grab_focus();launch.pressed.emit();break
		await process_frame
	var locked:=_palette(menu)
	if not is_instance_valid(locked):
		push_error("No visible appearance selector in the actual Mastery page");quit(1);return
	assert(locked.is_item_disabled(1) and menu.call("preferences").regalia == Regalia.ORIGINAL)
	var awarded := profile.award_run({"run_id":"regalia-test-win", "boss":"vulkan", "mode":"quick", "difficulty":2,
		"waves_cleared":15, "outcome":"win"})
	assert(awarded.get("ok", false))
	await process_frame
	var before_bytes := FileAccess.get_file_as_string(file)
	var palette := _palette(menu)
	assert(not palette.is_item_disabled(1))
	palette.select(1)
	palette.item_selected.emit(1)
	assert(menu.call("preferences").regalia == Regalia.SILVER)
	assert(FileAccess.get_file_as_string(file) == before_bytes)
	menu.queue_free()
	await process_frame
	var reopened := menu_scene.instantiate() as Control
	reopened.call("bind_profile", profile)
	root.add_child(reopened)
	assert(reopened.call("preferences").regalia == Regalia.SILVER)
	reopened.queue_free()

	var count := 0
	for boss: Dictionary in Catalog.roster():
		var avatar := Avatar.new()
		root.add_child(avatar)
		avatar.configure(str(boss.id), Catalog.get_character(str(boss.id)))
		avatar.set_local_regalia(Regalia.SILVER)
		for tier: int in range(3):
			avatar.paint(0.016, {"phase":1, "evolution":tier}, 0.0)
			assert(avatar.skin_tier == tier and avatar.anim != null and _trim_count(avatar.skin) > 0)
			count += 1
		avatar.set_local_regalia(Regalia.ORIGINAL)
		assert(_trim_count(avatar) == 0)
		avatar.queue_free()
		await process_frame

	var host := Combat.new()
	var guest := Combat.new()
	root.add_child(host)
	root.add_child(guest)
	var seats := {0:{"boss":"vulkan"}, 1:{"boss":"vulkan"}}
	host.setup(seats, true, 0)
	guest.setup(seats, false, 1)
	var baseline := host.boss_stats(0)
	host.set_local_regalia(Regalia.SILVER)
	guest.set_local_regalia(Regalia.SILVER)
	assert(_trim_count(host.players[0].rig) > 0 and _trim_count(host.players[1].rig) == 0)
	assert(_trim_count(guest.players[1].rig) > 0 and _trim_count(guest.players[0].rig) == 0)
	assert(host.boss_stats(0) == baseline and not host.snapshot().players[0].has("regalia"))
	assert(FileAccess.get_file_as_string(file) == before_bytes)
	print("Regalia PASS: earned policy and saved preference, %d original rigs, independent local copies, unchanged stats/save." % count)
	quit()
