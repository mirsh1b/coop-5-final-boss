extends SceneTree

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Profile = preload("res://scripts/progression/profile_store.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Host = preload("res://scripts/run_host.gd")
var failures: Array[String] = []
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)

func receipt(id: String) -> Dictionary:
	return {"run_id":id,"boss":"vulkan","mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"}

func _initialize() -> void:
	var folder := "user://opening-audit-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var path := folder.path_join("profile.json")
	var file := ProjectSettings.globalize_path(path)
	var p: Profile = Profile.new(path)
	var original := p.load_from_disk()
	check(original.mastery.vulkan.openings.size() == 2 and p.opening_styles().is_empty(), "no free selection; two distinct visible thresholds")
	check(not p.set_opening_style("vulkan", "forge_breath").ok and not FileAccess.file_exists(path), "fresh profile cannot equip or write an unearned choice")
	var one := p.award_run(receipt("first"))
	check(one.ok and one.xp == 590 and one.mastery_level < 10 and one.new_openings.is_empty(), "first normal Quick keeps documented earnings, not a fictional immediate mastery grant")
	var two := p.award_run(receipt("second"))
	check(two.ok and two.xp == 590 and two.mastery_level >= 10 and two.new_openings == ["Дыхание домны"], "second normal Quick earns a named start")
	check(p.opening_styles().is_empty() and not p.set_opening_style("mortis", "borrowed_breath").ok, "no automatic change and earned hero cannot grant another hero a move")
	var prior := p.summary()
	var selected := p.set_opening_style("vulkan", "forge_breath")
	check(selected.ok and p.opening_styles() == {"vulkan":"forge_breath"}, "explicitly choose one move")
	check(selected.profile.crystals == prior.crystals and selected.profile.total_runs == prior.total_runs and selected.profile.mastery.vulkan.xp == prior.mastery.vulkan.xp, "selection never spends, pays or invents a run")
	var reopened: Profile = Profile.new(path)
	check(reopened.load_from_disk() == selected.profile and reopened.opening_styles() == p.opening_styles(), "exactly restored after restart")
	var bytes := FileAccess.get_file_as_string(path)
	check(not reopened.award_run(receipt("second")).ok and FileAccess.get_file_as_string(path) == bytes, "replayed reward cannot alter a loadout or wallet")
	check(not reopened.set_opening_style("vulkan","grave_warden").ok and not reopened.set_opening_style("unknown","anything").ok, "wrong hero and unrecognized option rejected")
	# Six normal Quick wins reach rank 25. A pack-origin cast still needs ownership.
	for i: int in range(3, 7):
		p.award_run(receipt("clear-%d" % i))
	check(p.summary().mastery.vulkan.level >= 25 and not p.set_opening_style("vulkan", "crater_seal").ok, "second route needs its original pack as well as mastery")
	var expanded := p.purchase("draft.ember_ledger")
	check(expanded.new_openings == ["Печать жерла"], "buying a prerequisite announces the already-mastered opening")
	check(expanded.ok and p.set_opening_style("vulkan","crater_seal").ok and p.opening_styles() == {"vulkan":"crater_seal"}, "second loadout replaces first, never stacks with it")
	check(p.set_opening_style("vulkan", "").ok and p.opening_styles().is_empty(), "restoring ordinary kit is free and reversible")
	for h: Dictionary in Catalog.roster(false):
		var routes := Catalog.mastery_openings(str(h.id))
		check(routes.size() == 2 and routes[0].level == 10 and routes[1].level == 25, str(h.id) + " two genuine milestones")
		for route: Dictionary in routes:
			var b: Build = Build.new(str(h.id))
			var base := b.snapshot()
			check(b.install_mastery_opening(str(route.id)), str(h.id) + ": installed " + str(route.id))
			var changed := b.snapshot()
			check(changed.variants == {str(route.slot):str(route.id)} and changed.picks == 0 and changed.upgrades.is_empty() and changed.relics.is_empty(), "exactly one replaced action, never a free card")
			check(not b.install_mastery_opening(str(routes[0].id)) and changed.resonances.is_empty(), "no stacked opening")
			for k: String in Build.DEFAULT_STATS:
				check(is_equal_approx(float(base[k]), float(changed[k])), str(h.id) + ": unchanged opening " + k)
			for card: Dictionary in Catalog.upgrades():
				if card.get("variant") == route.id:
					check(not b.can_apply_upgrade(card.id, 10), "draft will not reoffer the installed skill")
	var config := {"mode":"quick", "difficulty":3, "players": {0:{"boss":"vulkan", "opening_style":"forge_breath"}, 1:{"boss":"mortis"}}}
	var host: Host = Host.new()
	check(host.configure(config) and host.begin() and host.director.wave == 1, "normal host starts")
	check(host.build_for(0).variants == {"e":"forge_breath"} and host.build_for(1).variants.is_empty(), "base and earned seats coexist from wave one")
	var daily: Host = Host.new()
	config["challenge_day"] = "2026-12-17"
	check(daily.configure(config) and daily.begin() and daily.build_for(0).variants.is_empty(), "daily starts remain common even with a persisted selection")
	var legacy_path := folder.path_join("legacy.json")
	var legacy_bytes := '{"version":1,"crystals":7,"total_runs":2,"wins":2,"receipts":["a","b"],"mastery":{"vulkan":{"xp":1180,"runs":2,"best_wave":15}}}'
	var legacy_file := FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy_file.store_string(legacy_bytes)
	legacy_file.close()
	var migrated: Profile = Profile.new(legacy_path)
	var v1 := migrated.load_from_disk()
	check(v1.mastery.vulkan.openings[0].available and v1.mastery.vulkan.opening_style.is_empty() and FileAccess.get_file_as_string(legacy_path) == legacy_bytes, "earned v1 mastery qualifies without rewriting or forcing a new kit")
	check(migrated.set_opening_style("vulkan","forge_breath").ok and migrated.summary().crystals == 7 and migrated.summary().total_runs == 2, "preserve previous economy while opting in")
	for f: String in [file, ProjectSettings.globalize_path(legacy_path), ProjectSettings.globalize_path(folder)]:
		DirAccess.remove_absolute(f)
	if failures.is_empty():
		print("MASTERY START PASS: %d checks; 12 actual moves, 2/6 Quick rank breakpoints, no stat stacking, reversible old-profile selection, seat-scoped and daily-safe." % checks)
	else:
		for explanation: String in failures:
			push_error(explanation)
	quit(0 if failures.is_empty() else 1)
