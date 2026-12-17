extends StaticBody3D
## A breakable only blocks the world; it is never a combat-enemy target.
signal broke(prop_id: int, point: Vector3, prop_kind: String)

var prop_id: int = 0
var prop_kind: String = "column"
var hp: float = 130.0
var max_hp: float = 130.0
var broken: bool = false
var _host: bool = true
var _intact: Node3D
var _rubble: Node3D
var _collider: CollisionShape3D


func setup(id: int, kind: String, at: Vector3, authority: bool = true) -> void:
	prop_id = id
	prop_kind = kind
	position = at
	_host = authority
	max_hp = float({"column": 132.0, "crate": 78.0, "ice_pillar": 108.0, "ice_cluster": 72.0, "frost_lamp": 90.0}.get(kind, 94.0))
	hp = max_hp


func set_host_mode(value: bool) -> void:
	_host = value


func _ready() -> void:
	add_to_group("arena_breakable")
	collision_layer = 1
	collision_mask = 0
	_intact = Node3D.new()
	_rubble = Node3D.new()
	add_child(_intact)
	add_child(_rubble)
	_collider = CollisionShape3D.new()
	add_child(_collider)
	_build()
	_update()


func _tile(mesh: Mesh, at: Vector3, tint: Color, parent: Node3D, bright: bool = false) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.position = at
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = 0.88
	if bright:
		paint.emission_enabled = true
		paint.emission = tint
		paint.emission_energy_multiplier = 0.48
	model.material_override = paint
	parent.add_child(model)
	return model


