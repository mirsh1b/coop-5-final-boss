extends Node
## The fixture drives the normal main scene through the real LAN singleton.
## This proves entry and live gameplay, not a native GUI or a human playthrough.

const MAIN := preload("res://main.tscn")
const ACTIONS := ["primary","special","q","e","ultimate","dash","jump","pair"]

var game: Node
var role: String
var port: int
var received: Dictionary = {}
var local := -1
var intent := 0
var throttle := 0.0
var session_live := false
var was_ready := false
var lobby_started := false
var chosen := false
var battlefield_seen := false
var wave_two := false
var paused_at := -1.0
var confirmed_pause := false
var clock := 0.0
var once: Dictionary = {}
var aim_yaw := 0.0
var pressed: Dictionary = {}
var kind_start: int
var shop_attempted := false
var requested_arena := "citadel"
var comfort_done := false
var rejoin_clock := -1.0
var rejoin_combat_clock := -1.0
var rejoin_digits := {}
var rejoin_cleared := false

func _ready() -> void:
	var argv := OS.get_cmdline_user_args()
	check(argv.size() == 2, "role and port required")
	if argv.size() != 2:
		return
	role = argv[0]
	port = int(argv[1])
	var selected_arena := OS.get_environment("BB_TEST_ARENA")
	if not selected_arena.is_empty():
		check(Lan.available_arenas().has(selected_arena), "requested test arena is actually installed")
		requested_arena = selected_arena
	if role == "host" and OS.get_environment("BB_TEST_COMFORT") == "1":
		var older := ConfigFile.new()
		older.set_value("older_release", "keep", "present")
		check(older.save("user://boss_menu.cfg") == OK, "prepare isolated original preferences")
	game = MAIN.instantiate()
	add_child(game)
	Lan.match_started.connect(_match)
	Lan.snapshot_received.connect(_frame)
	Lan.seat_status_changed.connect(_seat)
	Lan.offer_received.connect(_offer)
	for name: String in ACTIONS:
		pressed[name] = 0
	kind_start = Time.get_ticks_msec()
	if role == "host":
		check(Lan.start_host("Ведущий", "vulkan", "quick", 1, "127.0.0.1", port, requested_arena) == OK, "host bound agreed port")
		print("ENTRY OPEN")
	elif role == "guest":
		check(Lan.join_host("127.0.0.1:%d" % port, "Напарник", "mortis") == OK, "guest began actual ENet join")
	else:
		check(Lan.can_reconnect(), "saved reconnection credential is available")
		check(Lan.reconnect_last() == OK, "normal resume on same host")
	var speed := float(OS.get_environment("BB_TEST_SPEED"))
	Engine.time_scale = clampf(speed if speed > 0 else 1.0, 1.0, 3.0)

func _match(cfg: Dictionary) -> void:
	local = Lan.local_seat()
	session_live = true
	check(local in [0,1] and game.get_node_or_null("LanMatch") != null, "normal main installed a real match")
	check(String(cfg.get("arena_id", "citadel")) == requested_arena, "match configuration carries the selected arena")
	var scene: Variant = game.get_node("LanMatch").get("_arena")
	check(is_instance_valid(scene) and scene.has_method("arena_id") and String(scene.call("arena_id")) == requested_arena,
		"the real requested arena, not a backdrop or fallback, entered both clients")
	print("ENTRY MATCH SEAT ", local, " IN ", requested_arena)

func _process(step: float) -> void:
	clock += step
	if Time.get_ticks_msec() - kind_start > 150000:
		check(false, "entry fixture exceeded wall-clock budget")
		return
	if not session_live and role != "return":
		var room := Lan.lobby()
		var players: Dictionary = room.get("players", {})
		var mine: Dictionary = players.get(Lan.local_seat(), {})
		if not was_ready and bool(mine.get("connected", false)):
			was_ready = Lan.set_ready(true)
		if role == "host" and not lobby_started and bool(players.get(0, {}).get("ready", false)) and bool(players.get(1, {}).get("ready", false)):
			lobby_started = Lan.request_start()
		return
	if not session_live:
		return
	_check_rejoin_clock()
	if role == "host" and paused_at >= 0.0 and not confirmed_pause and not Lan.seat_connected(1):
		var w: Dictionary = received.get("wave", {})
		var elapsed := float(w.get("active_elapsed", -99.0))
		check(absf(elapsed - paused_at) < 0.40, "run clock holds while guest is gone")
		if clock - float(once.get("pause", clock)) >= 0.8:
			confirmed_pause = true
			print("ENTRY PAUSED ON DISCONNECT")
	throttle += step
	if throttle >= 0.097 and String(received.get("phase", "")) in ["wave", "endless"]:
		throttle = 0
		_drive()

