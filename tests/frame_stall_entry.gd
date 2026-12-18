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
var _check_pose := OS.get_environment("BB_STALL_POSE") == "1"
var _walk_before_hold := false
var _walk_peak := 0.0
var _walk_seq := 110
var _buffering := false
var _waiting_frames: Array[Dictionary] = []
var _present_world := Callable()
var _present_hud := Callable()
var _buffer_started := 0
var _last_display := -1
var _longest_gap := 0
var _old_frames := 0
var _first_old_hold := -1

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
	if OS.get_environment("BB_FRAME_BACKLOG") == "1":
		if role == "host":
			await _backlog_host()
		else:
			await _backlog_guest()
	elif role == "host":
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
	if _check_pose:
		# Trigger one normal host cast immediately before the passive ENet
		# receipt deadline. Its queued impact cannot happen during the hold.
		if not await _until(func() -> bool: return Time.get_ticks_msec() - int(room._frame_watch.last_ms) >= 3280 and room._battle_active,
				"real cast fits just before battlefield freezes"):
			return
		Lan.submit_input({"seq": 190, "move": Vector2.ZERO, "held": 0, "yaw": 0.0, "ultimate": 1})
	else:
		if not await _until(func() -> bool: return Time.get_ticks_msec() - int(room._frame_watch.last_ms) >= 2860 and room._battle_active,
				"room still in control just before soft wait"):
			return
		_walk_before_hold = true
	if not await _until(func() -> bool: return saw_hold, "continued socket without complete frames safely freezes wave"):
		return
	_walk_before_hold = false # user releases the original movement key while waiting
	var standing: Vector3 = room.combat.players[0].pos
	if not _check_pose and not _check(_walk_peak > 4.0, "approached real hold at sprint speed"):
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
	if _check_pose and not await _frozen_windup():
		return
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
	if not _check_pose and not _check(standing.distance_to(room.combat.players[0].pos) < 0.08, "no movement from a pre-hold key after countdown"):
		return
	if _check_pose:
		if not await _until(func() -> bool: return room.combat.major_events.any(func(e: Dictionary) -> bool: return e.get("kind") == "meteor_visual" and int(e.get("seat", -1)) == 0), "queued cast really releases after returned pair has control"):
			return

func _frozen_windup() -> bool:
	if not await _until(func() -> bool: return str(room.combat.players[0].rig.pose) == "ultimate" and not room._battle_active,
			"original hero's actual windup is visible on the frozen battlefield"):
		return false
	await get_tree().physics_frame
	await get_tree().physics_frame
	var fighter: Dictionary = room.combat.players[0]
	var rig: Node3D = fighter.rig
	var player: AnimationPlayer = rig.anim
	if not _check(player != null and not str(player.current_animation).is_empty(), "actual imported actor clip, not just a state label"):
		return false
	var cursor := player.current_animation_position
	var age := float(rig.pose_age)
	var battle_time := float(room.combat.clock)
	await get_tree().create_timer(0.52).timeout
	return _check(not str(player.current_animation).is_empty() and absf(player.current_animation_position - cursor) < .003
			and absf(float(rig.pose_age) - age) < .003 and absf(float(room.combat.clock) - battle_time) < .003
			and age < float(fighter.pose_impact), "authored pre-impact animation cursor, fallback pose age and real combat clock all stay frozen")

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
	if _check_pose and not await _frozen_windup():
		return
	if not await _until(func() -> bool: return bool(room._last_input_enabled) and room._battle_active and str(hud._network.text).is_empty(), "normal control and status restored"):
		return


