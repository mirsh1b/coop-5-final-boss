extends Node3D
## A compact volcanic stronghold: play stays on XZ at Y=0 in a 32m ring.
signal prop_broken(id: int, point: Vector3, kind: String)
const Breakable = preload("res://arena/breakable.gd")
const SpawnPlan = preload("res://waves/wave_plan.gd")
const Livery = preload("res://arena/encounter_livery.gd")
const RADIUS := 32.0
const SHIP_ART := "res://assets/models/arena/citadel/sky_galleon.glb"
const STARTS := [Vector3(-3, 0, 2), Vector3(3, 0, 2)]
const BUILD_SPOTS: Array[Vector3] = [
	Vector3(-7, 0, -7), Vector3(-7, 0, 7), Vector3(7, 0, -7),
	Vector3(7, 0, 7), Vector3(-10, 0, 0), Vector3(10, 0, 0),
]
const SCENE_PROPS := [
	["column", Vector3(-9, 0, 7)], ["column", Vector3(9, 0, 7)],
	["column", Vector3(-9, 0, -8)], ["column", Vector3(9, 0, -8)],
	["column", Vector3(-17, 0, 0)], ["column", Vector3(17, 0, 0)],
	["crate", Vector3(-15, 0, 12)], ["crate", Vector3(14, 0, 12)],
	["crate", Vector3(-13, 0, -14)], ["crate", Vector3(15, 0, -12)],
	["brazier", Vector3(-6, 0, 18)], ["brazier", Vector3(6, 0, -18)],
]
var _props: Dictionary = {}
var _materials: Dictionary = {}
var _authority := true
var _sun: DirectionalLight3D
var _sky: WorldEnvironment
var _ship: Node3D
var _livery: Node3D
var _light_blend := 0.0
var _light_from: Array[Color] = []
var _light_to: Array[Color] = []
var _ship_clock := 0.0
var _milestone: int = 0


func _ready() -> void:
	_make_lighting()
	_make_floor()
	_make_wall()
	_make_importance_marks()
	_make_props()
	_make_ship()
	_make_regional_scenery()
	_livery = Livery.new()
	_livery.name = "EncounterLivery"
	add_child(_livery)
	var initial_stage: int = _milestone
	_milestone = 0
	set_process(false)
	set_encounter(initial_stage)


func arena_id() -> String:
	return "citadel"


func _battle_theme(milestone: int) -> Dictionary:
	return Livery.for_stage(milestone)


func _prop_layout() -> Array:
	return SCENE_PROPS


func _tone(_feature: StringName, fallback: Color) -> Color:
	return fallback


func _tiled_floor_shade(i: int) -> Color:
	return Color.from_hsv(0.71 + float(i % 4) * 0.012, 0.17 + float(i % 7) * 0.021, 0.27 + float(i % 9) * 0.013)


func _make_regional_scenery() -> void:
	pass


func _paint(color: Color, emission: bool = false, unshaded: bool = false) -> StandardMaterial3D:
	var key := color.to_html() + str(emission) + str(unshaded)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.88
		if emission:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.39
		if unshaded:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = mat
	return _materials[key]


func _visual(mesh: Mesh, color: Color, at: Vector3, parent: Node3D = self, bright: bool = false, shadows: bool = true) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.position = at
	model.material_override = _paint(color, bright)
	if not shadows:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model


