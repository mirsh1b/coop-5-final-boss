extends SceneTree
## External harness can drive the exported PCK unchanged: both real peers, menus,
## two genuine terminal Quick receipts, then wave-one casts from both seats.
## Only the earnings phases accelerate wave clocks and neutralize enemies.

const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
var app: Node
var lan: Variant
var live: Variant
var role := ""
var phase := ""
var local := -1
var running := false
var prepared := false
var ready_sent := false
var started := false
var finished := false
var failed := false
var count := 0
var sequence := 0
var e_edge := 0
var since := 0.0
var latest: Dictionary = {}
var casts := {}
var selected_names := ["vulkan", "mortis"]
var team_probe := false
var tier := 2
var forced_fall := false
var manual_seen := 0
var joint_seen := 0
var t_edge := 0
var combat_healing := [0.0, 0.0]
var break_healing := [0.0, 0.0]
var terminal: Dictionary = {}
var rematch_case := false
var awaiting_return := false
var return_clicked := false
var rematch_active := false
var opening_sent := false
var first_match := ""
var ready_retry := 0.0
var roster_test := false
var roster_case := false
var school_case := false
var school_prior := {}

func _initialize() -> void:
	_boot.call_deferred()

func check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed = true
		push_error("MASTERY ENTRY FAIL: %s %s: %s" % [role, phase, why])
		quit(1)
	return ok

func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 3, "role port phase required"):
		return
	role = args[0]
	phase = args[2]
	team_probe = OS.get_environment("BB_TEST_TEAMWORK") == "1" and phase == "earn1"
	roster_test = OS.get_environment("BB_TEST_ROSTER_REMATCH") == "1"
	roster_case = roster_test and phase == "earn1"
	school_case = OS.get_environment("BB_TEST_SCHOOL") == "1" and phase == "earn1"
	rematch_case = (OS.get_environment("BB_TEST_LOBBY_REMATCH") == "1" and phase == "earn2") or roster_case or school_case
	if not phase.begins_with("earn") and OS.has_environment("BB_TEST_OPENING_DIFFICULTY"):
		tier = clampi(int(OS.get_environment("BB_TEST_OPENING_DIFFICULTY")), 2, 4)
	local = 0 if role == "host" else 1
	lan = root.get_node("Lan")
	app = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(app)
	var profile: Profile = app.get("_profile")
	if school_case and not _prepare_school(profile):
		return
	var pre := profile.summary()
	var expected_runs := {"earn1":15 if school_case else 0,"earn2":1,"host_alt":2,"guest_alt":2}
	if not check(expected_runs.has(phase) and pre.total_runs == expected_runs[phase], "prior native run count survives an executable restart"):
		return
	if phase.begins_with("earn"):
		if not check(profile.opening_styles().is_empty(), "ordinary fresh loadout"):
			return
	else:
		if not _choose_start():
			return
	lan.match_started.connect(_match)
	lan.lobby_returned.connect(_returned)
	lan.snapshot_received.connect(func(frame: Dictionary) -> void: latest = frame)
	lan.match_ended.connect(_ended)
	prepared = true
	var port := int(args[1])
	if role == "host":
		check(lan.start_host("Открытие · ведущий", "vulkan", "quick", tier, "127.0.0.1", port) == OK, "ENet host bound")
		print("MASTERY OPEN")
	else:
		check(lan.join_host("127.0.0.1:%d" % port, "Открытие · напарник", "mortis") == OK, "ENet client connecting")