func _backlog_host() -> void:
	if not await _until(func() -> bool: return _marked("buffer-start"), "guest began its bounded presentation queue"):
		return
	if not await _until(func() -> bool: return _marked("buffer-old"), "guest is still presenting advancing, but old, real frames"):
		return
	if not await _until(func() -> bool: return room._frame_watch.hold_seq > 0 and not room._battle_active,
			"advancing several-seconds-old receipts must not keep an unseen battle running", 8500):
		return
	var combat_clock := float(room.combat.clock)
	var wave_clock := float(room.run.director.active_elapsed)
	if not await _until(func() -> bool: return _marked("buffer-old-hold"), "old frozen frames presented on real guest"):
		return
	# The guest has sent at least one receipt for an old post-hold snapshot.
	# A current view, not just a sequence number newer than the hold, is required.
	await get_tree().create_timer(0.25).timeout
	if not _check(room._frame_watch.hold_seq > 0 and not saw_countdown and not room._last_input_enabled
			and absf(float(room.combat.clock) - combat_clock) < .001 and absf(float(room.run.director.active_elapsed) - wave_clock) < .001,
			"no false resume or damage while a growing replay continues"):
		return
	_mark("buffer-flush")
	if not await _until(func() -> bool: return saw_countdown and "Бой через" in str(hud._network.text), "current frame acknowledged, normal countdown"):
		return
	if not await _until(func() -> bool: return room._last_input_enabled and room.run.director.active_elapsed > wave_clock + .1, "combat resumes on original seats"):
		return

func _backlog_guest() -> void:
	_present_world = Callable(room, "_receive_snapshot")
	_present_hud = Callable(hud, "apply_snapshot")
	if not _check(Lan.snapshot_received.is_connected(_present_world) and Lan.snapshot_received.is_connected(_present_hud), "real user-facing data paths"):
		return
	Lan.snapshot_received.disconnect(_present_world)
	Lan.snapshot_received.disconnect(_present_hud)
	Lan.snapshot_received.connect(_queue_received_frame)
	_buffer_started = Time.get_ticks_msec()
	_buffering = true
	_mark("buffer-start")
	if not await _until(func() -> bool: return _old_frames >= 3, "delayed complete updates continue instead of a silent gap"):
		return
	_mark("buffer-old")
	if not await _until(func() -> bool: return _first_old_hold >= 0 and Time.get_ticks_msec() - _first_old_hold >= 1300,
			"fallen-behind guest sees hold on its still-delayed stream", 15500):
		return
	if not _check(not room._local_sync_wait and not room._last_input_enabled and _longest_gap < 1600 and "Сверяем" in str(hud._network.text),
			"always-receiving guest sees an authoritative hold, not a local no-frames timer"):
		return
	_mark("buffer-old-hold")
	if not await _until(func() -> bool: return _marked("buffer-flush"), "host ruled out false resume from late frozen view"):
		return
	_buffering = false
	Lan.snapshot_received.disconnect(_queue_received_frame)
	Lan.snapshot_received.connect(_present_world)
	Lan.snapshot_received.connect(_present_hud)
	if not _waiting_frames.is_empty():
		var newest: Dictionary = _waiting_frames.back().frame
		_present_world.call(newest)
		_present_hud.call(newest)
	_waiting_frames.clear()
	if not await _until(func() -> bool: return saw_countdown and "Бой через" in str(hud._network.text), "latest live packet restores guest countdown"):
		return
	if not await _until(func() -> bool: return room._last_input_enabled and room._battle_active, "live original guest can play again"):
		return

func _queue_received_frame(frame: Dictionary) -> void:
	if _buffering:
		if not _check(_waiting_frames.size() < 150, "fixture presentation backlog remains bounded"):
			return
		_waiting_frames.append({"time": Time.get_ticks_msec(), "frame": frame})

func _process(_delta: float) -> void:
	if not _buffering:
		return
	var now := Time.get_ticks_msec()
	var lag := mini(4800, roundi(float(now - _buffer_started) * 0.65))
	var show: Dictionary = {}
	while not _waiting_frames.is_empty() and now - int(_waiting_frames.front().time) >= lag:
		show = _waiting_frames.pop_front()
	if show.is_empty():
		return
	if _last_display >= 0:
		_longest_gap = maxi(_longest_gap, now - _last_display)
	_last_display = now
	var frame: Dictionary = show.frame
	_present_world.call(frame)
	_present_hud.call(frame)
	if now - int(show.time) >= 3800:
		_old_frames += 1
		if bool(frame.get("state_sync_wait", false)) and _first_old_hold < 0:
			_first_old_hold = now


func _physics_process(_delta: float) -> void:
	if not _walk_before_hold or room == null or not room._battle_active:
		return
	_walk_seq += 1
	Lan.submit_input({"seq": _walk_seq, "move": Vector2(0, 1), "held": 0, "yaw": 0.0})
	_walk_peak = maxf(_walk_peak, Vector3(room.combat.players[0].horizontal).length())