func _box(size: Vector3, color: Color, at: Vector3, parent: Node3D = self, bright: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _visual(mesh, color, at, parent, bright)


func _column(radius: float, height: float, color: Color, at: Vector3, parent: Node3D = self, top_radius: float = -1.0, sides: int = 8) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0 else top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _visual(mesh, color, at, parent)


func _solid(body_name: String, at: Vector3, shape: Shape3D, yaw: float = 0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	body.rotation.y = yaw
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _make_lighting() -> void:
	_sky = WorldEnvironment.new()
	var env := Environment.new()
	var daylight: Dictionary = _battle_theme(0)
	env.background_mode = Environment.BG_COLOR
	env.background_color = daylight["sky"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = daylight["ambient"]
	env.ambient_light_energy = 0.70
	_sky.environment = env
	add_child(_sky)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-54, -24, 0)
	_sun.light_color = daylight["sun"]
	_sun.light_energy = 1.16
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 48.0
	add_child(_sun)
	for i in 4:
		var a := float(i) * TAU / 4.0 + PI * 0.25
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(sin(a) * 22.5, 4.5, cos(a) * 22.5)
		lamp.omni_range = 13.0
		lamp.light_color = _tone(&"lamp_warm", Color("ff985e")) if i % 2 == 0 else _tone(&"lamp_cool", Color("a9a6ff"))
		lamp.light_energy = 0.91
		add_child(lamp)


func _make_floor() -> void:
	var floor_shape := CylinderShape3D.new()
	floor_shape.radius = RADIUS + 0.6
	floor_shape.height = 0.32
	_solid("CourtyardFloor", Vector3(0, -0.16, 0), floor_shape)
	_column(RADIUS + 0.4, 0.35, _tone(&"bedrock", Color("484358")), Vector3(0, -0.175, 0), self, RADIUS + 0.4, 56)
	_ring(30.2, 31.8, 0.014, _tone(&"floor_rail", Color("674f61")))
	_ring(30.0, 30.18, 0.018, _tone(&"inner_rail", Color("9d655e")))
	_ring(8.2, 8.42, 0.018, _tone(&"middle_line", Color("785663")))
	_ring(3.64, 3.78, 0.018, _tone(&"meeting_line", Color("8d6269")))
	_ring(33.0, 38.6, -0.85, _tone(&"moat", Color("e77a48")), true)
	_ring(38.6, 42.0, -0.95, _tone(&"moat_ledge", Color("90465a")))
	for i in 24:
		var a := float(i) * TAU / 24.0
		var slab := _box(Vector3(0.41, 0.045, 1.66), _tone(&"border_rail", Color("785760")), Vector3(sin(a) * 27.2, 0.009, cos(a) * 27.2))
		slab.rotation.y = a
	var tiles := MultiMesh.new()
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_colors = true
	var stones := BoxMesh.new()
	stones.size = Vector3(2.56, 0.026, 2.56)
	tiles.mesh = stones
	var positions: Array[Vector3] = []
	for ix in range(-10, 11):
		for iz in range(-10, 11):
			var p := Vector3(ix * 2.72, 0.012, iz * 2.72)
			if p.length() < 28.4 and p.length() > 4.16:
				positions.append(p)
	tiles.instance_count = positions.size()
	for i in positions.size():
		tiles.set_instance_transform(i, Transform3D(Basis(), positions[i]))
		tiles.set_instance_color(i, _tiled_floor_shade(i))
	var floor_pattern := MultiMeshInstance3D.new()
	floor_pattern.multimesh = tiles
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.9
	floor_pattern.material_override = paint
	floor_pattern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_pattern)


func _ring(inner: float, outer: float, height: float, color: Color, bright: bool = false) -> void:
	var raw := ImmediateMesh.new()
	var mat := _paint(color, bright)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	raw.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in 56:
		var a := float(i) * TAU / 56.0
		var b := float(i + 1) * TAU / 56.0
		var directions := [Vector3(sin(a), 0, cos(a)), Vector3(sin(b), 0, cos(b))]
		var ai: Vector3 = directions[0] * inner + Vector3.UP * height
		var ao: Vector3 = directions[0] * outer + Vector3.UP * height
		var bi: Vector3 = directions[1] * inner + Vector3.UP * height
		var bo: Vector3 = directions[1] * outer + Vector3.UP * height
		for point: Vector3 in [ai, ao, bo, ai, bo, bi]:
			raw.surface_set_normal(Vector3.UP)
			raw.surface_add_vertex(point)
	raw.surface_end()
	var mark := MeshInstance3D.new()
	mark.mesh = raw
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)


