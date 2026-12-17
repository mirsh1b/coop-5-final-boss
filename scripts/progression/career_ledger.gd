class_name CareerLedger
extends RefCounted
## The existing local reward transaction is the only writer. Achievement flags are derived
## from monotone records, so a replay, settings toggle or offline restart can't double-credit them.

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const DATA := "res://data/achievements.json"
const MODES := ["quick", "classic", "endless"]
const STAT_KEYS := ["kills", "damage", "healing", "revives", "downs"]
const MODE_FIELDS := ["runs", "wins", "best_wave", "top_win_difficulty", "fastest_win", "fastest_normal_win"]
const MAX_NUMBER := 2_000_000_000
# Active combat only. The Quick schedule itself needs over 14 minutes even without surviving enemies.
const SPEED_TARGET := 15 * 60
const TITLES := {
	"vulkan": ["Кузнец лавы", "Страж жерла", "Легенда горна"],
	"mortis": ["Ключник праха", "Голос склепов", "Легенда пустоты"],
	"gromm": ["Держатель утёса", "Утёс на ногах", "Легенда хребта"],
	"zevron": ["Ученик молний", "Сердце грозы", "Легенда разлома"],
	"drakar": ["Страж углей", "Пепельный венец", "Легенда затмения"],
	"glups": ["Повелитель ила", "Монарх топей", "Легенда отлива"],
}
const MILESTONES := [10, 25, 50]

static var _definitions: Array[Dictionary] = []

static func fresh() -> Dictionary:
	var modes: Dictionary = {}
	for mode: String in MODES:
		modes[mode] = {"runs": 0, "wins": 0, "best_wave": 0, "top_win_difficulty": 0, "fastest_win": 0, "fastest_normal_win": 0}
	var bests: Dictionary = {}
	var totals: Dictionary = {"active_seconds": 0}
	for key: String in STAT_KEYS:
		bests[key] = 0
		totals[key] = 0
	return {"modes": modes, "bests": bests, "totals": totals, "winning_heroes": {}, "winning_pairs": {}, "flawless_wins": 0}

static func checked_number(value: Variant, max_value: int = MAX_NUMBER, integral: bool = true) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return -1
	var number: float = float(value)
	if number < 0.0 or number > float(max_value) or (integral and number != floorf(number)):
		return -1
	# A progress requirement is a lower bound: 999.9 HP is not 1000 HP.
	# Keep integer storage so profiles written by earlier v1 builds still work.
	return floori(number)

static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var safe: Dictionary = fresh()
	var raw_modes: Variant = raw.get("modes", {})
	if not raw_modes is Dictionary:
		return {}
	for mode: String in MODES:
		var raw_row: Variant = raw_modes.get(mode, {})
		if not raw_row is Dictionary:
			return {}
		var safe_row: Dictionary = safe.modes[mode]
		for field: String in MODE_FIELDS:
			var number: int = checked_number(raw_row.get(field, 0), 4 if field == "top_win_difficulty" else MAX_NUMBER)
			if number < 0:
				return {}
			safe_row[field] = number
		if int(safe_row.wins) > int(safe_row.runs):
			return {}
	for name: String in ["bests", "totals"]:
		var raw_stats: Variant = raw.get(name, {})
		if not raw_stats is Dictionary:
			return {}
		var safe_stats: Dictionary = safe[name]
		for key: Variant in safe_stats:
			var value: int = checked_number(raw_stats.get(key, 0))
			if value < 0:
				return {}
			safe_stats[key] = value
	var wins: Variant = raw.get("winning_heroes", {})
	var pairs: Variant = raw.get("winning_pairs", {})
	if not wins is Dictionary or not pairs is Dictionary:
		return {}
	for hero: Variant in wins:
		if not hero is String or not Catalog.has_character(hero):
			continue
		var count: int = checked_number(wins[hero])
		if count <= 0:
			return {}
		safe.winning_heroes[hero] = count
	for pair: Variant in pairs:
		if not pair is String:
			continue
		var roles: PackedStringArray = String(pair).split("+", false)
		if roles.size() != 2 or not _eligible_pair(roles[0], roles[1]) or _pair_key(roles[0], roles[1]) != pair:
			continue
		var count: int = checked_number(pairs[pair])
		if count <= 0:
			return {}
		safe.winning_pairs[pair] = count
	var clean_wins: int = checked_number(raw.get("flawless_wins", 0))
	if clean_wins < 0:
		return {}
	safe.flawless_wins = clean_wins
	return safe

