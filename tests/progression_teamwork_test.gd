extends SceneTree

const Profile = preload("res://scripts/progression/profile_store.gd")
var failures: Array[String] = []
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)

func receipt(id: String, won: bool, team: Dictionary = {}, personal: Dictionary = {}) -> Dictionary:
	return {"run_id":id,"boss":"mortis","partner_boss":"vulkan","mode":"quick","difficulty":2,
		"waves_cleared":15 if won else 3,"outcome":"win" if won else "defeat","teamwork":team,"stats":personal}

func goal(profile: Dictionary, id: String) -> Dictionary:
	for g: Dictionary in profile.career.achievements:
		if g.id == id:
			return g
	return {}

func _initialize() -> void:
	var folder := "user://team-career-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var path := folder.path_join("career.json")
	var absolute := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	# Wins and best revives from unrelated old runs do not prove a joint rescue win.
	var legacy := '{"version":1,"total_runs":2,"wins":1,"crystals":8,"career":{"bests":{"revives":2},"modes":{"quick":{"wins":1,"runs":2,"fastest_normal_win":925}}}}'
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(legacy)
	f.close()
	var p: Profile = Profile.new(path)
	var old := p.load_from_disk()
	check(old.career.total == 29 and not goal(old,"in_unison").unlocked and not goal(old,"won_after_rescue").unlocked, "no invented team history during migration")
	check(goal(old,"offer_a_hand").unlocked and FileAccess.get_file_as_string(path) == legacy, "previous personal achievements and exact bytes survive a read")
	check(str(goal(old,"twelve_minutes").detail).contains("15:25") and str(goal(old,"twelve_minutes").detail).contains("15:00"), "real qualifying speed record compared to the actual threshold")
	var first := receipt("loss", false, {"pair_casts":4,"manual_rescue":true})
	var progress := p.award_run(first)
	check(progress.ok and progress.profile.crystals == 14 and goal(progress.profile,"in_unison").progress == 4, "authentic shared actions in a completed loss count; pay rate unchanged")
	check(not goal(progress.profile,"won_after_rescue").unlocked, "a rescue on defeat is not a comeback victory")
	check(progress.profile.career.next[0].id == "in_unison", "a 4/5 pair milestone genuinely outranks never-attempted goals")
	var previous := FileAccess.get_file_as_string(path)
	check(not p.award_run(first).ok and FileAccess.get_file_as_string(path) == previous, "replayed client result cannot double-count the team")
	for bad: Variant in [INF, -3, 0.1, true, 10_000_000]:
		var invalid := p.award_run(receipt("bad-"+str(checks), true, {"pair_casts":bad,"manual_rescue":1}))
		check(invalid.ok and goal(invalid.profile,"in_unison").progress == 4 and not goal(invalid.profile,"won_after_rescue").unlocked, "malformed optional team evidence cannot mint badges or block a valid base award")
	var finish := p.award_run(receipt("duo-victory", true, {"pair_casts":1,"manual_rescue":true}, {"revives":0,"downs":1}))
	var ids: Array = (finish.new_achievements as Array).map(func(badge: Dictionary) -> String: return str(badge.id))
	check(finish.ok and "in_unison" in ids and "won_after_rescue" in ids, "rescued participant earns each shared milestone once")
	check(not goal(finish.profile,"unscathed").unlocked and goal(finish.profile,"in_unison").progress == 5, "does not fake flawless personal credit")
	check(Profile.new(path).load_from_disk() == finish.profile, "persisted team records and recommendations stable")
	var broken := '{"version":1,"career":{"teamwork":{"pair_casts":-1}}}'
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(broken)
	out.close()
	var unreadable: Profile = Profile.new(path)
	check(unreadable.load_from_disk().read_error == "profile_unreadable" and not unreadable.award_run(receipt("ignore",true)).ok and FileAccess.get_file_as_string(path) == broken, "invalid career state fails closed without data loss")
	DirAccess.remove_absolute(absolute)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	if failures.is_empty():
		print("TEAM CAREER PASS: %d checks of honest shared versus personal thresholds, old saves, replay, invalid metrics, and actionable next goals." % checks)
	else:
		for msg: String in failures:
			push_error(msg)
	quit(0 if failures.is_empty() else 1)
