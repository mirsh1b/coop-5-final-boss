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


func _run() -> void:
	var strict := "--require-imported" in OS.get_cmdline_user_args()
	var loaded := 0
	for name: String in Animator.TIMINGS:
		var path := "res://assets/models/enemies/" + name + ".glb"
		if not ResourceLoader.exists(path, "PackedScene"):
			if strict:
				_check(false, name + " imported model unavailable")
			continue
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
		var timing: Array = Animator.TIMINGS[name]
		for frame in 60:
			body.pose(0.05, float(timing[1]) * 0.05, 0.0, 1, 0.0, false, false)
		_check(anim.is_playing() and anim.current_animation == &"walk", name + " sustained walk, not replayed as idle")
		for frame in 78:
			body.pose(0.05, float(timing[2]) * 0.05, 0.0, 1, 0.0, false, false)
		_check(anim.is_playing() and anim.current_animation == &"run", name + " sustained run, not replayed as walk")
		var attack: StringName = &"cast" if name in ["archer", "archmage", "paladin", "king"] else &"attack_1"
		body.pose(0.05, 0, 0.58, 1, 0.0, false, false, true)
		_check(anim.current_animation == attack and absf(anim.current_animation_position - 0.58 * float(timing[0])) < 0.008, name + " exact normalized attack sample")
		body.pose(0.05, 0, 0.58, 1, 0.0, false, false, true)
		_check(absf(anim.current_animation_position - 0.58 * float(timing[0])) < 0.008, name + " paused cast holds the same pose")
		var windup_bones := _joint_rotations(skeleton)
		body.pose(0.05, 0, 1.0, 3, 0.0, false, false, true)
		_check(absf(anim.current_animation_position - float(timing[0])) < 0.008, name + " contact frame")
		_check(_delta_movement(windup_bones, _joint_rotations(skeleton)) > 0.035, name + " contact actually moves bones")
		body.pose(0.045, 0, 0.0, 3, 0.0, false, false)
		_check(anim.current_animation == attack and anim.current_animation_position > float(timing[0]), name + " short follow-through")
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
