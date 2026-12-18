extends Node3D
## A lamp or the connected shutter can be hit. They are NOT separate network
## entities: a single existing breakable id owns the entire arcade opening.
const Ironwork := preload("res://arena/borough_ironwork.gd")
const COUNTER := preload("res://assets/models/arena/astral_borough/book_counter.glb")
# Only these wide linear bodies have authored exterior corners. Other maps and
# ordinary narrow props keep their existing steering/refuge behavior.
class StreetBody extends StaticBody3D:
	var owner_gate: Node3D
	func arena_chase_detour(from: Vector3, to: Vector3, radius: float, key: int) -> PackedVector3Array:
		# Ignore the last deferred physics callback from a shutter which just opened.
		if name == &"ShutterBody" and bool(owner_gate.get("opened")): return PackedVector3Array()
		return owner_gate.call("street_corners", from, to, radius, key)
	func arena_detour_revision() -> int: return 1 if bool(owner_gate.get("opened")) else 0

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
	var body := StreetBody.new()
	body.owner_gate = self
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

func street_corners(from: Vector3, to: Vector3, radius: float, key: int) -> PackedVector3Array:
	var answer := PackedVector3Array()
	var a := to_local(from)
	var b := to_local(to)
	if not a.is_finite() or not b.is_finite(): return answer
	# A player on the same side needs no prescribed detour. The fallback stays purely
	# local: fixed, physically clear corner pairs outside this pair of counters.
	var sign_z := -1.0 if a.z < 0.0 else 1.0
	if b.z*sign_z >= -.50: return answer
	var margin := clampf(radius,.20,1.35) + .36
	var width := 3.40 + margin
	var depth := .81 + margin
	var options := PackedFloat32Array([-width,width]) if key%2==0 else PackedFloat32Array([width,-width])
	if opened: options.append(0.0)
	var best := INF
	var best_x := width
	for x in options:
		var near := Vector3(x,0,sign_z*depth)
		var far := Vector3(x,0,-sign_z*depth)
		var cost := a.distance_to(near)+b.distance_to(far)
		if cost < best-.0001:
			best = cost
			best_x = x
	# Back away from the protruding book-stall corners before moving sideways.
	# This avoids grazing their enlarged footprint with the golem capsule.
	if absf(a.z) < depth-.14:
		answer.append(to_global(Vector3(a.x,0,sign_z*depth)))
	answer.append(to_global(Vector3(best_x,0,sign_z*depth)))
	answer.append(to_global(Vector3(best_x,0,-sign_z*depth)))
	return answer

func touches(point: Vector3, radius: float) -> bool:
	# Only the actual shutter counts, not its surrounding fixed shop counters.
	var local := to_local(point)
	var dx := maxf(0.0, absf(local.x) - HALF_WIDTH)
	var dz := maxf(0.0, absf(local.z) - DEPTH * .5)
	var dy := maxf(-local.y, maxf(0.0, local.y - 1.45))
	return dx * dx + dy * dy + dz * dz <= radius * radius
