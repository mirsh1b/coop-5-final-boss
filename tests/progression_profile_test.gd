extends SceneTree

const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
var failures: Array[String] = []
var events: int = 0

func check(value: bool, why: String) -> void:
	if not value:
		failures.append(why)

func _event(_summary: Dictionary) -> void:
	events += 1

func result(id: String, outcome: String = "win", waves: int = 15, mode: String = "quick") -> Dictionary:
	return {"run_id": id, "boss": "mortis", "waves_cleared": waves, "mode": mode, "difficulty": 2, "outcome": outcome}

func _initialize() -> void:
	var salt: String = Crypto.new().generate_random_bytes(8).hex_encode()
	var folder: String = "user://progression-qa-" + salt
	var profile_file: String = folder.path_join("career.json")
	var profile: Profile = Profile.new(profile_file)
	profile.changed.connect(_event)
	var tree: Dictionary = profile.load_from_disk()
	check(tree.crystals == 0 and tree.mastery.mortis.level == 1 and tree.unlocked_difficulties == [1, 2, 3], "clean local profile")
	check(not FileAccess.file_exists(profile_file) and events == 0, "reading a clean slot must not write")
	check(profile.can_select_boss("vulkan") and profile.can_select_boss("mortis") and not profile.can_select_boss("gromm"), "two free heroes")
	check(not profile.purchase("draft.bone_registry").ok, "no credit purchase")
	check(not profile.purchase("difficulty.nightmare").ok, "can't buy around the first-clear gate")

	var reward: Dictionary = profile.award_run(result("verified-room-1"))
	check(reward.ok and reward.crystals == 39 and reward.xp == 590, "documented Quick payout on actual clear")
	check(reward.profile.nightmare_unlocked and reward.profile.unlocked_difficulties == [1, 2, 3, 4] and events == 1, "first win unlocks difficulty once")
	check(reward.profile.mastery.mortis.level > 1 and reward.profile.mastery.vulkan.level == 1 and reward.profile.mastery.mortis.best_wave == 15, "personal mastery follows the played boss")
	var receipt_bytes: String = FileAccess.get_file_as_string(profile_file)
	check(not receipt_bytes.is_empty(), "transaction persisted")
	var another: Profile = Profile.new(profile_file)
	check(another.load_from_disk() == profile.summary(), "stays identical through a reload")
	check(not another.award_run(result("verified-room-1")).ok and FileAccess.get_file_as_string(profile_file) == receipt_bytes, "reconnect/replay no double credit and no write")
	check(not another.award_run(result("impossible", "win", 14)).ok, "premature win rejected")
	var corrupt: Dictionary = result("not-integral")
	corrupt.waves_cleared = 14.99
	check(not another.award_run(corrupt).ok, "reject non-integral authority receipt")
	check(not another.award_run(result("empty-room", "defeat", 0)).ok, "no participation farming")

	var purchase: Dictionary = profile.purchase("draft.bone_registry")
	check(purchase.ok and purchase.profile.crystals == 17 and purchase.equipped, "real first-clear affordability and automatic equip")
	check(profile.draft_unlocks() == ["draft.bone_registry"], "only equipped unlocks exposed for optional draft choices")
	var committed: String = FileAccess.get_file_as_string(profile_file)
	check(not another.purchase("draft.bone_registry").ok and FileAccess.get_file_as_string(profile_file) == committed, "a stale menu cannot spend twice")
	var run: Build = Build.new("mortis")
	var found: bool = false
	for seed: int in range(40):
		var authorized: Draft = Draft.new()
		authorized.configure(seed, "equipped%d" % seed)
		var with_pack: Dictionary = authorized.open_offer(1, 2, run, profile.draft_unlocks())
		var unauthorized: Draft = Draft.new()
		unauthorized.configure(seed, "unequipped%d" % seed)
		var without_pack: Dictionary = unauthorized.open_offer(1, 2, run)
		for choice: Dictionary in without_pack.cards:
			check(not str(choice.id).begins_with("bone_registry."), "locked card did not leak into a run")
		for choice: Dictionary in with_pack.cards:
			if str(choice.id).begins_with("bone_registry."):
				found = true
		if found:
			break
	check(found, "an equipped purchase expands the real pool by the second break")
	check(profile.set_draft_pack("draft.bone_registry", false).ok and profile.draft_unlocks().is_empty(), "can exclude bought choices without losing the purchase")
	check(profile.set_draft_pack("draft.bone_registry", true).ok, "can equip again")

	var loss: Dictionary = another.award_run(result("second-room", "defeat", 4))
	check(loss.ok and loss.crystals == 8 and loss.xp == 112 and loss.profile.wins == 1, "real progress even on defeat, without false win")
	for index: int in range(21):
		var late: Dictionary = profile.award_run(result("very-late-%d" % index))
		check(late.ok, "persistent reward " + str(index))
	check(profile.summary().mastery.mortis.level == 50, "mastery cap fifty")
	check(profile.summary().mastery.mortis.xp == Profile.xp_for_level(50), "no invisible XP growth past mastery cap")
	check(profile.purchase("draft.ember_ledger").ok, "another class pack purchase")
	var third: Dictionary = profile.purchase("draft.half_throne")
	check(third.ok and not third.equipped and profile.draft_unlocks().size() == 2, "third catalogue pack does not silently exceed two equip slots")
	check(not profile.set_draft_pack("draft.half_throne", true).ok, "explicit slots constraint")
	check(profile.set_draft_pack("draft.ember_ledger", false).ok and profile.set_draft_pack("draft.half_throne", true).ok, "real configurable loadout")
	check(Profile.new(profile_file).load_from_disk().equipped_packs == profile.draft_unlocks(), "loadout persists after re-opening")

	var roster_file: String = folder.path_join("roster.json")
	var roster: Profile = Profile.new(roster_file)
	check(not roster.can_select_boss("gromm") and not roster.can_select_boss("zevron"), "implemented heroes are still earned")
	check(not roster.purchase("hero.gromm").ok and not roster.purchase("hero.zevron").ok, "no spending from a fresh wallet")
	check(roster.award_run(result("roster-clear-1")).ok, "roster first verified receipt")
	check(not roster.purchase("hero.zevron").ok, "one normal Quick clear is short of Zevron")
	var quoted_bytes := FileAccess.get_file_as_string(roster_file)
	var stale_quote := roster.purchase("hero.gromm", 41)
	check(not stale_quote.ok and stale_quote.error == "stale_quote" and not roster.can_select_boss("gromm") and FileAccess.get_file_as_string(roster_file) == quoted_bytes, "a stale but still affordable quote cannot debit the newer local wallet")
	check(roster.purchase("hero.gromm", 39).ok and roster.can_select_boss("gromm") and roster.summary().crystals == 7, "first normal Quick clear buys Gromm for 32")
	check(not roster.purchase("hero.gromm").ok, "can't buy Gromm twice")
	check(roster.award_run(result("roster-clear-2")).ok and not roster.purchase("hero.zevron").ok, "46 crystals are still below Zevron's 48")
	check(roster.award_run(result("roster-wave-1", "defeat", 1)).ok, "actual additional wave earns 2 crystals")
	check(roster.purchase("hero.zevron").ok and roster.summary().crystals == 0, "Zevron unlocks at exactly 48")
	var reopened_roster: Profile = Profile.new(roster_file)
	reopened_roster.load_from_disk()
	check(reopened_roster.can_select_boss("gromm") and reopened_roster.can_select_boss("zevron"), "earned heroes remain selectable after reopening")
	check(not reopened_roster.can_select_boss("drakar") and not reopened_roster.can_select_boss("glups"), "the last two characters are earned")
	for hero: String in ["drakar", "glups"]:
		var late_roster: Profile = Profile.new(folder.path_join(hero + ".json"))
		check(late_roster.award_run(result("late-clear-1")).ok and not late_roster.purchase("hero." + hero).ok, hero + " cannot be bought after one Quick clear")
		check(late_roster.award_run(result("late-clear-2")).ok, hero + " second Quick clear gives the real economy")
		var unlocked: Dictionary = late_roster.purchase("hero." + hero)
		check(unlocked.ok and unlocked.cost == (64 if hero == "drakar" else 72) and late_roster.can_select_boss(hero), hero + " earned after two clears")
		var reload_late: Profile = Profile.new(folder.path_join(hero + ".json"))
		reload_late.load_from_disk()
		check(reload_late.can_select_boss(hero) and not reload_late.purchase("hero." + hero).ok, hero + " permanent unlock without double spend")

	# V1 accepted XP above the current cap. Preserve that known history without
	# promising negative XP, or more crystals than the wallet can actually store.
	var cap_file: String = folder.path_join("capped.json")
	var archived_xp := Profile.xp_for_level(Profile.MAX_LEVEL) + 999
	var cap_save := {"version":1,"mastery":{"mortis":{"xp":archived_xp,"runs":35,"best_wave":15}},"crystals":Profile.MAX_WALLET-1,"total_runs":35,"wins":20,"receipts":["old-win"]}
	var cap_writer := FileAccess.open(cap_file, FileAccess.WRITE)
	cap_writer.store_string(JSON.stringify(cap_save))
	cap_writer.close()
	var capped := Profile.new(cap_file)
	var cap_read := capped.load_from_disk()
	check(cap_read.read_error.is_empty() and cap_read.mastery.mortis.xp == archived_xp and cap_read.mastery.mortis.xp_in_level == 0 and FileAccess.get_file_as_string(cap_file) == JSON.stringify(cap_save), "accepted older max mastery reads unchanged with no phantom next level")
	var limited := capped.award_run(result("one-more-journey"))
	check(limited.ok and limited.xp == 0 and limited.crystals == 1 and limited.profile.crystals == Profile.MAX_WALLET and limited.profile.mastery.mortis.xp == archived_xp and limited.profile.wins == 21, "old XP stays monotone and the receipt reflects the crystals actually paid")
	var full := capped.award_run(result("last-at-cap"))
	check(full.ok and full.xp == 0 and full.crystals == 0 and full.profile.wins == 22, "a full wallet and maxed mastery do not suppress a new win or invent rewards")
	var capped_bytes := FileAccess.get_file_as_string(cap_file)
	var capped_reopened := Profile.new(cap_file)
	check(capped_reopened.load_from_disk().mastery.mortis.xp == archived_xp and not capped_reopened.award_run(result("last-at-cap")).ok and FileAccess.get_file_as_string(cap_file) == capped_bytes, "reopen and duplicate never rewrite or reduce archived progress")

	var bad_file: String = folder.path_join("unrecognized.json")
	var file: FileAccess = FileAccess.open(bad_file, FileAccess.WRITE)
	file.store_string('{"version":9,"unknown":"keep"}')
	file.close()
	var unchanged: String = FileAccess.get_file_as_string(bad_file)
	var future: Profile = Profile.new(bad_file)
	check(future.load_from_disk().read_error == "unsupported_profile", "unknown future version recognized")
	check(not future.award_run(result("must-not-write")).ok and FileAccess.get_file_as_string(bad_file) == unchanged, "fail closed, preserve unrecognized data")

	# Cleanup only directories and files created by this explicitly isolated fixture.
	for path: String in [profile_file, roster_file, folder.path_join("drakar.json"), folder.path_join("glups.json"), cap_file, bad_file, folder]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures.is_empty():
		print("Local profile PASS: versioned atomic persistence, one receipt/award, finite mastery, first-win difficulty, real equipped draft packs, future-profile preservation")
	else:
		for failure: String in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)
