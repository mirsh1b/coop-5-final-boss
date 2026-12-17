extends SceneTree
## Local fixtures only. No real profile, no normal game save.
const Profile = preload("res://scripts/progression/profile_store.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	var folder: String = "user://career-qa-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var legacy_path: String = folder.path_join("legacy.json")
	var speed_path: String = folder.path_join("speed.json")
	var damaged_path: String = folder.path_join("damaged.json")
	var clean: Profile = Profile.new(legacy_path)
	var fresh: Dictionary = clean.load_from_disk()
	_check(fresh.career.completed == 0 and fresh.career.total == 22 and fresh.career.records.is_empty(), "fresh profiles don't claim medals or zero-second records")
	_check(fresh.career.next.size() == 3 and fresh.mastery.vulkan.milestone.next_level == 10, "real first mastery target and varied suggestions")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var raw_fixture: String = '{"version":1,"crystals":48,"total_runs":2,"wins":1,"unlocks":["hero.gromm"],"receipts":["legacy-first"],"mastery":{"mortis":{"xp":590,"runs":2,"best_wave":15}}}'
	_write(legacy_path, raw_fixture)
	var migrated: Dictionary = clean.load_from_disk()
	_check(migrated.read_error.is_empty() and migrated.total_runs == 2 and migrated.crystals == 48 and int(migrated.mastery.mortis.xp) == 590, "existing v1 wallet and mastery survive")
	_check(_goal(migrated, "hold_the_throne").unlocked and _goal(migrated, "new_face").unlocked, "legacy facts already sufficient for honest compatible badges")
	_check(not _goal(migrated, "unscathed").unlocked and not _goal(migrated, "quick_clear").unlocked, "legacy result doesn't invent no-fall or specific mode")
	_check(_value(migrated, "best_wave") == 15 and _value(migrated, "fastest_quick") == -1, "only records supported by legacy data")
	_check(FileAccess.get_file_as_string(legacy_path) == raw_fixture, "reading legacy profile does not rewrite")
	_check(not clean.award_run(_receipt("legacy-first", "mortis", "quick", 2, 15)).ok and FileAccess.get_file_as_string(legacy_path) == raw_fixture, "legacy receipt remains once-only")
	var normal: Dictionary = _receipt("earned-1", "vulkan", "quick", 2, 15)
	normal["stats"] = {"kills": 121, "damage": 12400.52, "healing": 1004.1, "revives": 1, "downs": 2}
	normal["partner_boss"] = "mortis"
	normal["active_seconds"] = 891.833333332851
	var history: Dictionary = clean.award_run(normal)
	_check(history.ok and history.crystals == 39 and history.xp == 590 and history.profile.crystals == 87, "stats don't alter established economy")
	_check(history.profile.nightmare_unlocked and not history.has("new_unlocks"), "legacy victory already unlocked Nightmare, do not announce it again on migration")
	_check(_value(history.profile, "best_damage") == 12400 and _value(history.profile, "best_healing") == 1004 and _value(history.profile, "best_revives") == 1, "whole HP actually reached in personal records")
	_check(_value(history.profile, "fastest_quick") == 892 and _goal(history.profile, "twelve_minutes").unlocked, "combat seconds, rounded up, meet the real record")
	_check(_goal(history.profile, "trio_of_duets").progress == 1 and _goal(history.profile, "three_masks").progress == 1, "won with a recorded distinct boss pair")
	_check(not _goal(history.profile, "unscathed").unlocked, "downs avoid flawless badge")
	var items: Array = (history.new_achievements as Array).map(func(row: Dictionary) -> String: return str(row.id))
	_check("quick_clear" in items and "battle_surgeon" in items and "offer_a_hand" in items and not "hold_the_throne" in items, "returns only newly witnessed badges")
	var saved: String = FileAccess.get_file_as_string(legacy_path)
	normal.stats.downs = 0
	normal.stats.damage = 20000
	_check(not clean.award_run(normal).ok and FileAccess.get_file_as_string(legacy_path) == saved, "replayed receipt neither improves records nor changes stats")
	var modified: Dictionary = _receipt("earned-2", "mortis", "classic", 3, 30)
	modified["stats"] = {"downs": 0.01, "revives": -5, "damage": INF, "kills": true}
	modified["partner_boss"] = "vulkan"
	var second: Dictionary = clean.award_run(modified)
	_check(second.ok and _goal(second.profile, "classic_clear").unlocked and _goal(second.profile, "hard_clear").unlocked, "normal, classic and hard milestones are separate real results")
	_check(_goal(second.profile, "trio_of_duets").progress == 1, "mirroring positions doesn't invent a new pair")
	_check(_value(second.profile, "best_damage") == 12400 and _value(second.profile, "best_revives") == 1 and not _goal(second.profile, "unscathed").unlocked, "unknown/non-finite metrics don't poison the valid wallet or fake flawlessness")
	var third: Dictionary = _receipt("earned-3", "gromm", "quick", 4, 15)
	third["partner_boss"] = "mortis"
	third["stats"] = {"downs": 0}
	third["active_seconds"] = 833.8
	var finished: Dictionary = clean.award_run(third)
	_check(finished.ok and _goal(finished.profile, "nightmare_clear").unlocked and _goal(finished.profile, "unscathed").unlocked, "real Nightmare and explicit zero-down completion")
	_check(_goal(finished.profile, "three_masks").unlocked and _goal(finished.profile, "trio_of_duets").progress == 2, "three played bosses and two distinct actual partnerships")
	var fourth: Dictionary = _receipt("earned-4", "zevron", "quick", 2, 15)
	fourth["partner_boss"] = "mortis"
	var variety: Dictionary = clean.award_run(fourth)
	_check(variety.ok and _goal(variety.profile, "trio_of_duets").unlocked, "third real pair is counted without separate wallet action")
	var endless: Dictionary = _receipt("endless-boundary", "gromm", "endless", 2, 1001, "defeat")
	var far: Dictionary = clean.award_run(endless)
	var capped: Dictionary = Profile.reward_for(_receipt("endless-benchmark", "gromm", "endless", 2, 1000, "defeat"))
	_check(far.ok and capped.ok and far.crystals == capped.crystals and far.profile.mastery.gromm.best_wave == 1001, "long-endless history valid with bounded payout")
	_check(_value(far.profile, "endless_wave") == 1001 and _goal(far.profile, "second_dawn").unlocked and _goal(far.profile, "last_mastery").unlocked, "endless threshold and actual persistent mastery share the same accepted receipt")
	_check(far.profile.mastery.gromm.milestone.title == "Легенда хребта" and far.profile.mastery.gromm.milestone.next_level == 0, "capstone title at real mastery 50, no phantom level")
	var reloaded: Profile = Profile.new(legacy_path)
	_check(reloaded.load_from_disk() == far.profile, "career record/goal state stable from exact persisted JSON")
	var timing: Profile = Profile.new(speed_path)
	var easy: Dictionary = _receipt("easy-speed", "vulkan", "quick", 1, 15)
	easy["active_seconds"] = 880.0
	_check(not _goal(timing.award_run(easy).profile, "twelve_minutes").unlocked, "Easy record is shown, not used for Normal speed badge")
	var slow: Dictionary = _receipt("normal-missed", "vulkan", "quick", 2, 15)
	slow["active_seconds"] = 900.01
	_check(not _goal(timing.award_run(slow).profile, "twelve_minutes").unlocked, "one centisecond over the cutoff is not rounded into a win")
	var exact: Dictionary = _receipt("normal-exact", "vulkan", "quick", 2, 15)
	exact["active_seconds"] = 900.0
	_check(_goal(timing.award_run(exact).profile, "twelve_minutes").unlocked, "exact Normal threshold earned")
	var mirror: Dictionary = _receipt("legal-mirror", "vulkan", "quick", 2, 15)
	mirror["partner_boss"] = "vulkan"
	mirror["stats"] = {"damage":11999.75, "healing":999.9}
	var shared: Dictionary = timing.award_run(mirror)
	_check(_goal(shared.profile, "trio_of_duets").progress == 1, "two of the same boss are one genuine duet")
	_check(not _goal(shared.profile, "battle_surgeon").unlocked and not _goal(shared.profile, "storm_of_steel").unlocked, "near misses do not round up into threshold badges")
	var saved_mirror: Dictionary = Profile.new(speed_path).load_from_disk()
	_check(_goal(saved_mirror, "trio_of_duets").progress == 1, "legal mirror survives save/reload")
	mirror.run_id = "legal-mirror-again"
	var repeated: Dictionary = timing.award_run(mirror)
	_check(_goal(repeated.profile, "trio_of_duets").progress == 1, "same duet on another run is still one composition")
	var roster: Dictionary = timing.purchase("hero.gromm")
	var bought_badges: Array = (roster.new_achievements as Array).map(func(badge: Dictionary) -> String: return str(badge.id))
	_check(bought_badges == ["new_face"] and roster.name == "Громм", "first paid hero reports the newly earned badge in that same transaction")
	var credit_again: Dictionary = timing.purchase("hero.gromm")
	_check(not credit_again.ok and not credit_again.has("new_achievements"), "retrying a purchase cannot re-announce or re-spend")
	var after_shop: Dictionary = timing.award_run(_receipt("after-shop", "gromm", "quick", 2, 15))
	_check(not (after_shop.new_achievements as Array).any(func(badge: Dictionary) -> bool: return badge.id == "new_face"), "later game cannot duplicate the purchase award")
	var corrupt: String = '{"version":1,"crystals":100,"career":{"modes":{"quick":{"wins":1,"runs":0}}}}'
	_write(damaged_path, corrupt)
	var damaged: Profile = Profile.new(damaged_path)
	_check(damaged.load_from_disk().read_error == "profile_unreadable" and not damaged.award_run(normal).ok, "invalid optional career data fails closed")
	_check(FileAccess.get_file_as_string(damaged_path) == corrupt, "corrupt optional career data is not erased")
	for file_path: String in [legacy_path, speed_path, damaged_path, folder]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
	if failures.is_empty():
		print("Career ledger PASS: %d checks, 22 earned milestones, old profile/replay/records/mode/time thresholds." % checks)
	else:
		for message: String in failures:
			push_error(message)
	quit(0 if failures.is_empty() else 1)


func _receipt(id: String, boss: String, mode: String, difficulty: int, waves: int, outcome: String = "win") -> Dictionary:
	return {"run_id": id, "boss": boss, "mode": mode, "difficulty": difficulty, "waves_cleared": waves, "outcome": outcome}


func _goal(summary: Dictionary, id: String) -> Dictionary:
	for goal: Dictionary in summary.career.achievements:
		if str(goal.id) == id:
			return goal
	return {"unlocked": false, "progress": -1, "target": -1}


func _value(summary: Dictionary, id: String) -> int:
	for row: Dictionary in summary.career.records:
		if str(row.id) == id:
			return int(row.value)
	return -1


func _write(path: String, data: String) -> void:
	var writer: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	writer.store_string(data)
	writer.close()


func _check(condition: bool, why: String) -> void:
	checks += 1
	if not condition:
		failures.append(why)
