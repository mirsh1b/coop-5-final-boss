extends RefCounted
## An alternate way to qualify a starting move without minting personal mastery.
## Only actual, locally owned, played heroes are passed in. Nothing here is saved,
## replicated or applied to combat stats. Surplus XP on one hero cannot carry all six.

const RULES := {
	10: {"title":"Практика", "wave":5, "heroes_goal":2, "xp_goal":2200, "per_hero":1200},
	25: {"title":"Специализация", "wave":10, "heroes_goal":4, "xp_goal":9000, "per_hero":2400},
}

static func studied(record: Dictionary, wave: int) -> bool:
	return int(record.get("runs", 0)) > 0 and int(record.get("best_wave", 0)) >= wave and int(record.get("xp", 0)) > 0

static func evaluate(owned_records: Dictionary) -> Dictionary:
	var tracks := {}
	for level: int in RULES:
		var track: Dictionary = RULES[level].duplicate()
		var heroes := 0
		var xp := 0
		for record: Dictionary in owned_records.values():
			if studied(record, int(track.wave)):
				heroes += 1
				xp += mini(int(record.xp), int(track.per_hero))
		track["heroes"] = heroes
		track["xp"] = xp
		track["active"] = heroes >= int(track.heroes_goal) and xp >= int(track.xp_goal)
		tracks[level] = track
	return tracks

static func qualifies(tracks: Dictionary, level: int, record: Dictionary) -> bool:
	var track: Dictionary = tracks.get(level, {})
	return bool(track.get("active", false)) and studied(record, int(track.get("wave", 0)))