# Only prior saves are prepared by fixtures. The 16th accelerated terminal
# result, both roster selections, lobby acknowledgements, wave-one HUD and
# casts must all happen in real, separate production game processes.
func _prepare_school(profile: Profile) -> bool:
	if not check(profile.summary().total_runs == 0, "school driver requires a fresh, isolated directory"):
		return false
	var prior := ["vulkan","vulkan","mortis","gromm","mortis","gromm","zevron","vulkan","drakar","gromm","glups","zevron","drakar","glups","mortis"]
	var shop := ["hero.gromm", "hero.zevron", "hero.drakar", "hero.glups", "draft.ember_ledger", "draft.bone_registry", "draft.half_throne", "draft.storm_mason"]
	for ix: int in range(prior.size()):
		var id: String = prior[ix]
		if not check(profile.can_select_boss(id) and profile.award_run({"run_id":"prior-school-%d" % ix, "boss":id,"mode":"quick","difficulty":2,"outcome":"win","waves_cleared":15}).ok, "prior progress fixture follows real ownership/receipt rules"):
			return false
		for item: String in shop:
			if not profile.is_unlocked(item) and not profile.purchase(item).ok:
				break
	school_prior = profile.summary()
	var local_hero: String = selected_names[local]
	return check(school_prior.roster_school[25].xp == 8850 and not school_prior.roster_school[25].active and not school_prior.mastery[local_hero].openings[1].available, "15 balanced prior results leave both advanced moves genuinely locked")

func _cast_slot(seat: int) -> String:
	if rematch_active and school_case:
		return "special" if seat == 0 else "q"
	return "e"

func _click(menu: Node, title: String) -> bool:
	for candidate: Node in menu.find_children("*", "Button", true, false):
		var b := candidate as Button
		if b.is_visible_in_tree() and not b.disabled and b.text == title:
			b.pressed.emit()
			return true
	return check(false, "missing enabled production control: " + title)

func _expected(seat: int) -> String:
	if rematch_active:
		if roster_case:
			return ""
		if school_case:
			return "crater_seal" if seat == 0 else "grave_warden"
		return "forge_breath" if seat == 0 else "borrowed_breath"
	if seat == 0 and phase == "host_alt":
		return "forge_breath"
	if seat == 1 and phase == "guest_alt":
		return "borrowed_breath"
	return ""

func _choose_start() -> bool:
	var menu: Node = app.real_menu
	if not _click(menu, "Постоянная прокачка") or not _click(menu, "Стартовые приёмы"):
		return false
	var hero: String = selected_names[local]
	var choosers := menu.get("_content").find_children("*", "OptionButton", true, false) as Array
	if not check(choosers.size() == 1, "one real hero picker"):
		return false
	var pick := choosers[0] as OptionButton
	for idx: int in range(pick.item_count):
		if str(pick.get_item_metadata(idx)) == hero:
			pick.select(idx)
			pick.item_selected.emit(idx)
			break
	if not check(str(menu.get("_opening_hero")) == hero, "right hero before selection"):
		return false
	var disk: Profile = app.get("_profile")
	var expected := _expected(local)
	if not expected.is_empty() and str(disk.opening_styles().get(hero, "")) != expected:
		if not _click(menu, "Взять с первой волны"):
			return false
	elif expected.is_empty() and not str(disk.opening_styles().get(hero, "")).is_empty():
		if not _click(menu, "Вернуть обычный набор"):
			return false
	var next := Profile.new()
	var summary := next.load_from_disk()
	if not check(str(next.opening_styles().get(hero, "")) == expected and summary.mastery[hero].xp == 1180 and summary.crystals == 78 - (32 if role == "guest" and roster_test else 0), "actual menu writes only selected move on the correct profile"):
		return false
	print("MASTERY MENU ", role, " ", hero, " ", expected if not expected.is_empty() else "base")
	return true

func _match(config: Dictionary) -> void:
	live = app.get_node_or_null("LanMatch")
	if not check(is_instance_valid(live) and lan.local_seat() == local, "actual main mounted both seats"):
		return
	if not check(int(config.get("difficulty", 0)) == tier, "requested tier still governs the actual two-seat match"):
		return
	var current := str(config.get("match_id", ""))
	if not rematch_active:
		first_match = current
	elif not check(not current.is_empty() and not first_match.is_empty() and current != first_match and current.get_slice(":",0) == first_match.get_slice(":",0), "new match in original LAN room, not a reconnect/new room"):
		return
	for seat: int in [0,1]:
		var player: Dictionary = config.players.get(seat, {})
		if not check(str(player.get("boss", "")) == selected_names[seat] and str(player.get("opening_style", "")) == _expected(seat), "host-transmitted chosen move is bound to the right seat"):
			return
	if role == "host":
		live.combat.combat_event.connect(_cast)
	running = true

