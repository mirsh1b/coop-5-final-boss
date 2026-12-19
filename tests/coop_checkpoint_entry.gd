extends Node
## The real application, UI, ENet, clock, and two saved local seats. The external runner
## restarts only its disposable guest processes; it never synthesizes a network frame.
const APP := preload("res://main.tscn")
const COUNTERS := ["primary", "special", "q", "e", "ultimate", "dash", "jump", "pair"]
const BEATS := {"primary": 3, "special": 14, "q": 19, "e": 23, "ultimate": 37, "pair": 27}

var game: Node
var role: String
var address: String
var mode: String
var arena: String
var config: Dictionary = {}
var last: Dictionary = {}
var seen := {}
var guests_joined := 0
var gaps := 0
var gap_at := 0
var gap_wave: Dictionary = {}
var ready_at := -1000
var offer_choice := ""
var offer_id := ""
var action_counts := {}
var seq := 0
var throttle := 0.0
var verify_from := 0
var verify_elapsed := -1.0
var failed := false

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() != 4:
		_fail("expected role, UDP port, mode and arena")
		return
	role = a[0]
	address = "127.0.0.1:%s" % a[1]
	mode = a[2]
	arena = a[3]
	game = APP.instantiate()
	add_child(game)
	var menu: Variant = game.get("real_menu")
	if not is_instance_valid(menu):
		_fail("production home menu failed to load")
		return
	if role in ["prefs_host", "prefs_guest"]:
		var volume := 0.35 if role == "prefs_host" else 0.7
		if not menu.apply_quick_preference("music_volume", volume) or not menu.apply_quick_preference("shake", role == "prefs_guest"):
			_fail("prior build did not save isolated local preferences")
			return
		mark("PREFERENCES")
		set_process(false)
		await get_tree().create_timer(0.7, true, false, true).timeout
		game.call_deferred("request_quit")
		return
	var profile: Dictionary = game.get("_profile").call("summary")
	var prefs: Dictionary = menu.preferences()
	var own_hero := "vulkan" if role == "host" else "mortis"
	mark("PROFILE", {"crystals": profile.get("crystals"), "wins": profile.get("wins"), "runs": profile.get("total_runs"),
		"xp": profile.get("mastery", {}).get(own_hero, {}).get("xp"), "error": profile.get("read_error"),
		"music": prefs.get("music_volume"), "shake": prefs.get("shake"), "nightmare": profile.get("nightmare_unlocked")})
	for k: String in COUNTERS:
		action_counts[k] = 0
	Lan.match_started.connect(_started)
	Lan.seat_status_changed.connect(_seat)
	Lan.snapshot_received.connect(_snapshot)
	Lan.offer_acknowledged.connect(_acked)
	Lan.connection_status_changed.connect(_status)
	if role == "host":
		# Setup takes an ephemeral port so independent suites can run concurrently.
		if Lan.start_host("Ведущий QA", "vulkan", mode, 1, "127.0.0.1", int(a[1]), arena) != OK:
			_fail("could not create room")
			return
		mark("OPEN")
	elif role == "lobby":
		if not _click("Подключиться по IP"):
			return
		# Visual order may change with the layout. Use the actual named form controls
		# rather than writing "nickname" into whichever LineEdit comes first.
		var player_field:=menu.get("_nick") as LineEdit
		var address_field:=menu.get("_address") as LineEdit
		var picker:=game.real_menu.find_child("SetupBoss",true,false) as OptionButton
		if picker==null:
			for child: Node in game.real_menu.find_children("*","OptionButton",true,false):
				if child.is_visible_in_tree():
					picker=child as OptionButton;break
		if player_field==null or address_field==null or player_field==address_field or picker==null or not player_field.is_visible_in_tree() or not address_field.is_visible_in_tree() or not picker.is_visible_in_tree():
			_fail("guest identity, address and boss controls not genuinely visible")
			return
		player_field.text = "Напарник QA"
		player_field.text_changed.emit(player_field.text)
		address_field.text = address
		address_field.text_changed.emit(address_field.text)
		for i: int in picker.item_count:
			if str(picker.get_item_metadata(i)) == "mortis":
				picker.select(i)
				picker.item_selected.emit(i)
				break
		_click("Войти в комнату")
	else:
		if not Lan.can_reconnect() or Lan.reconnect_address() != address:
			_fail("fresh process could not find the original room")
			return
		_click("Переподключиться")

func _button(caption: String) -> Button:
	for node in game.real_menu.find_children("*", "Button", true, false):
		if node is Button and node.is_visible_in_tree() and node.text == caption:
			return node
	return null

func _click(caption: String) -> bool:
	var b := _button(caption)
	if b == null or b.disabled:
		_fail("no available menu action: " + caption)
		return false
	b.pressed.emit()
	return true

