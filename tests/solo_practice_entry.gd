extends SceneTree
## External Release-only driver for the actual packaged Main scene. No production
## settings, ticket or receipt is written. `defeat` exercises live input, one
## earned break/card, normal next wave and single-player death. `campaign` adds
## accelerated scripted actor deaths/ticks through all fifteen native waves.

const PATHS := ["user://boss_profile.json", "user://lan-seat.cfg"]
var game: Node
var viewport: SubViewport
var menu: Variant
var practice: Variant
var hud: Variant
var link: Variant
var lan: Variant
var checks := 0
var failed := false
var complete := false
var payload: Dictionary = {}
var lan_traffic := 0
var ledger_events := 0
var match_events := 0
var actors_seen: Dictionary = {}
var wave_starts: Dictionary = {}
var before_disk: Dictionary = {}
var before_profile: Dictionary = {}
var starting_peer: MultiplayerPeer


func _initialize() -> void:
	_drive.call_deferred()


func _ok(condition: bool, label: String) -> bool:
	checks += 1
	if not condition and not failed:
		failed = true
		push_error("SOLO PRACTICE FAIL: " + label)
		if is_instance_valid(game): game.call("request_quit")
		create_timer(.30, true, false, true).timeout.connect(func(): quit(1))
	return condition


func _until(test: Callable, label: String, ms := 4200) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	while not bool(test.call()):
		if failed or Time.get_ticks_msec() >= deadline: return _ok(false, label)
		await process_frame
	return _ok(true, label)


