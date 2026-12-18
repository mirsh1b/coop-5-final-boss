extends SceneTree
## Production main and two ENet peers. Seed selection only chooses a legal
## first/second-break offer pair. The two breaks are accelerated; actual menus,
## inputs, targeting, HP, HUD and snapshots are not replaced by this harness.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const HERO := ["drakar","glups"]
const SLOT := ["q","special"]
const PACK := ["draft.ember_ledger","draft.bone_registry"]
const CARD := ["ember_ledger.wing_ward","bone_registry.slime_gift"]
const STYLE := ["wing_ward","slime_gift"]
const TITLE := ["Крыло напарника","Доля сердца"]
var role := ""
var local := -1
var lan: Variant
var live: Variant
var app: Variant
var fail := false
var prepared := false
var started := false
var ready_sent := false
var seed_prefix := -1
var expected_seed := -1
var latest := {}
var selections := {}
var sequence := 60000
var presses := 0
var since := 0.0
var hint_seen := false
var armed := false
var action_sent := false
var received_gift := false
var received_ward := false
var host_verified := false
var done := false
var donor_before := 0.0
var receiver_before := 0.0
var healing_before := 0.0

func _initialize() -> void: _boot.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok and not fail:
		fail = true
		push_error("DUO ENTRY FAIL: %s %s" % [role,message])
		quit(1)
	return ok

func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	local = 0 if role == "host" else 1
	lan = root.get_node("Lan")
	app = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(app)
	var p: Profile = app.get("_profile")
	if not check(p.summary().total_runs == 0,"isolated clean profile required"): return
	for ix: int in range(3):
		if not check(p.award_run({"run_id":"prior-duo-%d" % ix, "boss":"vulkan","mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"}).ok,"bank legitimate prior profile fixture"): return
	if not check(p.purchase("hero." + str(HERO[local])).ok and p.purchase(str(PACK[local])).ok and p.draft_unlocks() == [PACK[local]],"local crystals buy hero and its deck only"): return
	lan.match_started.connect(_match)
	lan.snapshot_received.connect(func(frame: Dictionary) -> void: latest = frame)
	prepared = true
	if local == 0:
		for prefix: int in range(400):
			seed(prefix)
			var game_seed := randi()
			if _will_offer_both(game_seed):
				seed_prefix = prefix
				expected_seed = game_seed
				break
		if not check(seed_prefix >= 0,"found a genuine legal pair of early private offers"): return
		if not check(lan.start_host("Крыло",HERO[0],"quick",4,"127.0.0.1",int(args[1])) == OK,"real host bound"): return
		print("DUO OPEN seed=",expected_seed)
	else:
		check(lan.join_host("127.0.0.1:%s" % args[1],"Капля",HERO[1]) == OK,"real guest connecting")

func _will_offer_both(game_seed: int) -> bool:
	for seat: int in [0,1]:
		var model := Build.new(HERO[seat])
		var d := Draft.new()
		d.configure(game_seed,"fixture-only-offer-forecast")
		model.advance_evolution(1,15)
		var first := d.open_offer(seat,1,model,[PACK[seat]])
		if first.cards.size() != 3 or not d.choose(seat,first.offer_id,first.cards[0].id,model).ok: return false
		model.advance_evolution(2,15)
		var second := d.open_offer(seat,2,model,[PACK[seat]])
		if not second.cards.any(func(c: Dictionary) -> bool: return c.id == CARD[seat]): return false
	return true

func _match(config: Dictionary) -> void:
	live = app.get_node_or_null("LanMatch")
	if not check(is_instance_valid(live) and config.difficulty == 4 and live.combat.difficulty_tier == config.difficulty and str(config.players[0].boss) == HERO[0] and str(config.players[1].boss) == HERO[1],"actual heroes and Nightmare configuration on both committed seats"): return
	if local == 0:
		if not check(config.seed == expected_seed,"real production seed equals independently forecast seed"): return
		if not check(live.run.unlocked_drafts[0] == [PACK[0]] and live.run.unlocked_drafts[1] == [PACK[1]],"LAN preserved private equipped packs"): return
		live.combat.combat_event.connect(_observe_event)

func _select_card() -> void:
	if not is_instance_valid(live.hud) or live.hud._showing_modal != "draft": return
	var offer: Dictionary = live.hud._draft
	var wave := int(offer.get("wave",0))
	if wave not in [1,2] or selections.has(wave) or offer.get("cards",[]).size() != 3: return
	var picked: Dictionary = offer.cards[0]
	if wave == 2:
		picked = {}
		for card: Dictionary in offer.cards:
			if card.id == CARD[local]: picked = card
		if not check(not picked.is_empty() and picked.ability_change.slot == SLOT[local] and str(picked.effect_text).contains("→"),"earned private card is actually present with replacement/penalty explanation"): return
	for button: Node in live.hud._panel.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and not button.disabled and str(button.tooltip_text).begins_with(str(picked.name) + " · "):
			selections[wave] = str(picked.id)
			button.pressed.emit()
			print("DUO CARD ",role," wave=",wave," ",picked.id)
			return