func _cast(event: Dictionary) -> void:
	if team_probe:
		match str(event.get("kind", "")):
			"pair_combo": joint_seen += 1
			"revive":
				if event.get("helper", -1) == 0:
					manual_seen += 1
			"heal":
				var ledger: Array = combat_healing if live.run.director.phase in ["wave", "endless"] else break_healing
				ledger[int(event.seat)] += float(event.amount)
	if event.get("kind") == "cast" and event.get("slot") == _cast_slot(int(event.seat)):
		casts[int(event.seat)] = str(event.style)

func _process(delta: float) -> bool:
	if not prepared or failed:
		return false
	if awaiting_return:
		var go := OS.get_environment("BB_TEST_SYNC_ROOT").path_join("go-" + phase)
		if role == "host" and not return_clicked and FileAccess.file_exists(go):
			return_clicked = true
			_click(live.hud, "Вернуться в лобби")
		return false
	if finished:
		return false
	if rematch_active and not running:
		_rematch_lobby(delta)
		return false
	if not running:
		var members: Dictionary = lan.lobby().get("players", {})
		if not ready_sent and bool(members.get(local, {}).get("connected", false)):
			ready_sent = lan.set_ready(true)
		if role == "host" and not started and bool(members.get(0, {}).get("ready", false)) and bool(members.get(1, {}).get("ready", false)):
			started = lan.request_start()
		return false
	if not is_instance_valid(live) or not lan.is_world_ready(0) or not lan.is_world_ready(1):
		return false
	if phase.begins_with("earn") and not rematch_active:
		if team_probe:
			_teamwork_inputs(delta)
		if role == "host" and (not team_probe or manual_seen > 0):
			_advance_earning_fixture()
		return false
	var wave: Dictionary = latest.get("wave", {})
	if int(wave.get("wave", 0)) != 1 or str(wave.get("phase", "")) != "wave":
		return false
	var builds: Dictionary = latest.get("builds", {})
	for seat: int in [0,1]:
		# Public builds intentionally omit identity; the authoritative avatar snapshot owns it.
		if not builds.has(seat) or str(latest.get("players", {}).get(seat, {}).get("boss", "")) != selected_names[seat] or str(builds[seat].get("variants", {}).get(_cast_slot(seat), "")) != _expected(seat):
			return false
		if not check(int(builds[seat].get("picks", -1)) == 0, "opening did not invent a private draft pick"):
			return false
	var own: Dictionary = Catalog.get_ability(str(selected_names[local]), _cast_slot(local), _expected(local))
	var main_skill: Variant = live.hud._skills.get(_cast_slot(local), {}).get("name")
	if not is_instance_valid(main_skill) or str(main_skill.text) != str(own.label):
		return false
	since += delta
	if since < 0.11:
		return false
	since = 0
	sequence += 1
	if sequence > 1:
		e_edge += 1
	var input := {"seq":sequence,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.1,"held":0}
	input[_cast_slot(local)] = e_edge
	lan.submit_input(input)
	if latest.get("enemies", []).is_empty() or sequence < 5:
		return false
	# The guest continues submitting until the launcher observes the host's casts.
	if role == "guest" and (sequence == 5 or sequence % 15 == 0):
		print("REMATCH VIEW guest " if rematch_active else "MASTERY VIEW guest ", phase, " ", own.label)
	if role == "host" and casts.has(0) and casts.has(1):
		for seat: int in [0,1]:
			var spec: Dictionary = Catalog.get_ability(str(selected_names[seat]), _cast_slot(seat), _expected(seat))
			if not check(casts[seat] == str(spec.style), "actual selected action produced the matching host-authoritative cast"):
				return false
		finished = true
		print("REMATCH CASTS " if rematch_active else "MASTERY CASTS ", phase, " ", casts[0], " + ", casts[1], " · original coins and zero draft picks · wave 1 · tier=", tier)
	return false

