extends SceneTree
## After import: godot4 --headless --path . --fixed-fps 60 --script tests/combat_rig_smoke.gd -- --require-assets
const Combat = preload("res://scripts/combat/combat_world.gd")
const HERO: Array[String] = ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"]
var checked: int = 0
var failures: int = 0
var room: Node3D
var host: Node3D
var guest: Node3D
var input_m: int = 0
var timing: Dictionary = {}

class Practice extends Node3D:
	var hp: float = 750.0
	var max_hp: float = 750.0
	var hits: int = 0
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(amount: float, _at: Vector3, _k: float, _s: int, _effect: String) -> bool:
		hp -= amount
		hits += 1
		return true

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	var required: bool = "--require-assets" in OS.get_cmdline_user_args()
	room = Node3D.new()
	root.add_child(room)
	_block(room, Vector3(0,-0.5,0), Vector3(69,1,69))
	var proxy := Node3D.new()
	root.add_child(proxy)
	host = Combat.new()
	room.add_child(host)
	guest = Combat.new()
	proxy.add_child(guest)
	if FileAccess.file_exists("res://assets/actors/animation_timing.json"):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/actors/animation_timing.json"))
		if value is Dictionary:
			timing = value
	var imported: Array[String] = []
	var apex: Array[String] = []
	for id: String in HERO:
		if not ResourceLoader.exists("res://assets/actors/%s.glb" % id, "PackedScene"):
			continue
		imported.append(id)
		host.setup({0: {"boss": id}, 1: {"boss": "mortis"}}, true, 0)
		host.set_active(true)
		await _frames(4)
		var p: Dictionary = host.players[0]
		var rig: Node3D = p.rig
		_check(rig.anim != null, id + ": actual imported Blender AnimationPlayer")
		if rig.anim == null:
			continue
		if id == "vulkan":
			_check_frozen_correction(rig)
		for anim: String in ["idle", "walk", "run", "attack_1", "attack_2", "attack_3", "special", "cast", "dash", "hurt", "jump", "land", "ultimate", "transform", "death", "revive"]:
			_check(rig.anim.has_animation(anim), id + ": clip " + anim)
		for anim: String in ["idle", "walk", "run"]:
			_check(rig.anim.get_animation(anim).loop_mode == Animation.LOOP_LINEAR, id + ": loop authored runtime " + anim)
		for attachment: String in ["Hand_R", "Hand_L", "Cast", "Head", "FX_Chest"]:
			_check(rig.socket_position(attachment, Vector3.INF).is_finite(), id + ": actual socket " + attachment)
		_check(rig.prepared_models.size() >= 2 and rig.staged_paths.get(0,"") in rig.prepared_models,
			id + ": selected shape resources decoded during room setup")
		var base: Node3D = rig.skin
		var camera_distance: float = host.camera.global_position.distance_to(Vector3(p.pos))
		host.damage_player(0, float(p.max_hp) * 0.55)
		await _frames(26)
		_check(rig.skin != base and rig.anim != null and rig.skin.name == "AscendedRig", id + ": underlying evolved rig at <50%")
		_check(host.camera.global_position.distance_to(Vector3(p.pos)) > camera_distance + 0.82, id + ": widening camera without changing local aim")
		host.heal_player(0, float(p.max_hp))
		await _frames(14)
		_check(rig.skin == base and rig.skin.visible, id + ": clean cached base rig recovery")
		var required_apex: bool = ResourceLoader.exists("res://assets/actors/%s_apex.glb" % id, "PackedScene")
		if required_apex:
			apex.append(id)
			_check(rig.staged_paths.get(2,"") in rig.prepared_models, id + ": permanent apex ready before any mid-wave trigger")
		host.apply_build(0, {"evolution": 2, "scale": 1.42})
		await _frames(9)
		_check(int(host.boss_stats(0).phase) == 1 and rig.anim != null and int(rig.skin_tier) == (2 if required_apex else 1)
			and str(rig.skin.name) == ("ApexRig" if required_apex else "AscendedRig"),
			id + ": milestone evolution is independent of HP and falls back safely")
		if id in ["vulkan", "mortis"]:
			_test_a_mount(rig, id)
	if required:
		_check("vulkan" in imported and "mortis" in imported, "release must import both starters")
		if "--all-heroes" in OS.get_cmdline_user_args():
			_check(imported.size() == 6, "all six imported in the full roster")
	if "--require-apex" in OS.get_cmdline_user_args():
		_check("vulkan" in apex and "mortis" in apex, "both starter permanent apex assets are present")
	if "vulkan" in imported:
		await _measure_starter_movement()
	await _check_preview()
	print("Rig smoke: %d/%d passed, real imported models %s, permanent apex %s." % [checked - failures, checked, imported, apex])
	quit(1 if failures > 0 else 0)

