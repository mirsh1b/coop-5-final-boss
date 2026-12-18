extends Node3D
## Animation root lives below the collision body. Clips never drive the simulation.

const Kits = preload("res://scripts/combat/combat_kits.gd")
const Regalia = preload("res://scripts/combat/local_regalia.gd")
const MODEL_DIR: String = "res://assets/models/bosses/%s/%s.glb"
const LOOPING: Array[String] = ["idle", "walk", "run"]
const BATTLE_CLOCK_POSES := ["attack_1", "attack_2", "attack_3", "special", "cast", "ultimate", "transform", "dash", "jump"]
const RELEASE_MARKERS := {"attack_1": 0.51, "attack_2": 0.53, "attack_3": 0.57, "special": 0.58, "cast": 0.66, "ultimate": 0.62}
const TIMING_DATA: String = "res://assets/actors/animation_timing.json"
const ATTACHMENTS: Array[String] = ["Hand_R", "Hand_L", "Cast", "Head", "FX_Chest"]
var hero: String = "vulkan"
var accent: Color
var skin: Node3D
var anim: AnimationPlayer
var is_evolved: bool = false
var skin_tier: int = 0
var apex_asset: String = ""
var pose: String = ""
var scale_goal: float = 1.0
var phase: float = 0.0
var pose_age: float = 0.0
var _holding_action := false
var impact_time: float = 0.0
var move_mix: float = 0.0
var initial_scale: bool = true
var last_attempted_clip: StringName
var torso: Node3D
var head: Node3D
var hands: Array[Node3D] = []
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var boots: Array[Node3D] = []
var cape: Node3D
var shadow: MeshInstance3D
var materials: Dictionary = {}
var model_paths: Dictionary = {}
var staged_paths: Dictionary = {}
var prepared_models: Dictionary = {}
var attachment_nodes: Dictionary = {}
var variant_cache: Dictionary = {}
var last_pose_token: int = -1
var replay_animation: bool = false
var halo: MeshInstance3D
var rescue: Label3D
var skeleton: Skeleton3D
var feet: Array[int] = []
var foot_rest: Array[float] = []
var halo_time: float = 0.0
var _local_trim := Regalia.ORIGINAL
static var _timing_cache: Dictionary = {}
static var _timing_checked: bool = false

func configure(actor: String, data: Dictionary = {}) -> void:
	hero = actor
	accent = Color.from_string(str(data.get("accent_color", data.get("color", ""))), Kits.character(hero)["color"])
	model_paths = data
	# Only this seat's winning variants are decoded, while the room is still
	# awaiting both loaded worlds. Transforming never has to decode a big GLB.
	staged_paths.clear()
	prepared_models.clear()
	for tier: int in range(3):
		var asset: String = _model_path(tier)
		staged_paths[tier] = asset
		if not asset.is_empty() and not prepared_models.has(asset):
			var scene: PackedScene = load(asset) as PackedScene
			if scene != null:
				prepared_models[asset] = scene
	apex_asset = str(staged_paths.get(2, ""))
	if not is_instance_valid(skin):
		_load_skin(0)
	if not is_instance_valid(shadow):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.015, 0.02, 0.035, 0.27)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.34
		mesh.bottom_radius = 1.34
		mesh.height = 0.017
		mesh.radial_segments = 24
		shadow = MeshInstance3D.new()
		shadow.mesh = mesh
		shadow.material_override = m
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		shadow.position.y = 0.028
	if DisplayServer.get_name() != "headless" and not is_instance_valid(halo):
		_make_aura()
		_make_rescue_mark()