func _drive() -> void:
	var bosses: Dictionary = received.get("players", {})
	var self_player: Dictionary = bosses.get(local, {})
	if self_player.is_empty():
		return
	var own: Vector3 = self_player.get("pos", Vector3.ZERO)
	var other: Dictionary = bosses.get(1-local, {})
	var move := Vector2(-0.6 if local == 0 else 0.6, 0.0)
	var enemies: Array = received.get("enemies", [])
	var nearest: Dictionary = {}
	var dist := INF
	for unit: Dictionary in enemies:
		var pos: Vector3 = unit.get("pos", own)
		var d := own.distance_squared_to(pos)
		if d < dist and not bool(unit.get("dead", false)):
			nearest = unit
			dist = d
	var held := 0
	if bool(other.get("down", false)) and not bool(self_player.get("down", false)):
		var ally: Vector3 = other.get("pos", own)
		var off := ally - own
		move = Vector2(off.x, off.z).normalized() if off.length() > 2.4 else Vector2.ZERO
		held = 1
	elif not nearest.is_empty():
		var target: Vector3 = nearest["pos"]
		var diff := target - own
		aim_yaw = atan2(diff.x, diff.z)
		var wanted := 4.5 if local == 0 else 6.8
		move = Vector2(diff.x, diff.z).normalized() if diff.length() > wanted else Vector2.ZERO
		held = 2
	else:
		move = Vector2.ZERO if battlefield_seen else move
	intent += 1
	if held == 2:
		for name: String in ["primary","special","q","e","ultimate","dash","pair"]:
			var tick: int = {"primary": 3, "special": 14, "q": 19, "e": 23, "ultimate": 37, "dash": 58, "pair": 27}[name]
			if intent % tick == 1:
				pressed[name] = int(pressed[name]) + 1
	var packet := {"seq": intent, "move": move, "yaw": aim_yaw, "pitch": 0.2, "held": held}
	packet.merge(pressed)
	Lan.submit_input(packet)

func _frame(state: Dictionary) -> void:
	received = state
	var actors: Array = state.get("enemies", [])
	var boss_map: Dictionary = state.get("players", {})
	var wave: Dictionary = state.get("wave", {})
	if role == "host" and not shop_attempted and String(wave.get("phase", "")) == "break":
		var economy: Dictionary = state.get("economy", {})
		for building: Dictionary in economy.get("buildings", []):
			if String(building.get("id", "")) != "tower" or int(economy.get("gold", 0)) < int(building.get("cost", 99)):
				continue
			shop_attempted = true
			var quote := {"id":"tower", "level":int(building["level"]), "cost":int(building["cost"])}
			check(Lan.submit_action("build", quote), "native lobby action submitted exact tower quote")
			Lan.submit_action("build", quote)
			break
	if not battlefield_seen and not actors.is_empty() and boss_map.size() == 2:
		battlefield_seen = true
		check(game.get_node("LanMatch").get_node_or_null("CombatWorld/LocalBossCamera") != null, "actual local 3D camera attached")
		print("ENTRY LIVE ENEMIES")
		if role == "host" and OS.get_environment("BB_TEST_COMFORT") == "1":
			_comfort_probe.call_deferred()
	if not wave_two and int(wave.get("wave", 0)) == 2 and String(wave.get("phase", "")) == "wave":
		wave_two = true
		if role != "return":
			check(chosen, "reached wave 2 only after sending our actual upgrade selection")
		if role == "host":
			var match_node: Variant = game.get_node("LanMatch")
			check(OS.get_environment("BB_TEST_COMFORT") != "1" or comfort_done, "host completed the local in-run settings probe")
			check(int(match_node.run.statistics[0]["kills"]) + int(match_node.run.statistics[1]["kills"]) > 0, "actual host combat killed enemies")
			if OS.get_environment("BB_EXPECT_SHOP") == "1":
				check(shop_attempted, "earned gold before shopping")
				var rows: Array = (state.get("economy", {}) as Dictionary).get("buildings", [])
				var built := false
				for item: Dictionary in rows:
					if item.get("id") == "tower":
						built = int(item.get("level", 0)) == 1
				check(built, "exact quote spent once, not on a second higher tier")
				print("ENTRY SHOP QUOTE ONCE")
			for seat_i: int in [0,1]:
				var values: Dictionary = match_node.run.build_for(seat_i)
				check(int(values.get("stats_revision", 0)) >= 1, "each seat received a real build upgrade")
		print("ENTRY WAVE TWO")
		if role == "return":
			print("ENTRY RETURN SAW SAME WAVE")

