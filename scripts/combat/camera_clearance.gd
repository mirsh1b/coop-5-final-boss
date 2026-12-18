extends RefCounted
## A ray keeps the eye centre out of a wall but lets the edge of its picture
## enter narrow pillars. One world-only sweep protects the entire near plane.
var _sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()

func _init() -> void:
	_query.shape = _sphere
	_query.collision_mask = 1
	_query.collide_with_bodies = true
	_query.collide_with_areas = false
	_query.margin = 0.006

static func near_radius(near_distance: float, fov_degrees: float, aspect: float, keep_height: bool) -> float:
	var tangent := tan(deg_to_rad(fov_degrees) * 0.5)
	var ratio := maxf(0.01, aspect) if keep_height else 1.0 / maxf(0.01, aspect)
	return near_distance * sqrt(1.0 + tangent * tangent * (1.0 + ratio * ratio)) + 0.012

func fraction(space: PhysicsDirectSpaceState3D, focus: Vector3, eye: Vector3, padding: float) -> float:
	if space == null or focus.distance_squared_to(eye) < 0.00001:
		return 1.0
	if not is_equal_approx(_sphere.radius, padding):
		_sphere.radius = padding
	_query.transform = Transform3D(Basis.IDENTITY, focus)
	_query.motion = eye - focus
	var hit := space.cast_motion(_query)
	return clampf(hit[0], 0.0, 1.0) if hit.size() == 2 else 1.0
