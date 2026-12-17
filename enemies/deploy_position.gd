extends RefCounted
## One authority resolves a spell's footprint once, before announcing that spot.
## Searches only game geometry (static world bit 1), never body contact or damage.
const Pattern = preload("res://enemies/attack_pattern.gd")


static func find_open(world: World3D, desired: Vector3, clearance: float,
		reserved: Array[Vector3] = [], people: Array[Vector3] = [], try_gates: bool = false) -> Variant:
	if not desired.is_finite():
		return null
	var shape := SphereShape3D.new()
	shape.radius = clampf(clearance, 0.35, 1.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var facing := atan2(desired.x, desired.z)
	for distance: float in [0.0, 0.82, 1.63, 2.48, 3.75]:
		for step in (1 if distance <= 0.0 else 8):
			var angle: float = facing + float(step) * TAU / 8.0
			var point := Pattern.ground(desired + Vector3(sin(angle), 0, cos(angle)) * distance)
			if _is_open(world, query, point, shape.radius, reserved, people):
				return point
	if try_gates:
		# Ring gates are actual floor positions. This exceptional fallback is also
		# settled before showing the warning, not a post-telegraph teleport.
		for step in 8:
			var angle: float = float(posmod(roundi(facing * 8.0 / TAU) + step, 8)) * TAU / 8.0
			var point := Vector3(sin(angle), 0, cos(angle)) * 26.0
			if _is_open(world, query, point, shape.radius, reserved, people):
				return point
	return null


static func _is_open(world: World3D, query: PhysicsShapeQueryParameters3D, point: Vector3,
		clearance: float, reserved: Array[Vector3], people: Array[Vector3]) -> bool:
	for taken: Vector3 in reserved:
		if taken.distance_squared_to(point) < pow(clearance + 0.78, 2.0):
			return false
	for hero: Vector3 in people:
		if Vector3(hero.x, 0, hero.z).distance_squared_to(point) < pow(clearance + 0.61, 2.0):
			return false
	if world == null:
		return true
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (clearance + 0.06))
	return world.direct_space_state.intersect_shape(query, 1).is_empty()