## Use an ordinary damage hit to create the scenario, then move toward the
## fallen guest and hold F. Alternating kills fill the real team meter; both
## native clients must send their own T edge before the authority counts it.
func _teamwork_inputs(delta: float) -> void:
	if latest.is_empty() or str(latest.get("phase", "")) != "wave":
		return
	if role == "host" and not forced_fall and not latest.get("enemies", []).is_empty():
		live.combat.damage_player(0, 95.0)
		forced_fall = bool(live.combat.damage_player(1, 2000.0))
	var people: Dictionary = latest.get("players", {})
	if not people.has(0) or not people.has(1):
		return
	since += delta
	if since < .10:
		return
	since = 0
	var movement := Vector2.ZERO
	var held := 0
	if local == 0 and bool(people[1].get("down", false)):
		var diff: Vector3 = Vector3(people[1].pos) - Vector3(people[0].pos)
		if diff.length() > 2.3:
			movement = Vector2(diff.x, diff.z).normalized()
		held = 1
	# Sending T while uncharged cannot mint credit. Only the authoritative
	# pair_combo event is counted by the game and by this independent witness.
	if sequence > 1:
		t_edge += 1
	sequence += 1
	lan.submit_input({"seq":sequence,"move":movement,"yaw":0.0,"pitch":0.1,"held":held,"pair":t_edge})

func _advance_earning_fixture() -> void:
	var run: Variant = live.run
	for _i: int in range(18):
		if run.director.phase == "wave":
			if team_probe and joint_seen < 5 and live.combat._can_pair():
				return # Let both real clients react to a charged meter before advancing the wave.
			for actor: Variant in live.opponents.values():
				if is_instance_valid(actor) and not bool(actor.get("twin_down")) and bool(actor.call("is_alive")):
					actor.receive_hit(99999.0, actor.global_position, 0.0, count % 2, "acid")
					count += 1
		elif run.director.phase != "break":
			return
		run.advance(.25, live.opponents.size(), true)

func _ended(receipt: Dictionary) -> void:
	if not check(phase.begins_with("earn") and bool(receipt.get("victory")) and receipt.get("completed_waves") == 15, "genuine terminal Quick result"):
		return
	finished = true
	terminal = receipt
	_verify_earned.call_deferred()

func _verify_earned() -> void:
	var p := Profile.new()
	var view := p.load_from_disk()
	var plays := 1 if phase == "earn1" else 2
	var own: String = selected_names[local]
	if school_case:
		var earned: Dictionary = live.hud._local_reward
		if not check(view.total_runs == 16 and view.wins == 16 and view.roster_school[25].xp == 9440 and view.roster_school[25].active and view.mastery[own].xp == int(school_prior.mastery[own].xp) + 590 and view.mastery[own].level < 25 and view.crystals == int(school_prior.crystals) + 39, "terminal result crosses school threshold without gifting XP, currency or rank"):
			return
		if not check(view.mastery[own].openings[1].available and view.mastery[own].openings[1].basis == "school" and p.opening_styles().is_empty() and earned.new_school == ["Специализация"] and earned.new_openings.size() == 6, "six affordable advanced styles newly eligible with no auto-equip"):
			return
		var saw_banner := false
		for label: Node in live.hud.find_children("*", "Label", true, false):
			if label.is_visible_in_tree() and str(label.text).contains("Открыта школа совета: Специализация"):
				saw_banner = true
		if not check(saw_banner, "real results panel explained the school threshold"):
			return
		print("MASTERY EARNED ", phase, " ", role, " school=8850->9440 own=", view.mastery[own].xp, " rank=", view.mastery[own].level, " eligible_moves=6")
		awaiting_return = true
		return
	var other: String = selected_names[1 - local]
	if not check(view.total_runs == plays and view.wins == plays and view.crystals == 39 * plays - (32 if plays == 2 and role == "guest" and roster_test else 0) and view.mastery[own].xp == 590 * plays and view.mastery[other].xp == 0, "genuine wallet and independent mastery for both executable restarts"):
		return
	if not check(view.mastery[own].openings[0].available == (plays == 2) and p.opening_styles().is_empty(), "threshold reached only after second receipt, never auto-equipped"):
		return
	if team_probe:
		var badges := {}
		for badge: Dictionary in view.career.achievements:
			badges[str(badge.id)] = bool(badge.unlocked)
		if not check(terminal.get("pair_casts", 0) >= 5 and badges.get("in_unison", false) and badges.get("won_after_rescue", false), "both local careers earned the genuine shared actions"):
			return
		if not check(badges.get("offer_a_hand", false) == (local == 0) and badges.get("unscathed", false) == (local == 0), "helper/downed guest kept distinct personal results"):
			return
		if local == 0:
			if not check(manual_seen == 1 and joint_seen == terminal.pair_casts and break_healing[0] + break_healing[1] > 1, "manual revive, completed pair activations, and nonzero intermission recovery witnessed"):
				return
			for seat: int in [0,1]:
				if not check(is_equal_approx(float(terminal.players[seat].healing), float(combat_healing[seat])), "personal healing record excludes witnessed free intermission HP"):
					return
		print("TEAMWORK CREDIT ", role, " shared=", terminal.pair_casts, " personal_helper=", badges.offer_a_hand)
	print("MASTERY EARNED ", phase, " ", role, " ", own, " xp=", view.mastery[own].xp)
	if rematch_case:
		awaiting_return = true