func _status(code: String, detail: String) -> void:
	if code in ["rejected", "error", "unreachable"]:
		_fail("normal reconnect failed: %s %s" % [code, detail])

func _started(value: Dictionary) -> void:
	if not config.is_empty() or value.get("mode") != mode or value.get("arena_id") != arena:
		_fail("wrong/duplicate match start")
		return
	config = value.duplicate(true)
	var m: Variant = game.get_node_or_null("LanMatch")
	if not is_instance_valid(m) or not is_instance_valid(m.hud) or str(m._arena.call("arena_id")) != arena:
		_fail("the actual selected 3D arena and HUD were not mounted")
		return
	if Lan.local_seat() != (0 if role == "host" else 1) or value.players[1].boss != "mortis" or value.players[1].nickname != "Напарник QA":
		_fail("seat/character/identity did not survive the restart")
		return
	mark("MATCH", {"id": value.match_id, "mode": mode, "arena": arena})

func _seat(seat: int, connected: bool) -> void:
	if role != "host" or seat != 1 or failed:
		return
	if connected:
		guests_joined += 1
		gap_at = 0
		gap_wave.clear()
	else:
		gaps += 1
		gap_at = Time.get_ticks_msec()
		gap_wave.clear()
		if gaps == 5:
			mark("FINISHED")
			game.call_deferred("request_quit")

func _process(delta: float) -> void:
	if failed or not is_instance_valid(game) or seen.has("FINISHED"):
		return
	if config.is_empty():
		_lobby()
		return
	var chart: Dictionary = last.get("wave", {})
	var wave := int(chart.get("wave", 0))
	var phase := str(chart.get("phase", "idle"))
	if role == "host" and not Lan.seat_connected(1) and gap_at > 0 and not gap_wave.is_empty():
		if Time.get_ticks_msec() - gap_at >= 550:
			var frozen := str(gap_wave.phase) == phase and int(gap_wave.wave) == wave
			for k: String in ["seconds_left", "active_elapsed"]:
				frozen = frozen and absf(float(chart.get(k, -1.0)) - float(gap_wave.get(k, -2.0))) <= 0.04
			if not frozen:
				_fail("authoritative %s clock advanced with no guest" % phase)
				return
			mark("GAP_%d" % gaps, {"phase": phase, "wave": wave, "guest_picks": _picks(1)})
		return
	if chart.is_empty() or not Lan.world_pair_ready():
		return
	if phase == "wave":
		throttle += delta
		if throttle >= 0.095:
			throttle = 0.0
			_move()
		if not (last.get("enemies", []) as Array).is_empty() and (last.get("players", {}) as Dictionary).size() == 2:
			mark("LIVE_%d" % wave, {"run": chart.get("run_id")})
		if wave == 2 and role in ["host", "settled", "wave"]:
			if _picks(0) != 1 or _picks(1) != 1:
				_fail("wave two requires exactly one upgrade for each seat")
				return
			if role == "wave" and seen.has("LIVE_2"):
				if verify_from == 0:
					verify_from = Time.get_ticks_msec()
					verify_elapsed = float(chart.active_elapsed)
				elif Time.get_ticks_msec() - verify_from >= 900 and float(chart.active_elapsed) > verify_elapsed + 0.35 and not seen.has("FINISHED"):
					mark("FINISHED", {"run": chart.run_id, "elapsed": chart.active_elapsed})
					game.call_deferred("request_quit")
	elif phase == "break" and wave == 1:
		# Give two separate ENet timeout/restart cycles room inside one normal 17-s
		# draft. The director's seconds and auto-pick rule are never overridden.
		Engine.time_scale = 0.55
		var offer := Lan.current_offer()
		var choices: Array = offer.get("cards", [])
		var hud: Node = game.get_node("LanMatch").get("hud")
		var actionable := choices.size() == 3 and str(offer.get("chosen_id", "")).is_empty()
		if actionable and str(hud.get("_showing_modal")) == "draft":
			var ids: Array[String] = []
			for card: Dictionary in choices:
				ids.append(str(card.id))
			offer_id = str(offer.offer_id)
			if role in ["play", "pick"]:
				mark("OFFER", {"id": offer_id, "cards": ids, "run": chart.run_id})
			if role == "pick" and not seen.has("KEY"):
				offer_choice = ids[1]
				_key(1)
			elif role == "host" and guests_joined >= 4 and not seen.has("KEY"):
				# Let the fresh seat's reliable rejoin baseline reach its native HUD
				# before the host chooses. Normal break duration is unchanged.
				if verify_from == 0:
					verify_from = Time.get_ticks_msec()
				elif Time.get_ticks_msec() - verify_from >= 1100:
					offer_choice = ids[0]
					_key(0)
		if role == "settled" and _picks(1) == 1:
			if actionable:
				_fail("already confirmed guest was offered another actionable choice")
				return
			mark("SETTLED", {"picks": _picks(1), "run": chart.run_id})
		if role == "host" and _picks(1) == 1:
			var m: Variant = game.get_node("LanMatch")
			var resolved: Dictionary = m.run.draft.offer_for(1)
			mark("GUEST_PICK", {"id": resolved.get("offer_id"), "card": resolved.get("chosen_id"), "run": chart.run_id})

