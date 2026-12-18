extends RefCounted
## Keep the signature 24% execute on ordinary combatants, including elites.
## Hard legends still reward an opportunistic bite. Its damage now depends on
## the player's attack rather than multiplying the target's health pool.

const LEGEND_POWER := 1.80

static func flat_threshold(phase: int) -> float:
	return 39.0 + 20.0 * (clampi(phase, 1, 3) - 1)

static func in_finish_window(hp: float, maximum: float, phase: int) -> bool:
	return hp <= flat_threshold(phase) or hp / maxf(1.0, maximum) <= 0.24

static func bite_power(hp: float, power: float, phase: int, finisher: bool, legend: bool, difficulty: int) -> float:
	if not finisher:
		return power * 0.57
	var ordinary := maxf(hp + 3.0, power)
	if not legend or difficulty <= 2 or hp <= flat_threshold(phase):
		return ordinary
	# Earned attack, emergency form, crits and partner marks still matter; the
	# normal hit path handles those bonuses, phase gates, wards and real healing.
	return minf(ordinary, maxf(flat_threshold(phase) + 3.0, power * LEGEND_POWER))