func paint(delta: float, player: Dictionary, visual_speed: float, battle_clock_running: bool = true) -> void:
	var permanent: int = int(player.get("evolution", 0))
	var evolve: bool = int(player.get("phase", 1)) >= 2 or permanent > 0
	var wanted: int = 2 if permanent >= 2 and not apex_asset.is_empty() else (1 if evolve else 0)
	if wanted != skin_tier:
		_load_skin(wanted)
	scale_goal = float(player.get("scale", 1.0))
	if initial_scale:
		scale = Vector3.ONE * scale_goal
		initial_scale = false
	else:
		scale = scale.lerp(Vector3.ONE * scale_goal, 1.0 - exp(-6.5 * delta))
	var next_pose: String = str(player.get("pose", "idle"))
	var token: int = int(player.get("pose_token", 0))
	var held := not battle_clock_running and next_pose in BATTLE_CLOCK_POSES
	var field_age := maxf(0.0, float(player.get("pose_age", 0.0)))
	# A local timeout can hold an earlier sample of the very same windup.
	# Correct once when the real frozen field arrives; repeated copies must
	# neither spend nor restart the animation. Idle/death still present.
	var corrected_hold := held and (not _holding_action or (player.has("pose_age") and not is_equal_approx(field_age, pose_age)))
	if next_pose != pose or token != last_pose_token or corrected_hold:
		replay_animation = pose == next_pose and token != last_pose_token
		pose = next_pose
		last_pose_token = token
		pose_age = field_age if next_pose not in LOOPING else 0.0
		last_attempted_clip = &""
	_holding_action = held
	var action_delta := 0.0 if held else delta
	pose_age += action_delta
	impact_time = maxf(0.0, impact_time - delta)
	var speed_ratio: float = visual_speed / maxf(0.70, scale.x)
	if anim != null:
		_play_clip(speed_ratio, float(player.get("pose_impact", -1.0)), float(player.get("pose_duration", 0.0)))
		if held:
			anim.speed_scale = 0.0
	elif torso != null:
		_procedural_pose(action_delta, speed_ratio)
	_update_aura(delta, player)
	_update_rescue_mark(player)

func set_local_regalia(requested: String) -> void:
	var safe := Regalia.SILVER if requested == Regalia.SILVER else Regalia.ORIGINAL
	if _local_trim == safe:
		return
	_local_trim = safe
	for recorded: Dictionary in variant_cache.values():
		Regalia.apply_to(recorded.get("skin") as Node3D, _local_trim)

func flash() -> void:
	impact_time = 0.28

func socket_position(key: String, fallback: Vector3) -> Vector3:
	var socket: Node3D = attachment_nodes.get(key)
	if is_instance_valid(socket):
		var point: Vector3 = socket.global_position
		if point.is_finite():
			return point
	return fallback

func _model_path(tier: int) -> String:
	var qualifier: String = ["base", "evolved", "apex"][clampi(tier, 0, 2)]
	var located: String = MODEL_DIR % [hero, qualifier]
	var suffix: String = ["", "_evo", "_apex"][clampi(tier, 0, 2)]
	var external: String = "res://assets/actors/%s%s.glb" % [hero, suffix]
	var property: String = ["model", "evolved_model", "apex_model"][clampi(tier, 0, 2)]
	var hint: String = str(model_paths.get(property, external))
	for candidate: String in [hint, located, external]:
		if candidate.begins_with("res://assets/") and ResourceLoader.exists(candidate, "PackedScene"):
			return candidate
	return ""

func _load_skin(tier: int) -> void:
	if is_instance_valid(skin):
		skin.hide()
		skin.process_mode = Node.PROCESS_MODE_DISABLED
	skin_tier = tier
	is_evolved = tier > 0
	last_attempted_clip = &""
	if variant_cache.has(tier):
		var saved: Dictionary = variant_cache[tier]
		skin = saved.skin
		anim = saved.anim
		torso = saved.torso
		head = saved.head
		cape = saved.cape
		hands = saved.hands
		thighs = saved.thighs
		shins = saved.shins
		boots = saved.boots
		attachment_nodes = saved.attachments
		skeleton = saved.skeleton
		feet = saved.feet
		foot_rest = saved.foot_rest
		skin.show()
		skin.process_mode = Node.PROCESS_MODE_INHERIT
		return
	anim = null
	torso = null
	head = null
	cape = null
	hands = []
	thighs = []
	shins = []
	boots = []
	attachment_nodes = {}
	skeleton = null
	feet = []
	foot_rest = []
	skin = Node3D.new()
	skin.name = ["Rig", "AscendedRig", "ApexRig"][clampi(tier, 0, 2)]
	add_child(skin)
	var selected: String = apex_asset if tier == 2 else str(staged_paths.get(tier, ""))
	if tier == 1 and selected.is_empty():
		selected = str(staged_paths.get(0, ""))
	if not selected.is_empty():
		var resource: PackedScene = prepared_models.get(selected)
		if resource != null:
			var instance := resource.instantiate() as Node3D
			if instance != null:
				skin.add_child(instance)
				anim = _find_animation(instance)
				if anim != null:
					_set_loop_modes()
					_collect_foot_bones(instance)
					for key: String in ATTACHMENTS:
						var socket := instance.find_child(key, true, false) as Node3D
						if socket != null:
							attachment_nodes[key] = socket
				else:
					skin.remove_child(instance)
					instance.queue_free()
	if anim == null:
		if tier == 2:
			# No blank replacement if an optional Apex file is corrupt or not an animated actor.
			apex_asset = ""
			var unusable: Node3D = skin
			_load_skin(1)
			remove_child(unusable)
			unusable.queue_free()
			return
		_build_fallback(tier > 0)
	elif _local_trim != Regalia.ORIGINAL:
		Regalia.apply_to(skin, _local_trim)
	variant_cache[tier] = {"skin": skin, "anim": anim, "torso": torso, "head": head, "cape": cape,
		"hands": hands, "thighs": thighs, "shins": shins, "boots": boots, "attachments": attachment_nodes,
		"skeleton": skeleton, "feet": feet, "foot_rest": foot_rest}