static func _eligible_pair(a: String, b: String) -> bool:
	# Mirrored duos are legal in the lobby and have a working pair attack.
	return Catalog.has_character(a) and Catalog.has_character(b)

static func _pair_key(a: String, b: String) -> String:
	return a + "+" + b if a < b else b + "+" + a

static func _inc(before: Variant, by: int = 1) -> int:
	return mini(MAX_NUMBER, int(before) + by)

static func _better_time(existing: Variant, candidate: int) -> int:
	return candidate if int(existing) <= 0 else mini(int(existing), candidate)

# Call only for a validated, not-yet-awarded receipt. Missing optional metrics are unknown.
static func record(store: Dictionary, reward: Dictionary, receipt: Dictionary) -> void:
	var mode: String = str(reward.mode)
	var rounds: Dictionary = store.modes[mode]
	rounds["runs"] = _inc(rounds.runs)
	rounds["best_wave"] = maxi(int(rounds.best_wave), int(reward.waves_cleared))
	var stats: Variant = receipt.get("stats", {})
	if not stats is Dictionary:
		stats = {}
	for key: String in STAT_KEYS:
		var amount: int = checked_number(stats.get(key, -1), 9_999_999, key not in ["damage", "healing"])
		if amount >= 0:
			store.totals[key] = _inc(store.totals[key], amount)
			store.bests[key] = maxi(int(store.bests[key]), amount)
	# Round up durations to avoid crediting a faster clear at the exact cutoff.
	var time_value: Variant = receipt.get("active_seconds", -1)
	var seconds: int = -1
	if checked_number(time_value, MAX_NUMBER, false) >= 0 and float(time_value) > 0.0:
		seconds = ceili(float(time_value))
		store.totals["active_seconds"] = _inc(store.totals.active_seconds, seconds)
	if not bool(reward.won):
		return
	var difficulty: int = int(reward.difficulty)
	rounds["wins"] = _inc(rounds.wins)
	rounds["top_win_difficulty"] = maxi(int(rounds.top_win_difficulty), difficulty)
	if seconds > 0:
		rounds["fastest_win"] = _better_time(rounds.fastest_win, seconds)
		if difficulty >= 2:
			rounds["fastest_normal_win"] = _better_time(rounds.fastest_normal_win, seconds)
	var boss: String = str(reward.boss)
	store.winning_heroes[boss] = _inc(store.winning_heroes.get(boss, 0))
	var partner: Variant = receipt.get("partner_boss", "")
	if partner is String and _eligible_pair(boss, partner):
		var pair: String = _pair_key(boss, partner)
		store.winning_pairs[pair] = _inc(store.winning_pairs.get(pair, 0))
	if stats.has("downs") and checked_number(stats.get("downs", -1), 9_999_999) == 0:
		store["flawless_wins"] = _inc(store.flawless_wins)

static func mastery_milestone(hero: String, level: int) -> Dictionary:
	var titles: Array = TITLES.get(hero, [])
	var earned: String = ""
	for index: int in range(titles.size()):
		var threshold: int = int(MILESTONES[index])
		if level < threshold:
			return {"title": earned, "next_title": str(titles[index]), "next_level": threshold}
		earned = str(titles[index])
	return {"title": earned, "next_title": "", "next_level": 0}

static func _read_definitions() -> Array[Dictionary]:
	if _definitions.is_empty() and FileAccess.file_exists(DATA):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if parsed is Dictionary and int(parsed.get("version", 0)) == 1:
			var used: Dictionary = {}
			for row: Variant in parsed.get("achievements", []):
				if row is Dictionary and row.has("id") and not used.has(row.id) and int(row.get("target", 0)) > 0:
					used[row.id] = true
					_definitions.append(row.duplicate(true))
	return _definitions

