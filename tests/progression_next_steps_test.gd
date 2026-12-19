extends SceneTree
## A summary must accurately predict actual existing transactions while leaving
## currency, selected loadouts, receipt IDs, and legacy save bytes untouched.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const PLAN := ["vulkan","vulkan","mortis","gromm","mortis","gromm","zevron","vulkan","drakar","gromm","glups","zevron","drakar","glups","mortis","zevron"]
const SHOP := ["hero.gromm","hero.zevron","hero.drakar","hero.glups","draft.ember_ledger","draft.bone_registry","draft.half_throne","draft.storm_mason"]
var folder := ""
var files: Array[String] = []
var failures: Array[String] = []
var checks := 0
var signals := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: failures.append(why)

func path_for(id: String) -> String:
	var path := folder.path_join(id+".json")
	files.append(path)
	return path

func run_receipt(id: String, hero: String="vulkan", did_win: bool=true, waves: int=15) -> Dictionary:
	return {"run_id":id,"boss":hero,"mode":"quick","difficulty":2,"waves_cleared":waves,"outcome":"win" if did_win else "defeat","partner_boss":"mortis"}

func kind(view: Dictionary,label: String) -> Dictionary:
	for row: Dictionary in view.get("next_steps",[]):
		if row.kind==label: return row
	return {}

func shape(view: Dictionary, profile: Profile) -> void:
	var goals: Array = view.get("next_steps",[])
	check(goals.size()<=3,"bounded model, at most three actionable rows")
	var unique := {}
	for row: Dictionary in goals:
		check(not unique.has(row.kind),"one row per kind without competing duplicates")
		unique[row.kind]=true
		check(row.progress is int and row.goal is int and row.goal>0 and row.progress>=0 and row.progress<=row.goal and not str(row.heading).is_empty() and not str(row.detail).is_empty(),"honest bounded integer meter and complete visible copy")
		if row.action=="openings":
			check(profile.can_select_boss(str(row.target)),"opening/school never directs the player to a locked or foreign hero")
		else:
			var candidates: Array = (view.catalog as Array).filter(func(x: Dictionary)->bool: return x.id==row.target and x.implemented and not x.unlocked)
			check(row.action=="shop" and candidates.size()==1,"every shop link names a real implemented unowned item")
			if not candidates.is_empty() and row.kind=="shop":
				check(row.cost==int(candidates[0].cost) and row.shortfall==maxi(0,row.cost-int(view.crystals)) and (row.status=="ready")==bool(candidates[0].can_purchase),"price, affordability and shortage measured by existing store")

