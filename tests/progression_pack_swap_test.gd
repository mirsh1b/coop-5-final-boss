extends SceneTree
## Local publication transaction. No campaign timing or live LAN simulation here.
const Profile = preload("res://scripts/progression/profile_store.gd")
const A := "draft.ember_ledger"
const B := "draft.bone_registry"
const C := "draft.half_throne"
const D := "draft.storm_mason"
var failures: Array[String] = []
var checks := 0
var events := 0

func _initialize() -> void:
	var path := "user://pack-swap-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	var live := Profile.new(path)
	for i in range(3):
		var r := live.award_run({"run_id":"pack-swap-fixture-%d" % i,"boss":"mortis","waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"})
		check(r.ok, "profile fixture uses ordinary accepted receipt")
	# Order deliberately disagrees with catalog order, as real purchases can.
	for id in [B, A, C, D]: check(live.purchase(id).ok, "owned fixture pack: " + id)
	var original := live.summary()
	var baseline := FileAccess.get_file_as_string(path)
	check(original.equipped_packs == [A,B] and original.crystals == 13, "known loadout and balance")
	live.changed.connect(func(_view: Dictionary) -> void: events += 1)
	for invalid in [[A,A,[A,B]], [A,C,[A]], [A,C,[A,A]], [A,C,[A,D]], [C,A,[A,B]], ["hero.gromm",C,[A,B]], [A,"hero.gromm",[A,B]], [A,"draft.unknown",[A,B]]]:
		var r := live.replace_draft_pack(invalid[0], invalid[1], invalid[2])
		check(not r.ok and FileAccess.get_file_as_string(path) == baseline and events == 0, "invalid/stale quote never writes")
	var lock_dir := ProjectSettings.globalize_path(path) + ".lock"
	check(DirAccess.make_dir_absolute(lock_dir) == OK, "simulated concurrent writer holds profile lease")
	var busy := live.replace_draft_pack(A,C,[A,B])
	check(not busy.ok and busy.error == "profile_busy" and FileAccess.get_file_as_string(path) == baseline and events == 0, "busy leaves BOTH original slots untouched")
	DirAccess.remove_absolute(lock_dir)
	var old_view := Profile.new(path)
	old_view.load_from_disk()
	var answer := live.replace_draft_pack(B,C,[A,B])
	check(answer.ok and events == 1, "exactly one successful publication for the two-slot replacement")
	var after := live.summary()
	check(after.equipped_packs == [A,C] and after.crystals == original.crystals and after.unlocks == original.unlocks, "only chosen slot changed; no ownership/wallet changes")
	check(after.mastery == original.mastery and after.career == original.career and after.total_runs == original.total_runs, "history and unlock conditions intact")
	var persisted := FileAccess.get_file_as_string(path)
	var stale := old_view.replace_draft_pack(A,D,[A,B])
	check(not stale.ok and stale.error == "loadout_changed" and FileAccess.get_file_as_string(path) == persisted, "stale other-window selection cannot replace its former pair")
	check(not live.replace_draft_pack(B,C,[A,B]).ok and events == 1 and FileAccess.get_file_as_string(path) == persisted, "double click cannot apply twice or undo")
	check(Profile.new(path).load_from_disk() == after, "re-open produces the exact published profile")
	var disabled := Profile.new(path, false)
	disabled.load_from_disk()
	check(not disabled.replace_draft_pack(A,B,[A,C]).ok and FileAccess.get_file_as_string(path) == persisted, "unimplemented packs fail closed")
	var future := FileAccess.open(path, FileAccess.WRITE)
	future.store_string('{"version":99,"unknown":"untouched"}')
	future.close()
	var before_future := FileAccess.get_file_as_string(path)
	var unsupported := live.replace_draft_pack(A,B,[A,C])
	check(not unsupported.ok and unsupported.error == "unsupported_profile" and FileAccess.get_file_as_string(path) == before_future, "future schema never rewritten")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for failure in failures: push_error("PACK REPLACE FAIL " + failure)
	if failures.is_empty(): print("PASS atomic two-slot pack exchange: same bank/ownership, validated quote, busy/future/double-click no-write, reload; checks=", checks)
	quit(0 if failures.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)