func _returned() -> void:
	if not awaiting_return:
		return
	awaiting_return = false
	rematch_active = true
	if roster_case:
		selected_names[1] = "gromm"
	finished = false
	running = false
	started = false
	ready_sent = false
	sequence = 0
	e_edge = 0
	since = 0
	casts.clear()
	latest.clear()
	tier = clampi(int(OS.get_environment("BB_TEST_OPENING_DIFFICULTY")), 2, 4)
	if role == "host":
		check(lan.configure("quick", tier) == OK, "host can choose the previously earned difficulty in the same room")

func _rematch_lobby(delta: float) -> void:
	var records: Dictionary = lan.lobby().get("players", {})
	if records.size() < 2 or not bool(records.get(local, {}).get("connected", false)) or int(lan.lobby().get("difficulty",0)) != tier:
		return
	var menu: Variant = app.real_menu
	if not is_instance_valid(menu) or not menu.visible or menu._page != "lobby" or menu._seat_widgets.size() != 2:
		return
	if roster_case:
		_roster_lobby(menu, records, delta)
		return
	var picker: OptionButton = menu._seat_widgets[local].get("opening")
	if not opening_sent:
		if not is_instance_valid(picker) or not picker.visible or picker.disabled:
			return
		var selected := _expected(local)
		for idx: int in range(picker.item_count):
			if picker.get_item_metadata(idx) == selected:
				picker.select(idx)
				picker.item_selected.emit(idx)
				opening_sent = true
				break
		if not check(opening_sent, "newly earned move is selectable without leaving room"):
			return
		var saved := Profile.new()
		saved.load_from_disk()
		check(saved.opening_styles().get(selected_names[local], "") == selected, "lobby selection persisted in this seat's own profile")
		print("REMATCH MENU ", role, " ", selected)
		return
	for seat: int in [0,1]:
		if str(records.get(seat, {}).get("opening_style", "")) != _expected(seat):
			return
	var teammate := Catalog.get_ability(str(selected_names[1 - local]), _cast_slot(1-local), _expected(1 - local))
	if not str(menu._seat_widgets[1-local].identity.text).contains(str(teammate.label)):
		return
	ready_retry += delta
	if not bool(records[local].get("ready",false)) and ready_retry >= .30 and not menu._check_ready.disabled:
		ready_retry = 0
		menu._check_ready.pressed.emit()
	if role == "host" and not started and bool(records[0].get("ready",false)) and bool(records[1].get("ready",false)):
		if check(is_instance_valid(picker) and picker.disabled, "ready players cannot change their starting move silently"):
			started = _click(menu,"Начать забег")


func _select_item(picker: OptionButton, value: String) -> bool:
	for index: int in range(picker.item_count):
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return true
	return check(false, "missing earned lobby offer/hero: " + value)


