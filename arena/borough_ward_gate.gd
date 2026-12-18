extends Node3D
## A lamp or the connected shutter can be hit. They are NOT separate network
## entities: a single existing breakable id owns the entire arcade opening.
const Ironwork := preload("res://arena/borough_ironwork.gd")
const COUNTER := preload("res://assets/models/arena/astral_borough/book_counter.glb")
const HALF_WIDTH := 1.94
const DEPTH := .36
var opened := false
var _panel: Node3D
var _barrier: StaticBody3D
var _shape: CollisionShape3D

func _ready() -> void:
	for side: int in [-1, 1]:
		var at := Vector3(side * 2.67, 0, 0)
		var counter := COUNTER.instantiate() as Node3D
		counter.name = "ShopEast" if side > 0 else "ShopWest"
		counter.position = at
		counter.scale = Vector3(1.01, 1.02, 1.50)
		if side < 0: counter.rotation.y = PI
		add_child(counter)
		_box_body("StallEast" if side > 0 else "StallWest", at, Vector3(1.39, 1.12, 1.57))
	_barrier = _box_body("ShutterBody", Vector3.ZERO, Vector3(HALF_WIDTH * 2.0, 1.45, DEPTH))
	_shape = _barrier.get_child(0) as CollisionShape3D
	_panel = Ironwork.new()
	_panel.name = "Shutters"
	add_child(_panel)

func _box_body(title: String, base: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = base
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collision := CollisionShape3D.new()
	collision.position.y = dimensions.y * .5
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

func set_open(value: bool) -> void:
	if opened == value: return
	opened = value
	if not is_instance_valid(_barrier): return
	# The causal snapshot already contains the result, so even a new client gets
	# the final shape, never an old blocking collider behind an open doorway.
	_shape.set_deferred("disabled", opened)
	_barrier.set_deferred("collision_layer", 0 if opened else 1)
	_panel.visible = not opened

func touches(point: Vector3, radius: float) -> bool:
	# Only the actual shutter counts, not its surrounding fixed shop counters.
	var local := to_local(point)
	var dx := maxf(0.0, absf(local.x) - HALF_WIDTH)
	var dz := maxf(0.0, absf(local.z) - DEPTH * .5)
	return dx * dx + dz * dz <= radius * radius