func _collect_foot_bones(model: Node3D) -> void:
	var found: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	skeleton = found[0] as Skeleton3D
	for index: int in range(skeleton.get_bone_count()):
		var id: String = skeleton.get_bone_name(index).to_lower()
		if id.contains("foot") or id.contains("paw") or (hero == "glups" and id in ["foot", "pad"]):
			feet.append(index)
			var anchor: Transform3D = skeleton.get_bone_global_pose(index)
			foot_rest.append(maxf(0.0, (skeleton.global_transform * anchor.origin).y - global_position.y) / maxf(scale.y, 0.01))
			if feet.size() >= 4:
				break

func foot_points() -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if skeleton == null:
		for index: int in range(boots.size()):
			points.append({"position": boots[index].global_position, "floor": 0.24 * scale.y, "key": index})
		return points
	for index: int in range(feet.size()):
		var bone: Transform3D = skeleton.get_bone_global_pose(feet[index])
		points.append({"position": skeleton.global_transform * bone.origin,
			"floor": (float(foot_rest[index]) + 0.083) * scale.y, "key": index})
	return points

func _set_loop_modes() -> void:
	for name: String in LOOPING:
		var key: StringName = _clip(name)
		if key != &"":
			var clip: Animation = anim.get_animation(key)
			clip.loop_mode = Animation.LOOP_LINEAR

func _find_animation(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found := _find_animation(child)
		if found != null:
			return found
	return null

func _play_clip(speed: float, impact: float, duration: float) -> void:
	var normalized: String = pose
	if normalized == "attack_2" or normalized == "attack_3":
		if not _has_clip(normalized):
			normalized = "attack_1"
	elif normalized == "ultimate" and not _has_clip("ultimate"):
		normalized = "cast"
	elif normalized == "land" and not _has_clip("land"):
		normalized = "idle"
	var actual: StringName = _clip(normalized)
	if actual == &"":
		actual = _clip("cast" if normalized != "idle" else "walk")
	if actual == &"":
		return
	var clip: Animation = anim.get_animation(actual)
	var loop: bool = normalized in LOOPING
	var clip_length: float = maxf(0.05, clip.length)
	var marker: float = _release_time(normalized, clip_length)
	var sync_attack: bool = impact >= 0.03 and marker >= 0.03
	var recovery_at: float = maxf(impact + 0.11, duration)
	if normalized == "walk":
		anim.speed_scale = clampf(speed / _walk_speed("walk_speed", 3.83), 0.21, 1.83)
	elif normalized == "run":
		anim.speed_scale = clampf(speed / _walk_speed("run_speed", 6.98), 0.32, 1.88)
	elif sync_attack:
		var position: float = anim.current_animation_position if anim.is_playing() and anim.current_animation == actual else 0.0
		anim.speed_scale = clampf((marker / impact) if position < marker else ((clip_length - marker) / (recovery_at - impact)), 0.52, 4.30)
	elif normalized in ["dash", "land", "hurt", "transform"] and duration >= 0.08:
		anim.speed_scale = clampf(clip_length / duration, 0.76, 3.8)
	else:
		anim.speed_scale = 1.0
	if last_attempted_clip != actual:
		var same: bool = anim.current_animation == actual
		last_attempted_clip = actual
		anim.play(actual, 0.09 if loop else 0.056)
		if not loop:
			var seek: float = 0.0
			if pose_age > 0.035:
				if sync_attack:
					seek = lerpf(0.0, marker, clampf(pose_age / impact, 0.0, 1.0)) if pose_age < impact else lerpf(marker, clip_length, clampf((pose_age - impact) / (recovery_at - impact), 0, 1))
				else:
					seek = minf(pose_age * anim.speed_scale, clip_length * 0.95)
			if same or replay_animation or seek > 0.0:
				anim.seek(seek, true)
		replay_animation = false

func _walk_speed(key: String, fallback: float) -> float:
	var authored: Dictionary = _timing()
	return clampf(float(authored.get(key, fallback)), 1.0, 12.0)

func _timing() -> Dictionary:
	if not _timing_checked:
		_timing_checked = true
		if FileAccess.file_exists(TIMING_DATA):
			var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMING_DATA))
			if decoded is Dictionary:
				_timing_cache = decoded
	return _timing_cache.get(hero, {})