func _check_frozen_correction(rig: Node3D) -> void:
	var shown := {"pose":"ultimate", "pose_token":27, "pose_age":0.09, "pose_impact":0.58, "pose_duration":0.9}
	rig.paint(0.02, shown, 0.0, false)
	var stale := float(rig.anim.current_animation_position)
	shown.pose_age = 0.29 # newer frozen field, same actual action and token
	rig.paint(0.02, shown, 0.0, false)
	var corrected := float(rig.anim.current_animation_position)
	_check(is_equal_approx(rig.pose_age, 0.29) and corrected > stale + 0.06, "the latest frozen field corrects an earlier local timeout within the same imported windup")
	rig.paint(0.35, shown, 0.0, false)
	_check(is_zero_approx(rig.anim.speed_scale) and is_equal_approx(rig.anim.current_animation_position, corrected), "repeating the corrected frozen field neither spends nor restarts its clip")

func _test_a_mount(rig: Node3D, id: String) -> void:
	var skeleton: Skeleton3D = _skeleton(rig.skin)
	_check(skeleton != null and skeleton.get_bone_count() >= 21, "%s: functional deformation skeleton" % id)
	if skeleton == null:
		return
	var root_idx: int = _bone(skeleton, "root")
	var rival: int = _bone(skeleton, "foot_l")
	_check(root_idx >= 0 and rival >= 0, id + ": meter-scale root and a real planted foot")

