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
	local = 0 if role == "host" else 1
	lan = root.get_node("Lan")
	app = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(app)
	var profile: Profile = app.get("_profile")
	var pre := profile.summary()
	var expected_runs := {"earn1":0,"earn2":1,"host_alt":2,"guest_alt":2}
	if not check(expected_runs.has(phase) and pre.total_runs == expected_runs[phase], "prior native run count survives an executable restart"):
		return
	if phase.begins_with("earn"):
		if not check(profile.opening_styles().is_empty(), "ordinary fresh loadout"):
			return
	else:
		if not _choose_start():
			return
	lan.match_started.connect(_match)
	lan.snapshot_received.connect(func(frame: Dictionary) -> void: latest = frame)
	lan.match_ended.connect(_ended)
	prepared = true
	var port := int(args[1])
	if role == "host":
		check(lan.start_host("Открытие · ведущий", "vulkan", "quick", 2, "127.0.0.1", port) == OK, "ENet host bound")
		print("MASTERY OPEN")
	else:
		check(lan.join_host("127.0.0.1:%d" % port, "Открытие · напарник", "mortis") == OK, "ENet client connecting")

func _click(menu: Node, title: String) -> bool:
	for candidate: Node in menu.find_children("*", "Button", true, false):
		var b := candidate as Button
		if b.is_visible_in_tree() and not b.disabled and b.text == title:
			b.pressed.emit()
			return true
	return check(false, "missing enabled production control: " + title)

func _expected(seat: int) -> String:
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
	if not expected.is_empty():
		if not _click(menu, "Взять с первой волны"):
			return false
	elif not str(disk.opening_styles().get(hero, "")).is_empty():
		if not _click(menu, "Вернуть обычный набор"):
			return false
	var next := Profile.new()
	var summary := next.load_from_disk()
	if not check(str(next.opening_styles().get(hero, "")) == expected and summary.mastery[hero].xp == 1180 and summary.crystals == 78, "actual menu writes only selected move on the correct profile"):
		return false
	print("MASTERY MENU ", role, " ", hero, " ", expected if not expected.is_empty() else "base")
	return true

func _match(config: Dictionary) -> void:
	live = app.get_node_or_null("LanMatch")
	if not check(is_instance_valid(live) and lan.local_seat() == local, "actual main mounted both seats"):
		return
	for seat: int in [0,1]:
		var player: Dictionary = config.players.get(seat, {})
		if not check(str(player.get("opening_style", "")) == _expected(seat), "host-transmitted chosen move is bound to the right seat"):
			return
	if role == "host":
		live.combat.combat_event.connect(_cast)
	running = true

func _cast(event: Dictionary) -> void:
	if event.get("kind") == "cast" and event.get("slot") == "e":
		casts[int(event.seat)] = str(event.style)

func _process(delta: float) -> bool:
	if not prepared or failed or finished:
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
	if phase.begins_with("earn"):
		if role == "host":
			_advance_earning_fixture()
		return false
	var wave: Dictionary = latest.get("wave", {})
	if int(wave.get("wave", 0)) != 1 or str(wave.get("phase", "")) != "wave":
		return false
	var builds: Dictionary = latest.get("builds", {})
	for seat: int in [0,1]:
		if not builds.has(seat) or str(builds[seat].get("variants", {}).get("e", "")) != _expected(seat):
			return false
		if not check(int(builds[seat].get("picks", -1)) == 0, "opening did not invent a private draft pick"):
			return false
	var own: Dictionary = Catalog.get_ability(str(selected_names[local]), "e", _expected(local))
	var main_skill: Variant = live.hud._skills.get("e", {}).get("name")
	if not is_instance_valid(main_skill) or str(main_skill.text) != str(own.label):
		return false
	since += delta
	if since < 0.11:
		return false
	since = 0
	sequence += 1
	if sequence > 1:
		e_edge += 1
	lan.submit_input({"seq":sequence,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.1,"held":0,"e":e_edge})
	if latest.get("enemies", []).is_empty() or sequence < 5:
		return false
	# The guest continues submitting until the launcher observes the host's casts.
	if role == "guest" and sequence == 5:
		print("MASTERY VIEW guest ", phase, " ", own.label)
	elif role == "guest" and sequence % 15 == 0:
		print("MASTERY VIEW guest ", phase, " ", own.label)
	if role == "host" and casts.has(0) and casts.has(1):
		for seat: int in [0,1]:
			var spec: Dictionary = Catalog.get_ability(str(selected_names[seat]), "e", _expected(seat))
			if not check(casts[seat] == str(spec.style), "actual E button produced the matching host-authoritative cast"):
				return false
		finished = true
		print("MASTERY CASTS ", phase, " ", casts[0], " + ", casts[1], " · original coins and zero draft picks · wave 1")
	return false

func _advance_earning_fixture() -> void:
	var run: Variant = live.run
	for _i: int in range(18):
		if run.director.phase == "wave":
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
	_verify_earned.call_deferred()

func _verify_earned() -> void:
	var p := Profile.new()
	var view := p.load_from_disk()
	var plays := 1 if phase == "earn1" else 2
	var own: String = selected_names[local]
	var other: String = selected_names[1 - local]
	if not check(view.total_runs == plays and view.wins == plays and view.crystals == 39 * plays and view.mastery[own].xp == 590 * plays and view.mastery[other].xp == 0, "genuine wallet and independent mastery for both executable restarts"):
		return
	if not check(view.mastery[own].openings[0].available == (plays == 2) and p.opening_styles().is_empty(), "threshold reached only after second receipt, never auto-equipped"):
		return
	print("MASTERY EARNED ", phase, " ", role, " ", own, " xp=", view.mastery[own].xp)
