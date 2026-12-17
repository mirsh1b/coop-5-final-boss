extends RefCounted
## Seeded recipes. This file has no scene, clock, or network dependencies.
const LANES := 8
const DIFFICULTIES := {
	"story": {"hp": 0.82, "damage": 0.75, "cap": -2, "extra": 0},
	"normal": {"hp": 1.0, "damage": 1.0, "cap": 0, "extra": 0},
	"hard": {"hp": 1.18, "damage": 1.18, "cap": 2, "extra": 1},
	"nightmare": {"hp": 1.36, "damage": 1.32, "cap": 4, "extra": 1},
}
const ENCOUNTERS := {
	5: ["Артур · капитан", ["captain"], "К воротам подходит капитан"],
	10: ["Элира · архимаг", ["archmage"], "Четыре цвета вспыхивают у ворот"],
	15: ["Близнецы · два знамени", ["twins", "twins"], "Два знамени поднимаются одновременно"],
	20: ["Паладин · сияющий круг", ["paladin"], "За рыцарями движется сияющий круг"],
	25: ["Драконоборец · тень корабля", ["dragon_slayer"], "Над воротами проходит тень корабля"],
	30: ["Король · четыре генерала", ["king", "general", "general", "general", "general"], "Король и четыре генерала выходят на арену"],
}
const CREWS := {
	"levy": ["Щиты и мечи", "swordsman", "swordsman", "swordsman", "shieldbearer"],
	"shooters": ["Отряд лучников", "archer", "swordsman", "archer", "shieldbearer"],
	"shield_line": ["Королевская стража", "shieldbearer", "swordsman", "archer", "swordsman"],
	"embers": ["Круг огня", "fire_mage", "swordsman", "shieldbearer", "archer"],
	"frost": ["Круг инея", "frost_mage", "shieldbearer", "archer", "swordsman"],
	"chapel": ["Отряд с целителем", "healer", "swordsman", "shieldbearer", "archer"],
	"banner": ["Под знаменем", "banner", "shieldbearer", "swordsman", "archer"],
	"gallop": ["Галоп", "rider", "swordsman", "archer", "rider"],
	"iron": ["Железный дозор", "golem", "swordsman", "shieldbearer", "healer"],
	"workshop": ["Цех чудес", "engineer", "shieldbearer", "archer", "swordsman"],
	"engines": ["Осадный караван", "siege", "engineer", "shieldbearer", "swordsman"],
	"hunt": ["Гильдия охотников", "hunter", "hunter", "shieldbearer", "healer"],
	"blink": ["Отряд фокусников", "assassin", "banner", "archer", "berserker"],
	"rabble": ["Упрямый отряд", "berserker", "swordsman", "rider", "shieldbearer"],
}
const CHAPTERS := [
	["levy", "shooters", "levy", "shield_line"],
	["embers", "shooters", "chapel", "frost", "shield_line"],
	["gallop", "banner", "chapel", "frost", "embers", "rabble"],
	["workshop", "iron", "engines", "gallop", "chapel"],
	["hunt", "blink", "banner", "chapel", "iron", "rabble"],
	["engines", "gallop", "hunt", "frost", "blink", "iron", "embers", "chapel"],
]


static func normalize_limit(limit: int) -> int:
	if limit == 5:
		return 5 # Rehearsal for early integration.
	return 30 if limit > 15 else 15


static func normalize_difficulty(value: Variant) -> String:
	if value is int:
		return ["story", "normal", "hard", "nightmare"][clampi(int(value), 1, 4) - 1]
	var key: String = str(value)
	match key:
		"easy", "casual": return "story"
		"veteran": return "hard"
		"legend", "legendary", "mythic": return "nightmare"
	return key if DIFFICULTIES.has(key) else "normal"


static func point_in_lane(lane: int, slot: int, count: int, radius: float = 26.0) -> Vector3:
	var a: float = float(posmod(lane, LANES)) * TAU / float(LANES)
	var outward := Vector3(sin(a), 0, cos(a))
	var lateral := Vector3(outward.z, 0, -outward.x)
	var width: int = mini(4, maxi(1, count))
	var row: int = floori(float(slot) / float(width))
	var n: int = mini(width, maxi(1, count - row * width))
	return outward * maxf(5.0, radius - float(row) * 1.48) + lateral * (float(posmod(slot, width)) - 0.5 * float(n - 1)) * 1.42


