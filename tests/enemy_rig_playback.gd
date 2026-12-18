extends SceneTree
const VisualRig = preload("res://enemies/enemy_visual.gd")
const Animator = preload("res://enemies/enemy_animator.gd")
const Catalog = preload("res://enemies/enemy_catalog.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)


func _skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var result := _skeleton(child)
		if result != null:
			return result
	return null


func _joint_rotations(sk: Skeleton3D) -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	if sk != null:
		for bone in sk.get_bone_count():
			result.append(sk.get_bone_pose_rotation(bone))
	return result


func _delta_movement(before: Array[Quaternion], after: Array[Quaternion]) -> float:
	var total: float = 0.0
	for bone in mini(before.size(), after.size()):
		total += before[bone].angle_to(after[bone])
	return total


func _check_shared_template(kind: String, path: String) -> void:
	var first := VisualRig.new()
	var second := VisualRig.new()
	root.add_child(first)
	root.add_child(second)
	first.build(kind, Catalog.get_profile(kind), false, false)
	_check(ResourceLoader.has_cached(path), kind + " live skin keeps its immutable template warm")
	second.build(kind, Catalog.get_profile(kind), false, false)
	_check(first._rig_scene != null and first._rig_scene == second._rig_scene, kind + " siblings reuse one decoded scene")
	_check(first._outsourced != second._outsourced and _skeleton(first) != _skeleton(second), kind + " siblings own separate playback and bones")
	first.free()
	_check(ResourceLoader.has_cached(path), kind + " remaining sibling keeps the template")
	second.free()
	_check(not ResourceLoader.has_cached(path), kind + " last despawn releases the template without a global cache")


func _check_duet(strict: bool) -> void:
	var pair: Array[Node3D] = []
	for slot in 2:
		var self_same := VisualRig.new()
		root.add_child(self_same)
		self_same.build("twins", Catalog.get_profile("twins"), false, false, slot)
		pair.append(self_same)
	if pair[0]._outsourced == null or pair[1]._outsourced == null:
		if strict:
			_check(false,"both opposite cast slots must own imported costumes")
		for sibling in pair: sibling.free()
		return
	_check(pair[0]._rig_scene != pair[1]._rig_scene and str(pair[1]._rig_scene.resource_path).ends_with("twins_moon.glb"),
		"two real slots select different costume templates, not a local random dye")
	for actor in pair:
		var player: AnimationPlayer = actor._outsourced
		var bones := _skeleton(actor)
		for _i in 13: actor.pose(.05, 0, 0, 1, 0, true, false)
		var held := _joint_rotations(bones)
		_check(player.assigned_animation == &"kneel" and not player.is_playing(), "co-op down window settles on a non-death pose")
		for _i in 8: actor.pose(.05, 0, 0, 1, 0, true, false)
		_check(_delta_movement(held,_joint_rotations(bones))<0.009, "held kneel does not flicker")
		for _i in 15: actor.pose(.05, .23, 0, 1, 0, false, false)
		_check(player.is_playing() and player.current_animation==&"run", "a recovered twin stands and moves normally")
		for _i in 13: actor.pose(.05, 0, 0, 1, 0, true, false)
		for _i in 17: actor.pose(.05, 0, 0, 1, 0, false, true)
		_check(player.assigned_animation==&"death" and not player.is_playing()
			and _delta_movement(held,_joint_rotations(bones))>.4,"real paired defeat replaces even a frozen kneel with a different final silhouette")
		actor.free()

func _run() -> void:
	var strict := "--require-imported" in OS.get_cmdline_user_args()
	var loaded := 0
	_check_duet(strict)
	for name: String in Animator.TIMINGS:
		var path := "res://assets/models/enemies/" + name + ".glb"
		if not ResourceLoader.exists(path, "PackedScene"):
			if strict:
				_check(false, name + " imported model unavailable")
			continue
		_check_shared_template(name, path)
		var body := VisualRig.new()
		root.add_child(body)
		body.build(name, Catalog.get_profile(name), name == "shieldbearer", name == "archer")
		var anim := body.get("_outsourced") as AnimationPlayer
		if anim == null:
			_check(false, name + " AnimationPlayer missing")
			body.queue_free()
			continue
		loaded += 1
		var skeleton := _skeleton(body)
		_check(skeleton != null and skeleton.get_bone_count() > 10, name + " real animated rig")
		_check(anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, name + " follows the game clock")
		for clip: StringName in [&"idle", &"walk", &"run"]:
			_check(anim.has_animation(clip) and anim.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, name + " loop " + clip)
		for clip: StringName in [&"attack_1", &"cast", &"death"]:
			_check(anim.has_animation(clip) and anim.get_animation(clip).loop_mode == Animation.LOOP_NONE, name + " one-shot " + clip)
		if name in ["fire_mage", "frost_mage", "healer", "banner", "engineer", "twins", "dragon_slayer", "general"]:
			var pieces := body.find_children("*", "MeshInstance3D", true, false)
			var painted: MeshInstance3D = pieces[0] if pieces.size() == 1 else null
			_check(painted != null and painted.mesh.get_surface_count() == 2, name + " field infantry stays within two draw surfaces")
			if painted != null:
				var first: Array = painted.mesh.surface_get_arrays(0)
				var second: Array = painted.mesh.surface_get_arrays(1)
				_check(first[Mesh.ARRAY_COLOR] != null or second[Mesh.ARRAY_COLOR] != null, name + " original painted costume survived import")
		var timing: Array = Animator.TIMINGS[name]
		for frame in 60:
			body.pose(0.05, float(timing[1]) * 0.05, 0.0, 1, 0.0, false, false)
		_check(anim.is_playing() and anim.current_animation == &"walk", name + " sustained walk, not replayed as idle")
		for frame in 78:
			body.pose(0.05, float(timing[2]) * 0.05, 0.0, 1, 0.0, false, false)
		_check(anim.is_playing() and anim.current_animation == &"run", name + " sustained run, not replayed as walk")
		var attack: StringName = &"cast" if name in ["archer", "archmage", "paladin", "king", "fire_mage", "frost_mage", "healer", "banner", "engineer", "twins", "dragon_slayer", "general"] else &"attack_1"
		body.pose(0.05, 0, 0.58, 1, 0.0, false, false, true)
		_check(anim.current_animation == attack and absf(anim.current_animation_position - 0.58 * float(timing[0])) < 0.008, name + " exact normalized attack sample")
		body.pose(0.05, 0, 0.58, 1, 0.0, false, false, true)
		_check(absf(anim.current_animation_position - 0.58 * float(timing[0])) < 0.008, name + " paused cast holds the same pose")
		var windup_bones := _joint_rotations(skeleton)
		var late_attack: StringName = &"cast_downbeat" if name=="dragon_slayer" else attack
		body.pose(0.05, 0, 1.0, 3, 0.0, false, false, true)
		_check(absf(anim.current_animation_position - float(timing[0])) < 0.008, name + " contact frame")
		_check(_delta_movement(windup_bones, _joint_rotations(skeleton)) > 0.035, name + " contact actually moves bones")
		# The real host can cross the end in one coarse physics step; a
		# confirmed release must still sample the authored contact exactly.
		body.pose(0.09, 0, 0.86, 3, 0.0, false, false, true)
		body.pose(0.09, 0, 0.0, 3, 0.0, false, false, false, true)
		_check(absf(anim.current_animation_position - float(timing[0])) < 0.008, name + " coarse step still lands on authored contact")
		body.pose(0.045, 0, 0.0, 3, 0.0, false, false)
		_check(anim.current_animation == late_attack and anim.current_animation_position > float(timing[0]), name + " short follow-through")
		body.pose(0.05, 0, 0.78, 3, 0.0, false, false, true)
		body.pose(0.05, 0, 0.0, 3, 0.0, false, false)
		_check(anim.current_animation != late_attack, name + " canceled windup isn't played as an impact")
		var expected_badge := "EliteBadge" if name == "shieldbearer" else ("GoldBadge" if name == "archer" else "")
		if not expected_badge.is_empty():
			_check(body.find_child(expected_badge, true, false) != null, name + " retains a visible status badge with imported skin")
		for frame in 18:
			body.pose(0.05, 0, 0.0, 3, 0.0, false, true)
		var held: float = anim.current_animation_position
		var held_bones := _joint_rotations(skeleton)
		for frame in 18:
			body.pose(0.05, 0, 0.0, 3, 0.0, false, true)
		_check(anim.assigned_animation == &"death" and not anim.is_playing() and absf(anim.current_animation_position - held) < 0.002, name + " death ends and never loops")
		_check(_delta_movement(held_bones, _joint_rotations(skeleton)) < 0.009, name + " final joint pose held")
		body.queue_free()
	print("Enemy rigs: %d skins, %d checks, %d failures" % [loaded, _checks, _failures])
	quit(1 if _failures else 0)
