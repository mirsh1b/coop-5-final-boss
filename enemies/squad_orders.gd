extends RefCounted
## Small host-only rules for fantasy NPC cooperation, independent of transport.
const SCREENED := ["archer", "fire_mage", "frost_mage", "healer", "hunter", "siege"]


static func target_bias(kind: String, health: float) -> float:
	var weight := 5.1 if kind in ["hunter", "assassin"] else (3.6 if kind == "berserker" else 1.05)
	return -(1.0 - clampf(health, 0.0, 1.0)) * weight


static func forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


static func is_between(source: Vector3, target: Vector3, at: Vector3, facing: Vector3) -> bool:
	var line: Vector3 = (source - target).slide(Vector3.UP)
	if line.length_squared() < 0.20:
		return false
	var offset: Vector3 = (at - target).slide(Vector3.UP)
	if offset.length_squared() > 8.12:
		return false
	var fraction: float = offset.dot(line) / line.length_squared()
	if fraction < 0.09 or fraction > 0.92 or (offset - line * fraction).length_squared() > 0.53:
		return false
	return facing.dot((line - offset).normalized()) > 0.48


static func curve_around(radial: Vector3, facing: Vector3, distance: float, default_side: float) -> Vector3:
	var left := Vector3(-radial.z, 0, radial.x)
	var how_left: float = (-facing).dot(left)
	var side: float = signf(how_left) if absf(how_left) > 0.07 else default_side
	var tighten: float = clampf((distance - 3.0) * 0.38, -0.66, 0.80)
	return left * 0.93 * side - radial * tighten