func _new_and_stale() -> void:
	var path := path_for("fresh")
	var a := Profile.new(path)
	a.changed.connect(func(_value: Dictionary)->void: signals+=1)
	var clean := a.load_from_disk()
	shape(clean,a)
	check(kind(clean,"shop").get("shortfall",-1)==22 and kind(clean,"shop").get("hero","") in ["vulkan","mortis"],"fresh recommendation prioritizes an attainable deck for a starter, not a cheap incompatible book")
	check(kind(clean,"opening").get("goal",0)==Profile.xp_for_level(10) and kind(clean,"opening").get("unit","")=="xp","fresh training shows the real personal level-10 experience threshold")
	check(kind(clean,"school").get("wave",0)==5 and kind(clean,"school").get("heroes_missing",0)==2,"first school track gives an exact feasible five-wave target")
	var changed_model := a.summary()
	changed_model.next_steps.clear()
	check(a.summary().next_steps.size()==3 and signals==0 and not FileAccess.file_exists(path),"caller editing a summary cannot alter future suggestions or write a fresh save")
	var first := a.award_run(run_receipt("earned-vulkan-quick-1"))
	check(first.ok and first.crystals==39 and first.xp==590,"actual accepted first Quick receipt stays 39 crystal/590 XP")
	var after := first.profile as Dictionary
	shape(after,a)
	var offer := kind(after,"shop")
	check(offer.status=="ready" and offer.hero=="vulkan" and offer.cost==22 and offer.shortfall==0,"first receipt yields a relevant real affordable pack without buying it")
	check(a.draft_unlocks().is_empty() and not a.is_unlocked(str(offer.target)),"report never equips or purchases")
	var old := Profile.new(path)
	old.load_from_disk()
	check(a.award_run(run_receipt("earned-vulkan-quick-2")).ok,"a second process can bank another genuine receipt")
	var checkpoint := FileAccess.get_file_as_string(path)
	var bad := old.purchase(str(offer.target),int(after.crystals))
	check(not bad.ok and bad.error=="stale_quote" and old.summary().crystals==78 and FileAccess.get_file_as_string(path)==checkpoint,"old recommendation cannot defeat a real stale quote or write shared wallet")
	var fresh := old.summary()
	shape(fresh,old)
	var move := kind(fresh,"opening")
	check(move.status=="ready" and move.hero=="vulkan" and move.progress==1 and move.goal==1 and old.opening_styles().is_empty(),"two genuine receipts suggest a real optional starting move without selecting it")
	check(old.set_opening_style(str(move.hero),str(move.option_id)).ok and old.opening_styles().get(str(move.hero))==move.option_id,"actual opening transaction accepts exactly the suggested eligible move")
	var current := old.summary()
	check(kind(current,"opening").get("option_id", "")!=move.option_id,"don't advertise the already equipped option as new")
	var purchase := old.purchase(str(offer.target),int(current.crystals))
	check(purchase.ok and purchase.cost==offer.cost and old.is_unlocked(str(offer.target)),"fresh confirmation spends exactly the suggested real price")
	var saved := FileAccess.get_file_as_string(path)
	var saved_events := signals
	for _i: int in range(12):
		var fresh_copy := Profile.new(path)
		check(fresh_copy.load_from_disk()==old.summary(),"read-only recommendations are stable across cold opens")
	check(FileAccess.get_file_as_string(path)==saved and signals==saved_events and not JSON.parse_string(saved).has("next_steps"),"no persisted hint schema, no extra callbacks and no hidden write")
	check(not JSON.stringify(old.summary().next_steps).contains("earned-vulkan-quick"),"private guidance contains neither reward receipt IDs nor peer material")

func _legacy() -> void:
	var path := path_for("legacy-unmodified")
	var original := {"version":1,"mastery":{"vulkan":{"xp":1199,"runs":2,"best_wave":5},"mortis":{"xp":1001,"runs":2,"best_wave":5},"zevron":{"xp":10000,"runs":5,"best_wave":30}},"total_runs":4,"wins":2,"crystals":120,"unlocks":["draft.bone_registry","draft.half_throne","draft.ember_ledger"]}
	var text := JSON.stringify(original,"  ")+"\n"
	var writer := FileAccess.open(path,FileAccess.WRITE)
	writer.store_string(text); writer.close()
	var profile := Profile.new(path)
	var view := profile.load_from_disk()
	shape(view,profile)
	check(FileAccess.get_file_as_string(path)==text and str(view.read_error).is_empty() and view.roster_school[10].active,"v1 school progress builds from owned data without writing it")
	check(kind(view,"school").get("heroes_missing",0)==4 and kind(view,"school").get("target","")=="hero.gromm" and kind(view,"school").get("unit","")=="heroes","advanced schooling identifies a real roster bottleneck and doesn't count locked hero mastery")
	check(kind(view,"shop").get("target","")!="draft.storm_mason" and kind(view,"opening").get("hero","")!="zevron","historically credited locked hero cannot justify a currently unplayable book or move")
	check(profile.purchase("hero.gromm",120).ok,"roster gap refers to a genuine affordable hero purchase")
	var upgraded := profile.summary()
	var model := kind(upgraded,"shop")
	check(model.get("target","")=="draft.storm_mason" and model.get("hero","")=="gromm","same book becomes the next valid option once a compatible hero is actually owned")
	var purchase := profile.purchase("draft.storm_mason",int(upgraded.crystals))
	check(purchase.ok and purchase.cost==22 and purchase.equipped,"real stores equip the paid choice when a slot is free")
	var build := Build.new("gromm")
	build.advance_evolution(2,15)
	var dealer := Draft.new(); dealer.configure(926, "recommended-pack-real-deck")
	var draft := dealer.open_offer(0,2,build,profile.draft_unlocks())
	check(draft.get("cards",[]).size()==3 and str(draft.cards[2].id).begins_with("storm_mason."),"suggestion corresponds to a real native third draft card, not a money-only dead purchase")
	var disabled := Profile.new(path,false)
	var off := disabled.load_from_disk()
	shape(off,disabled)
	check(not str(kind(off,"shop").get("target","")).begins_with("draft.") and off.equipped_packs.is_empty(),"feature-disabled packs never advertised or silently equipped")

