extends Node
## Pause only client-side polling for ordinary world updates. The peers stay
## admitted and the test checks both user-visible HUDs and real combat clocks.
const Main := preload("res://main.tscn")
var role: String
var port: int
var markers: String
var game: Node
var room: Variant
var hud: Variant
var failed := false
var local := -1
var seat_drops := 0
var saw_hold := false
var saw_countdown := false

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
		push_error("FRAME STALL FAIL %s: %s" % [role, detail])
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
	Lan.seat_status_changed.connect(func(_seat: int, connected: bool):
		if not connected:
			seat_drops += 1)
	Lan.snapshot_received.connect(func(frame: Dictionary):
		if bool(frame.get("state_sync_wait", false)):
			saw_hold = true
		if float(frame.get("rejoin_seconds", 0.0)) > 0.0:
			saw_countdown = true)
	# Keep ENet's distinct hard-disconnect test independent from this soft stall.
	var net := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var before_id := multiplayer.get_unique_id()
	net.get_peer(Lan._guest_peer if role == "host" else 1).set_timeout(32, 8000, 17000)
	if role == "host":
		await _host()
	else:
		await _guest()
	if failed:
		return
	if not _check(seat_drops == 0 and multiplayer.get_unique_id() == before_id, "same live ENet connection and exact original seats"):
		return
	_mark(role + "-done")
	if not await _until(func() -> bool: return _marked("host-done") and _marked("guest-done"), "other player complete"):
		return
	print("FRAME STALL PASS %s" % role)
	game.request_quit()

func _host() -> void:
	if not await _until(func() -> bool: return _marked("guide-open"), "guest is reading the normal guide"):
		return
	var started := float(room.run.director.active_elapsed)
	if not await _until(func() -> bool: return _marked("guide-finished"), "normal menu didn't stall state"):
		return
	if not _check(not saw_hold and not saw_countdown and room.run.director.active_elapsed - started > 3.05 and room._frame_watch.copies == 0,
			"a local guide is not a two-player pause, no reliable recovery on healthy link"):
		return
	_mark("may-suspend")
	if not await _until(func() -> bool: return saw_hold, "continued socket without complete frames safely freezes wave"):
		return
	var clock_before := float(room.combat.clock)
	var wave_before := float(room.run.director.active_elapsed)
	var sequence_required := int(room._frame_watch.hold_seq)
	# A queued earlier confirmation never unpauses the world.
	room._action(1, "frame_seen", {"seq": sequence_required - 1})
	if not _check(sequence_required > 1 and not room._battle_active and not room._last_input_enabled
			and room._frame_watch.hold_seq == sequence_required and "Сверяем" in str(hud._network.text), "UI, input and late ordinary confirmation while frozen"):
		return
	_mark("host-holding")
	if not await _until(func() -> bool: return _marked("local-stale"), "guest shows local stale-frame notice too"):
		return
	var extended := OS.get_environment("BB_FRAME_STALL_EXTENDED") == "1"
	await get_tree().create_timer(2.62 if extended else 0.55).timeout
	if not _check(absf(float(room.combat.clock) - clock_before) < .001 and absf(float(room.run.director.active_elapsed) - wave_before) < .001,
			"actor and encounter clocks pause without physical disconnect"):
		return
	if not _check(room._frame_watch.copies >= (2 if extended else 1) and room._frame_watch.copies <= 2, "bounded reliable recovery copies"):
		return
	_mark("resume-poll")
	if not await _until(func() -> bool: return saw_countdown and "Бой через" in str(hud._network.text), "host sees standard fair countdown after a current-frame receipt"):
		return
	if not _check(absf(float(room.combat.clock) - clock_before) < .08 and not room._battle_active and room._frame_watch.hold_seq == 0,
			"restored link does not spend the battle countdown on attacks"):
		return
	if not await _until(func() -> bool: return bool(room._last_input_enabled) and room.run.director.active_elapsed > wave_before + .2,
			"same active wave resumed"):
		return

func _guest() -> void:
	_key(KEY_F1)
	await get_tree().process_frame
	if not _check(hud._showing_modal == "controls" and not room._last_input_enabled, "real controls screen opened"):
		return
	_mark("guide-open")
	await get_tree().create_timer(2.9).timeout
	get_tree().multiplayer_poll = false
	await get_tree().create_timer(0.65).timeout
	get_tree().multiplayer_poll = true
	await get_tree().create_timer(0.6).timeout
	_key(KEY_F1)
	await get_tree().process_frame
	if not _check(not saw_hold and not saw_countdown and room._battle_active and room._last_input_enabled, "guide closed without false pause"):
		return
	_mark("guide-finished")
	if not await _until(func() -> bool: return _marked("may-suspend"), "host checked healthy movement"):
		return
	get_tree().multiplayer_poll = false
	if not await _until(func() -> bool: return room._local_sync_wait and "Сверяем" in str(hud._network.text), "stalled guest freezes its controls and reports why"):
		return
	if not _check(not room._battle_active and not room._last_input_enabled and Lan.world_pair_ready(), "world still loaded, no action input"):
		return
	_mark("local-stale")
	if not await _until(func() -> bool: return _marked("resume-poll"), "host finished frozen-clock checks"):
		return
	get_tree().multiplayer_poll = true
	if not await _until(func() -> bool: return saw_countdown and "Бой через" in str(hud._network.text), "guest sees three-second restart on original room"):
		return
	if not _check(saw_hold and not room._local_sync_wait and not room._battle_active and not room._last_input_enabled, "guest saw complete hold frame, then protected countdown"):
		return
	if not await _until(func() -> bool: return bool(room._last_input_enabled) and room._battle_active and str(hud._network.text).is_empty(), "normal control and status restored"):
		return