func _make_wall() -> void:
	for i in 32:
		var a := (float(i) + 0.5) * TAU / 32.0
		var dir := Vector3(sin(a), 0, cos(a))
		var wall := BoxShape3D.new()
		wall.size = Vector3(6.54, 7.0, 0.52)
		_solid("Boundary%d" % i, dir * 32.45 + Vector3.UP * 2.4, wall, a)
		if i % 4 != 0 and i % 4 != 3:
			var main := _box(Vector3(6.44, 3.20, 1.52), _tone(&"rampart", Color("524253")), dir * 32.93 + Vector3.UP * 1.48)
			main.rotation.y = a
			for j in [-1, 0, 1]:
				var top := _box(Vector3(1.04, 0.53, 1.64), _tone(&"battlement", Color("745164")), main.position + main.basis.x * j * 2.04 + Vector3.UP * 1.79)
				top.rotation.y = a
	for lane in 8:
		var a := float(lane) * TAU / 8.0
		var dir := Vector3(sin(a), 0, cos(a))
		var tangent := Vector3(dir.z, 0, -dir.x)
		var center: Vector3 = dir * 33.2
		for side in [-1, 1]:
			var at: Vector3 = center + tangent * side * 2.5
			_column(0.79, 4.83, _tone(&"gate_post", Color("685164")), at + Vector3.UP * 2.4, self, 0.63, 6)
			_column(0.98, 0.41, _tone(&"gate_cap", Color("af746d")), at + Vector3.UP * 4.85, self, 0.89, 6)
			_box(Vector3(0.27, 0.87, 0.24), _tone(&"gate_lamp", Color("f69d68")), at + Vector3.UP * 1.67 - dir * 0.84, self, true)
		var top := _box(Vector3(6.07, 0.68, 1.21), _tone(&"gate_lintel", Color("725267")), center + Vector3.UP * 4.90)
		top.rotation.y = a
		var stone := _box(Vector3(0.69, 0.69, 0.13), _tone(&"gate_jewel", Color("d39874")), center - dir * 0.66 + Vector3.UP * 4.61, self, true)
		stone.rotation_degrees = Vector3(0, rad_to_deg(a), 45)


func _make_importance_marks() -> void:
	var markers := Node3D.new()
	markers.name = "Anchors"
	add_child(markers)
	for i in STARTS.size():
		var start := Marker3D.new()
		start.name = "Player" + str(i)
		start.position = STARTS[i]
		markers.add_child(start)
		_column(0.80, 0.024, Color("696480") if i == 0 else Color("537484"), STARTS[i] + Vector3.UP * 0.012, markers, 0.78, 6)
	for lane in 8:
		var gate := Marker3D.new()
		gate.name = "Gate" + str(lane)
		gate.position = SpawnPlan.point_in_lane(lane, 0, 1)
		markers.add_child(gate)
	var places := build_spots()
	for slot in places.size():
		var build := Marker3D.new()
		build.name = "Build" + str(slot)
		build.position = places[slot]
		markers.add_child(build)


func _new_breakable() -> StaticBody3D:
	return Breakable.new()


func _make_props() -> void:
	var group := Node3D.new()
	group.name = "Breakables"
	add_child(group)
	var layout: Array = _prop_layout()
	for i in layout.size():
		var data: Array = layout[i]
		var piece: Variant = _new_breakable()
		piece.setup(i + 1, data[0], data[1], _authority)
		if data.size() > 2:
			piece.rotation.y = float(data[2])
		piece.name = "Prop" + str(i + 1)
		piece.broke.connect(func(id: int, at: Vector3, prop_kind: String) -> void: prop_broken.emit(id, at, prop_kind))
		group.add_child(piece)
		_props[i + 1] = piece


func _make_ship() -> void:
	_ship = Node3D.new()
	_ship.name = "SkyGalleon"
	add_child(_ship)
	if _load_ship_visual():
		_ship.hide()
		return
	var hull := _box(Vector3(2.2, 0.71, 4.4), Color("57394d"), Vector3.ZERO, _ship)
	hull.rotation.z = 0.12
	_box(Vector3(2.4, 0.18, 4.6), Color("a57968"), Vector3(0, 0.40, 0), _ship)
	_box(Vector3(0.12, 2.78, 0.12), Color("815e54"), Vector3(0, 1.58, 0), _ship)
	var sail := _box(Vector3(2.20, 1.62, 0.14), Color("d1a1bc"), Vector3(0, 2.06, -0.08), _ship)
	sail.rotation.z = 0.10
	for side in [-1, 1]:
		_box(Vector3(0.50, 0.16, 1.86), Color("af6a68"), Vector3(side * 1.45, -0.08, 0), _ship)
		_column(0.29, 0.51, Color("e99d5d"), Vector3(side * 0.79, -0.59, 0), _ship, 0.49, 6)
	_ship.hide()