func _balanced_school() -> void:
	var path := path_for("balanced")
	var store := Profile.new(path)
	for i: int in range(PLAN.size()):
		var hero: String = PLAN[i]
		check(store.can_select_boss(hero),"real affordable roster progression at outing %d" % (i+1))
		var reward := store.award_run(run_receipt("balanced-accepted-%02d"%i,hero))
		check(reward.ok and reward.crystals==39 and reward.xp==590,"recommendations don't change earnings at receipt %d" % (i+1))
		var view: Dictionary = reward.profile
		shape(view,store)
		var school := kind(view,"school")
		if i<3:
			check(school.get("level",0)==10,"before the fourth payment, honest first-school requirement")
		elif i<15:
			check(school.get("level",0)==25,"at fourth payment, move to the next true school goal, not an already-earned one")
		else:
			check(school.is_empty() and view.roster_school[25].active,"after sixteen real accepted rewards, stop recommending the completed school")
		for item: String in SHOP:
			if not store.is_unlocked(item) and not store.purchase(item).ok: break
	var view := store.summary()
	check(view.total_runs==16 and view.crystals==304 and kind(view,"shop").is_empty(),"fully purchased and trained career keeps exact old wallet and no ghost purchase")
	var still_open := kind(view,"opening")
	check(still_open.status=="ready" and store.opening_styles().is_empty(),"all options unlocked does not auto-equip; compare a real sidegrade")

func _unreadable() -> void:
	var path := path_for("read-errors")
	var store := Profile.new(path)
	check(store.award_run(run_receipt("prior-good")).ok and not store.summary().next_steps.is_empty(),"prior valid cache can have honest suggestions")
	# Valid JSON with the wrong schema tests refusal without an expected Godot
	# parser ERROR, which the release harness rightly treats as a red gate.
	for trial: Array in [["{\"version\":1,\"mastery\":[]}", "profile_unreadable"], ["{\"version\":327,\"crystals\":600}", "unsupported_profile"]]:
		var raw: String = trial[0]
		var writer := FileAccess.open(path,FileAccess.WRITE)
		writer.store_string(raw); writer.close()
		var refused := store.load_from_disk()
		check(str(refused.read_error)==trial[1] and refused.next_steps.is_empty() and FileAccess.get_file_as_string(path)==raw,"invalid-schema/future bytes preserved, exact refusal shown and old cached advice suppressed")
		var denied := store.purchase("draft.ember_ledger",39)
		check(not denied.ok and str(denied.error)==trial[1] and FileAccess.get_file_as_string(path)==raw,"diagnostic/read-only feature can't bypass an unsupported save")

func _initialize() -> void:
	folder = "user://career-next-" + Crypto.new().generate_random_bytes(6).hex_encode()
	_new_and_stale(); _legacy(); _balanced_school(); _unreadable()
	for path: String in files: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	for reason: String in failures: push_error(reason)
	if failures.is_empty(): print("CAREER NEXT STEPS PASS: %d checks; real local prices, privacy, stale quote, compatible drafts, 4/16 accepted Normal receipts, unreadable files untouched." % checks)
	quit(int(not failures.is_empty()))
