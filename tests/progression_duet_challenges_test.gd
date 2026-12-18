extends SceneTree
const Profile = preload("res://scripts/progression/profile_store.gd")
var checks := 0
var errors: Array[String] = []
var p: Profile
var seq := 0
var latest := {}

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: errors.append(why)

func row(state: Dictionary, id: String) -> Dictionary:
	for goal: Dictionary in state.career.achievements:
		if goal.id == id: return goal
	return {}

func grant(a: String,b: String,mode: String="quick",tier: int=2,waves: int=15,won: bool=true) -> Dictionary:
	seq += 1
	check(p.can_select_boss(a),"local seat legitimately owns its chosen hero")
	latest={"run_id":"challenge-%s"%seq,"boss":a,"partner_boss":b,"mode":mode,"difficulty":tier,"waves_cleared":waves,"outcome":"win" if won else "defeat"}
	var r:=p.award_run(latest)
	check(r.ok,"legitimate terminal receipt accepted")
	return r

func _initialize() -> void:
	var folder := "user://qa-duet-challenges-"+Crypto.new().generate_random_bytes(6).hex_encode()
	var path := folder.path_join("actual.json")
	p=Profile.new(path)
	var first:=p.load_from_disk()
	check(first.career.total==29 and first.career.completed==0 and not FileAccess.file_exists(path),"no invented claims on first read")
	var mirror:=grant("vulkan","vulkan")
	check(row(mirror.profile,"same_throne").unlocked and row(mirror.profile,"closed_triangle").progress==0 and row(mirror.profile,"six_seats").progress==0,"mirror qualifies only as mirror, never two distinct participants")
	var edge:=grant("vulkan","mortis")
	var reverse:=grant("mortis","vulkan","quick",4)
	check(row(edge.profile,"closed_triangle").progress==1 and row(reverse.profile,"closed_triangle").progress==1 and row(reverse.profile,"six_seats").progress==1,"seat order and duplicate victory do not create new edges")
	check(row(reverse.profile,"double_nightfall").progress==1 and row(reverse.profile,"three_fronts").progress==1,"one real mode and one real Nightmare mode")
	grant("vulkan","gromm","classic",3,30)
	var triangle:=grant("mortis","gromm")
	check(row(triangle.profile,"closed_triangle").unlocked and row(triangle.profile,"six_seats").progress==1,"triangle earned; no three disjoint teams hidden inside it")
	var both:=grant("vulkan","mortis","classic",4,30)
	check(row(both.profile,"double_nightfall").unlocked and row(both.profile,"three_fronts").progress==2,"both distinct Nightmare wins, not an Endless clear")
	var shortfall:=grant("mortis","vulkan","endless",2,14,false)
	check(row(shortfall.profile,"three_fronts").progress==2,"14 Endless waves cannot finish a 15-wave goal")
	var fronts:=grant("mortis","vulkan","endless",2,15,false)
	check(row(fronts.profile,"three_fronts").unlocked,"the 15th real Endless wave qualifies; no impossible Endless victory required")
	check(p.purchase("hero.gromm").ok and p.purchase("hero.drakar").ok,"new participants bought through the real earned wallet")
	var second:=grant("gromm","zevron")
	check(row(second.profile,"six_seats").progress==2,"two admissible disjoint wins")
	var relay:=grant("drakar","glups")
	check(row(relay.profile,"six_seats").unlocked and relay.crystals==39 and relay.xp==590,"six different heroes across three pairs; base economy unchanged")
	var stored:=FileAccess.get_file_as_string(path)
	check(not p.award_run(latest).ok and FileAccess.get_file_as_string(path)==stored and Profile.new(path).load_from_disk()==relay.profile,"duplicate and cold read do not rewrite or re-award")
	var old_path:=folder.path_join("old.json")
	var legacy:='{"version":1,"total_runs":22,"wins":20,"career":{"winning_heroes":{"vulkan":10,"mortis":10}}}'
	var file:=FileAccess.open(old_path,FileAccess.WRITE)
	file.store_string(legacy); file.close()
	var coarse:=Profile.new(old_path).load_from_disk()
	for id: String in ["same_throne","closed_triangle","six_seats","three_fronts","double_nightfall"]:
		check(row(coarse,id).progress==0,"coarse older totals never invent " + id)
	check(FileAccess.get_file_as_string(old_path)==legacy,"reading an existing save is byte-for-byte inert")
	for f: String in [path,old_path,folder]: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	if errors.is_empty(): print("DUET CHALLENGES PASS: %d checks; five new non-grinding goals from real accepted profiles, zero new save fields and no guessed partner history."%checks)
	else:
		for why: String in errors: push_error(why)
	quit(0 if errors.is_empty() else 1)