func _comfort_probe() -> void:
	var match_node: Variant = game.get_node_or_null("LanMatch")
	var sheet: Variant = match_node.hud
	if not is_instance_valid(sheet) or not bool(sheet.has_method("blocks_gameplay_input")):
		check(false, "real HUD missing from comfort probe")
		return
	var tick: float = float((received.get("wave", {}) as Dictionary).get("active_elapsed", 0.0))
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not bool(match_node.get("_last_input_enabled")) and bool(match_node.get("_battle_active")),
		"losing OS focus releases local controls without halting the live authoritative battle")
	await get_tree().create_timer(0.36, true, false, true).timeout
	check(float((received.get("wave", {}) as Dictionary).get("active_elapsed", 0.0)) > tick + 0.14,
		"battle time continues while this window is in the background")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(bool(match_node.get("_last_input_enabled")), "regaining game focus restores available controls")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_ESCAPE
	press.pressed = true
	get_viewport().push_input(press, true)
	await get_tree().process_frame
	var open: Button
	for item: Node in sheet.find_children("*", "Button", true, false):
		if item is Button and item.text == "Экран и звук" and item.is_visible_in_tree():
			open = item
			break
	if open == null:
		check(false, "Escape opens the real in-run menu")
		return
	open.pressed.emit()
	await get_tree().process_frame
	var toggle: CheckButton
	for item: Node in sheet.find_children("*", "CheckButton", true, false):
		if item is CheckButton and item.text == "Тряска камеры" and item.is_visible_in_tree():
			toggle = item
			break
	var pref: Variant = game.get("real_menu")
	check(sheet.blocks_gameplay_input() and not bool(match_node.get("_last_input_enabled")), "settings owns only this client's controls")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(not bool(match_node.get("_last_input_enabled")), "returning focus must not recapture the mouse behind an open local panel")
	if toggle == null or not is_instance_valid(pref):
		check(false, "actual comfort controls missing")
		return
	toggle.button_pressed = false
	for item: Node in sheet.find_children("*", "HSlider", true, false):
		if item is HSlider and item.tooltip_text == "Музыка" and item.is_visible_in_tree():
			item.value = 0.45
			break
	check(not pref.call("apply_quick_preference", "pause_partner", true), "comfort can't invoke unrelated actions")
	await get_tree().create_timer(0.65, true, false, true).timeout
	var cfg := ConfigFile.new()
	var saved := cfg.load("user://boss_menu.cfg") == OK
	var local_values: Dictionary = pref.call("preferences")
	check(saved and not local_values.get("shake", true) and is_equal_approx(float(local_values.get("music_volume", 0.0)), 0.45),
		"actual buttons changed existing local preferences")
	check(not cfg.get_value("settings", "shake", true) and is_equal_approx(float(cfg.get_value("settings", "music_volume", 0.0)), 0.45)
		and cfg.get_value("older_release", "keep", "") == "present", "both choices persisted and unrelated settings stayed intact")
	check(float((received.get("wave", {}) as Dictionary).get("active_elapsed", 0.0)) > tick + 0.25 and Lan.seat_connected(1),
		"network partner and authoritative combat advanced while local menu was open")
	get_viewport().push_input(press, true)
	await get_tree().process_frame
	check(not sheet.blocks_gameplay_input() and bool(match_node.get("_last_input_enabled")),
		"Escape returns from comfort to normal local controls")
	comfort_done = true
	print("ENTRY COMFORT LOCAL ONLY")

