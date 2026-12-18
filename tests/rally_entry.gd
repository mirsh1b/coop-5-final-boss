extends Node
## Full project entry, real ENet, normal modal/key handling and one deliberately
## inflicted host-authoritative fall; no changes to any saved player profile.
const Main := preload("res://main.tscn")
var role: String
var port: int
var markers: String
var game: Node
var room: Variant
var hud: Variant
var failed := false
var local := -1
var revive_input := false
var seq := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	markers = args[2]
	game = Main.instantiate()
	add_child(game)
	_run.call_deferred()

func _mark(key: String) -> void:
	var f := FileAccess.open(markers.path_join(key), FileAccess.WRITE)
	if f:
		f.store_string("ok")

func _marked(key: String) -> bool:
	return FileAccess.file_exists(markers.path_join(key))

func _check(ok: bool, detail: String) -> bool:
	if not ok and not failed:
		failed = true
		push_error("RALLY FAIL %s: %s" % [role, detail])
		get_tree().quit(1)
	return ok

func _until(test: Callable, detail: String, ms := 11000) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	while not bool(test.call()):
		if Time.get_ticks_msec() > deadline:
			return _check(false, detail)
		await get_tree().process_frame
	return true

func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		get_viewport().push_input(e, true)

func _call(seat: int) -> Dictionary:
	return hud._model.get("rally_calls", {}).get(seat, {})

func _run() -> void:
	if role == "host":
		if not _check(Lan.start_host("Король", "vulkan", "quick", 1, "127.0.0.1", port) == OK, "open room"):
			return
		_mark("host-open")
	elif not _check(Lan.join_host("127.0.0.1:%d" % port, "Королева", "mortis") == OK, "join room"):
		return
	if not await _until(func() -> bool: return Lan.seat_connected(1), "connect second seat"):
		return
	if not _check(Lan.set_ready(true), "mark ready"):
		return
	if role == "host":
		if not await _until(func() -> bool: return bool(Lan.lobby().players[1].get("ready")), "second player's consent"):
			return
		if not _check(Lan.request_start(), "start pair"):
			return
	if not await _until(func() -> bool: return game.get_node_or_null("LanMatch") != null and Lan.world_pair_ready(), "actual entered pair"):
		return
	room = game.get_node("LanMatch")
	hud = room.hud
	local = Lan.local_seat()
	if not await _until(func() -> bool: return bool(room._last_input_enabled) and room._battle_active, "normal wave controls enabled"):
		return
	# A modal consumes keyboard focus. G there must not unexpectedly call a partner.
	_key(KEY_F1)
	await get_tree().process_frame
	_key(KEY_G)
	await get_tree().create_timer(0.23).timeout
	if not _check(hud._showing_modal == "controls" and _call(local).is_empty(), "F1 owns local keys"):
		return
	var guide_text := ""
	for line: Label in hud._panel.find_children("*", "Label", true, false):
		guide_text += " " + line.text
	if not _check("G — позвать" in guide_text, "the native controls explain the new key"):
		return
	_key(KEY_F1)
	await get_tree().process_frame
	if not _check(not hud.blocks_gameplay_input() and bool(room._last_input_enabled), "focus returned to combat"):
		return
	if not _check(not Lan.submit_action("rally", {"pos": Vector3.ZERO}), "requests cannot select a client-provided point"):
		return
	if role == "host":
		await _host()
	else:
		await _guest()

func _host() -> void:
	_key(KEY_G)
	if not await _until(func() -> bool: return not _call(0).is_empty(), "host's physical G creates a world call"):
		return
	if not _check(not _call(0).help and _call(0).pos.distance_to(Vector3(-3.0, 0.06, 2.0)) < 0.18,
			"ordinary call is tied to this hero's real start position"):
		return
	if not await _until(func() -> bool: return bool(_call(0).get("answered", false)) and _marked("saw-host-reply"), "guest acknowledged my specific call"):
		return
	if not _check(room.get_node("AlliedSignals/Seat0Call/Flag").text == "СБОР ПОДТВЕРЖДЁН" and int(room.audio._last_cue.get("ally_call", -1)) > 0,
			"sender sees and hears a confirmed reply"):
		return
	_mark("may-signal")
	if not await _until(func() -> bool: return not _call(1).is_empty(), "guest can also call"):
		return
	if not _check("Напарник зовёт" in str(hud._help.text) and room.get_node("AlliedSignals/Seat1Call").visible,
			"host renders the guest's incoming signal and direction"):
		return
	# Exercise the real downed state, then allow its special call to supersede
	# the live rally instead of forcing the player to wait for a cooldown.
	if not _check(room.combat.damage_player(1, 99999.0, Vector3.ZERO, "hit") and room.combat.players[1].down, "actual guest fall"):
		return
	if not await _until(func() -> bool: return bool(_call(1).get("help", false)), "help request reached host"):
		return
	var help_flag: Label3D = room.get_node("AlliedSignals/Seat1Call/Flag")
	if not _check(help_flag.text == "ПОМОГИ" and "помощь" in str(hud._help.text).to_lower(), "different rescue marker and useful HUD guidance"):
		return
	# With uneven frame caps, a legitimate fast V can coalesce with the
	# initial help snapshot. When checking both captions, acknowledge only
	# after the other real viewport actually saw its unanswered caption.
	if not await _until(func() -> bool: return _marked("saw-unanswered-help"), "guest saw unanswered help"):
		return
	_key(KEY_V)
	if not await _until(func() -> bool: return _marked("saw-rescue-reply"), "downed player received I-am-coming response"):
		return
	# Move in and hold ordinary validated F inputs until the actual revive ends.
	revive_input = true
	if not await _until(func() -> bool: return not bool(room.combat.players[1].down), "actual nearby F revive", 9000):
		return
	revive_input = false
	if not await _until(func() -> bool: return _call(0).is_empty() and _call(1).is_empty(), "timed gather and finished rescue cleared"):
		return
	if not _check(int(room.combat.players[0].stats.revives) == 1, "help signal never auto-revived or applied a second revive"):
		return
	if not await _until(func() -> bool: return _marked("guest-done"), "guest saw both signals retire"):
		return
	print("RALLY PASS host")
	game.request_quit()

