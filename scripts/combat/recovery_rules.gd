extends RefCounted
## The break is a safety net, not a better alternative to a four-second combat rescue.
const PARTNER_FRACTION := .38
const BREAK_HEAL := .15

# Shared wire values, sent only while a boss is on the ground. Keep the HUD
# descriptive: a proximity check alone cannot promise a rescue through a wall.
enum Aid { NONE, TOO_FAR, OTHER_LEVEL, COVER, HIT, DASH, READY }

static func range_gate(helper: Vector3, fallen: Vector3, helper_scale: float, fallen_scale: float) -> int:
	var gap := helper - fallen
	var reach := 4.8 + maxf(helper_scale, fallen_scale) * 0.7
	if Vector2(gap.x, gap.z).length_squared() > reach * reach:
		return Aid.TOO_FAR
	if absf(gap.y) > 2.5:
		return Aid.OTHER_LEVEL
	return Aid.READY

static func unattended_fraction(difficulty: int) -> float:
	return .25 if difficulty >= 4 else .31

static func shares_break_heal(difficulty: int) -> bool:
	return difficulty <= 2
