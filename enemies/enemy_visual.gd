extends Node3D
## Cheap, rigged low-poly enemy silhouettes. Gameplay never reads this visual.
const CourtKit = preload("res://enemies/court_kit.gd")
const SkyVanes = preload("res://enemies/sky_vanes.gd")
const ActorAnimator = preload("res://enemies/enemy_animator.gd")
const CAVALRY_ART := "res://assets/models/enemies/details/cavalry_mount.glb"
static var palette: Dictionary = {}
# These keys come from the finite catalogue. Weak references allow a finished
# wave to release its geometry without rebuilding it for every living sibling.
static var _boxes: Dictionary = {}
static var _frustums: Dictionary = {}
var _body: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _motion := 0.0
var _clock := 0.0
var _visual_scale := 1.0
var _stride := 1.8
var _gait := 0.0
var _recovery := 0.0
var _carriage_at := Vector3.ZERO
var _held_prop: Node3D
var _caster := false
var _height := 1.8
var _look := "melee"
# Keep the immutable template while this rig is alive. Instantiation alone does
# not pin a PackedScene in Godot’s resource cache; a formation used to reload
# its .scn for every soldier, even when its neighbours used the same skin.
var _rig_scene: PackedScene
var _outsourced: AnimationPlayer
var _animator: RefCounted
var _court: CourtKit
var _vanes: SkyVanes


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
	var cached: WeakRef = _boxes.get(dims)
	var mesh: BoxMesh = cached.get_ref() as BoxMesh if cached != null else null
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = dims
		_boxes[dims] = weakref(mesh)
	var render := MeshInstance3D.new()
	render.mesh = mesh
	render.position = at
	render.material_override = _mat(tint, bright)
	parent.add_child(render)
	return render


func _point(at: Vector3, radius: float, height: float, tint: Color, parent: Node3D, bright: bool = false, sides: int = 7, pointed: bool = false) -> MeshInstance3D:
	var key := Vector4(radius, height, sides, int(pointed))
	var cached: WeakRef = _frustums.get(key)
	var mesh: CylinderMesh = cached.get_ref() as CylinderMesh if cached != null else null
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.bottom_radius = radius
		mesh.top_radius = 0.0 if pointed else radius * 0.71
		mesh.height = height
		mesh.radial_segments = sides
		mesh.rings = 1
		_frustums[key] = weakref(mesh)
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
	_rig_scene = null
	_animator = null
	_vanes = null
	_court = null
	_height = float(profile["height"])
	_look = str(profile["art"])
	_held_prop = null
	_caster = _look == "staff" or _look == "gear"
	# One full left-to-left cycle, not one footstep. Phase advances only by
	# distance moved; position corrections are not used to drive a free timer.
	_stride = 1.74 if _look == "rider" else 1.92 * _height / 1.80
	_motion = 0.0
	_visual_scale = 1.0
	_gait = 0.0
	_recovery = 0.0
	_body = _joint(self, Vector3.ZERO)
	var appearance := "twins_moon" if kind == "twins" and slot == 1 else kind
	var override_path := "res://assets/models/enemies/" + appearance + ".glb"
	if ResourceLoader.exists(override_path, "PackedScene"):
		var model := load(override_path) as PackedScene
		if model != null:
			var rig := model.instantiate() as Node3D
			if rig != null:
				_body.add_child(rig)
				_outsourced = _find_animation(rig)
				if _outsourced != null:
					_rig_scene = model
					_animator = ActorAnimator.new()
					_animator.call("configure", _outsourced, kind, slot)
					if kind == "general":
						_court = CourtKit.new()
						_court.bind(rig,slot)
					if kind == "dragon_slayer":
						_vanes = SkyVanes.new()
						_vanes.bind(rig)
					_build_rank_badge(elite, gold)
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
		_build_rank_badge(elite, gold)
		return
	if _look == "turret":
		_build_turret(tint, ink, trim)
		_build_rank_badge(elite, gold)
		return
	if _look == "rider":
		_build_mount(tint, ink, trim)
	if _look == "golem":
		_build_golem(h, tint, ink, trim)
		_build_rank_badge(elite, gold)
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
	if _look == "banner" or _caster:
		_held_prop = _joint(_arms[1], Vector3(0, -0.34, 0.16) * scale_height)
		if _look == "banner":
			_held_prop.name = "RallyStandard"
			_box(Vector3(0.055, 1.85, 0.055) * scale_height, Vector3(0.06, 0.52, 0) * scale_height, trim, _held_prop)
			_box(Vector3(0.70, 0.45, 0.063) * scale_height, Vector3(0.35, 1.19, 0) * scale_height, tint, _held_prop, true)
		else:
			_held_prop.name = "CastingFocus"
			_box(Vector3(0.074, 1.06, 0.083) * scale_height, Vector3(0, 0.22, 0) * scale_height, trim, _held_prop)
			_point(Vector3(0, 0.81, 0) * scale_height, 0.14 * scale_height, 0.23 * scale_height, tint, _held_prop, true, 5)
	elif _look == "rider":
		# Only the presentation rig owns the lance. The existing charge
		# footprint, reach, damage and mounted collision body stay unchanged.
		_box(Vector3(0.075, 0.075, 1.36) * h, Vector3(0, -0.26, 0.35) * h, ink, _arms[1])
		var tip := _point(Vector3(0, -0.26, 1.10) * h, 0.115 * h, 0.30 * h, trim, _arms[1], false, 5, true)
		tip.rotation.x = PI * 0.5
		tip.name = "LanceTip"
	elif ranged:
		_box(Vector3(0.084, 0.76, 0.095) * scale_height, Vector3(0, -0.18 * scale_height, 0.31), trim, _arms[1])
		_point(Vector3(0, 0.26 * scale_height, 0.31), 0.12 * scale_height, 0.20 * scale_height, tint, _arms[1], true, 5)
	else:
		_box(Vector3(0.09, 0.66, 0.065) * scale_height, Vector3(0, -0.18 * scale_height, 0.29), trim, _arms[1], royal)
		_box(Vector3(0.22, 0.082, 0.085) * scale_height, Vector3(0, -0.38 * scale_height, 0.29), ink, _arms[1])
	if gold or elite:
		var insignia := _point(Vector3(0, torso, 0.39 * scale_height), 0.075 * scale_height, 0.03 * scale_height, trim, _body, true)
		insignia.rotation.x = PI * 0.5


