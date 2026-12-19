extends SceneTree
## External harness around the real player pack. A prior ENet room issues the
## reconnect ticket before all its processes end. Only then does local practice
## launch, with a real positive-wave terminal result that may not write a receipt.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const SAVE := "user://boss_profile.json"
const PREFS := "user://boss_menu.cfg"
const TICKET := "user://lan-seat.cfg"
const FILES := [SAVE,PREFS,TICKET]
var role := ""
var port := 0
var scratch := ""
var lan: Variant
var game: Variant
var failed := false
var private_result := {}
var false_rewards := 0
var changed := 0
var observed_network := false

func _initialize() -> void: _boot.call_deferred()

func check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed=true
		push_error("SOLO ISOLATION FAIL %s: %s" % [role,why])
		quit(1)
	return ok

func until(f: Callable, why: String, timeout_ms: int=12500) -> bool:
	var deadline := Time.get_ticks_msec()+timeout_ms
	while not bool(f.call()):
		if failed or Time.get_ticks_msec()>deadline: return check(false,why)
		await process_frame
	return true

func _boot() -> void:
	var args:=OS.get_cmdline_user_args()
	if not check(args.size()==3,"role, local test port and private barrier required"): return
	role=args[0];port=int(args[1]);scratch=args[2]
	lan=root.get_node("Lan")
	match role:
		"host":
			if not check(lan.start_host("Ведущий", "vulkan", "quick",2,"127.0.0.1",port,"citadel")==OK,"actual original ENet room opens"):return
			print("ISOLATION HOST OPEN")
			if not await until(func() -> bool: return FileAccess.file_exists(scratch.path_join("host-end")),"host fixture shutdown requested",24000): return
			lan.leave(true)
			await create_timer(.48).timeout
			print("ISOLATION HOST PASS")
			quit()
		"prepare":
			if not _prior_career(): return
			if not check(lan.join_host("127.0.0.1:%d"%port,"Старый напарник","mortis")==OK,"previous player actually joined the prepared room"):return
			if not await until(func() -> bool: return lan.seat_connected(1) and lan.local_seat()==1 and FileAccess.file_exists(TICKET),"actual authority generated its reconnect ticket"):return
			print("ISOLATION PRIOR PASS actual accepted career and host-issued physical ticket")
			# Simulate closing the original client unexpectedly, not an intentional
			# lobby departure, whose correct behavior would revoke the ticket.
			quit()
		"solo": await _solo()
		_: check(false,"unknown fixture role")

func _prior_career() -> bool:
	var profile := Profile.new(SAVE)
	if not check(profile.load_from_disk().total_runs==0,"disposable independent prior career"):return false
	for i: int in range(2):
		var payout := profile.award_run({"run_id":"prior-earned-%d"%i,"boss":"mortis","partner_boss":"vulkan","mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"})
		if not check(payout.ok and payout.crystals==39,"prior pack accepts a genuine-format normal receipt"):return false
	if not check(profile.purchase("draft.bone_registry",78).ok and profile.set_opening_style("mortis","borrowed_breath").ok,"old earned loadout and one real move persist"):return false
	var preferences := ConfigFile.new()
	preferences.set_value("identity","nickname","Старый напарник")
	preferences.set_value("identity","boss","mortis")
	preferences.set_value("network","address","127.0.0.1:%d"%port)
	preferences.set_value("network","mode","classic")
	preferences.set_value("network","arena_id","frostkeep")
	preferences.set_value("settings","music_volume",.37)
	preferences.set_value("settings","shake",false)
	return check(preferences.save(PREFS)==OK,"old local LAN settings safely present")

func _hashes() -> Dictionary:
	var snapshot := {}
	for path: String in FILES:
		if not FileAccess.file_exists(path): return {}
		snapshot[path]=FileAccess.get_sha256(path)
	return snapshot

