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
# High-tier counterplay uses real existing roles, never extra bodies or hidden
# multipliers. Both crews reveal what to do before combat; the two seats can split jobs.
const PRESSURE_CREWS := {
	"relay": ["Лекарь под щитом", "Зайдите с двух сторон", ["shieldbearer", "healer", "archer", "swordsman"]],
	"crossfire": ["Ледяной перекрёсток", "Разойдитесь и выйдите из меток", ["frost_mage", "archer", "swordsman", "archer"]],
}
const PRESSURE_LEAD := 1.35
const EVENTS := [
	{"id": "gold", "label": "Золото на сапогах", "hint": "Первый отряд привёл золотого героя с дополнительной наградой."},
	{"id": "opposite_gates", "label": "Два звонка", "hint": "Отряды будут выходить из двух противоположных ворот по очереди."},
	{"id": "quickstep", "label": "Перепутали расписание", "hint": "Промежутки между отрядами короче. Знаки на полу не исчезают."},
	{"id": "cover", "label": "Щиты в прокате", "hint": "Два отряда привезли щитоносцев вместо первых бойцов."},
	{"id": "care", "label": "Все с запасной пуговицей", "hint": "В среднем отряде появится поддержка; первым волнам помогает щитоносец."},
	{"id": "spotlight", "label": "Звезда утренника", "hint": "Один заметный элитный герой ведёт отряд в середине волны."},
]
const FIRST_WAVE := ["levy", "levy", "shooters", "shooters", "shield_line", "levy", "shield_line", "shooters", "levy", "shield_line"]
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


static func event_for(wave: int, seed: int) -> Dictionary:
	if wave < 3 or posmod(wave, 3) != 0:
		return {}
	var slot: int = posmod(floori(float(wave) / 3.0) + posmod(seed, EVENTS.size()), EVENTS.size())
	return (EVENTS[slot] as Dictionary).duplicate(true)


static func pace_for(wave: int) -> Dictionary:
	# Real input smoke found that trained players erase a pack before the next
	# planned large squad. More small, readable beats fill the time with play.
	if wave <= 5:
		return {"groups": [10, 12, 13, 14, 15][maxi(1, wave) - 1],
			"seconds": [34.0, 40.0, 46.0, 51.0, 56.0][maxi(1, wave) - 1]}
	if wave <= 10:
		return {"groups": 18, "seconds": 61.0 + float(wave - 6) * 0.61}
	if wave <= 20:
		return {"groups": 19, "seconds": 64.0 + (1.6 if wave % 5 == 0 else 0.0)}
	return {"groups": 20, "seconds": 64.0 + (2.6 if wave % 5 == 0 else 0.0)}


