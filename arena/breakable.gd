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
	max_hp = 132.0 if kind == "column" else (78.0 if kind == "crate" else 94.0)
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