func _build_rank_badge(elite: bool, gold: bool) -> void:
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
	# One painted body and four rigid hooves. Keep the same four animating
	# pivots if an export is missing this optional original Blender detail.
	if ResourceLoader.exists(CAVALRY_ART, "PackedScene"):
		var scene := load(CAVALRY_ART) as PackedScene
		if scene != null:
			var mount := scene.instantiate() as Node3D
			if mount != null:
				for key: String in ["ForeL", "HindL", "ForeR", "HindR"]:
					var hoof := mount.get_node_or_null(NodePath(key)) as MeshInstance3D
					if hoof != null:
						_legs.append(hoof)
				if _legs.size() == 4 and mount.has_node("HorseShell"):
					_rig_scene = scene
					_body.add_child(mount)
					return
				_legs.clear()
				mount.free()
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
	arm.name = "BoltCarriage"
	_carriage_at = arm.position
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
	lever.name = "ThrowArm"
	_box(Vector3(0.10, 0.14, 1.18) * h, Vector3(0, 0.22 * h, 0.36 * h), trim, lever)
	_arms.append(lever)
	_point(Vector3(0, 0.37 * h, 0.53 * h), 0.16 * h, 0.25 * h, tint, lever, true).name = "SlingCup"


func _find_animation(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var player := _find_animation(child)
		if player:
			return player
	return null


func pose(delta: float, travel: float, windup: float, boss_phase: int, hurt: float, kneeling: bool, dead: bool, winding: bool = false, released: bool = false, supporting: bool = false) -> void:
	if _body == null:
		return
	var dt := maxf(0.0, delta)
	var speed := travel / maxf(0.001, dt)
	var phase_scale: float = 1.0 + clampf(float(boss_phase - 1) * 0.055, 0.0, 0.11)
	if _visual_scale != phase_scale:
		_visual_scale = lerpf(_visual_scale, phase_scale, minf(1.0, dt * 7.0))
		if absf(_visual_scale - phase_scale) < 0.0001:
			_visual_scale = phase_scale
		_body.scale = Vector3.ONE * _visual_scale
	if _animator != null:
		_animator.call("pose", dt, speed, windup, winding, hurt, kneeling, dead, released, boss_phase, supporting)
		if _court != null:
			_court.apply()
		if _vanes != null:
			_vanes.sample(1 if dead or kneeling else boss_phase, dt)
		return
	_clock += dt
	_motion = fmod(_motion + maxf(0, travel) / _stride * TAU, TAU)
	_gait = lerpf(_gait, clampf(speed / 2.1, 0.0, 1.0), minf(1.0, dt * 15.0))
	_recovery = 0.22 if released else maxf(0, _recovery - dt)
	if dead or kneeling or winding:
		_recovery = 0.0
	var recoil := smoothstep(0.0, 0.22, _recovery)
	var draw := smoothstep(0.0, 0.88, windup) if winding else 0.0
	var fall := 1.25 if dead else (0.68 if kneeling else 0.0)
	var bank := minf(0.22, hurt * 0.9)
	if _look == "turret" or _look == "siege":
		# Keep tripod feet/wheels planted. The moving mechanism, not the
		# entire structure, anticipates and absorbs the shot.
		_body.rotation.x = lerpf(_body.rotation.x, fall, minf(1.0, dt * 13.0))
		_body.rotation.z = lerpf(_body.rotation.z, bank * 0.45, minf(1.0, dt * 18.0))
		if _look == "turret":
			_arms[0].position = _carriage_at + Vector3(0, 0, 0.07 * draw - 0.24 * recoil)
			_arms[0].rotation.x = -0.13 * draw - 0.24 * recoil
		else:
			_arms[0].rotation.x = 0.43 * draw - 1.19 * recoil
			for wheel in _wheels:
				wheel.rotate_x(travel / (0.30 * _height / 1.80))
		return

	var step := sin(_motion)
	var bob := absf(step) * 0.052 * _gait + sin(_clock * 2.8) * 0.015
	var lean := -0.14 * draw + 0.10 * recoil
	var mounted := _look == "rider"
	if mounted:
		bob = (1.0 - cos(_motion)) * 0.047 * _gait
		lean = 0.085 * step * _gait + 0.20 * draw + 0.25 * recoil
	elif _caster:
		lean = -0.18 * draw + 0.22 * recoil
	_body.position.y = lerpf(_body.position.y, bob - (0.19 if kneeling else 0.0), minf(1, dt * 14.0))
	_body.rotation.x = lerpf(_body.rotation.x, fall if dead or kneeling else lean, minf(1, dt * 15.0))
	_body.rotation.z = lerpf(_body.rotation.z, bank, minf(1, dt * 18.0))
	for i in _legs.size():
		var cycle := step if i % 2 == 0 else -step
		if mounted:
			# Front legs lead, the second hoof of each pair lands a little
			# later. The rider's weight follows the long, low-slung stride.
			cycle = sin(_motion + (0.33 if i >= 2 else 0.0) + (2.56 if i % 2 else 0.0))
		_legs[i].rotation.x = cycle * (0.73 if mounted else 0.51) * _gait
	for i in _arms.size():
		var arm := _arms[i]
		var swing := 0.0 if winding else (-step if i == 0 else step) * 0.42 * _gait
		var spread := 0.0
		if _caster:
			# Staff hand gathers overhead; the open hand points at the mark.
			swing += (-1.62 * draw + 0.26 * recoil) if i == 1 else (-0.75 * draw - 1.25 * recoil)
			spread = (0.31 if i == 1 else -0.44) * draw
		elif _look == "banner":
			# Hoist the pole vertically rather than swiping it like a sword.
			swing = -1.05 * draw - 0.36 * recoil if i == 1 else swing - 1.35 * draw
			spread = (0.08 if i == 1 else -0.64) * draw
		elif mounted:
			# Bring the lance down from a travelling angle into the line.
			swing = (-0.73 + 0.56 * draw + 0.68 * recoil) if i == 1 else (-0.42 - 0.12 * step * _gait - 0.25 * draw)
		else:
			swing += -(1.30 if i % 2 else 0.57) * draw + (0.43 if i % 2 else -0.17) * recoil
		# Use the progress directly during the action: a held windup has
		# a held arm pose, independent of how fast either peer renders.
		arm.rotation.x = swing if winding or _recovery > 0.0 else lerpf(arm.rotation.x, swing, minf(1, dt * 18.0))
		arm.rotation.z = spread if winding else lerpf(arm.rotation.z, 0.0, minf(1, dt * 18.0))
	if _held_prop != null:
		# Counter-rotate the wrist so the gem/standard clears its owner's
		# head. A strong recoil points the caster's focus downfield.
		_held_prop.rotation.x = -_arms[1].rotation.x * 0.9 + (0.80 * recoil if _caster else 0.0)