static func make_plan(wave: int, limit: int = 15, difficulty: Variant = "normal", seed: int = 1) -> Dictionary:
	var n: int = maxi(1, wave)
	var max_waves := normalize_limit(limit)
	var difficulty_name := normalize_difficulty(difficulty)
	var tier: Dictionary = DIFFICULTIES[difficulty_name]
	var rng := RandomNumberGenerator.new()
	rng.seed = posmod(seed, 2147483647) + n * 91493
	var event: Dictionary = event_for(n, seed)
	var event_id: String = str(event.get("id", ""))
	var stage: int = mini(CHAPTERS.size() - 1, floori(float(n - 1) / 5.0))
	var crews: Array = CHAPTERS[stage]
	var pacing: Dictionary = pace_for(n)
	var active: float = float(pacing["seconds"])
	var milestone: int = n if ENCOUNTERS.has(n) else 0
	if n > 30 and posmod(n, 5) == 0:
		milestone = 5 + 5 * posmod(floori(float(n - 35) / 5.0), 6)
	var batches: Array[Dictionary] = []
	var lane: int = rng.randi_range(0, LANES - 1)
	var groups: int = int(pacing["groups"])
	for i in groups:
		var key: String = str(crews[posmod(i + n - 1, crews.size())])
		if n == 1:
			key = FIRST_WAVE[i % FIRST_WAVE.size()]
		var squad: Array = CREWS[key]
		var count: int = mini(6, 2 + floori(float(n) / 8.5) + int(i % 4 == 2) + (int(tier["extra"]) if i % 2 == 1 else 0))
		var pressure_id := _pressure_crew(n, i, groups, difficulty_name)
		var pressure: Array = PRESSURE_CREWS.get(pressure_id, [])
		# Only the Nightmare crossfire divides its existing fighters between known safe gates.
		# The ranged wing can keep casting when the other entrance is covered by one local area attack.
		var two_gates := difficulty_name == "nightmare" and pressure_id == "crossfire"
		var other_gate := 2 if posmod(seed + n, 2) == 0 else -2
		var wing_lane := posmod(lane + (4 if event_id == "opposite_gates" else other_gate), LANES)
		var units: Array[Dictionary] = []
		for j in count:
			var middle: int = floori(float(groups) * 0.5)
			var first: bool = j == 0
			var unit: String = str(squad[1 + j % 4])
			if not pressure.is_empty():
				unit = str(pressure[2][j % 4])
				# The wounded-target specialist joins only in the late campaign.
				if pressure_id == "crossfire" and j == 1 and n >= 16:
					unit = "hunter"
			if event_id == "cover" and first and (i == 1 or i == middle):
				unit = "shieldbearer"
			if event_id == "care" and first and i == middle:
				unit = "healer" if n >= 6 else "shieldbearer"
			var special := {"elite": first and ((n >= 7 and (n + i) % 4 == 0) or (event_id == "spotlight" and i == middle))}
			if event_id == "gold" and i == 0 and j == 0:
				special["gold"] = true
			if two_gates:
				var main_wing := j % 2 == 0
				var wing_size := ceili(count * .5) if main_wing else floori(count * .5)
				units.append(_unit(unit, lane if main_wing else wing_lane, floori(j * .5), wing_size, n, tier, rng, special))
			else:
				units.append(_unit(unit, lane, j, count, n, tier, rng, special))
		var scheduled: float = lerpf(1.38, active, float(i) / float(groups - 1))
		if event_id == "quickstep":
			scheduled = 1.38 + (scheduled - 1.38) * 0.91
		var batch_label: String = str(squad[0])
		if event_id == "cover" and (i == 1 or i == floori(float(groups) * 0.5)):
			batch_label = "Усиленные щиты"
		if event_id == "care" and i == floori(float(groups) * 0.5):
			batch_label = "Группа с поддержкой"
		var batch := {
			"at": scheduled, "lane": lane, "group": key,
			"label": batch_label, "units": units, "lead": 0.90,
		}
		if not pressure.is_empty():
			batch.group = "pressure_" + pressure_id
			batch.label = str(pressure[0])
			batch.lead = PRESSURE_LEAD
			batch["tactic_hint"] = "%s\n%s" % [pressure[0], "Два фланга · разделите цели" if two_gates else pressure[1]]
			if two_gates:
				batch.lead = 1.7
		batches.append(batch)
		lane = posmod(lane + (4 if event_id == "opposite_gates" else rng.randi_range(2, 5)), LANES)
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
		# The named legend leads the latter part of its wave instead of leaving
		# a long, anticlimactic cleanup after a strong party beats it.
		var arrival: float = active * (0.78 if milestone in [15, 30] else 0.65)
		batches.append({"at": arrival + 0.014, "lane": gate, "group": "legend", "label": encounter[2], "units": bosses, "lead": 1.36})
	batches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["at"]) < float(b["at"]))
	var total := 0
	for i in batches.size():
		batches[i]["batch_id"] = n * 100 + i + 1
		total += (batches[i]["units"] as Array).size()
	return {
		"wave": n, "max_waves": max_waves, "milestone": milestone, "encounter_name": encounter[0] if not encounter.is_empty() else "",
		"batches": batches, "planned": total, "event": event, "tempo_target": active, "nominal_active_seconds": float(batches.back()["at"]),
		"draft_seconds": 17.0 if n == 1 else (9.0 if max_waves == 5 else (10.0 if max_waves == 15 else 10.5)),
		"max_alive": mini(36, 12 + floori(float(n) * 0.5) + int(tier["cap"])), "empty_gap": 2.78, "min_between_batches": 1.07,
	}


static func _pressure_crew(wave: int, batch: int, groups: int, difficulty: String) -> String:
	if wave < 6 or difficulty not in ["hard", "nightmare"]:
		return ""
	# Stay away from the first gate, the middle event squad and legendary entrance.
	# Schedules and difficulty caps are unchanged; only the roles inside this squad change.
	var first := floori(float(groups - 1) * .30)
	var second := floori(float(groups - 1) * .87)
	var relay_first := wave % 2 == 0
	if batch == first:
		return "relay" if relay_first else "crossfire"
	if difficulty == "nightmare" and batch == second:
		return "crossfire" if relay_first else "relay"
	return ""