func _box(size: Vector3, at: Vector3, tint: Color, parent: Node3D, bright: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _tile(mesh, at, tint, parent, bright)


func _cylinder(radius: float, height: float, at: Vector3, tint: Color, parent: Node3D, top: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return _tile(mesh, at, tint, parent)


func _build() -> void:
	if prop_kind in ["ice_pillar", "ice_cluster", "frost_lamp"]:
		_build_ice()
		return
	var stone := Color("665768")
	var cap := Color("9f6772")
	if prop_kind == "column":
		_cylinder(0.75, 0.29, Vector3(0, 0.145, 0), stone.darkened(0.25), _intact)
		_cylinder(0.54, 2.44, Vector3(0, 1.48, 0), stone, _intact, 0.44)
		_cylinder(0.66, 0.21, Vector3(0, 2.82, 0), cap, _intact)
		_point_rune(Vector3(0, 1.72, 0.495), _intact)
		var collision := CylinderShape3D.new()
		collision.height = 2.94
		collision.radius = 0.61
		_collider.position.y = collision.height * 0.5
		_collider.shape = collision
	elif prop_kind == "crate":
		stone = Color("936246")
		_box(Vector3(1.15, 1.14, 1.06), Vector3(0, 0.57, 0), stone, _intact)
		for side in [-0.39, 0.39]:
			_box(Vector3(0.15, 1.18, 1.10), Vector3(side, 0.59, 0), Color("bb9364"), _intact)
		_box(Vector3(1.15, 0.10, 1.10), Vector3(0, 0.57, 0), Color("594050"), _intact)
		var collision := BoxShape3D.new()
		collision.size = Vector3(1.15, 1.14, 1.06)
		_collider.position.y = collision.size.y * 0.5
		_collider.shape = collision
	else:
		_cylinder(0.48, 1.03, Vector3(0, 0.515, 0), stone, _intact, 0.34)
		_cylinder(0.64, 0.22, Vector3(0, 1.10, 0), cap, _intact)
		_box(Vector3(0.42, 0.43, 0.40), Vector3(0, 1.32, 0), Color("ffc36b"), _intact, true).rotation.y = 0.71
		var collision := CylinderShape3D.new()
		collision.height = 1.3
		collision.radius = 0.55
		_collider.position.y = collision.height * 0.5
		_collider.shape = collision
	_cylinder(0.60, 0.15, Vector3(0, 0.075, 0), stone.darkened(0.28), _rubble)
	for i in 5:
		var a: float = float(i) * TAU / 5.0 + float(prop_id % 7) * 0.23
		var rock := _box(Vector3(0.32, 0.20, 0.16), Vector3(sin(a) * 0.72, 0.12, cos(a) * 0.72), stone, _rubble)
		rock.rotation = Vector3(a * 0.41, a, 0.26)


func _build_ice() -> void:
	var blue := Color("679aaf")
	var glacial := Color("a1c8dc")
	var snow := Color("d5ebee")
	if prop_kind == "ice_pillar":
		_cylinder(0.79, 0.28, Vector3(0, 0.14, 0), Color("486578"), _intact, 0.75)
		_cylinder(0.71, 1.88, Vector3(0, 1.24, 0), blue, _intact, 0.53)
		_cylinder(0.54, 0.82, Vector3(0, 2.58, 0), glacial, _intact, 0.055).rotation.y = 0.19
		for sign_value: float in [-1.0, 1.0]:
			var slab := _box(Vector3(0.15, 0.93, 0.11), Vector3(sign_value * 0.31, 1.08, 0.52), snow, _intact, true)
			slab.rotation.z = sign_value * 0.35
		var collider := CylinderShape3D.new()
		collider.height = 2.70
		collider.radius = 0.71
		_collider.position.y = 1.35
		_collider.shape = collider
	elif prop_kind == "ice_cluster":
		_box(Vector3(1.55, 0.35, 1.14), Vector3(0, 0.18, 0), Color("729eaf"), _intact)
		for i in 3:
			var side: float = (i - 1.0) * 0.43
			_cylinder(0.35, 0.86 + float(i % 2) * 0.32, Vector3(side, 0.62, side * 0.53), glacial if i == 1 else blue, _intact, 0.03).rotation.z = side * 0.41
		var collider := BoxShape3D.new()
		collider.size = Vector3(1.55, 0.88, 1.12)
		_collider.position.y = 0.44
		_collider.shape = collider
	else:
		_cylinder(0.49, 1.24, Vector3(0, 0.62, 0), Color("628391"), _intact, 0.34)
		_box(Vector3(0.43, 0.43, 0.43), Vector3(0, 1.28, 0), Color("abece8"), _intact, true).rotation.y = 0.56
		var collider := CylinderShape3D.new()
		collider.height = 1.38
		collider.radius = 0.52
		_collider.position.y = 0.69
		_collider.shape = collider
	for i in 6:
		var arc: float = TAU * float(i) / 6.0 + float(prop_id % 5) * 0.19
		var point := Vector3(sin(arc) * 0.67, 0.12, cos(arc) * 0.67)
		_cylinder(0.15, 0.24 + float(i % 3) * 0.07, point, glacial if i % 2 == 0 else blue, _rubble, 0.02).rotation = Vector3(0.38, arc, 0.46)


func _point_rune(at: Vector3, parent: Node3D) -> void:
	var rune := _box(Vector3(0.19, 0.19, 0.026), at, Color("e5917c"), parent, true)
	rune.rotation.z = PI / 4.0


func _update() -> void:
	if _intact == null:
		return
	_intact.visible = not broken
	_rubble.visible = broken
	_collider.set_deferred("disabled", broken)
	set_deferred("collision_layer", 0 if broken else 1)


func apply_broken(value: bool) -> void:
	if broken == value:
		return
	broken = value
	hp = 0.0 if value else max_hp
	_update()


func receive_terrain_hit(amount: float, _origin: Vector3 = Vector3.ZERO) -> bool:
	if not _host or broken or not is_finite(amount) or amount <= 0:
		return false
	hp = maxf(0.0, hp - amount)
	if hp > 0.0:
		return false
	apply_broken(true)
	broke.emit(prop_id, global_position, prop_kind)
	return true


func reset_damage() -> void:
	hp = max_hp
	apply_broken(false)
