extends RefCounted
## The break is a safety net, not a better alternative to a four-second combat rescue.
const PARTNER_FRACTION := .38
const BREAK_HEAL := .15

static func unattended_fraction(difficulty: int) -> float:
	return .25 if difficulty >= 4 else .31

static func shares_break_heal(difficulty: int) -> bool:
	return difficulty <= 2
