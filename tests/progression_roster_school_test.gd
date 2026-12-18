extends SceneTree

const Profile = preload("res://scripts/progression/profile_store.gd")
const School = preload("res://scripts/progression/roster_school.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Plan = ["vulkan","vulkan","mortis","gromm","mortis","gromm","zevron","vulkan","drakar","gromm","glups","zevron","drakar","glups","mortis","zevron"]
const Shop = ["hero.gromm", "hero.zevron", "hero.drakar", "hero.glups", "draft.ember_ledger", "draft.bone_registry", "draft.half_throne", "draft.storm_mason"]
var checks := 0
var failures: Array[String] = []

func check(condition: bool, why: String) -> void:
	checks += 1
	if not condition:
		failures.append(why)

func row(xp: int, wave := 15) -> Dictionary:
	return {"xp":xp, "best_wave":wave, "runs":1}

func _initialize() -> void:
	var one := {"a":row(10_000_000)}
	check(School.evaluate(one)[10].xp == 1200 and not School.evaluate(one)[10].active and School.evaluate(one)[25].xp == 2400, "one old overcap hero cannot dominate either cooperative track")
	var low := {"a":row(1099),"b":row(1100)}
	check(not School.evaluate(low)[10].active, "2199 is below first threshold")
	low.a.xp += 1
	check(School.evaluate(low)[10].active and School.qualifies(School.evaluate(low), 10, row(160,5)) and not School.qualifies(School.evaluate(low), 10, row(160,4)), "first threshold and exact own wave requirement")
	var high := {"a":row(2400), "b":row(2400), "c":row(2100), "d":row(2099)}
	check(not School.evaluate(high)[25].active, "8999 is below the advanced threshold")
	high.d.xp += 1
	check(School.evaluate(high)[25].active and School.qualifies(School.evaluate(high),25,row(320,10)) and not School.qualifies(School.evaluate(high),25,row(320,9)), "9000 and a genuine tenth wave qualify")
	high.b.runs = 0
	check(not School.evaluate(high)[25].active and School.evaluate(high)[25].heroes == 3, "no credited run never counts as real training")
	var folder := "user://school-audit-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var path := folder.path_join("profile.json")
	var p := Profile.new(path)
	var fresh := p.load_from_disk()
	check(not fresh.roster_school[10].active and not FileAccess.file_exists(path), "no free training or save on read")
	var spent := 0
	var personal := {}
	var first_opened := 0
	var veteran_opened := 0
	for ix: int in range(Plan.size()):
		var id: String = Plan[ix]
		check(p.can_select_boss(id), "real affordable roster progression at outing %d" % (ix+1))
		var receipt := {"run_id":"school-clear-%02d" % ix, "boss":id, "waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"}
		var reward := p.award_run(receipt)
		check(reward.get("ok",false) and reward.xp == 590 and reward.crystals == 39, "original economy preserved at outing %d" % (ix+1))
		personal[id] = int(personal.get(id, 0)) + 590
		for hero: Dictionary in Catalog.roster(false):
			check(int(reward.profile.mastery[hero.id].xp) == int(personal.get(hero.id,0)), "no phantom personal XP for " + str(hero.id))
		if "Практика" in reward.new_school:
			first_opened += 1
			check(ix == 3 and "Плата живым" in reward.new_openings, "fourth result recognizes a different already-played hero's first sidegrade")
		if "Специализация" in reward.new_school:
			veteran_opened += 1
			check(ix == 15 and reward.new_openings.size() == 6, "sixteen paid results unlock all six second routes once")
		check(bool(reward.profile.roster_school[25].active) == (ix >= 15), "no early veteran bypass")
		if ix == 3:
			check(not p.can_select_boss("glups") and not p.set_opening_style("glups","silt_field").ok, "school never bypasses roster purchase or actual play")
		if ix == 6:
			check(not p.set_opening_style("drakar","embers_nest").ok, "purchased but never played hero cannot borrow a move")
		for item: String in Shop:
			if not p.is_unlocked(item):
				var bought := p.purchase(item)
				if not bought.ok:
					break
				spent += int(bought.cost)
	check(first_opened == 1 and veteran_opened == 1, "each threshold announced once")
	var ending := p.summary()
	check(ending.total_runs == 16 and ending.wins == 16 and ending.crystals == 16 * 39 - spent and spent == 320, "full roster and four packs were earned, not gifted")
	check(ending.roster_school[25].xp == 9440 and ending.roster_school[25].heroes == 6 and p.opening_styles().is_empty(), "activation never forces a loadout")
	var before := FileAccess.get_file_as_string(path)
	var reopened := Profile.new(path)
	check(reopened.load_from_disk() == ending and FileAccess.get_file_as_string(path) == before, "no disk migration on read")
	check(not reopened.award_run({"run_id":"school-clear-15","boss":"zevron","waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"}).ok and FileAccess.get_file_as_string(path) == before, "duplicate cannot retrigger school or rewards")
	for hero: Dictionary in Catalog.roster(false):
		var slots: Array = ending.mastery[hero.id].openings
		check(ending.mastery[hero.id].level < 25 and slots[0].available and slots[1].available and slots[1].basis == "school", "advanced route earned through variety, not manufactured rank: " + str(hero.id))
		for option: Dictionary in slots:
			check(reopened.set_opening_style(str(hero.id), str(option.id)).ok and reopened.opening_styles().get(hero.id) == option.id, "either earned sidegrade uses one explicit slot on " + str(hero.id))
	check(reopened.summary().crystals == ending.crystals and reopened.summary().mastery.vulkan.xp == ending.mastery.vulkan.xp, "no new costs or XP conversion when equipping")
	# A historical v1 file may contain unknown or not-owned mastery rows. They
	# must survive a read byte-for-byte, not contribute hidden school credit.
	var legacy_path := folder.path_join("legacy.json")
	var old := {"version":1,"mastery":{"vulkan":row(2400),"mortis":row(2400),"gromm":row(2400),"future_boss":row(10_000_000)},"total_runs":5,"wins":3,"crystals":15}
	var writer := FileAccess.open(legacy_path, FileAccess.WRITE)
	writer.store_string(JSON.stringify(old))
	writer.close()
	var legacy := Profile.new(legacy_path)
	var restored := legacy.load_from_disk()
	check(restored.read_error.is_empty() and restored.roster_school[25].heroes == 2 and restored.roster_school[25].xp == 4800 and FileAccess.get_file_as_string(legacy_path) == JSON.stringify(old), "owned and enabled rows only; legacy archive unmodified")
	for f: String in [path, legacy_path, folder]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	if failures.is_empty():
		print("ROSTER SCHOOL PASS: %d checks; 4/16 Normal Quick receipt milestones, all 12 selectable by outing 16, exact wealth/XP, no writes on read." % checks)
	else:
		for why: String in failures:
			push_error(why)
	quit(0 if failures.is_empty() else 1)
