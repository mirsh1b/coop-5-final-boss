class_name ProfileStore
extends RefCounted
## Local data only. Call award_run with an authoritative Room result, never with wallet data from a peer.

signal changed(profile: Dictionary)

const VERSION: int = 1
const PATH: String = "user://boss_profile.json"
const META_PATH: String = "res://data/meta_unlocks.json"
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Career = preload("res://scripts/progression/career_ledger.gd")
const School = preload("res://scripts/progression/roster_school.gd")
const NextSteps = preload("res://scripts/progression/career_next_steps.gd")
const MAX_LEVEL: int = 50
const EQUIPPED_PACK_SLOTS: int = 2
const MAX_WALLET: int = 100_000_000
const MAX_RECEIPTS: int = 4096
const MAX_PAID_ENDLESS_WAVES: int = 1000
const MAX_FILE_SIZE: int = 2_000_000
const VALID_ID_CHARS: String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-:."
const DIFFICULTY_NAMES: Dictionary = {"easy": 1, "normal": 2, "hard": 3, "nightmare": 4}
const DIFFICULTY_FACTORS: Array[float] = [.85, 1.0, 1.15, 1.28]

var _path: String
var _state: Dictionary = {}
var _read_error: String = ""
var _draft_packs_enabled: bool
static var _meta: Array[Dictionary] = []

func _init(path: String = PATH, draft_packs_enabled: bool = true) -> void:
	_path = path
	_draft_packs_enabled = draft_packs_enabled
	_state = _fresh()

static func _fresh() -> Dictionary:
	return {"version": VERSION, "crystals": 0, "mastery": {}, "unlocks": [], "equipped_packs": [], "opening_styles": {}, "total_runs": 0, "wins": 0, "receipts": [], "career": Career.fresh()}

static func _valid_id(id: String, limit: int = 90) -> bool:
	if id.is_empty() or id.length() > limit:
		return false
	for index: int in range(id.length()):
		if not VALID_ID_CHARS.contains(id.substr(index, 1)):
			return false
	return true

static func _whole(value: Variant, max_allowed: int = MAX_WALLET) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and float(value) >= 0.0 and float(value) <= max_allowed and float(value) == floorf(float(value))

func _valid_path() -> bool:
	return _path.begins_with("user://") and not _path.trim_prefix("user://").is_empty() and not _path.contains("..") and not _path.contains("\\") and not _path.ends_with("/")