static func _record_box(rows: Array[Dictionary], id: String, label: String, value: int, unit: String = "") -> void:
	if value > 0:
		rows.append({"id": id, "label": label, "value": value, "unit": unit})

static func summarize(state: Dictionary, mastery: Dictionary) -> Dictionary:
	var records: Dictionary = state.career
	var modes: Dictionary = records.modes
	var bests: Dictionary = records.bests
	var top_mastery: int = 1
	var trained_count: int = 0
	var best_wave: int = 0
	for value: Variant in mastery.values():
		var level: int = int(value.get("level", 1))
		top_mastery = maxi(top_mastery, level)
		trained_count += 1 if level >= 10 else 0
		best_wave = maxi(best_wave, int(value.get("best_wave", 0)))
	var fastest_normal: int = int(modes.quick.fastest_normal_win)
	var unlocked_bosses: int = 0
	for hero: Dictionary in Catalog.roster(false):
		if not bool(hero.starter) and state.unlocks.has("hero." + str(hero.id)):
			unlocked_bosses += 1
	var all_metrics: Dictionary = {
		"runs": int(state.total_runs), "wins": int(state.wins), "quick_wins": int(modes.quick.wins), "classic_wins": int(modes.classic.wins),
		"top_win_difficulty": maxi(int(modes.quick.top_win_difficulty), int(modes.classic.top_win_difficulty)),
		"endless_wave": int(modes.endless.best_wave), "flawless_wins": int(records.flawless_wins),
		"best_revives": int(bests.revives), "best_healing": int(bests.healing), "best_kills": int(bests.kills), "best_damage": int(bests.damage),
		"heroes_bought": unlocked_bosses, "winning_heroes": records.winning_heroes.size(), "winning_pairs": records.winning_pairs.size(),
		"speed_clear": 1 if fastest_normal > 0 and fastest_normal <= SPEED_TARGET else 0, "top_mastery": top_mastery, "studied_heroes": trained_count,
	}
	var goals: Array[Dictionary] = []
	var finished: int = 0
	for entry: Dictionary in _read_definitions():
		var key: String = str(entry.get("metric", ""))
		if not all_metrics.has(key):
			continue
		var target: int = int(entry.target)
		var current: int = mini(int(all_metrics[key]), target)
		var achieved: bool = current >= target
		goals.append({"id": str(entry.id), "name": str(entry.name), "description": str(entry.description), "progress": current,
			"target": target, "unlocked": achieved, "group": str(entry.get("group", "journey"))})
		if achieved:
			finished += 1

	var next: Array[Dictionary] = []
	for group: String in ["journey", "variety", "combat", "challenge", "mastery"]:
		for goal: Dictionary in goals:
			if not bool(goal.unlocked) and str(goal.group) == group:
				next.append(goal.duplicate(true))
				break
		if next.size() >= 3:
			break

	var rows: Array[Dictionary] = []
	_record_box(rows, "best_wave", "Высшая пройденная волна", best_wave)
	_record_box(rows, "endless_wave", "Рекорд бесконечного", int(modes.endless.best_wave), "волна")
	_record_box(rows, "fastest_quick", "Быстрее всего: короткий поход", int(modes.quick.fastest_win), "сек")
	_record_box(rows, "fastest_classic", "Быстрее всего: полный поход", int(modes.classic.fastest_win), "сек")
	_record_box(rows, "best_damage", "Урон за один забег", int(bests.damage), "HP")
	_record_box(rows, "best_healing", "Исцеление за один забег", int(bests.healing), "HP")
	_record_box(rows, "best_kills", "Побеждённые враги за забег", int(bests.kills), "шт.")
	_record_box(rows, "best_revives", "Подъёмы союзника за забег", int(bests.revives), "шт.")
	_record_box(rows, "active_seconds", "Всего в бою (без перерывов)", int(records.totals.active_seconds), "сек")
	return {"records": rows, "achievements": goals, "completed": finished, "total": goals.size(), "next": next}