static func _unit(kind: String, lane: int, slot: int, count: int, wave: int, tier: Dictionary, rng: RandomNumberGenerator, extras: Dictionary = {}) -> Dictionary:
	var progression: float = 1.0 + mini(29, wave - 1) * 0.037 + mini(55, maxi(0, wave - 30)) * 0.018
	var elite: bool = bool(extras.get("elite", false))
	var legend: bool = bool(extras.get("legend", false))
	var golden: bool = not elite and not legend and wave >= 4 and rng.randi_range(0, 44) == 0
	var result := {
		"kind": kind, "pos": point_in_lane(lane, slot, count), "lane": lane, "slot": slot,
		"elite": elite, "legend": legend, "gold": golden,
		"hp_scale": progression * float(tier["hp"]) * (1.31 if elite else 1.0),
		"damage_scale": (1.0 + mini(85, wave - 1) * 0.014) * float(tier["damage"]) * (1.14 if elite else 1.0),
	}
	result.merge(extras, true)
	return result


static func make_plan(wave: int, limit: int = 15, difficulty: Variant = "normal", seed: int = 1) -> Dictionary:
	var n: int = maxi(1, wave)
	var max_waves := normalize_limit(limit)
	var tier: Dictionary = DIFFICULTIES[normalize_difficulty(difficulty)]
	var rng := RandomNumberGenerator.new()
	rng.seed = posmod(seed, 2147483647) + n * 91493
	var stage: int = mini(CHAPTERS.size() - 1, floori(float(n - 1) / 5.0))
	var crews: Array = CHAPTERS[stage]
	var active: float = 39.0 if n == 1 else (44.0 if n == 2 else 46.0 + minf(11.0, float(n - 3) * 0.48))
	var milestone: int = n if ENCOUNTERS.has(n) else 0
	if n > 30 and posmod(n, 5) == 0:
		milestone = 5 + 5 * posmod(floori(float(n - 35) / 5.0), 6)
	if milestone > 0:
		active = maxf(active, 50.5 + minf(9.5, float(n) * 0.26))
	var batches: Array[Dictionary] = []
	var lane: int = rng.randi_range(0, LANES - 1)
	# The short run has one extra small squad in waves 3–15, not an idle minimum timer.
	var quick_pressure: int = 1 if max_waves == 15 and n >= 3 and n <= 15 else 0
	var waves: int = mini(8, 5 + floori(float(n - 1) / 5.0) + quick_pressure)
	for i in waves:
		var key: String = str(crews[posmod(i + n - 1, crews.size())])
		if n == 1:
			key = "levy" if i < 2 else ("shooters" if i < 4 else "shield_line")
		var squad: Array = CREWS[key]
		var count: int = mini(8, 2 + floori(float(n) / 4.5) + int(i % 3 == 2) + (int(tier["extra"]) if i % 2 == 1 else 0))
		var units: Array[Dictionary] = []
		for j in count:
			var special := {"elite": n >= 7 and j == 0 and (n + i) % 4 == 0}
			units.append(_unit(str(squad[1 + j % 4]), lane, j, count, n, tier, rng, special))
		batches.append({
			"at": lerpf(1.38, active, float(i) / float(waves - 1)), "lane": lane,
			"group": key, "label": squad[0], "units": units, "lead": 0.90,
		})
		lane = posmod(lane + rng.randi_range(2, 5), LANES)
	var encounter: Array = ENCOUNTERS.get(milestone, [])
	if not encounter.is_empty():
		var boss_kinds: Array = encounter[1]
		var bosses: Array[Dictionary] = []
		var gate: int = posmod(lane + 2, LANES)
		for i in boss_kinds.size():
			var tag := str(encounter[0]) if i == 0 else ""
			if milestone == 15:
				tag = "Близнец · Солнце" if i == 0 else "Близнец · Луна"
			elif milestone == 30 and i > 0:
				tag = ["", "Генерал · Щит", "Генерал · Жар", "Генерал · Иней", "Генерал · Знамя"][i]
			bosses.append(_unit(str(boss_kinds[i]), gate, i, boss_kinds.size(), n, tier, rng,
				{"legend": true, "encounter": milestone, "boss_slot": i, "label": tag}))
		batches.append({"at": 11.75, "lane": gate, "group": "legend", "label": encounter[2], "units": bosses, "lead": 1.36})
	batches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["at"]) < float(b["at"]))
	var total := 0
	for i in batches.size():
		batches[i]["batch_id"] = n * 100 + i + 1
		total += (batches[i]["units"] as Array).size()
	return {
		"wave": n, "max_waves": max_waves, "milestone": milestone, "encounter_name": encounter[0] if not encounter.is_empty() else "",
		"batches": batches, "planned": total, "nominal_active_seconds": active,
		"draft_seconds": 17.0 if n == 1 else (9.0 if max_waves == 5 else (10.0 if max_waves == 15 else 10.5)),
		"max_alive": mini(36, 12 + floori(float(n) * 0.5) + int(tier["cap"])), "empty_gap": 2.1, "min_between_batches": 0.92,
	}