func _lobby() -> void:
	var lobby := Lan.lobby()
	var players: Dictionary = lobby.get("players", {})
	var guest: Dictionary = players.get(1, {})
	if not bool(guest.get("connected", false)):
		if role == "host" and gaps == 1 and not seen.has("GAP_1") and Time.get_ticks_msec() - gap_at >= 300:
			if bool(players.get(0, {}).get("ready", true)) or bool(guest.get("ready", true)) or guest.get("boss") != "mortis":
				_fail("before the fight the old seat must stay reserved and both Ready flags clear")
			else:
				mark("GAP_1", {"phase": "lobby"})
		return
	if guest.get("boss") != "mortis" or guest.get("nickname") != "Напарник QA":
		_fail("lobby did not preserve the joined identity")
		return
	if role == "lobby":
		if Lan.can_reconnect() and _button("Я готов") != null:
			mark("ADMITTED", {"room": lobby.get("room_id")})
		return
	if role not in ["host", "play"]:
		return
	var mine: Dictionary = players.get(Lan.local_seat(), {})
	if not bool(mine.get("ready", false)) and Time.get_ticks_msec() - ready_at > 600:
		var ready := _button("Я готов")
		if ready != null and not ready.disabled:
			ready_at = Time.get_ticks_msec()
			ready.pressed.emit()
	if role == "host" and guests_joined == 1 and bool(mine.get("ready", false)):
		mark("FIRST_READY", {"room": lobby.get("room_id")})
	if role == "play" and bool(mine.get("ready", false)):
		mark("REJOIN_LOBBY", {"room": lobby.get("room_id")})
	if role == "host" and bool(mine.get("ready", false)) and bool(guest.get("ready", false)):
		var start := _button("Начать забег")
		if start != null and not start.disabled:
			start.pressed.emit()

func _snapshot(frame: Dictionary) -> void:
	last = frame
	if role == "host" and gap_at > 0 and gap_wave.is_empty() and not Lan.seat_connected(1) and not bool(frame.get("world_pair_ready", true)):
		gap_wave = (frame.get("wave", {}) as Dictionary).duplicate(true)
	if str(frame.get("phase", "")) == "wave":
		Engine.time_scale = 2.0

func _picks(seat: int) -> int:
	return int((last.get("builds", {}) as Dictionary).get(seat, {}).get("picks", -1))

func _key(index: int) -> void:
	mark("KEY")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_1 + index
	key.pressed = true
	get_viewport().push_input(key, true)
	key = key.duplicate()
	key.pressed = false
	get_viewport().push_input(key, true)

func _acked(id: String, card: String) -> void:
	if id != offer_id or card != offer_choice:
		_fail("acknowledgement differed from the card selected through HUD input")
		return
	mark("ACK", {"id": id, "card": card})

func _move() -> void:
	var players: Dictionary = last.get("players", {})
	var mine: Dictionary = players.get(Lan.local_seat(), {})
	if mine.is_empty() or bool(mine.get("down", false)):
		return
	var pos: Vector3 = mine.get("pos", Vector3.ZERO)
	var target: Vector3 = pos
	var closest := INF
	for actor: Dictionary in last.get("enemies", []):
		var foe: Vector3 = actor.get("pos", pos)
		var d := pos.distance_squared_to(foe)
		if not actor.get("dead", false) and d < closest:
			closest = d
			target = foe
	var diff := target - pos
	var move := Vector2(diff.x, diff.z).normalized() if diff.length() > (4.0 if role == "host" else 6.0) else Vector2.ZERO
	seq += 1
	if closest < INF:
		for key: String in BEATS:
			if seq % int(BEATS[key]) == 1:
				action_counts[key] = int(action_counts[key]) + 1
	var sample := {"seq": seq, "move": move, "yaw": atan2(diff.x, diff.z), "pitch": 0.2, "held": 2 if closest < INF else 0}
	sample.merge(action_counts)
	Lan.submit_input(sample)

func mark(label: String, value: Dictionary = {}) -> void:
	if seen.has(label):
		return
	seen[label] = true
	print("CHECKPOINT ", label, " ", JSON.stringify(value))

func _fail(reason: String) -> void:
	if failed:
		return
	failed = true
	push_error("CHECKPOINT FAILED: " + reason)
	get_tree().quit(1)
