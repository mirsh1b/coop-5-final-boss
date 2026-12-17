extends Node3D
## Cheap, rigged low-poly enemy silhouettes. Gameplay never reads this visual.
const ActorAnimator = preload("res://enemies/enemy_animator.gd")
static var palette: Dictionary = {}
var _body: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _motion := 0.0
var _clock := 0.0
var _height := 1.8
var _look := "melee"
var _outsourced: AnimationPlayer
var _animator: RefCounted


static func _mat(tint: Color, bright: bool = false) -> StandardMaterial3D:
	var key: String = tint.to_html() + str(bright)
	if not palette.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.85
		if bright:
			mat.emission_enabled = true
			mat.emission = tint
			mat.emission_energy_multiplier = 0.34
		palette[key] = mat
	return palette[key]


func _box(dims: Vector3, at: Vector3, tint: Color, parent: Node3D, bright: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	var render := MeshInstance3D.new()
	render.mesh = mesh
	render.position = at
	render.material_override = _mat(tint, bright)
	parent.add_child(render)
	return render


func _point(at: Vector3, radius: float, height: float, tint: Color, parent: Node3D, bright: bool = false, sides: int = 7) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius * 0.71
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var render := MeshInstance3D.new()
	render.mesh = mesh
	render.position = at
	render.material_override = _mat(tint, bright)
	parent.add_child(render)
	return render


func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	return pivot


func build(kind: String, profile: Dictionary, elite: bool, gold: bool, slot: int = 0) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_legs.clear()
	_arms.clear()
	_wheels.clear()
	_outsourced = null
	_animator = null
	_height = float(profile["height"])
	_look = str(profile["art"])
	_body = _joint(self, Vector3.ZERO)
	var override_path := "res://assets/models/enemies/" + kind + ".glb"
	if ResourceLoader.exists(override_path, "PackedScene"):
		var model := load(override_path) as PackedScene
		if model != null:
			var rig := model.instantiate() as Node3D
			if rig != null:
				_body.add_child(rig)
				_outsourced = _find_animation(rig)
				if _outsourced != null:
					_animator = ActorAnimator.new()
					_animator.call("configure", _outsourced, kind)
					_build_imported_badge(elite, gold)
					return
				_body.remove_child(rig)
				rig.queue_free()
	var tint: Color = profile["color"]
	if kind == "twins" and slot == 1:
		tint = Color("8bb3ef")
	var ink := tint.darkened(0.59)
	var trim := tint.lightened(0.34)
	if gold:
		trim = Color("f7c958")
	var staff := _look in ["staff", "archmage", "gear"]
	var ranged := _look in ["bow", "staff", "archmage", "gear", "dragon_slayer"]
	var royal := _look in ["king", "captain", "paladin", "dragon_slayer", "archmage"]
	var h: float = _height / 1.8
	if _look == "siege":
		_build_siege(h, tint, ink, trim)
		return
	if _look == "turret":
		_build_turret(tint, ink, trim)
		return
	if _look == "rider":
		_build_mount(tint, ink, trim)
	if _look == "golem":
		_build_golem(h, tint, ink, trim)
		return
	var rider_height := 0.66 if _look == "rider" else 0.0
	var scale_height: float = h * (0.76 if _look == "rider" else 1.0)
	var pelvis := 0.70 * scale_height + rider_height
	var torso := 1.03 * scale_height + rider_height
	var eyes := 1.56 * scale_height + rider_height
	_point(Vector3(0, torso, 0), (0.39 if royal else 0.33) * scale_height, 0.62 * scale_height, tint, _body, false, 6)
	_box(Vector3(0.53, 0.12, 0.37) * scale_height, Vector3(0, pelvis + 0.04, 0.02), ink, _body)
	_box(Vector3(0.14, 0.10, 0.035) * scale_height, Vector3(0, pelvis + 0.04, 0.22 * scale_height), trim, _body, elite)
	_point(Vector3(0, eyes, 0), (0.245 if staff else 0.215) * scale_height, 0.37 * scale_height, ink, _body, false, 6)
	_box(Vector3(0.28, 0.047, 0.032) * scale_height, Vector3(0, eyes + 0.016, 0.186 * scale_height), trim, _body, true)
	if staff:
		_point(Vector3(0, eyes + 0.18 * scale_height, 0), 0.22 * scale_height, 0.21 * scale_height, tint, _body)
	if royal or elite:
		_box(Vector3(0.63, 0.63, 0.07) * scale_height, Vector3(0, torso - 0.06, -0.26 * scale_height), ink, _body)
		_point(Vector3(0, eyes + 0.23 * scale_height, 0), 0.21 * scale_height, 0.12 * scale_height, trim, _body, true)
		for i in range(-1, 2):
			_box(Vector3(0.083, 0.12, 0.08) * scale_height, Vector3(i * 0.11 * scale_height, eyes + 0.34 * scale_height, 0.08), trim, _body, true)
	if _look != "rider":
		for i in [-1, 1]:
			var leg := _joint(_body, Vector3(i * 0.16 * scale_height, pelvis, 0))
			_box(Vector3(0.23, 0.53, 0.22) * scale_height, Vector3(0, -0.27 * scale_height, 0), ink, leg)
			_box(Vector3(0.235, 0.14, 0.33) * scale_height, Vector3(0, -0.60 * scale_height, 0.07 * scale_height), tint, leg)
			_legs.append(leg)
	for i in [-1, 1]:
		var arm := _joint(_body, Vector3(i * 0.38 * scale_height, torso + 0.15 * scale_height, 0))
		_box(Vector3(0.20, 0.45, 0.23) * scale_height, Vector3(0, -0.20 * scale_height, 0), ink, arm)
		_point(Vector3(0, -0.01, 0), 0.15 * scale_height, 0.18 * scale_height, trim, arm, elite)
		_arms.append(arm)
	if _look in ["shield", "paladin"]:
		_box(Vector3(0.53, 0.67, 0.14) * scale_height, Vector3(-0.03, -0.28 * scale_height, 0.35 * scale_height), trim, _arms[0])
		_point(Vector3(-0.03, -0.27 * scale_height, 0.46 * scale_height), 0.115 * scale_height, 0.13 * scale_height, ink, _arms[0], true).rotation.x = PI * 0.5
	if _look == "banner":
		_box(Vector3(0.055, 1.85, 0.055) * scale_height, Vector3(0.20, 0.18 * scale_height, 0.19), trim, _arms[1])
		_box(Vector3(0.70, 0.45, 0.063) * scale_height, Vector3(0.49, 0.85 * scale_height, 0.19), tint, _arms[1], true)
	elif ranged:
		_box(Vector3(0.084, 0.76, 0.095) * scale_height, Vector3(0, -0.18 * scale_height, 0.31), trim, _arms[1])
		_point(Vector3(0, 0.26 * scale_height, 0.31), 0.12 * scale_height, 0.20 * scale_height, tint, _arms[1], true, 5)
	else:
		_box(Vector3(0.09, 0.66, 0.065) * scale_height, Vector3(0, -0.18 * scale_height, 0.29), trim, _arms[1], royal)
		_box(Vector3(0.22, 0.082, 0.085) * scale_height, Vector3(0, -0.38 * scale_height, 0.29), ink, _arms[1])
	if gold or elite:
		var insignia := _point(Vector3(0, torso, 0.39 * scale_height), 0.075 * scale_height, 0.03 * scale_height, trim, _body, true)
		insignia.rotation.x = PI * 0.5


func _build_imported_badge(elite: bool, gold: bool) -> void:
	if not elite and not gold:
		return
	var marker := _joint(_body, Vector3(0, _height + 0.32, 0))
	marker.name = "GoldBadge" if gold else "EliteBadge"
	if gold:
		var token := _point(Vector3(0, 0.04, 0), 0.16, 0.12, Color("f7c958"), marker, true, 6)
		token.rotation.x = PI * 0.5
		_box(Vector3(0.065, 0.21, 0.038), Vector3(0, 0.04, 0.083), Color("874829"), marker)
	else:
		for i in [-1, 1]:
			var jewel := _box(Vector3(0.14, 0.14, 0.10), Vector3(i * 0.11, 0, 0), Color("c6a6ee"), marker, true)
			jewel.rotation.z = PI * 0.25


func _build_mount(tint: Color, ink: Color, trim: Color) -> void:
	_box(Vector3(0.68, 0.64, 1.15), Vector3(0, 0.69, 0), ink, _body)
	_box(Vector3(0.40, 0.50, 0.45), Vector3(0, 0.96, 0.61), tint, _body)
	_box(Vector3(0.48, 0.12, 0.61), Vector3(0, 0.99, -0.09), trim, _body)
	for x in [-1, 1]:
		for z in [1, -1]:
			var leg := _joint(_body, Vector3(x * 0.23, 0.65, z * 0.40))
			_box(Vector3(0.14, 0.55, 0.15), Vector3(0, -0.32, 0), tint, leg)
			_legs.append(leg)


func _build_golem(h: float, tint: Color, ink: Color, trim: Color) -> void:
	_box(Vector3(0.91, 0.95, 0.65) * h, Vector3(0, 1.02 * h, 0), tint, _body)
	_box(Vector3(0.55, 0.46, 0.48) * h, Vector3(0, 1.56 * h, 0), ink, _body)
	_box(Vector3(0.38, 0.09, 0.05) * h, Vector3(0, 1.57 * h, 0.25 * h), trim, _body, true)
	for i in [-1, 1]:
		var leg := _joint(_body, Vector3(i * 0.25 * h, 0.66 * h, 0))
		_box(Vector3(0.28, 0.58, 0.31) * h, Vector3(0, -0.31 * h, 0), ink, leg)
		_legs.append(leg)
		var arm := _joint(_body, Vector3(i * 0.58 * h, 1.19 * h, 0))
		_box(Vector3(0.33, 0.60, 0.39) * h, Vector3(0, -0.26 * h, 0), ink, arm)
		_arms.append(arm)


func _build_turret(tint: Color, ink: Color, trim: Color) -> void:
	for i in 3:
		var tripod := _joint(_body, Vector3.ZERO)
		tripod.rotation.y = float(i) * TAU / 3.0
		_box(Vector3(0.21, 0.13, 0.73), Vector3(0, 0.11, 0.28), ink, tripod)
		_point(Vector3(0, 0.145, 0.58), 0.12, 0.11, tint, tripod)
	_point(Vector3(0, 0.34, 0), 0.31, 0.52, tint, _body, false, 6)
	var arm := _joint(_body, Vector3(0, 0.64, 0.035))
	_box(Vector3(0.25, 0.17, 0.57), Vector3(0, 0.06, 0.28), trim, arm)
	_point(Vector3(0, 0.17, 0.08), 0.12, 0.28, Color("80e4c5"), arm, true, 5)
	_arms.append(arm)


func _build_siege(h: float, tint: Color, ink: Color, trim: Color) -> void:
	_box(Vector3(0.91, 0.37, 1.58) * h, Vector3(0, 0.48 * h, 0), tint, _body)
	_box(Vector3(0.64, 0.35, 0.66) * h, Vector3(0, 0.75 * h, -0.31 * h), ink, _body)
	for x in [-1, 1]:
		for z in [-1, 1]:
			var pivot := _joint(_body, Vector3(x * 0.56 * h, 0.32 * h, z * 0.53 * h))
			_point(Vector3.ZERO, 0.30 * h, 0.13 * h, ink, pivot).rotation.z = PI / 2
			_box(Vector3(0.15, 0.08, 0.44) * h, Vector3.ZERO, trim, pivot)
			_wheels.append(pivot)
	var lever := _joint(_body, Vector3(0, 0.71 * h, -0.22 * h))
	_box(Vector3(0.10, 0.14, 1.18) * h, Vector3(0, 0.22 * h, 0.36 * h), trim, lever)
	_arms.append(lever)
	_point(Vector3(0, 1.08 * h, 0.31 * h), 0.16 * h, 0.25 * h, tint, _body, true)


func _find_animation(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var player := _find_animation(child)
		if player:
			return player
	return null


func pose(delta: float, travel: float, windup: float, boss_phase: int, hurt: float, kneeling: bool, dead: bool, winding: bool = false) -> void:
	if _body == null:
		return
	_clock += maxf(0, delta)
	_motion = fmod(_motion + maxf(0, travel) / maxf(0.32, _height * 0.31) * TAU, TAU)
	var moving: float = minf(1.0, travel / maxf(0.001, delta) / 2.1)
	var phase_scale: float = 1.0 + clampf(float(boss_phase - 1) * 0.055, 0.0, 0.11)
	_body.scale = _body.scale.lerp(Vector3.ONE * phase_scale, minf(1, delta * 7.0))
	if _animator != null:
		_animator.call("pose", delta, travel / maxf(0.001, delta), windup, winding, hurt, kneeling, dead)
		return
	var bend := smoothstep(0.0, 1.0, windup)
	var desired_bob: float = absf(sin(_motion)) * 0.06 * moving + sin(_clock * 2.8) * 0.028
	var slump: float = 1.25 if dead else (0.68 if kneeling else bend * -0.14)
	_body.position.y = lerpf(_body.position.y, desired_bob - (0.19 if kneeling else 0.0), minf(1, delta * 14.0))
	_body.rotation.x = lerpf(_body.rotation.x, slump, minf(1, delta * 13.0))
	_body.rotation.z = lerpf(_body.rotation.z, minf(0.22, hurt * 0.9), minf(1, delta * 18.0))
	for i in _legs.size():
		var parity := float((i + int(i >= 2)) % 2)
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, sin(_motion + PI * parity) * 0.70 * moving, minf(1, delta * 19.0))
	for i in _arms.size():
		var swing: float = (sin(_motion + PI * (1.0 - float(i % 2))) * 0.42 * moving) - (bend * (1.30 if i % 2 else 0.57))
		_arms[i].rotation.x = lerpf(_arms[i].rotation.x, swing, minf(1, delta * 18.0))
	for wheel in _wheels:
		wheel.rotate_x(travel / maxf(0.2, _height * 0.19))