func _release_time(key: String, length: float) -> float:
	var authored: Dictionary = _timing()
	# Earlier exports lack a marker table, but retain their release fraction.
	var inferred: float = float(RELEASE_MARKERS.get(key, -1.0)) * length
	var seconds: float = float(authored.get(key, inferred))
	return minf(length * 0.91, seconds)

func _clip(key: String) -> StringName:
	if anim == null:
		return &""
	if anim.has_animation(key):
		return StringName(key)
	for clip: StringName in anim.get_animation_list():
		if str(clip).get_slice("/", 1).to_lower() == key or str(clip).to_lower() == key:
			return clip
	return &""

func _has_clip(key: String) -> bool:
	return _clip(key) != &""

func _pigment(color: Color, glow: float = 0.0, metal: float = 0.05) -> StandardMaterial3D:
	var key: String = "%s:%s:%s" % [color, glow, metal]
	if materials.has(key):
		return materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = 0.73 if metal < 0.3 else 0.43
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	materials[key] = m
	return m

func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	joint.position = at
	return joint

func _solid(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, pigment: StandardMaterial3D, shape: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	mesh.material = pigment
	piece.mesh = mesh
	parent.add_child(piece)
	piece.position = at
	piece.scale = shape
	return piece

func _ball(parent: Node3D, at: Vector3, shape: Vector3, m: StandardMaterial3D) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	return _solid(parent, mesh, at, m, shape)

func _box(parent: Node3D, at: Vector3, shape: Vector3, m: StandardMaterial3D) -> MeshInstance3D:
	return _solid(parent, BoxMesh.new(), at, m, shape)

func _cone(parent: Node3D, at: Vector3, length: float, a: float, b: float, m: StandardMaterial3D, sides: int = 7) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = a
	mesh.bottom_radius = b
	mesh.height = length
	mesh.radial_segments = sides
	return _solid(parent, mesh, at, m)

func _build_fallback(evolved: bool) -> void:
	var mortis: bool = hero == "mortis"
	var stone: bool = hero == "gromm"
	var slime: bool = hero == "glups"
	var storm: bool = hero == "zevron"
	var dragon: bool = hero == "drakar"
	var armor := _pigment(Color("#302b59") if mortis or storm else (Color("#60516a") if stone else (Color("#28492b") if slime else Color("#582532"))), 0.0, 0.56)
	var dark := _pigment(Color("#151529"), 0.0, 0.23)
	var trim := _pigment(Color("#8cb3a4") if mortis else Color("#c9884a"), 0.0, 0.53)
	var bright := _pigment(accent, 2.9 if evolved else 1.24, 0.13)
	var crown := _pigment(accent.lightened(0.46), 0.37, 0.65)
	var mask := _pigment(Color("#d7d5ab") if mortis else Color("#1f182e"), 0.0, 0.18)
	var shoulder: float = 1.04 if mortis else (1.49 if stone else 1.23)
	torso = _joint(skin, Vector3(0.0, 2.1, 0.0))
	if slime:
		_ball(torso, Vector3(0, -0.35, 0), Vector3(1.75, 1.55, 1.2), armor)
		_ball(torso, Vector3(0, -0.4, 0.65), Vector3(1.25, 1.05, 0.68), bright)
	else:
		_cone(torso, Vector3(0.0, 0.66, 0.0), 1.49, shoulder, 0.72, armor, 6)
		_box(torso, Vector3(0.0, 0.26, 0.02), Vector3(1.64, 0.28, 0.85), trim)
		var medallion := _box(torso, Vector3(0.0, 0.92, 0.86), Vector3(0.40, 0.40, 0.11), bright)
		medallion.rotation.z = PI * 0.25
		for i: int in range(-1, 2):
			_box(torso, Vector3(float(i) * 0.38, 0.64 + absf(float(i)) * 0.13, 0.83), Vector3(0.15, 0.12, 0.11), trim)
	if mortis:
		_cone(torso, Vector3(0, -0.74, 0), 2.11, 0.58, 1.11, armor, 7)
		var silk := _box(torso, Vector3(0, -0.82, 0.77), Vector3(0.40, 1.33, 0.09), bright)
		silk.rotation.x = -0.16
	cape = _joint(torso, Vector3(0, 1.12, -0.69))
	var mantle := _box(cape, Vector3(0.0, -1.11, -0.34), Vector3(1.70 if mortis else 1.36, 2.62 if mortis else 1.76, 0.17), armor)
	mantle.rotation.x = 0.23
	if evolved or dragon:
		for sign: float in [-1.0, 1.0]:
			var wing := _joint(cape, Vector3(sign * 0.63, -0.20, 0))
			wing.rotation.z = sign * -0.42
			for row: int in range(3):
				var vane := _cone(wing, Vector3(sign * (0.41 + 0.37 * row), 0.94 - 0.40 * row, -0.58), 1.75 - 0.22 * row, 0.03, 0.30, armor, 5)
				vane.rotation.z = sign * -0.44
				var filigree := _cone(wing, vane.position + Vector3(0, 0.15, -0.02), 1.38 - 0.21 * row, 0.016, 0.062, bright, 4)
				filigree.rotation.z = vane.rotation.z
	head = _joint(torso, Vector3(0, 1.76 if not slime else 0.30, 0.08))
	_ball(head, Vector3(0, 0.37, 0), Vector3(0.63, 0.62, 0.56), mask)
	for sign: float in [-1.0, 1.0]:
		_box(head, Vector3(sign * 0.23, 0.46, 0.51), Vector3(0.29, 0.12, 0.064), bright)
		if mortis or slime or storm:
			_cone(head, Vector3(sign * 0.36, 1.0, 0.01), 0.56, 0.05, 0.18, crown, 5)
		else:
			var horn := _cone(head, Vector3(sign * 0.55, 0.88, -0.06), 0.98, 0.025, 0.24, trim, 6)
			horn.rotation.z = -sign * 0.47
	_cone(head, Vector3(0, 0.76, 0), 0.20, 0.67, 0.63, crown, 8)
	if mortis or slime or storm:
		_cone(head, Vector3(0, 1.07, 0.06), 0.65, 0.025, 0.22, bright, 5)
	for sign: float in [-1.0, 1.0]:
		var arm := _joint(torso, Vector3(sign * (shoulder + 0.04), 1.04, 0))
		hands.append(arm)
		_ball(arm, Vector3.ZERO, Vector3(0.64, 0.47, 0.58) if not mortis else Vector3(0.48, 0.39, 0.43), trim)
		_cone(arm, Vector3(0, -0.50, 0), 1.05, 0.39, 0.27, armor, 6)
		_box(arm, Vector3(0, -0.91, 0.10), Vector3(0.55, 0.40, 0.48), trim)
		_ball(arm, Vector3(0, -1.12, 0.09), Vector3(0.30, 0.34, 0.30), mask)
		var thigh := _joint(skin, Vector3(sign * 0.54, 2.00, 0))
		thighs.append(thigh)
		_cone(thigh, Vector3(0, -0.47, 0), 0.94, 0.43, 0.36, armor, 7)
		var shin := _joint(thigh, Vector3(0, -0.91, 0))
		shins.append(shin)
		_cone(shin, Vector3(0, -0.41, 0), 0.82, 0.34, 0.31, dark, 7)
		_box(shin, Vector3(0, -0.20, 0.23), Vector3(0.50, 0.59, 0.17), trim)
		var boot := _joint(shin, Vector3(0, -0.88, 0))
		boots.append(boot)
		_box(boot, Vector3(0, -0.09, 0.17), Vector3(0.69, 0.24, 0.88), armor)
	var held := _joint(hands[1], Vector3(0, -1.20, 0.25))
	if mortis or storm:
		held.rotation.x = 0.15
		_cone(held, Vector3(0, 0.82, 0), 4.03, 0.081, 0.105, trim, 6)
		_ball(held, Vector3(0, 3.05, 0), Vector3(0.37, 0.45, 0.37), bright)
		for sign: float in [-1.0, 1.0]:
			var prong := _cone(held, Vector3(sign * 0.45, 3.04, 0), 1.13, 0.01, 0.24, trim, 5)
			prong.rotation.z = sign * -0.22
	elif hero == "vulkan":
		held.rotation.x = -0.18
		_cone(held, Vector3(0, -0.04, 0), 0.72, 0.115, 0.11, dark)
		_box(held, Vector3(0, 0.45, 0), Vector3(0.91, 0.21, 0.18), trim)
		_box(held, Vector3(0, 1.60, 0), Vector3(0.55, 2.06 if not evolved else 3.12, 0.20), trim)
		_box(held, Vector3(0, 1.62, 0.118), Vector3(0.26, 2.13 if not evolved else 3.19, 0.055), bright)
		_cone(held, Vector3(0, 2.92 if not evolved else 3.58, 0), 0.58, 0.0, 0.34, bright, 4)

func _procedural_pose(delta: float, speed: float) -> void:
	var is_walk: bool = pose == "walk" or pose == "run"
	var walking_speed: float = speed if is_walk else 0.0
	move_mix = lerpf(move_mix, clampf(walking_speed / 2.8, 0.0, 1.0), 1.0 - exp(-13.0 * delta))
	phase = fposmod(phase + walking_speed * delta / 3.5, 1.0)
	var tempo: float = phase * TAU
	var live: float = sin(pose_age * 3.0)
	var gesture: float = sin(clampf(pose_age / 0.44, 0.0, 1.0) * PI)
	skin.rotation = Vector3.ZERO
	torso.rotation = Vector3(-0.11 * move_mix, sin(tempo) * 0.075 * move_mix, cos(tempo) * 0.040 * move_mix)
	torso.position.y = 2.10 + 0.08 * absf(sin(tempo)) * move_mix + 0.022 * live * (1.0 - move_mix)
	head.rotation = Vector3(0.035 * live, sin(pose_age * 1.1) * 0.045, 0.0)
	cape.rotation = Vector3(-0.15 * move_mix + 0.09 * sin(pose_age * 3.6), sin(tempo) * 0.08 * move_mix, 0)
	for i: int in range(2):
		var fin: float = fposmod(phase + i * 0.5, 1.0)
		var swing: float = 0.0
		var bend: float = 0.0
		if fin < 0.58:
			swing = lerpf(-0.66, 0.63, fin / 0.58)
			bend = 0.13
		else:
			var up: float = (fin - 0.58) / 0.42
			swing = lerpf(0.63, -0.66, smoothstep(0.0, 1.0, up))
			bend = sin(up * PI) * 0.91
		thighs[i].rotation = Vector3(swing * move_mix, 0, (-1.0 if i == 0 else 1.0) * 0.015)
		shins[i].rotation.x = bend * move_mix
		boots[i].rotation.x = -thighs[i].rotation.x - shins[i].rotation.x
		hands[i].rotation = Vector3(-swing * move_mix * 0.68 + 0.04 * live, 0.0, -0.11 if i == 0 else 0.11)
	if pose.begins_with("attack"):
		var direction: float = -1.0 if pose == "attack_2" else 1.0
		var swing_t: float = clampf(pose_age / 0.41, 0.0, 1.0)
		var rake: float = sin(swing_t * PI) * direction
		torso.rotation.y = 0.67 * rake - 0.18 * direction
		hands[1].rotation.x = -1.55 * gesture
		hands[1].rotation.z = 0.12 + rake * 1.33
		hands[0].rotation.x = -0.68 * gesture
	elif pose in ["cast", "special", "ultimate", "transform", "revive"]:
		var power: float = 1.0 + 0.27 * live
		var raise: float = (1.26 if pose == "transform" or pose == "ultimate" else 0.85) * power
		hands[0].rotation.z = -raise
		hands[1].rotation.z = raise
		hands[0].rotation.x = -0.55
		hands[1].rotation.x = -1.13
		torso.rotation.x = -0.11 * power
		head.rotation.x = -0.14 * power
	elif pose in ["jump", "dash", "land"]:
		torso.rotation.x = -0.38 if pose == "dash" else (0.23 if pose == "land" else -0.23)
		thighs[0].rotation.x = -0.39
		thighs[1].rotation.x = -0.66
		shins[0].rotation.x = 0.79
		shins[1].rotation.x = 0.94
		hands[0].rotation.x = -0.73
		hands[1].rotation.x = 0.64
	elif pose == "hurt":
		torso.rotation.x = -0.36 * gesture
		head.rotation.y = 0.44 * gesture
	elif pose == "death":
		torso.rotation.x = lerpf(0.0, 0.78, smoothstep(0.0, 0.7, pose_age))
		torso.position.y = lerpf(2.1, 1.15, smoothstep(0.0, 0.62, pose_age))
		hands[0].rotation.x = -0.53
		hands[1].rotation.x = -0.66
		thighs[0].rotation.x = -0.58
		thighs[1].rotation.x = -0.77
		shins[0].rotation.x = 1.21
		shins[1].rotation.x = 1.35

func _make_aura() -> void:
	var surf := ImmediateMesh.new()
	surf.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for mark: int in range(13):
		var angle: float = TAU * mark / 13.0
		var outward := Vector3(sin(angle), 0.0, cos(angle))
		var across := Vector3(outward.z, 0.0, -outward.x)
		surf.surface_add_vertex(outward * 1.78 + across * 0.12)
		surf.surface_add_vertex(outward * 2.21)
		surf.surface_add_vertex(outward * 1.78 - across * 0.12)
	surf.surface_end()
	halo = MeshInstance3D.new()
	halo.mesh = surf
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(accent, 0.28)
	halo.material_override = m
	add_child(halo)
	halo.position.y = 0.054
	halo.hide()

func _update_aura(delta: float, player: Dictionary) -> void:
	if not is_instance_valid(halo):
		return
	var phase_value: int = int(player.get("phase", 1))
	var evolve: int = int(player.get("evolution", 0))
	var awakened: bool = bool(player.get("awakened", false))
	var shielding: bool = bool(player.get("invulnerable", float(player.get("inv_until", -1.0)) > float(player.get("visual_time", 0.0))))
	var down: bool = bool(player.get("down", false))
	halo.visible = not down and (shielding or awakened or phase_value > 1 or impact_time > 0.0)
	if halo.visible:
		halo_time += delta
		halo.rotation.y += delta * (0.80 if shielding else 0.29)
		var tone: Color = accent.lightened(0.53) if shielding else accent
		if impact_time > 0.0 and not shielding:
			tone = tone.lerp(Color("#ffe0c6"), impact_time * 2.3)
		var c: float = (0.71 if shielding else (0.43 if phase_value == 3 or evolve == 2 else (0.26 if phase_value == 2 else 0.16)))
		(halo.material_override as StandardMaterial3D).albedo_color = Color(tone, c + 0.09 * sin(halo_time * 4.6))

func _make_rescue_mark() -> void:
	rescue = Label3D.new()
	rescue.name = "ReviveSign"
	rescue.text = "+   F"
	rescue.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rescue.font_size = 64
	rescue.outline_size = 13
	rescue.pixel_size = 0.011
	rescue.modulate = Color("#ffdec2")
	rescue.outline_modulate = Color("#442537")
	rescue.no_depth_test = false
	add_child(rescue)
	rescue.position.y = 3.12
	rescue.hide()

func _update_rescue_mark(p: Dictionary) -> void:
	if not is_instance_valid(rescue):
		return
	rescue.visible = bool(p.get("down", false)) and bool(p.get("show_rescue", false))
	if not rescue.visible:
		return
	var progress: float = clampf(float(p.get("revive_progress", 0.0)), 0.0, 1.0)
	var done: int = clampi(int(progress * 6.0), 0, 6)
	rescue.text = "+   F" if done == 0 else ("+" + "=".repeat(done) + "-".repeat(6 - done))
	rescue.modulate = Color("#ffe9c0").lerp(Color("#a8ffd9"), progress)