func _load_ship_visual() -> bool:
	if not ResourceLoader.exists(SHIP_ART, "PackedScene"):
		return false
	var packed := ResourceLoader.load(SHIP_ART, "PackedScene") as PackedScene
	if packed == null:
		return false
	var body := packed.instantiate()
	if not body is Node3D:
		body.free()
		return false
	_ship.add_child(body)
	if body is MeshInstance3D:
		(body as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh: Node in body.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true


func _process(delta: float) -> void:
	if _light_blend > 0.0:
		_light_blend = maxf(0.0, _light_blend - delta)
		var t := smoothstep(0.0, 1.0, 1.0 - _light_blend / 0.80)
		_sky.environment.background_color = _light_from[0].lerp(_light_to[0], t)
		_sky.environment.ambient_light_color = _light_from[1].lerp(_light_to[1], t)
		_sun.light_color = _light_from[2].lerp(_light_to[2], t)
	if _ship.visible:
		_ship_clock += delta
		_place_ship()
	elif _light_blend <= 0.0:
		set_process(false)


func _place_ship() -> void:
	var a: float = _ship_clock * 0.22
	_ship.position = Vector3(sin(a) * 25.0, 9.1 + sin(a * 1.2) * 0.68, cos(a) * 25.0)
	_ship.rotation.y = a + PI * 0.5


func set_encounter(milestone: int) -> void:
	var mark: int = milestone if Livery.THEMES.has(milestone) else 0
	if mark == _milestone:
		return
	_milestone = mark
	if _sun == null or _ship == null or _livery == null:
		return
	var theme: Dictionary = _battle_theme(mark)
	_livery.call("set_stage", mark)
	_light_from = [_sky.environment.background_color, _sky.environment.ambient_light_color, _sun.light_color]
	_light_to = [theme["sky"], theme["ambient"], theme["sun"]]
	_light_blend = 0.80
	_ship.visible = mark == 25
	if _ship.visible:
		_ship_clock = TAU * posmod(mark, 8) / 8.0
		_place_ship()
	set_process(true)


func set_host_mode(authority: bool) -> void:
	_authority = authority
	for id in _props:
		_props[id].set_host_mode(authority)


func player_spawn(seat: int) -> Vector3:
	return STARTS[clampi(seat, 0, 1)]


func spawn_at(lane: int, slot: int = 0, count: int = 1) -> Vector3:
	return SpawnPlan.point_in_lane(lane, slot, count)


func build_spots() -> Array[Vector3]:
	return BUILD_SPOTS.duplicate()


func is_clear_ground(point: Vector3, radius: float = 0.68) -> bool:
	if not point.is_finite() or Vector2(point.x, point.z).length() >= RADIUS - maxf(radius, 0.5):
		return false
	if not is_inside_tree():
		return true
	var sphere := SphereShape3D.new()
	sphere.radius = clampf(radius, 0.23, 0.88)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), Vector3(point.x, sphere.radius + 0.17, point.z))
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func recover_spawn_at(point: Vector3, radius: float = 0.68) -> Vector3:
	if not point.is_finite():
		return spawn_at(0)
	var wanted := Vector3(point.x, 0, point.z)
	if is_clear_ground(wanted, radius):
		return wanted
	for ring: float in [1.05, 2.05, 3.4]:
		for i in 8:
			var a := i * TAU / 8.0
			var option := wanted + Vector3(sin(a), 0, cos(a)) * ring
			if is_clear_ground(option, radius):
				return option
	var lane: int = roundi(atan2(wanted.x, wanted.z) / TAU * 8.0)
	return spawn_at(lane)


func damage_at(point: Vector3, radius: float, amount: float) -> Array[int]:
	var changed: Array[int] = []
	if not _authority or not point.is_finite() or not is_finite(radius) or not is_finite(amount) or radius <= 0 or amount <= 0:
		return changed
	var center := Vector3(point.x, 0, point.z)
	for id in _props:
		var piece = _props[id]
		if piece.broken:
			continue
		if piece.position.distance_squared_to(center) <= pow(minf(16, radius) + 0.36, 2) and piece.receive_terrain_hit(amount, point):
			changed.append(int(id))
	return changed


func broken_prop_ids() -> Array[int]:
	var found: Array[int] = []
	for id in _props:
		if _props[id].broken:
			found.append(int(id))
	return found


func apply_broken_props(ids: Array) -> void:
	if _authority:
		return
	for id in _props:
		_props[id].apply_broken(ids.has(id))


func reset_props() -> void:
	for id in _props:
		_props[id].reset_damage()



func impact_terrain(point: Vector3, radius: float, strength: float) -> Array[int]:
	return damage_at(point, radius, strength * 138.0)


func snapshot() -> Dictionary:
	return {"arena_id": arena_id(), "broken_props": broken_prop_ids(), "milestone": _milestone}


func apply_snapshot(state: Dictionary) -> void:
	if _authority or str(state.get("arena_id", arena_id())) != arena_id():
		return
	var ids: Variant = state.get("broken_props", [])
	if ids is Array:
		apply_broken_props(ids)
	set_encounter(int(state.get("milestone", 0)))