func _solo() -> void:
	var before := _hashes()
	var entries := DirAccess.get_files_at("user://")
	entries.sort()
	if not check(before.size()==3 and lan.local_seat()==-1 and lan.can_reconnect() and lan.reconnect_address()=="127.0.0.1:%d"%port,"fresh process loads the actual previously issued ticket without connecting"):return
	var status: String=lan.status()
	var transport: Variant=lan.get("_peer")
	lan.match_started.connect(func(_cfg: Dictionary) -> void: observed_network=true)
	var main := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	game=main.instantiate(); root.add_child(game)
	var local_profile: Profile=game.get("_profile")
	var profile := local_profile.summary()
	local_profile.changed.connect(func(_view: Dictionary) -> void: changed+=1)
	if not check(profile.crystals==56 and profile.total_runs==2 and profile.equipped_packs==["draft.bone_registry"] and local_profile.opening_styles().get("mortis")=="borrowed_breath","native previous mastery and set intact before practice"):return
	if not check(game.start_solo("Практика","mortis","quick",3,"citadel")==OK,"the real local start accepts an owned hero and a different map/difficulty without changing LAN choices"):return
	var match_node: Variant=game.active_match
	var local_link: Variant=game.get("_solo_session")
	match_node.local_run_result.connect(func(_result: Dictionary) -> void: false_rewards+=1)
	local_link.match_ended.connect(func(value: Dictionary) -> void: private_result=value.duplicate(true))
	if not await until(func() -> bool: return is_instance_valid(match_node) and match_node._battle_active and match_node.run.director.phase=="wave", "local match enters a real wave with only one input seat"):return
	if not check(match_node.config.solo and match_node.combat.players.size()==1 and local_link.local_seat()==0 and lan.local_seat()==-1 and not lan.is_running() and lan.get("_peer")==transport,"actual solo hero only; unchanged disconnected LAN transport"):return
	var opening_slot := ""
	for option: Dictionary in Catalog.mastery_openings("mortis"):
		if option.id=="borrowed_breath": opening_slot=str(option.slot)
	if not check(not opening_slot.is_empty() and match_node.run.build_for(0).variants.get(opening_slot,"")=="borrowed_breath","practice uses the old actual earned opening without changing its stored selection"):return
	# Shorten wave waiting for this transaction-isolation case. Every resulting
	# idle/break/defeat still comes from real live actors and the production host.
	for frame: int in range(16):
		if match_node.run.director.phase!="wave": break
		for _i: int in range(20):
			if match_node.run.director.phase!="wave": break
			for enemy: Variant in match_node.opponents.values():
				if is_instance_valid(enemy) and enemy.is_alive(): enemy.receive_hit(99999.0,enemy.global_position,0.0,0,"acid")
			match_node.run.advance(.25,match_node.opponents.size(),true)
		await process_frame
	if not check(match_node.run.director.completed_waves==1 and match_node.run.director.phase=="break","genuine positive-wave result exists, not an empty nonpaying quit"):return
	var offer: Dictionary=local_link.current_offer()
	if not check(offer.get("cards",[]).size()==3 and local_link.submit_upgrade(str(offer.offer_id),str(offer.cards[0].id)),"local draft actually consumes an ordinary option without granting it permanently"):return
	for _i: int in range(36):
		if match_node.run.director.phase=="wave": break
		match_node.run.advance(.25,match_node.opponents.size(),true)
	if not await until(func() -> bool: return match_node._battle_active and match_node.run.director.wave==2,"next actual wave resumes after the one local pick"):return
	for _attempt: int in range(3):
		if not private_result.is_empty(): break
		match_node.combat.players[0].inv_until=match_node.combat.clock
		match_node.combat.damage_player(0,100000.0)
		await process_frame
	if not await until(func() -> bool: return not private_result.is_empty(),"ordinary combat defeat creates a real local terminal result"):return
	var otherwise := Profile.reward_for({"run_id":"regular-control","boss":"mortis","mode":"quick","difficulty":3,"waves_cleared":1,"outcome":"defeat"})
	if not check(otherwise.ok and otherwise.crystals>0 and private_result.solo and not private_result.victory and private_result.completed_waves==1 and false_rewards==0 and changed==0,"positive-wave defeat would pay in the regular mode, but practice emits no receipt or profile change"):return
	if not check(local_link.return_to_lobby(),"return from actual result, not deleting or restarting the process"):return
	if not await until(func() -> bool: return not is_instance_valid(game.active_match),"solo is torn down and main UI returns"):return
	var after := DirAccess.get_files_at("user://")
	after.sort()
	if not check(before==_hashes() and entries==after and profile==local_profile.summary() and lan.can_reconnect() and lan.status()==status and lan.reconnect_address()=="127.0.0.1:%d"%port and not observed_network and changed==0,"all three original files byte-identical; no new save, ticket, network action, wallet, rank or selection mutation"):return
	print("SOLO PROFILE ISOLATION PASS: real former ENet ticket and earned old career; one Hero/one draft/one genuine positive-wave defeat, zero reward events; profile, preferences and ticket SHA-256 unchanged.")
	game.call_deferred("request_quit")
