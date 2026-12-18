extends Node
## A live guest can choose a private card while its local game has not yet polled
## the partner's disconnect. Exercise a real ENet cut, not a simulated RPC.
const MAIN := preload("res://main.tscn")
var game: Node
var room: Node
var role := ""
var marks := ""
var port := 0
var ever_lost := false
var starts := 0
var guest_choices := 0
var failed := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	marks = args[2]
	game = MAIN.instantiate()
	add_child(game)
	Lan.match_started.connect(func(_cfg: Dictionary) -> void: starts += 1)
	Lan.seat_status_changed.connect(func(seat: int, online: bool) -> void:
		if seat == 1 and not online and Lan.is_running():
			ever_lost = true)
	Lan.upgrade_chosen.connect(func(seat: int, _id: String, _card: String) -> void:
		if seat == 1:
			guest_choices += 1)
	_drive.call_deferred()

func _mark(key: String) -> void:
	var marker := FileAccess.open(marks.path_join(key), FileAccess.WRITE)
	if marker:
		marker.store_string("ready")

func _marked(key: String) -> bool:
	return FileAccess.file_exists(marks.path_join(key))

func _check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed = true
		push_error("RECOVERY CHOICE FAIL (%s): %s" % [role, why])
		get_tree().quit(1)
	return ok

func _until(condition: Callable, what: String, limit := 15000) -> bool:
	var until := Time.get_ticks_msec() + limit
	while not bool(condition.call()):
		if Time.get_ticks_msec() >= until:
			return _check(false, what)
		await get_tree().process_frame
	return true

func _press_card(index: int, keypad := false, control := false) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = (KEY_KP_1 if keypad else KEY_1) + index
		key.keycode = key.physical_keycode
		key.ctrl_pressed = control
		key.pressed = down
		get_viewport().push_input(key, true)

func _drive() -> void:
	if role == "host":
		if not _check(Lan.start_host("Ведущий", "vulkan", "quick", 1, "127.0.0.1", port) == OK, "open a loopback room"):
			return
		_mark("host-open")
	else:
		if not _check(Lan.join_host("127.0.0.1:%d" % port, "Напарник", "mortis") == OK, "join the room"):
			return
	if not await _until(func() -> bool: return Lan.seat_connected(1), "connect the guest"):
		return
	if not _check(Lan.set_ready(true), "mark our seat ready"):
		return
	if role == "host":
		if not await _until(func() -> bool: return bool(Lan.lobby().players[1].get("ready")), "receive guest consent"):
			return
		if not _check(Lan.request_start(), "start the run"):
			return
	if not await _until(func() -> bool: return starts == 1 and Lan.world_pair_ready(), "load both actual worlds"):
		return
	room = game.get_node("LanMatch")
	if role == "host":
		await _host()
	else:
		await _guest()

func _host() -> void:
	if not await _until(func() -> bool: return room.run.director.phase == "wave", "first real wave"):
		return
	# Only accelerate waiting for the first intermission. Kills, offers, and both
	# choices below go through the production run, build, network and HUD.
	while room.run.director.phase == "wave":
		for _step in 8:
			if room.run.director.phase != "wave":
				break
			for actor: Node3D in room.opponents.values():
				if actor.call("is_alive"):
					actor.call("receive_hit", 99999.0, actor.position, 0.0, 0, "fire")
			room.run.advance(0.25, room.opponents.size(), true)
		await get_tree().process_frame
	var original: Dictionary = room.run.pending_offer(1)
	if not _check(original.get("cards", []).size() == 3, "real seat-specific offer"):
		return
	if not await _until(func() -> bool: return _marked("guest-delaying-poll"), "guest is about to choose"):
		return
	# Let ENet detect the silent peer via its normal timeout. Shorten only
	# the test timeout so the first draft cannot expire before detection.
	var net := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var connection := net.get_peer(multiplayer.get_peers()[0])
	connection.ping_interval(70)
	connection.set_timeout(4, 240, 1100)
	connection.ping()
	if not await _until(func() -> bool: return ever_lost, "host recognizes interrupted connection"):
		return
	_mark("line-cut")
	if not _check(guest_choices == 0 and room.run.pending_offer(1) == original, "the interrupted request did not reach the host"):
		return
	var held_at := float(room.run.director.snapshot().seconds_left)
	if not await _until(func() -> bool: return _marked("guest-restored"), "guest regained the same offer"):
		return
	if not _check(float(room.run.director.snapshot().seconds_left) > held_at - 2.0, "intermission held during the gap"):
		return
	_mark("may-pick")
	if not await _until(func() -> bool: return guest_choices > 0, "restored guest choice accepted"):
		return
	var receipt: Dictionary = room.run.draft.offer_for(1)
	if not _check(guest_choices == 1 and receipt.chosen_id == original.cards[2].id and int(room.run.build_for(1).picks) == 1,
			"only the deliberate post-reconnect card was applied"):
		return
	_press_card(0)
	if not await _until(func() -> bool: return _marked("guest-done"), "guest entered the next actual wave"):
		return
	print("RECOVERY CHOICE PASS host")
	game.request_quit()

func _guest() -> void:
	var hud: Variant = room.hud
	if not await _until(func() -> bool: return hud._showing_modal == "draft" and Lan.current_offer().get("cards", []).size() == 3, "first private draft"):
		return
	var original := Lan.current_offer()
	# Hold only this client's ordinary network poll to deterministically reach
	# the input-between-link-loss-and-notification window.
	# Bound the guest's detection too. A loaded CI host can otherwise spend
	# most of the assertion window waiting for ENet's default second timeout.
	var old_connection := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
	old_connection.ping_interval(70)
	old_connection.set_timeout(4, 240, 1500)
	get_tree().multiplayer_poll = false
	_mark("guest-delaying-poll")
	if not await _until(func() -> bool: return _marked("line-cut"), "partner cut the old connection"):
		return
	_press_card(1)
	if not _check(hud._pending_pick == original.cards[1].id, "actual keyboard selection is awaiting confirmation"):
		return
	get_tree().multiplayer_poll = true
	if not await _until(func() -> bool: return ever_lost and Lan.world_pair_ready() and hud._showing_modal == "draft", "same process rejoins the same intermission"):
		return
	if not _check(starts == 1 and Lan.current_offer() == original and hud._pending_pick == "" and hud._last_pick == "",
			"same unspent offer returns, and the old unacknowledged choice no longer locks its buttons"):
		return
	_mark("guest-restored")
	if not await _until(func() -> bool: return _marked("may-pick"), "authority still has the original offer"):
		return
	_press_card(0, true, true)
	if not _check(hud._pending_pick == "" and hud._last_pick == "", "a modified keypad shortcut cannot take a card"):
		return
	_press_card(2, true)
	if not await _until(func() -> bool: return int(hud._waves.get("wave", 0)) == 2, "both separate choices reach wave two"):
		return
	if not _check(int(hud._model.get("builds", {}).get(1, {}).get("picks", 0)) == 1, "guest sees one confirmed upgrade"):
		return
	_mark("guest-done")
	print("RECOVERY CHOICE PASS guest")
	game.request_quit()