func _measure_starter_movement() -> void:
	host.setup({0:{"boss":"vulkan"},1:{"boss":"mortis"}}, true, 0)
	host.set_active(true)
	guest.setup({0:{"boss":"vulkan"},1:{"boss":"mortis"}}, false, 1)
	guest.set_active(true)
	guest.apply_snapshot(host.snapshot())
	var p: Dictionary = host.players[0]
	var rig: Node3D = p.rig
	var skel: Skeleton3D = _skeleton(rig.skin)
	if skel == null:
		return
	var idx: int = _bone(skel, "foot_l")
	if idx < 0:
		return
	var base: Vector3 = p.pos
	var foot_positions: Array[Vector3] = []
	var forward_seconds: int = 0
	var repeats: int = 0
	var cursor: float = 0.0
	for count: int in range(152):
		if count % 3 == 0:
			_send(Vector2(0.0, 0.86))
		await _frames(1)
		if str(rig.anim.current_animation) == "run":
			forward_seconds += 1
			var now: float = rig.anim.current_animation_position
			if now < cursor - 0.24:
				repeats += 1
			cursor = now
			if count > 20:
				foot_positions.append(skel.global_transform * skel.get_bone_global_pose(idx).origin)
	_check(Vector3(p.pos).distance_to(base) > 12.0 and forward_seconds > 115 and repeats > 1, "engine-authoritative movement plays several real run loops")
	var lowest: float = 100.0
	var highest: float = -1.0
	for foot: Vector3 in foot_positions:
		lowest = minf(lowest, foot.y)
		highest = maxf(highest, foot.y)
	var stances: int = 0
	var locked: int = 0
	for i: int in range(1, foot_positions.size()):
		if foot_positions[i - 1].y <= lowest + 0.040 and foot_positions[i].y <= lowest + 0.040:
			stances += 1
			if absf(foot_positions[i].z - foot_positions[i - 1].z) < 0.075:
				locked += 1
	_check(highest - lowest > 0.16 and stances >= 6 and locked >= int(stances * 0.58), "stance foot stays in world while body runs")
	_send()
	await _frames(42)
	_check(float(p.speed) < 0.10 and str(rig.anim.current_animation) == "idle", "stop actually blends into idle; actor does not skate")
	var enemy := Practice.new()
	room.add_child(enemy)
	enemy.global_position = Vector3(p.pos) + Vector3(0,0,4.35)
	enemy.add_to_group("combat_enemy")
	var actual: Array[float] = []
	host.combat_event.connect(func(e: Dictionary) -> void:
		if str(e.kind) == "hit" and int(e.seat) == 0:
			actual.append(float(rig.anim.current_animation_position))
	)
	_send(Vector2.ZERO, 1)
	await _frames(58)
	var marker: float = float(timing.get("vulkan", {}).get("attack_1", 0.36))
	_check(enemy.hits == 1 and not actual.is_empty() and absf(actual[0] - marker) <= 0.17,
		"rendered first sword contact vs true damage event; actual=%s, desired=%.3f" % [actual, marker])
	print("Real rig trace: %d looping run frames, %d wraps, %d/%d quiet stance pairs; sword contact %s / authored %.2f sec." %
		[forward_seconds, repeats, locked, stances, actual, marker])

func _check_preview() -> void:
	var own: Dictionary = guest.players.get(1, {})
	if own.is_empty():
		guest.setup({0:{"boss":"vulkan"},1:{"boss":"mortis"}}, false, 1)
		own = guest.players[1]
	guest.sample_seq = 14
	own.input_seq = 11
	var start: Vector3 = own.pos
	var lead: Vector3 = guest._preview_position(own, Vector2(1.0, 0.0))
	_check(start.distance_to(lead) > 0.30 and start.distance_to(lead) <= 0.672 and Vector3(guest.boss_stats(1).pos) == start,
		"guest has short visual lead but authoritative position is unchanged")
	var obstacle: StaticBody3D = _block(guest.get_parent(), start + Vector3(0.36,1.0,0.0), Vector3(0.13,2.0,4.0))
	await _frames(3)
	var capped: Vector3 = guest._preview_position(own, Vector2(1.0, 0.0))
	_check(capped == start, "guest prediction never shortcuts a wall")
	obstacle.queue_free()
	var other_yaw: float = host.camera_yaw
	guest.camera_yaw = 0.83
	guest._update_camera(1.0 / 60.0)
	_check(is_equal_approx(host.camera_yaw, other_yaw) and not is_equal_approx(guest.camera_yaw, host.camera_yaw), "the two clients keep independent cameras")

func _bone(skeleton: Skeleton3D, name: String) -> int:
	for index: int in range(skeleton.get_bone_count()):
		if str(skeleton.get_bone_name(index)).to_lower().replace(".", "_") == name:
			return index
	return -1

func _skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var result: Skeleton3D = _skeleton(child)
		if result != null:
			return result
	return null

func _block(parent: Node3D, at: Vector3, s: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = s
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	parent.add_child(body)
	body.global_position = at
	return body

func _send(move: Vector2 = Vector2.ZERO, primary: int = 0) -> void:
	input_m += 1
	host.handle_input(0, {"seq": input_m, "move": move, "yaw": 0.0, "pitch": 0.0, "held": 0, "primary": primary})

func _frames(frames: int) -> void:
	for i: int in range(frames):
		await physics_frame

func _check(value: bool, label: String) -> void:
	checked += 1
	if not value:
		failures += 1
		push_error(label)