func _roster_lobby(menu: Variant, records: Dictionary, delta: float) -> void:
	var picker: OptionButton = menu._seat_widgets[local].selector
	if not opening_sent:
		if not is_instance_valid(picker) or not picker.visible or picker.disabled:
			return
		var file_id := Profile.PATH
		var unspent := FileAccess.get_file_as_string(file_id)
		if not _select_item(picker, "hero.gromm"):
			return
		var box: Dictionary = menu._lobby_shop
		if not check(box.details.visible and str(box.caption.text).contains("32 крист. из ваших 39. Останется 7") and box.cancel.has_focus(), "private price, remaining wallet and safe initial keyboard choice"):
			return
		if not check(FileAccess.get_file_as_string(file_id) == unspent and str(records[local].boss) != "gromm", "preview alone cannot buy or switch a hero"):
			return
		if not _click(menu, "Отмена") or not check(not box.details.visible and FileAccess.get_file_as_string(file_id) == unspent, "cancel keeps the original file byte for byte"):
			return
		if role == "host" and tier == 4:
			# This process runs in the wrapper's isolated temporary HOME. A newer
			# writer replacing its test slot after the quote must not downgrade its
			# already accepted Nightmare room, write over that slot, or change hero.
			if not _select_item(picker, "hero.gromm"): return
			var future := '{"version":777,"crystals":1234}'
			var write := FileAccess.open(file_id, FileAccess.WRITE)
			if not check(write != null,"isolated future-wallet fixture available"): return
			write.store_string(future); write.close()
			var attempted := _click(menu,"Открыть и выбрать")
			menu._sync_lobby_profile() # A later lobby refresh also must keep the agreed rules.
			var unmodified: bool = FileAccess.get_file_as_string(file_id) == future and not menu._profile.storage_readable()
			var preserved: bool = int(lan.lobby().difficulty) == 4 and str(lan.lobby().players[0].boss) == "vulkan" and str(box.feedback.text).contains("не изменены")
			write = FileAccess.open(file_id,FileAccess.WRITE)
			if not check(write != null,"restore isolated legitimate receipt"): return
			write.store_string(unspent); write.close()
			menu._profile.load_from_disk()
			if not check(attempted and unmodified and preserved and menu._profile.storage_readable() and FileAccess.get_file_as_string(file_id)==unspent,"failed quote cannot rewrite a newer wallet, change hero or revoke live Nightmare"): return
			print("ROSTER READ GUARD host: future fixture unmodified, accepted Nightmare and hero retained")
		if role == "guest":
			# An innocuous, immediately preceding reliable lobby request consumes
			# the host's 70 ms input throttle. The purchase must not repeat; only
			# its new identity can be retried before Ready becomes available.
			if not check(lan.set_identity(str(records[local].nickname), str(records[local].boss)), "queued preceding lobby input"):
				return
			if not _select_item(picker, "hero.gromm") or not _click(menu, "Открыть и выбрать"):
				return
			if not check(menu._check_ready.disabled and str(box.pending) == "gromm", "network send alone never means that the new hero is ready"):
				return
			var p := Profile.new()
			var saved := p.load_from_disk()
			if not check(saved.crystals == 7 and p.can_select_boss("gromm") and not p.can_select_boss("zevron") and str(box.feedback.text).contains("Достижение:"), "confirmed purchase is local, exact, permanent, and announces the roster achievement"):
				return
			# An accidental extra activation cannot debit this slot again.
			menu._confirm_lobby_hero()
			if not check(p.load_from_disk().crystals == 7, "repeat activation after commit cannot charge twice"):
				return
		opening_sent = true
		print("ROSTER MENU ", role, " ", "bought+equipped" if role == "guest" else "cancelled", " actual wallet=", 7 if role == "guest" else 39)
		return
	for seat: int in [0,1]:
		var player: Dictionary = records[seat]
		if str(player.get("boss", "")) != selected_names[seat]:
			return
		if not check(not player.has("crystals") and not player.has("unlocks") and not player.has("mastery"), "partner can see a hero, not the purchase or wallet"):
			return
	var name := str(Catalog.get_character(selected_names[1-local]).name)
	if not str(menu._seat_widgets[1-local].identity.text).contains(name):
		return
	ready_retry += delta
	if not bool(records[local].get("ready",false)) and ready_retry >= .30 and not menu._check_ready.disabled:
		ready_retry = 0
		menu._check_ready.pressed.emit()
	if role == "host" and not started and bool(records[0].get("ready",false)) and bool(records[1].get("ready",false)):
		if check(picker.disabled, "ready player cannot spend or select through the lobby roster"):
			started = _click(menu,"Начать забег")