func _accelerate() -> void:
	for _i: int in range(12):
		var w: int = live.run.director.wave
		if w > 2: return
		if live.run.director.phase == "wave":
			for actor: Variant in live.opponents.values():
				if is_instance_valid(actor) and actor.is_alive(): actor.receive_hit(99999.0,actor.global_position,0.0,0,"acid")
		elif live.run.director.phase == "break":
			# Never let expiry or an authority-side autochoice pick for the user.
			if not (live.run._ready_choices.get(0,false) and live.run._ready_choices.get(1,false)): return
		else: return
		live.run.advance(.25, live.opponents.size(), true)

func _flag(name: String) -> String:
	return OS.get_environment("BB_DUO_SYNC").path_join(name)

func _signal(name: String) -> void:
	var file := FileAccess.open(_flag(name),FileAccess.WRITE)
	if check(file != null,"test barrier writable"):
		file.store_line("observed")
		file.close()

func _send(slot: String) -> void:
	sequence += 1
	var cmd := {"seq":sequence,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.1,"held":0}
	if not slot.is_empty():
		presses += 1
		cmd[slot] = presses
	lan.submit_input(cmd)

func _observe_event(event: Dictionary) -> void:
	if event.get("kind") == "field" and event.get("style") == STYLE[0]:
		received_ward = true
		if local == 0:
			var partner: Vector3 = live.combat.players[1].pos
			check(Vector2(partner.x,partner.z).distance_to(Vector2(event.position.x,event.position.z)) < 0.3,"ward anchored to actual partner, not caster")
	if event.get("kind") == "pulse" and float(event.get("gift",0.0)) > 1.0:
		received_gift = true
		if local == 0 and not host_verified:
			var amount := float(event.gift)
			var donor: Dictionary = live.combat.players[1]
			var ally: Dictionary = live.combat.players[0]
			host_verified = check(amount > 25.0 and is_equal_approx(donor_before-float(donor.hp),amount) and is_equal_approx(float(ally.hp)-receiver_before,amount) and is_equal_approx(float(donor.stats.healing)+float(ally.stats.healing),healing_before),"host observed conserved HP and no phantom healing credit")
			if host_verified: print("DUO TRANSFER ",amount," conserved; real waves 1/2, private choices, no revive")

func _process(dt: float) -> bool:
	if not prepared or fail or done: return false
	if not is_instance_valid(live):
		var members: Dictionary = lan.lobby().get("players",{})
		if not ready_sent and members.get(local,{}).get("connected",false): ready_sent = lan.set_ready(true)
		if local == 0 and not started and members.get(0,{}).get("ready",false) and members.get(1,{}).get("ready",false):
			seed(seed_prefix)
			started = lan.request_start()
		return false
	if not lan.is_world_ready(0) or not lan.is_world_ready(1): return false
	_select_card()
	if local == 0 and live.run.director.wave <= 2:
		_accelerate()
		return false
	if int(latest.get("wave",{}).get("wave",0)) != 3 or latest.get("phase") != "wave": return false
	if not check(selections.size() == 2,"genuine local UI selected both private cards"): return false
	var builds: Dictionary = latest.get("builds",{})
	if builds.size() != 2 or not is_instance_valid(live.hud._skills.get(SLOT[local],{}).get("name")): return false
	for seat: int in [0,1]:
		if not check(builds[seat].picks == 2 and builds[seat].variants.get(SLOT[seat],"") == STYLE[seat],"two legitimate picks with one paid variant in each real build"): return false
	if live.hud._skills[SLOT[local]].name.text != TITLE[local]: return false
	since += dt
	if since < .09: return false
	since = 0.0
	if local == 1:
		# Also observe the reliable value snapshot for the same host-authoritative actions.
		for event: Dictionary in latest.get("combat",{}).get("events",[]): _observe_event(event)
		if not hint_seen:
			if live.hud._skills.special.time.text == "Все HP":
				hint_seen = true
				_signal("guest-full")
				print("DUO FULL guest saw actual HUD reason; no cooldown")
			else:
				_send("special")
		elif not received_gift and FileAccess.file_exists(_flag("injured")):
			_send("special")
		if received_gift and received_ward:
			done = true
			print("DUO PASS guest: both paid cards, current HUD name and reason, remote ward and health handoff")
	else:
		# A single controlled ordinary hit makes the comparison reproducible;
		# briefly exclude unrelated hostile damage while measuring the transfer.
		if not armed:
			if not FileAccess.file_exists(_flag("guest-full")):
				# A fixture sets no attack cooldowns, build values or amount here.
				live.combat.players[0].inv_until = live.combat.clock + .25
				return false
			var ally: Dictionary = live.combat.players[0]
			ally.inv_until = live.combat.clock
			if not check(live.combat.damage_player(0,105),"controlled damage accepted by real authority"): return false
			donor_before = float(live.combat.players[1].hp)
			receiver_before = float(ally.hp)
			healing_before = float(ally.stats.healing) + float(live.combat.players[1].stats.healing)
			ally.inv_until = live.combat.clock + 4.0
			live.combat.players[1].inv_until = live.combat.clock + 4.0
			armed = true
			_signal("injured")
		if not received_ward: _send("q")
		if received_ward and host_verified:
			done = true
			print("DUO PASS host: paid build branch, anchored authority effects, exact HP, no net healing")
	return false