func _physics_process(_dt: float) -> void:
	if not revive_input:
		return
	seq += 1
	var left: Vector3 = room.combat.players[0].pos
	var right: Vector3 = room.combat.players[1].pos
	var move := Vector2(right.x - left.x, right.z - left.z)
	Lan.submit_input({"seq": seq, "move": move.normalized() if move.length() > 2.8 else Vector2.ZERO, "held": 1, "yaw": 0.0})

func _guest() -> void:
	if not await _until(func() -> bool: return not _call(0).is_empty(), "guest receives host call"):
		return
	var marker: Node3D = room.get_node("AlliedSignals/Seat0Call")
	var label: Label3D = marker.get_node("Flag")
	if not _check(marker.is_visible_in_tree() and label.text == "СБОР" and "Напарник зовёт:" in str(hud._help.text)
			and "м" in str(hud._help.text), "world marker plus camera-relative distance on guest"):
		return
	var built_marks := room.get_node("AlliedSignals").get_child_count() as int
	var heard := int(room.audio._last_cue.get("ally_call", -1))
	await get_tree().create_timer(0.20).timeout
	if not _check(heard > 0 and heard == int(room.audio._last_cue.get("ally_call", -1)), "repeated snapshots do not repeat the ally sound"):
		return
	_key(KEY_V)
	if not await _until(func() -> bool: return bool(_call(0).get("answered", false)), "only the partner's current marker was answered"):
		return
	if not _check("К месту сбора:" in str(hud._help.text), "response is visible to the responder too"):
		return
	_mark("saw-host-reply")
	if not await _until(func() -> bool: return _marked("may-signal"), "host saw our reply"):
		return
	_key(KEY_G)
	if not await _until(func() -> bool: return not _call(1).is_empty(), "real guest G crosses ENet"):
		return
	var first := int(_call(1).id)
	for _repeat in 2:
		_key(KEY_G)
	await get_tree().create_timer(0.20).timeout
	if not _check(first == int(_call(1).get("id", -1)) and room.get_node("AlliedSignals").get_child_count() <= built_marks + 1,
			"repeated G does not refresh or allocate duplicate markers"):
		return
	if not await _until(func() -> bool: return bool(hud._state(1).get("down", false)), "downed model replicated"):
		return
	_key(KEY_G)
	if not await _until(func() -> bool: return bool(_call(1).get("help", false)), "downed guest receives real accepted help call"):
		return
	if not _check(int(_call(1).id) > first and "Вы позвали на помощь" in str(hud._help.text), "downed call replaces gather and confirms locally"):
		return
	_mark("saw-unanswered-help")
	if not await _until(func() -> bool: return bool(_call(1).get("answered", false)), "rescuer confirmed the current help marker"):
		return
	if not _check("Напарник спешит на помощь" in str(hud._help.text), "downed guest receives positive rescue feedback"):
		return
	_mark("saw-rescue-reply")
	if not await _until(func() -> bool: return not bool(hud._state(1).get("down", true)) and _call(1).is_empty() and _call(0).is_empty(),
			"confirmed revival removes help and ordinary rally naturally expires"):
		return
	if not _check(not room.get_node("AlliedSignals/Seat0Call").visible and not room.get_node("AlliedSignals/Seat1Call").visible,
			"no stale world marker on resumed battlefield"):
		return
	_mark("guest-done")
	print("RALLY PASS guest")
	game.request_quit()