static func read_meta_catalog(draft_packs_enabled: bool = true) -> Array[Dictionary]:
	if _meta.is_empty() and FileAccess.file_exists(META_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if parsed is Dictionary and int(parsed.get("version", -1)) == 1:
			for item: Variant in parsed.get("items", []):
				if item is Dictionary:
					_meta.append(item.duplicate(true))
	var items: Array[Dictionary] = []
	for hero: Dictionary in Catalog.roster():
		if bool(hero.get("starter", false)):
			continue
		var id: String = str(hero.id)
		items.append({
			"id": "hero." + id, "name": str(hero.name), "category": "hero", "target": id,
			"description": str(hero.description), "cost": int(hero.get("unlock_cost", 0)),
			"implemented": bool(hero.get("enabled", false)),
		})
	for raw: Dictionary in _meta:
		var entry: Dictionary = raw.duplicate(true)
		if str(entry.get("category", "")) == "draft_pack" and not draft_packs_enabled:
			entry["implemented"] = false
		items.append(entry)
	return items

static func xp_for_level(level: int) -> int:
	var prior: int = clampi(level, 1, MAX_LEVEL) - 1
	return prior * 70 + floori(6.0 * prior * (prior - 1) / 2.0)

static func mastery_level(xp: int) -> int:
	var level: int = 1
	while level < MAX_LEVEL and xp >= xp_for_level(level + 1):
		level += 1
	return level

static func reward_for(receipt: Dictionary) -> Dictionary:
	var id: String = str(receipt.get("run_id", ""))
	if not _valid_id(id):
		return {"ok": false, "error": "invalid_run"}
	var boss: String = str(receipt.get("boss", receipt.get("character_id", "")))
	if not Catalog.is_enabled(boss):
		return {"ok": false, "error": "unknown_boss"}
	var mode: String = str(receipt.get("mode", "quick"))
	if mode not in ["quick", "classic", "endless"]:
		return {"ok": false, "error": "invalid_mode"}
	var difficulty_raw: Variant = receipt.get("difficulty", 2)
	var difficulty: int = 0
	if difficulty_raw is String:
		difficulty = int(DIFFICULTY_NAMES.get(difficulty_raw, 0))
	elif _whole(difficulty_raw, 4):
		difficulty = int(difficulty_raw)
	if difficulty < 1 or difficulty > 4:
		return {"ok": false, "error": "invalid_difficulty"}
	var wave_count: Variant = receipt.get("waves_cleared", receipt.get("wave", -1))
	var limit: int = 15 if mode == "quick" else (30 if mode == "classic" else MAX_WALLET)
	if not _whole(wave_count, limit):
		return {"ok": false, "error": "invalid_waves"}
	var waves: int = int(wave_count)
	var outcome: String = str(receipt.get("outcome", "win" if bool(receipt.get("won", false)) else "defeat"))
	if outcome == "victory":
		outcome = "win"
	if outcome not in ["win", "defeat", "retired"] or (outcome == "win" and (mode == "endless" or waves != limit)):
		return {"ok": false, "error": "invalid_outcome"}
	if waves == 0:
		return {"ok": false, "error": "no_progress"}
	var won: bool = outcome == "win"
	var paid_waves: int = mini(waves, MAX_PAID_ENDLESS_WAVES) if mode == "endless" else waves
	var milestones: int = floori(paid_waves / 5.0)
	var difficulty_factor: float = DIFFICULTY_FACTORS[difficulty - 1]
	var crystals: int = roundi((2 * paid_waves + milestones + (6 if won else 0)) * difficulty_factor)
	var xp: int = roundi((28 * paid_waves + milestones * 20 + (110 if won else 0)) * difficulty_factor)
	return {"ok": true, "run_id": id, "boss": boss, "waves_cleared": waves, "won": won, "mode": mode, "difficulty": difficulty, "crystals": crystals, "xp": xp}

func _read_disk() -> Dictionary:
	if not _valid_path():
		return {"ok": false, "error": "invalid_path"}
	if not FileAccess.file_exists(_path):
		return {"ok": true, "profile": _fresh()}
	var file: FileAccess = FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "profile_unreadable"}
	if file.get_length() > MAX_FILE_SIZE:
		file.close()
		return {"ok": false, "error": "profile_unreadable"}
	var json_text: String = file.get_as_text()
	file.close()
	var raw: Variant = JSON.parse_string(json_text)
	if not raw is Dictionary or not _whole(raw.get("version", -1), 1000):
		return {"ok": false, "error": "profile_unreadable"}
	if int(raw.version) != VERSION:
		return {"ok": false, "error": "unsupported_profile"}
	var state: Dictionary = _fresh()
	for field: String in ["crystals", "total_runs", "wins"]:
		var number: Variant = raw.get(field, 0)
		if not _whole(number):
			return {"ok": false, "error": "profile_unreadable"}
		state[field] = int(number)
	if state.wins > state.total_runs:
		return {"ok": false, "error": "profile_unreadable"}
	var unlocked: Variant = raw.get("unlocks", [])
	var receipts: Variant = raw.get("receipts", [])
	var estimates: Variant = raw.get("mastery", {})
	var equipped: Variant = raw.get("equipped_packs", [])
	if not unlocked is Array or not receipts is Array or not estimates is Dictionary or not equipped is Array or receipts.size() > MAX_RECEIPTS or equipped.size() > EQUIPPED_PACK_SLOTS:
		return {"ok": false, "error": "profile_unreadable"}
	for unlock: Variant in unlocked:
		if not unlock is String or not _valid_id(unlock) or state.unlocks.has(unlock):
			return {"ok": false, "error": "profile_unreadable"}
		state.unlocks.append(unlock)
	for id: Variant in equipped:
		if not id is String or not _valid_id(id) or not id.begins_with("draft.") or not state.unlocks.has(id) or state.equipped_packs.has(id):
			return {"ok": false, "error": "profile_unreadable"}
		state.equipped_packs.append(id)
	var seen: Dictionary = {}
	for item: Variant in receipts:
		if not item is String or not _valid_id(item) or seen.has(item):
			return {"ok": false, "error": "profile_unreadable"}
		seen[item] = true
		state.receipts.append(item)
	for boss: Variant in estimates:
		if not boss is String or not _valid_id(boss):
			return {"ok": false, "error": "profile_unreadable"}
		var saved: Variant = estimates[boss]
		if not saved is Dictionary:
			return {"ok": false, "error": "profile_unreadable"}
		var row: Dictionary = {}
		for field: String in ["xp", "runs", "best_wave"]:
			var number: Variant = saved.get(field, 0)
			if not _whole(number):
				return {"ok": false, "error": "profile_unreadable"}
			row[field] = int(number)
		state.mastery[boss] = row
	var starters: Variant = raw.get("opening_styles", {})
	if not starters is Dictionary or starters.size() > 64:
		return {"ok": false, "error": "profile_unreadable"}
	for hero: Variant in starters:
		var style: Variant = starters[hero]
		if not hero is String or not _valid_id(hero, 48) or not style is String or not _valid_id(style, 48):
			return {"ok": false, "error": "profile_unreadable"}
		# Preserve an unrecognized well-formed preference, but never activate it.
		state.opening_styles[hero] = style
	var career: Dictionary = Career.normalize(raw.get("career", {}))
	if career.is_empty():
		return {"ok": false, "error": "profile_unreadable"}
	state["career"] = career
	# Reading never saves, repairs or deletes an existing file, including one from a future version.
	return {"ok": true, "profile": state}