func _offer(record: Dictionary) -> void:
	var cards: Array = record.get("cards", [])
	if chosen or cards.size() != 3 or String(record.get("chosen_id", "")) != "":
		return
	var id := String(record.get("offer_id", ""))
	var slot := 0 if local == 0 else 1
	var card := String(cards[slot].get("id", ""))
	check(not Lan.submit_upgrade(id, "fictitious-card-qa"), "a spoofed upgrade can't be applied")
	check(Lan.submit_upgrade(id, card), "selected a valid, private draft card through ENet")
	chosen = true
	print("ENTRY CHOSEN")
	if Lan.is_host():
		check(not Lan.submit_upgrade(id, card), "the host authority rejects a repeated choice")
	else:
		# Older transports may enqueue a duplicate before ack. The host must still apply one card only.
		Lan.submit_upgrade(id, card)

func _seat(idx: int, connected: bool) -> void:
	if role != "host" or idx != 1 or not wave_two:
		return
	if not connected and rejoin_cleared:
		game.request_quit.call_deferred()
	elif not connected and paused_at < 0.0:
		paused_at = float(received.get("wave", {}).get("active_elapsed", 0.0))
		once["pause"] = clock
		print("ENTRY GUEST GAP")
	elif connected and confirmed_pause:
		print("ENTRY EXACT SEAT REJOIN")
		# Each side exits after independently observing the hold and live resume.

func _check_rejoin_clock() -> void:
	var scene: Variant = game.get_node_or_null("LanMatch")
	if not is_instance_valid(scene) or not wave_two or rejoin_cleared:
		return
	var seconds := float(received.get("rejoin_seconds", 0.0))
	var wave: Dictionary = received.get("wave", {})
	var timeline := float(wave.get("active_elapsed", 0.0))
	var sim := float(received.get("combat", {}).get("t", 0.0))
	if seconds > 0.0:
		if rejoin_clock < 0.0:
			rejoin_clock = timeline
			rejoin_combat_clock = sim
		check(is_equal_approx(timeline, rejoin_clock) and is_equal_approx(sim, rejoin_combat_clock),
			"neither the director nor actor simulation spends time during shared rejoin grace")
		check(not bool(scene._last_input_enabled) and not bool(scene.combat.enabled) and Lan.world_pair_ready(),
			"both real worlds are loaded while combat is held")
		var n := ceili(seconds)
		check(scene.hud._network.is_visible_in_tree() and str(scene.hud._network.text).contains("Бой через %d" % n),
			"the readable local HUD displays countdown %d: text=%s visible=%s modal=%s offline=%s model=%s" % [n, scene.hud._network.text, scene.hud._network.is_visible_in_tree(), scene.hud._showing_modal, scene.hud._offline, scene.hud._model.get("rejoin_seconds")])
		rejoin_digits[n] = true
	elif rejoin_clock >= 0.0 and timeline > rejoin_clock + 0.18:
		check(rejoin_digits.has(2) and rejoin_digits.has(1), "multiple countdown seconds reached this seat")
		check(bool(scene.combat.enabled) and bool(scene._last_input_enabled) and sim > rejoin_combat_clock,
			"the correct player's controls and combat resumed after the countdown")
		rejoin_cleared = true
		print("ENTRY SHARED RESUME ", role)
		if role == "return":
			get_tree().create_timer(0.35, true, false, true).timeout.connect(func(): game.call("request_quit"))

func check(good: bool, reason: String) -> void:
	if not good:
		push_error("ENTRY SMOKE FAIL: " + reason)
		get_tree().quit(1)
