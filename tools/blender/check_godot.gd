## Local fixture: godot --headless --path <game-root> --script tools/blender/check_godot.gd
extends SceneTree

const TRACKS := ["idle", "walk", "run", "attack_1", "attack_2", "attack_3", "special", "cast", "jump", "land", "dash", "hurt", "death", "transform", "revive", "ultimate"]
const ANCHORS := ["Hand_R", "Hand_L", "Cast", "Head", "FX_Chest"]

func _initialize() -> void:
	call_deferred("_check")

func _find_type(n: Node, wanted: String) -> Node:
	if n.is_class(wanted):
		return n
	for child in n.get_children():
		var found := _find_type(child, wanted)
		if found != null:
			return found
	return null

func _stance(actor: String, player: AnimationPlayer, skeleton: Skeleton3D, foot: int, key: String) -> bool:
	var animation := player.get_animation(key)
	var first := Vector3.ZERO
	var last := Vector3.ZERO
	var min_height := INF
	var max_height := -INF
	player.play(key)
	for sample in range(7):
		var at := (0.12 + 0.21 * float(sample) / 6.0) * animation.length
		player.seek(at, true)
		skeleton.force_update_all_bone_transforms()
		var position := skeleton.get_bone_global_pose(foot).origin
		min_height = minf(position.y, min_height)
		max_height = maxf(position.y, max_height)
		if sample == 0:
			first = position
		last = position
	var rate := absf(last.z - first.z) / (0.21 * animation.length)
	var bob := max_height - min_height
	print("FORGE-STANCE ", actor, " ", key, " floor-delta=", snappedf(bob, 0.001), " backward-metres/s=", snappedf(rate, 0.01), " imported-loop=", animation.loop_mode)
	return bob < 0.065 and rate > 2.4 and absf(last.x - first.x) < 0.12

func _check() -> void:
	var failed := false
	var actors := OS.get_cmdline_user_args()
	if actors.is_empty():
		for file in DirAccess.get_files_at("res://assets/actors"):
			if file.ends_with(".glb"):
				actors.append(file.get_basename())
		actors.sort()
	if actors.is_empty():
		printerr("No actors to import")
		quit(1)
		return
	for actor in actors:
		var path := "res://assets/actors/%s.glb" % actor
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(path, state)
		if err != OK:
			printerr("GLTFDocument rejected ", path, ": ", err)
			failed = true
			continue
		var instance := doc.generate_scene(state)
		root.add_child(instance)
		var skeleton := _find_type(instance, "Skeleton3D") as Skeleton3D
		var player := _find_type(instance, "AnimationPlayer") as AnimationPlayer
		if skeleton == null or player == null:
			printerr(actor, " missing rig or animations")
			failed = true
			instance.free()
			continue
		for anchor in ANCHORS:
			if not instance.find_child(anchor, true, false):
				printerr(actor, " missing anchor ", anchor)
				failed = true
		for clip in TRACKS:
			if not player.has_animation(clip):
				printerr(actor, " missing clip ", clip)
				failed = true
		var slime: bool = actor.begins_with("glups")
		var foot := skeleton.find_bone("Body" if slime else "Foot.L")
		if foot < 0 or not player.has_animation("walk"):
			failed = true
		else:
			player.play("walk")
			player.advance(0.1)
			skeleton.force_update_all_bone_transforms()
			var one := skeleton.get_bone_global_pose(foot).origin
			player.advance(0.32)
			skeleton.force_update_all_bone_transforms()
			var two := skeleton.get_bone_global_pose(foot).origin
			if slime:
				player.play("run")
				player.seek(0.05, true)
				skeleton.force_update_all_bone_transforms()
				var grounded := skeleton.get_bone_global_pose(foot).origin.y
				player.seek(0.43, true)
				skeleton.force_update_all_bone_transforms()
				var flying := skeleton.get_bone_global_pose(foot).origin.y
				print("FORGE-HOP ", actor, " root-relative rise=", snappedf(flying-grounded, 0.001))
				if flying-grounded < 0.27:
					printerr(actor, " run lacks a squash/hop")
					failed = true
			elif not _stance(actor,player,skeleton,foot,"walk") or not _stance(actor,player,skeleton,foot,"run"):
				printerr(actor, " gait fails planted-contact check")
				failed = true
			if one.distance_to(two) < 0.3:
				printerr(actor, " walk lacks foot movement ", one, " versus ", two)
				failed = true
		print("FORGE-GODOT ", actor, " joints=", skeleton.get_bone_count(), " clips=", player.get_animation_list().size(), " anchors=", ANCHORS.size())
		instance.free()
	quit(int(failed))