func storage_readable() -> bool:
	return _read_error.is_empty()

func load_from_disk() -> Dictionary:
	var disk: Dictionary = _read_disk()
	_read_error = str(disk.get("error", ""))
	if bool(disk.get("ok", false)):
		_state = disk.profile
	return summary()

static func _mastery_summary(raw: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	for hero: Dictionary in Catalog.roster():
		var id: String = str(hero.id)
		var mastery: Dictionary = raw.get(id, {})
		var xp: int = int(mastery.get("xp", 0))
		var level: int = mastery_level(xp)
		var floor_xp: int = xp_for_level(level)
		var milestone: Dictionary = Career.mastery_milestone(id, level)
		var next_level: int = int(milestone.next_level)
		milestone["xp_to_title"] = maxi(0, xp_for_level(next_level) - xp) if next_level > 0 else 0
		values[id] = {"xp": xp, "level": level, "runs": int(mastery.get("runs", 0)), "best_wave": int(mastery.get("best_wave", 0)),
			"xp_in_level": xp - floor_xp if level < MAX_LEVEL else 0, "xp_to_next": maxi(0, xp_for_level(level + 1) - xp) if level < MAX_LEVEL else 0,
			"milestone": milestone}
	return values

static func _can_select_in(state: Dictionary, hero: String) -> bool:
	var spec: Dictionary = Catalog.get_character(hero)
	return bool(spec.get("enabled", false)) and (bool(spec.get("starter", false)) or state.unlocks.has("hero." + hero))

static func _school_for(state: Dictionary) -> Dictionary:
	var records := {}
	for boss: Dictionary in Catalog.roster(false):
		var id := str(boss.id)
		if bool(boss.starter) or state.unlocks.has("hero." + id):
			records[id] = state.mastery.get(id, {})
	return School.evaluate(records)

static func _opening_basis(state: Dictionary, hero: String, level: int, school: Dictionary) -> String:
	var row: Dictionary = state.mastery.get(hero, {})
	if int(row.get("xp", 0)) >= xp_for_level(level):
		return "mastery"
	return "school" if School.qualifies(school, level, row) else ""

static func _opening_allowed(state: Dictionary, hero: String, option: Dictionary, school: Dictionary) -> bool:
	if not _can_select_in(state, hero):
		return false
	var required_pack := str(option.get("requires_pack", ""))
	return (required_pack.is_empty() or state.unlocks.has(required_pack)) and not _opening_basis(state, hero, int(option.level), school).is_empty()

static func _available_openings(state: Dictionary, school: Dictionary) -> Dictionary:
	var available := {}
	for hero: Dictionary in Catalog.roster(false):
		for option: Dictionary in Catalog.mastery_openings(str(hero.id)):
			if _opening_allowed(state, str(hero.id), option, school):
				available[str(hero.id) + ":" + str(option.id)] = str(option.name)
	return available

## Only the explicitly selected, eligible openings leave this computer. The peer
## never receives wallet, roster school, mastery totals, or unselected options.
func opening_styles() -> Dictionary:
	return _eligible_starts(_school_for(_state))

func _eligible_starts(school: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not _read_error.is_empty():
		return out
	for hero: String in _state.opening_styles:
		for option: Dictionary in Catalog.mastery_openings(hero):
			if str(option.id) == str(_state.opening_styles[hero]) and _opening_allowed(_state, hero, option, school):
				out[hero] = str(option.id)
	return out

func summary() -> Dictionary:
	var values: Dictionary = _mastery_summary(_state.mastery)
	var goods: Array[Dictionary] = read_meta_catalog(_draft_packs_enabled)
	var pack_labels: Dictionary = {}
	for item: Dictionary in goods:
		if item.category == "draft_pack":
			pack_labels[str(item.id)] = str(item.name)
	var school := _school_for(_state) if _read_error.is_empty() else School.evaluate({})
	var starts: Dictionary = _eligible_starts(school)
	var levels: Dictionary = {}
	for hero: String in values:
		var options := Catalog.mastery_openings(hero)
		for option: Dictionary in options:
			var level := int(option.level)
			levels[level] = xp_for_level(level)
			option["basis"] = _opening_basis(_state, hero, int(option.level), school) if _read_error.is_empty() else ""
			option["available"] = _read_error.is_empty() and _opening_allowed(_state, hero, option, school)
			option["pack_missing"] = str(pack_labels.get(option.requires_pack, "")) if not _state.unlocks.has(option.requires_pack) else ""
		values[hero]["openings"] = options
		values[hero]["opening_style"] = str(starts.get(hero, ""))
	for item: Dictionary in goods:
		item["unlocked"] = is_unlocked(str(item.id))
		item["equipped"] = (_state.equipped_packs as Array).has(str(item.id))
		item["can_purchase"] = bool(item.get("implemented", false)) and not bool(item.get("auto_unlock", false)) and not bool(item.unlocked) and int(_state.crystals) >= int(item.get("cost", 0))
		item["requirement"] = str(item.get("requirement", ""))
	var difficulty_unlocked: bool = is_unlocked("difficulty.nightmare")
	var view := {
		"version": VERSION, "crystals": int(_state.crystals), "mastery": values, "roster_school": school,
		"unlocks": (_state.unlocks as Array).duplicate(), "equipped_packs": draft_unlocks(), "total_runs": int(_state.total_runs),
		"wins": int(_state.wins), "catalog": goods, "read_error": _read_error,
		"nightmare_unlocked": difficulty_unlocked,
		"career": Career.summarize(_state, values),
		"unlocked_difficulties": [1, 2, 3, 4] if difficulty_unlocked else [1, 2, 3],
	}
	view["next_steps"] = NextSteps.suggest(view, levels)
	return view

func is_unlocked(id: String) -> bool:
	if (_state.unlocks as Array).has(id) or (id == "difficulty.nightmare" and int(_state.wins) > 0):
		return true
	var boss_id: String = id.trim_prefix("hero.")
	return id != boss_id and bool(Catalog.get_character(boss_id).get("starter", false))

func can_select_boss(id: String) -> bool:
	return Catalog.is_enabled(id) and is_unlocked("hero." + id)

func draft_unlocks() -> Array[String]:
	var out: Array[String] = []
	if not _draft_packs_enabled:
		return out
	for item: Dictionary in read_meta_catalog(true):
		if str(item.get("category", "")) == "draft_pack" and bool(item.get("implemented", false)) and is_unlocked(str(item.id)) and (_state.equipped_packs as Array).has(str(item.id)):
			out.append(str(item.id))
	return out

func _lock() -> String:
	if not _valid_path():
		return ""
	var absolute: String = ProjectSettings.globalize_path(_path)
	var parent: String = absolute.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent) and DirAccess.make_dir_recursive_absolute(parent) != OK:
		return ""
	var lock_path: String = absolute + ".lock"
	# A crashed writer can leave an empty lock directory. An active write takes milliseconds;
	# recover only a verifiably old empty directory so a second local instance cannot race it.
	if DirAccess.dir_exists_absolute(lock_path):
		var age: int = int(Time.get_unix_time_from_system()) - FileAccess.get_modified_time(lock_path)
		var directory: DirAccess = DirAccess.open(lock_path)
		if age > 180 and FileAccess.get_modified_time(lock_path) > 0 and directory != null and directory.get_files().is_empty() and directory.get_directories().is_empty():
			DirAccess.remove_absolute(lock_path)
	if DirAccess.make_dir_absolute(lock_path) != OK:
		return ""
	return lock_path

func _write_locked(state: Dictionary) -> bool:
	var absolute: String = ProjectSettings.globalize_path(_path)
	var temporary: String = absolute + ".tmp-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(state, "\t") + "\n")
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK or DirAccess.rename_absolute(temporary, absolute) != OK:
		DirAccess.remove_absolute(temporary)
		return false
	return true

func _earned_ids(state: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	var goals: Dictionary = Career.summarize(state, _mastery_summary(state.mastery))
	for goal: Dictionary in goals.achievements:
		if bool(goal.unlocked):
			ids[str(goal.id)] = true
	return ids

func _finish_success(candidate: Dictionary, result: Dictionary, earned_before: Variant = null) -> Dictionary:
	_state = candidate
	_read_error = ""
	var view: Dictionary = summary()
	result["profile"] = view
	if earned_before is Dictionary:
		var earned_now: Array[Dictionary] = []
		for goal: Dictionary in view.career.achievements:
			if bool(goal.unlocked) and not earned_before.has(str(goal.id)):
				earned_now.append({"id": str(goal.id), "name": str(goal.name)})
		result["new_achievements"] = earned_now
	changed.emit(view.duplicate(true))
	return result

func purchase(id: String, quoted_balance: int = -1) -> Dictionary:
	var item: Dictionary = {}
	for option: Dictionary in read_meta_catalog(_draft_packs_enabled):
		if str(option.id) == id:
			item = option
			break
	if item.is_empty() or not bool(item.get("implemented", false)) or bool(item.get("auto_unlock", false)):
		return {"ok": false, "error": "unavailable_unlock"}
	var lock_path: String = _lock()
	if lock_path.is_empty():
		return {"ok": false, "error": "profile_busy"}
	var disk: Dictionary = _read_disk()
	if not disk.ok:
		DirAccess.remove_absolute(lock_path)
		_read_error = str(disk.error)
		return disk
	var candidate: Dictionary = disk.profile
	# Bind an explicit wallet preview to the actual locked transaction. A newer
	# award or purchase from another local game must cause a fresh confirmation.
	if quoted_balance >= 0 and int(candidate.crystals) != quoted_balance:
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		return {"ok": false, "error": "stale_quote"}
	if (candidate.unlocks as Array).has(id):
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		return {"ok": false, "error": "already_unlocked"}
	var cost: int = int(item.get("cost", -1))
	if cost < 0 or int(candidate.crystals) < cost:
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		return {"ok": false, "error": "not_enough_crystals"}
	var earned_before: Dictionary = _earned_ids(candidate)
	candidate.crystals = int(candidate.crystals) - cost
	candidate.unlocks.append(id)
	var equipped: bool = str(item.get("category", "")) == "draft_pack" and (candidate.equipped_packs as Array).size() < EQUIPPED_PACK_SLOTS
	if equipped:
		candidate.equipped_packs.append(id)
	var written: bool = _write_locked(candidate)
	DirAccess.remove_absolute(lock_path)
	if not written:
		return {"ok": false, "error": "write_failed"}
	var starts: Array[String] = []
	if str(item.category) == "draft_pack":
		var school := _school_for(candidate)
		# The pack can be the last missing condition for an already-trained hero.
		for hero: Dictionary in Catalog.roster(false):
			for option: Dictionary in Catalog.mastery_openings(str(hero.id)):
				if str(option.requires_pack) == id and _opening_allowed(candidate, str(hero.id), option, school):
					starts.append(str(option.name))
	return _finish_success(candidate, {"ok": true, "id": id, "name": str(item.name), "cost": cost, "equipped": equipped, "new_openings": starts}, earned_before)

## Replace just the slot the player explicitly chose, in a single disk commit.
## The visible quote uses catalog order; the on-disk list can be in a different
## order (e.g. purchased second pack first). Compare membership, not ordering.
func replace_draft_pack(outgoing: String, incoming: String, shown: Array) -> Dictionary:
	if outgoing == incoming or shown.size() != EQUIPPED_PACK_SLOTS or shown.count(outgoing) != 1 or shown.has(incoming):
		return {"ok": false, "error": "loadout_changed"}
	var known: Dictionary = {}
	for item: Dictionary in read_meta_catalog(_draft_packs_enabled):
		if item.category == "draft_pack" and bool(item.get("implemented", false)):
			known[str(item.id)] = true
	if not known.has(outgoing) or not known.has(incoming):
		return {"ok": false, "error": "unavailable_unlock"}
	var lock_path: String = _lock()
	if lock_path.is_empty():
		return {"ok": false, "error": "profile_busy"}
	var disk: Dictionary = _read_disk()
	if not disk.ok:
		DirAccess.remove_absolute(lock_path)
		_read_error = str(disk.error)
		return disk
	var candidate: Dictionary = disk.profile
	var equipped: Array = candidate.equipped_packs
	var problem := ""
	if not candidate.unlocks.has(incoming):
		problem = "not_unlocked"
	elif equipped.size() != EQUIPPED_PACK_SLOTS or not equipped.has(outgoing) or equipped.has(incoming):
		problem = "loadout_changed"
	else:
		for id: Variant in equipped:
			if not known.has(id) or not shown.has(id):
				problem = "loadout_changed"
				break
	if not problem.is_empty():
		DirAccess.remove_absolute(lock_path)
		return {"ok": false, "error": problem}
	equipped[equipped.find(outgoing)] = incoming
	var written: bool = _write_locked(candidate)
	DirAccess.remove_absolute(lock_path)
	if not written:
		return {"ok": false, "error": "write_failed"}
	return _finish_success(candidate, {"ok": true, "removed": outgoing, "equipped": incoming})

func set_draft_pack(id: String, enabled: bool) -> Dictionary:
	var known: bool = false
	for item: Dictionary in read_meta_catalog(_draft_packs_enabled):
		if str(item.id) == id and str(item.category) == "draft_pack" and bool(item.implemented):
			known = true
			break
	if not known:
		return {"ok": false, "error": "unavailable_unlock"}
	var lock_path: String = _lock()
	if lock_path.is_empty():
		return {"ok": false, "error": "profile_busy"}
	var disk: Dictionary = _read_disk()
	if not disk.ok:
		DirAccess.remove_absolute(lock_path)
		_read_error = str(disk.error)
		return disk
	var candidate: Dictionary = disk.profile
	if not (candidate.unlocks as Array).has(id):
		DirAccess.remove_absolute(lock_path)
		return {"ok": false, "error": "not_unlocked"}
	var equipped: Array = candidate.equipped_packs
	if equipped.has(id) == enabled:
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		return {"ok": true, "id": id, "equipped": enabled, "profile": summary()}
	if enabled and equipped.size() >= EQUIPPED_PACK_SLOTS:
		DirAccess.remove_absolute(lock_path)
		return {"ok": false, "error": "pack_slots_full"}
	if enabled:
		equipped.append(id)
	else:
		equipped.erase(id)
	var written: bool = _write_locked(candidate)
	DirAccess.remove_absolute(lock_path)
	if not written:
		return {"ok": false, "error": "write_failed"}
	return _finish_success(candidate, {"ok": true, "id": id, "equipped": enabled})

## One mutually exclusive starting move per boss. The empty ID restores the base
## kit. Validate against disk under the same lock as awards and shop purchases.
func set_opening_style(hero: String, requested: String) -> Dictionary:
	if not Catalog.is_enabled(hero):
		return {"ok": false, "error": "unknown_boss"}
	var lock_path: String = _lock()
	if lock_path.is_empty():
		return {"ok": false, "error": "profile_busy"}
	var disk: Dictionary = _read_disk()
	if not disk.ok:
		DirAccess.remove_absolute(lock_path)
		_read_error = str(disk.error)
		return disk
	var candidate: Dictionary = disk.profile
	var allowed: bool = requested.is_empty() and _can_select_in(candidate, hero)
	var school := _school_for(candidate)
	for option: Dictionary in Catalog.mastery_openings(hero):
		if requested == str(option.id) and _opening_allowed(candidate, hero, option, school):
			allowed = true
	if not allowed:
		DirAccess.remove_absolute(lock_path)
		return {"ok": false, "error": "opening_locked"}
	if str(candidate.opening_styles.get(hero, "")) == requested:
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		_read_error = ""
		return {"ok": true, "opening_style": requested, "profile": summary()}
	if requested.is_empty():
		candidate.opening_styles.erase(hero)
	else:
		candidate.opening_styles[hero] = requested
	var written: bool = _write_locked(candidate)
	DirAccess.remove_absolute(lock_path)
	if not written:
		return {"ok": false, "error": "write_failed"}
	return _finish_success(candidate, {"ok": true, "opening_style": requested})

func award_run(receipt: Dictionary) -> Dictionary:
	var reward: Dictionary = reward_for(receipt)
	if not reward.ok:
		return reward
	var lock_path: String = _lock()
	if lock_path.is_empty():
		return {"ok": false, "error": "profile_busy"}
	var disk: Dictionary = _read_disk()
	if not disk.ok:
		DirAccess.remove_absolute(lock_path)
		_read_error = str(disk.error)
		return disk
	var candidate: Dictionary = disk.profile
	if (candidate.receipts as Array).has(reward.run_id):
		DirAccess.remove_absolute(lock_path)
		_state = candidate
		return {"ok": false, "error": "already_awarded"}
	if (candidate.receipts as Array).size() >= MAX_RECEIPTS:
		DirAccess.remove_absolute(lock_path)
		return {"ok": false, "error": "receipt_history_full"}
	var earned_before: Dictionary = _earned_ids(candidate)
	var previous_school := _school_for(candidate)
	var previous_openings := _available_openings(candidate, previous_school)
	var id: String = str(reward.boss)
	var progress: Dictionary = candidate.mastery.get(id, {"xp": 0, "runs": 0, "best_wave": 0})
	var previous: int = int(progress.get("xp", 0))
	# Older accepted v1 profiles may already exceed today's final threshold.
	# Stop new accrual there; never erase historic XP or show a negative reward.
	progress.xp = maxi(previous, mini(xp_for_level(MAX_LEVEL), previous + int(reward.xp)))
	progress.runs = mini(MAX_WALLET, int(progress.runs) + 1)
	progress.best_wave = maxi(int(progress.best_wave), int(reward.waves_cleared))
	candidate.mastery[id] = progress
	var previous_crystals: int = int(candidate.crystals)
	candidate.crystals = mini(MAX_WALLET, previous_crystals + int(reward.crystals))
	candidate.total_runs = mini(MAX_WALLET, int(candidate.total_runs) + 1)
	if bool(reward.won):
		# A v1 victory already opens Nightmare even if an older writer omitted its explicit flag.
		var inherited_win: bool = int(candidate.wins) > 0
		candidate.wins = mini(MAX_WALLET, int(candidate.wins) + 1)
		if not candidate.unlocks.has("difficulty.nightmare"):
			candidate.unlocks.append("difficulty.nightmare")
			if not inherited_win:
				reward["new_unlocks"] = ["difficulty.nightmare"]
	Career.record(candidate.career, reward, receipt)
	candidate.receipts.append(str(reward.run_id))
	var written: bool = _write_locked(candidate)
	DirAccess.remove_absolute(lock_path)
	if not written:
		return {"ok": false, "error": "write_failed"}
	reward["xp"] = int(progress.xp) - previous
	reward["crystals"] = int(candidate.crystals) - previous_crystals
	reward["mastery_level"] = mastery_level(int(progress.xp))
	# A real threshold can qualify a different, previously played hero. Announce
	# exactly the new moves, not every school-eligible move on every receipt.
	var school := _school_for(candidate)
	var opened := _available_openings(candidate, school)
	var new_openings: Array[String] = []
	for key: String in opened:
		if not previous_openings.has(key):
			new_openings.append(str(opened[key]))
	var new_school: Array[String] = []
	for level: int in school:
		if bool(school[level].active) and not bool(previous_school[level].active):
			new_school.append(str(school[level].title))
	reward["new_school"] = new_school
	reward["new_openings"] = new_openings
	return _finish_success(candidate, reward, earned_before)