func _disk() -> Dictionary:
	var state := {}
	for path: String in PATHS:
		state[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	return state


func _key(k: Key) -> void:
	for on: bool in [true, false]:
		var input := InputEventKey.new()
		input.keycode = k
		input.physical_keycode = k
		input.pressed = on
		viewport.push_input(input, true)


func _select(node_name: String, value: Variant) -> bool:
	var control := menu.find_child(node_name, true, false) as OptionButton
	if not _ok(is_instance_valid(control) and control.is_visible_in_tree(), "actual option control " + node_name): return false
	for i in control.item_count:
		if control.get_item_metadata(i) == value:
			control.select(i)
			control.item_selected.emit(i)
			return true
	return _ok(false, "selectable " + node_name)


func _activate(parent: Node, name: String) -> bool:
	var b := parent.find_child(name, true, false) as Button
	if not _ok(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled, "real enabled button " + name): return false
	b.grab_focus()
	_key(KEY_ENTER)
	await process_frame
	return true


func _solo_ledger_untouched() -> bool:
	return _disk() == before_disk and game.get("_profile").summary() == before_profile and ledger_events == 0


func _lan_untouched() -> bool:
	return starting_peer == root.multiplayer.multiplayer_peer and root.multiplayer.get_peers().is_empty() and lan.local_seat() == -1 and lan.status() == "offline" and lan.invite_address().is_empty() and lan_traffic == 0


func _drive() -> void:
	var a := OS.get_cmdline_user_args()
	if not _ok(a.size() == 5 and a[0] in ["defeat", "campaign"], "arguments: scenario arena difficulty width height"): return
	var scenario := a[0]
	var arena := a[1]
	var tier := int(a[2])
	var width := int(a[3])
	var height := int(a[4])
	create_timer(50.0, true, false, true).timeout.connect(func():
		if not complete: _ok(false, "external solo test watchdog"))
	before_disk = _disk()
	starting_peer = root.multiplayer.multiplayer_peer
	lan = root.get_node("Lan")
	lan.match_started.connect(func(_x: Dictionary): lan_traffic += 1)
	lan.lobby_updated.connect(func(_x: Dictionary): lan_traffic += 1)
	lan.match_ended.connect(func(_x: Dictionary): lan_traffic += 1)
	viewport = SubViewport.new()
	viewport.size = Vector2i(width, height)
	root.add_child(viewport)
	game = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	viewport.add_child(game)
	menu = game.get("real_menu")
	before_profile = game.get("_profile").summary()
	game.get("_profile").changed.connect(func(_x: Dictionary): ledger_events += 1)
	await process_frame
	await process_frame
	if not _ok(_lan_untouched() and _solo_ledger_untouched() and not starting_peer is ENetMultiplayerPeer, "freshly entered production application has no ENet peer"): return
	if not _ok(game.call("start_solo", "Тест", "vulkan", "classic", 2, "citadel") == ERR_INVALID_PARAMETER and game.call("start_solo", "Тест", "vulkan", "quick", 4, "citadel") == ERR_INVALID_PARAMETER and game.call("start_solo", "Тест", "vulkan", "quick", 2, "lost-map") == ERR_UNAVAILABLE, "not an unsupported selectable mode, tier or arena"): return
	if not await _activate(menu, "SoloRoom"): return
	if not await _until(func() -> bool: return menu.get("_page") == "solo", "ordinary home action opens a separate solo setup"): return
	if not _select("PracticeBoss", "vulkan") or not _select("PracticeArena", arena): return
	var tiers := menu.find_child("PracticeDifficulty", true, false) as OptionButton
	if not _ok(is_instance_valid(tiers) and tier >= 1 and tier <= tiers.item_count, "real bounded difficulty options"): return
	tiers.select(tier - 1)
	tiers.item_selected.emit(tier - 1)
	if not await _activate(menu, "StartSoloPractice"): return
	if not await _until(func() -> bool: return game.get_node_or_null("PracticeMatch") != null, "real solo scene mounts from its visible button"): return
	practice = game.get_node("PracticeMatch")
	hud = practice.hud
	link = practice.lan
	link.match_ended.connect(func(result: Dictionary):
		payload = result.duplicate(true)
		match_events += 1)
	practice.local_run_result.connect(func(_result: Dictionary): ledger_events += 1)
	practice.run.world_event.connect(func(event: Dictionary):
		if event.get("type", "") == "wave_started": wave_starts[int(event.wave)] = true
		if event.get("type", "") == "spawn": actors_seen[int(event.spawn_id)] = true)
	if not await _until(func() -> bool: return practice._battle_active and practice.run.director.wave == 1 and hud._waves.get("wave", 0) == 1, "normal world readiness and time automatically start an actual first wave"): return
	if not _ok(practice.config.solo and practice.config.arena_id == arena and practice.config.difficulty == tier and practice.run.director.max_waves == 15 and not practice.config.has("challenge_day"), "correct one-seat Quick arena/difficulty, not Daily"): return
	if not _ok(practice.combat.players.keys() == [0] and practice.run.players.keys() == [0] and practice.run.builds.keys() == [0] and link.local_seat() == 0 and not link.seat_connected(1) and not link.is_host(), "no dummy player, fake ready seat or authority room"): return
	if not _ok(not hud._offline and hud._solo and hud._showing_modal.is_empty() and not hud._hero_widgets[1].panel.visible and not hud._pair_card.visible and _lan_untouched(), "single HUD and no misleading waiting/rescue display"): return
	if not _ok(practice.combat.get_targets().size() == 1 and not link.submit_action("team_choice", {"id":"fake", "choice":"risk"}) and not link.submit_action("rally", {}), "one real target; partner-only actions disabled"): return
	if not await _input(): return
	if not await _until(func() -> bool: return not practice.opponents.is_empty(), "actual first batch of native foes"): return
	var first: Node3D = practice.opponents.values()[0]
	if not _ok(first.is_inside_tree() and first.call("is_alive") and float(first.get("hp")) > 0.0, "fresh live opponents, not a menu preview"): return
	if not await _reach_draft(): return
	if not await _card(): return
	if not await _until(func() -> bool: return practice._battle_active and practice.run.director.wave == 2, "one real card advances the ordinary minimum break, no nonexistent partner", 9000): return
	if scenario == "campaign":
		if not await _clear_campaign(): return
	else:
		if not _ok(practice.combat.damage_player(0, 99999.0), "normal damage can fell a sole player"): return
	if not await _until(func() -> bool: return not payload.is_empty() and hud._showing_modal == "result", "real result signal and control"): return
	var victory := scenario == "campaign"
	if not _ok(payload.get("victory") == victory and payload.get("solo", false) and payload.players.keys() == [0] and payload.completed_waves == (15 if victory else 1) and match_events == 1, "one actual one-seat result with correct completed waves and outcome"): return
	if not _ok(not payload.has("team_route_receipt") and not payload.has("challenge_day") and _solo_ledger_untouched() and _lan_untouched(), "no Daily/team outcome, no career write, no new reconnect ticket or socket"): return
	if not _ok(is_instance_valid(hud._panel.find_child("PracticeReceipt", true, false)) and hud._local_reward.is_empty(), "result explicitly describes practice rather than a failed reward write"): return
	if not await _activate(hud, "ReturnToPractice"): return
	if not await _until(func() -> bool: return game.get_node_or_null("PracticeMatch") == null and menu.is_visible_in_tree() and menu.get("_page") == "solo", "normal result returns directly to training settings, never a lobby"): return
	if not _ok(_solo_ledger_untouched() and _lan_untouched() and lan.can_start_local_practice(), "preserved profile and original network state after clean teardown"): return
	complete = true
	print("SOLO PRACTICE PASS ", scenario, " arena=", arena, " tier=", tier, " size=", width, "x", height, " checks=", checks, " native_actors=", actors_seen.size(), " wave_starts=", wave_starts.size(), " ledger_events=", ledger_events, " LAN_events=", lan_traffic)
	game.call("request_quit")


func _input() -> bool:
	var p: Dictionary = practice.combat.players[0]
	var initial: Vector3 = p.pos
	var headless := DisplayServer.get_name() == "headless"
	# A truly headless engine intentionally skips periodic native pointer/input
	# sampling; call that same sampler explicitly, not a fabricated battle action.
	Input.action_press("bb_forward")
	for _attempt in 25:
		if headless: practice.combat.call("_send_intent")
		await physics_frame
	Input.action_release("bb_forward")
	if headless: practice.combat.call("_send_intent")
	if not _ok(initial.distance_to(p.pos) > 0.5 and p.input_seq >= 1, "ordinary movement reaches actual authoritative body"): return false
	_key(KEY_Q)
	if headless: practice.combat.call("_send_intent")
	return await _until(func() -> bool: return float(p.cooldowns.get("q", 0.0)) > 0.0, "ordinary physical Q invokes real character ability, not a dummy input field")


func _accelerated_step() -> void:
	# Supplement game time transparently while using the production actor HP,
	# phase guards, twin rules, encounters, deaths, lifecycle, build and results.
	for actor: Node3D in practice.opponents.values():
		if not is_instance_valid(actor) or not actor.call("is_alive"): continue
		if float(actor.get("_phase_guard")) > 0.0:
			actor.call("step_host", .25)
		else:
			actor.call("receive_hit", 99999.0, actor.global_position, 0.0, 0, "acid")
	practice.run.advance(.25, practice.opponents.size(), true)


func _reach_draft() -> bool:
	var step := 0
	while practice.run.director.phase == "wave" and step < 3000:
		for i in 12:
			if practice.run.director.phase != "wave": break
			_accelerated_step()
			step += 1
		await process_frame
	return await _until(func() -> bool: return practice.run.director.phase == "break" and hud._showing_modal == "draft", "ordinary wave clear opens genuine card draft")


func _card() -> bool:
	var offer: Dictionary = link.current_offer()
	if not _ok(offer.get("cards", []).size() == 3 and practice.run.pending_offer(1).is_empty() and not hud._waves.has("team_choice"), "exact single-seat earned three-card draft and no two-person route"): return false
	var card: String = offer.cards[1].id
	_key(KEY_2)
	if not await _until(func() -> bool: return int(practice.run.build_for(0).picks) == 1, "actual HUD keyboard draft applies the chosen card"): return false
	return _ok(not link.submit_upgrade(offer.offer_id, card) and bool(practice.run.snapshot().private_pick_complete.get(0)) and not practice.run.snapshot().private_pick_complete.has(1), "no replay or fake private seat")


func _clear_campaign() -> bool:
	var step := 0
	while payload.is_empty() and step < 12500 and not failed:
		for i in 16:
			if not payload.is_empty(): break
			if practice.run.director.phase == "break":
				var pending: Dictionary = link.current_offer()
				if not pending.is_empty() and not _ok(link.submit_upgrade(pending.offer_id, pending.cards[0].id), "one authoritative local card at each break"): return false
			_accelerated_step()
			step += 1
		await process_frame
	return _ok(payload.get("victory", false) and wave_starts.size() == 15 and actors_seen.size() > 100 and not practice.run.snapshot().get("endless_available", true), "all 15 genuine authored waves, native opposing actors and final outcome")
