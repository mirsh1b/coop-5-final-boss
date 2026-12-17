extends Node
## Real process fixture: no overridden RPC handler, ENet packet transport, or scene autoload.

var role := ""
var port := 7777
var started := false
var guest_count := 0
var reset_verified := false
var arena_verified := false
var last_control := ""
var seen_match := 0
var seen_snapshot := false
var seen_offer := false
var seen_input := false
var seen_action := false
var chosen := false
var ack := false
var joined_at := 0
var sent_input_at := 0
var sent_drop_marker := false
var endpoint := ""
var bind_ip := "127.0.0.1"
var match_id := ""
var auto_returned := false
var prior_lobby_revision := -1
var partial_visible := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	bind_ip = args[2] if args.size() >= 3 else "127.0.0.1"
	endpoint = "%s:%d" % [bind_ip, port]
	Lan.connection_status_changed.connect(_status)
	Lan.lobby_updated.connect(_lobby)
	Lan.match_started.connect(_match)
	Lan.snapshot_received.connect(_snap)
	Lan.input_received.connect(_input_sample)
	Lan.action_received.connect(_action)
	Lan.seat_status_changed.connect(_seat)
	Lan.world_readiness_changed.connect(_world_ready)
	Lan.offer_received.connect(_offer)
	Lan.upgrade_chosen.connect(_chosen)
	Lan.offer_acknowledged.connect(_acked)
	Lan.match_ended.connect(_result)
	Lan.lobby_returned.connect(_returned)
	_begin.call_deferred()

func _begin() -> void:
	for invalid in ["http://127.0.0.1", "8.8.8.8", "example.com", "0.0.0.0", "::1", "026.4.5.6", "127.0.0.1:0", "127.0.0.1:65536"]:
		check(Lan.parse_endpoint(invalid).is_empty(), "unsafe address rejected: " + invalid)
	check(Lan.parse_endpoint(" 26.17.42.51 ").get("port") == 7777, "Radmin address/default port")
	check(Lan.parse_endpoint("192.168.1.1:7777").get("port") == 7777, "private address")
	match role:
		"host":
			check(Lan.set_draft_unlocks(["draft.ember_ledger"]), "host can equip a known draft pack")
			check(not Lan.set_draft_unlocks(["draft.ember_ledger", "draft.ember_ledger"]), "duplicate pack rejected")
			check(Lan.start_host("Ведущий", "vulkan", "quick", 2, bind_ip, port) == OK, "host UDP bind")
			check(Lan.configure("quick", 4) == ERR_UNAUTHORIZED and Lan.configure("endless", 2) == ERR_UNAUTHORIZED, "a new profile cannot open locked challenge or mode")
			check(Lan.configure_arena("res://arena/frostkeep.tscn") == ERR_INVALID_PARAMETER and Lan.configure_arena("invented") == ERR_INVALID_PARAMETER, "host can't provide arbitrary scene paths")
			check(Lan.lobby().arena_id == "citadel", "default arena is canonical")
			check(Lan.set_ready(true), "host can get ready")
			check(not Lan.request_start(), "host alone cannot start")
			print("HOST_OPEN")
		"guest":
			check(Lan.configure_arena("frostkeep") == ERR_UNAUTHORIZED, "guest cannot choose the authoritative arena")
			check(Lan.set_draft_unlocks(["draft.bone_registry"]), "guest equips a known draft pack before joining")
			check(Lan.join_host(endpoint, "Напарник", "mortis") == OK, "guest connection started")
		"stranger":
			check(Lan.join_host(endpoint, "Чужой", "mortis") == OK, "new peer reaches room")
		"return":
			check(Lan.can_reconnect() and Lan.reconnect_address() == endpoint, "persisted seat ticket points to old host")
			check(Lan.reconnect_last() == OK, "new process reconnects")
		"new_host":
			check(Lan.start_host("Другая комната", "vulkan", "quick", 2, bind_ip, port) == OK, "host can reopen the same endpoint")
			print("FRESH_ROOM_OPEN")
		"stale":
			check(Lan.can_reconnect(), "previous ticket is present")
			check(Lan.reconnect_last() == OK, "try previous seat on the same endpoint")
		_:
			check(false, "unknown role")

func _status(status: String, detail: String) -> void:
	if role == "stranger" and status == "rejected":
		check("прежним игроком" in detail, "stranger not granted reserved seat")
		print("STRANGER_REJECTED")
		get_tree().quit(0)
	elif role == "stale" and status == "rejected":
		check("Старая комната закрыта" in detail and not Lan.can_reconnect(), "same endpoint with a new host never counts as the same run")
		print("STALE_TICKET_REJECTED")
		get_tree().quit(0)
	elif role == "guest" and status == "match" and "восстановлена" in detail:
		check(seen_match == 1, "automatic rejoin does not recreate an active scene")
		auto_returned = true
		_loaded_later.call_deferred(0.10)
		print("AUTO_GUEST_RETURNED")
	elif status in ["rejected", "unreachable", "error"]:
		check(false, status + ": " + detail)

func _lobby(incoming: Dictionary) -> void:
	var a: Dictionary = incoming.players[0]
	var b: Dictionary = incoming.players[1]
	if role == "host":
		check(incoming.invite == endpoint, "invite uses bound LAN interface and port")
		if b.get("connected", false) and not b.get("ready", false):
			check(not Lan.request_start(), "host cannot start until guest ready")
		if not started and a.get("ready", false) and b.get("ready", false):
			if not reset_verified:
				reset_verified = true
				Lan.configure.call_deferred("classic", 3)
				_ready_again.call_deferred()
			elif not arena_verified:
				arena_verified = true
				Lan.configure_arena.call_deferred("frostkeep")
				_ready_for_ice.call_deferred()
			else:
				started = true
				_start_pair.call_deferred()
	if role == "guest" and not started and b.get("connected", false):
		check(Lan.local_seat() == 1, "guest physical ENet peer ID never leaks into seat")
		check(a.nickname == "Ведущий" and b.nickname == "Напарник", "authoritative seat identities")
		var rules := "%s/%s" % [incoming.mode, incoming.arena_id]
		if rules != last_control and not b.get("ready", false):
			last_control = rules
			_guest_ready.call_deferred()

func _ready_again() -> void:
	var state := Lan.lobby()
	check(state.mode == "classic" and state.difficulty == 3, "host chose original 30-wave mode and challenge")
	check(not state.players[0].ready and not state.players[1].ready, "settings revision clears both ready flags")
	Lan.set_ready(true)

func _ready_for_ice() -> void:
	var state := Lan.lobby()
	check(state.arena_id == "frostkeep" and state.mode == "classic", "known map changed, mode unaffected")
	check(not state.players[0].ready and not state.players[1].ready, "changing map clears both separate ready flags")
	Lan.set_ready(true)

func _guest_ready() -> void:
	await get_tree().create_timer(0.16).timeout
	check(Lan.set_ready(true), "guest set ready")

func _start_pair() -> void:
	check(Lan.request_start(), "both ready start on host")
	check(not Lan.world_pair_ready(), "lobby consent differs from actual loaded worlds")
	await get_tree().create_timer(.24).timeout
	check(not Lan.world_pair_ready(), "one slow world keeps both before first wave")
	print("SLOW_WORLD_HELD")
	while not Lan.world_pair_ready():
		await get_tree().process_frame
	await get_tree().create_timer(.10).timeout
	_lost_frame_probe()
	await get_tree().create_timer(.16).timeout
	var enemies: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 945
	for i in range(120):
		enemies.append({"id": i, "position": Vector3(i, 2, -3), "type": "archer", "hp": 14.0,
			"action_noise": Vector3(rng.randf(), rng.randf(), rng.randf())})
	Lan.publish_snapshot({"wave": 12, "clock": 42, "enemies": enemies})
	check(Lan.publish_offer(0, {"offer_id": "host-only", "wave": 12, "cards": cards("host")}), "host private offer")
	check(Lan.publish_offer(1, {"offer_id": "guest-only", "wave": 12, "cards": cards("guest")}), "guest private offer")

func _lost_frame_probe() -> void:
	# Isolated QA deliberately omits the middle chunk, then resumes the real publisher.
	# The guest must never be shown incomplete state and must recover on the next full frame.
	var incomplete := var_to_bytes({"wave": -1, "verification": "MISSING_MIDDLE".repeat(180)})
	var peer := multiplayer.get_peers()[0]
	Lan.rpc_id(peer, "_snapshot_remote", match_id, 1, 0, incomplete.size(), 0, incomplete.slice(0, 900))
	Lan.rpc_id(peer, "_snapshot_remote", match_id, 1, 2, incomplete.size(), 0, incomplete.slice(1800, 2700))


func cards(prefix: String) -> Array[Dictionary]:
	return [{"id": prefix + "-1", "name": "I"}, {"id": prefix + "-2", "name": "II"}, {"id": prefix + "-3", "name": "III"}]

func _match(config: Dictionary) -> void:
	seen_match += 1
	check(seen_match == 1, "match is not recreated by retransmit")
	check(config.mode == "classic" and config.difficulty == 3 and config.arena_id == "frostkeep"
		and config.players[1].boss == "mortis", "canonical match settings including arena: " + str(config))
	check(Lan.configure_arena("citadel") == ERR_UNAUTHORIZED, "an existing run cannot switch arena")
	match_id = str(config.match_id)
	check(match_id.length() > 18, "host provides replay-safe match identifier")
	check(config.players[1].draft_unlocks == ["draft.bone_registry"], "guest draft settings survive fresh process without changing the match")
	check(config.players[0].draft_unlocks == (["draft.ember_ledger"] if role == "host" else []), "another seat's packs are not exposed to the guest")
	if role == "guest":
		started = true
		joined_at = Time.get_ticks_msec()
	if role == "host":
		check(not Lan.submit_action("world_ready", {"unexpected": "payload"}), "world readiness only accepts an empty known action")
		check(Lan.submit_action("world_ready", {}), "host finished its own world")
	else:
		_loaded_later.call_deferred(.65 if role == "guest" else .10)

func _loaded_later(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	check(Lan.submit_action("world_ready", {}), "guest reports after actual setup boundary")

func _world_ready(_seat_nr: int, ready: bool) -> void:
	if ready and Lan.world_pair_ready():
		if role == "host":
			print("BOTH_WORLDS_READY ", guest_count)
		elif role == "return" and seen_snapshot and seen_offer and not chosen:
			_choose.call_deferred()

func _snap(snapshot: Dictionary) -> void:
	if snapshot.get("wave") == -1:
		partial_visible = true
	check(not partial_visible, "a missing network fragment never changes the game")
	check(snapshot.clock == 42 and snapshot.wave == 12 and snapshot.enemies.size() == 120, "exact state survives compressed snapshot")
	if role in ["guest", "return"]:
		check(snapshot.enemies[119].position == Vector3(119, 2, -3), "large state decodes all Vector3 data")
		seen_snapshot = true
		if role == "return" and not chosen and seen_offer:
			_choose.call_deferred()

func _offer(offer: Dictionary) -> void:
	if offer.is_empty():
		return
	if role == "host":
		check(offer.offer_id == "host-only", "host UI receives only host offer")
	else:
		check(offer.offer_id == "guest-only", "guest receives only guest offer")
		check(not Lan.submit_upgrade("host-only", "host-1"), "another seat's offer is not selectable")
		check(not Lan.submit_upgrade("guest-only", "wrong"), "unknown upgrade rejected")
		seen_offer = true
		if role == "return" and not chosen and seen_snapshot:
			_choose.call_deferred()

func _process(_delta: float) -> void:
	if role == "guest" and started and seen_snapshot and seen_offer and not sent_drop_marker:
		var now := Time.get_ticks_msec()
		if now > sent_input_at + 65:
			Lan.submit_input({"seq": now, "move": Vector2(0.25, -0.5), "yaw": 0.1, "pitch": 0.2,
				"aim": Vector3(4, 0, 8), "held": 1, "primary": 3})
			sent_input_at = now
		if now > joined_at + 800:
			check(Lan.submit_action("build", {"id": "tower"}), "guest sent host-owned build request")
			sent_drop_marker = true
			print("FIRST_GUEST_LIVE")

func _input_sample(seat: int, input: Dictionary) -> void:
	check(role == "host" and seat == 1 and input.primary == 3 and input.move == Vector2(0.25, -0.5), "validated input received from guest seat")
	if not seen_input:
		seen_input = true
		print("INPUT_CONFIRMED")

func _action(seat: int, kind: String, data: Dictionary) -> void:
	check(role == "host" and seat == 1 and kind == "build" and data.id == "tower", "authority receives only the player's action request")
	if not seen_action:
		seen_action = true
		print("ACTION_CONFIRMED")
		_cut_for_auto_reconnect.call_deferred()

func _cut_for_auto_reconnect() -> void:
	var ids := multiplayer.get_peers()
	check(ids.size() == 1, "only the authorized peer is active")
	(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(ids[0])


func _seat(seat: int, connected: bool) -> void:
	if role != "host" or seat != 1:
		return
	if connected:
		guest_count += 1
		if guest_count > 1:
			check(seen_input and seen_action, "original participant had active transport")
			print("SAME_SEAT_RETURNED ", guest_count)
	else:
		if not Lan.is_running() and chosen:
			return
		check(Lan.is_running() and not Lan.seat_connected(1), "world can pause without closing the run")
		check(Lan.is_world_ready(0) and not Lan.world_pair_ready(), "disconnected seat has lost world readiness, host keeps it")
		check(not Lan.release_disconnected_guest(), "can't replace an active run's seat")
		print("SEAT_RESERVED ", guest_count)

func _choose() -> void:
	if chosen or not Lan.world_pair_ready():
		return
	chosen = true
	check(Lan.local_seat() == 1 and seen_match == 1 and seen_snapshot and seen_offer, "new process resumes logical seat, active match and draft")
	check(Lan.submit_upgrade("guest-only", "guest-2"), "selected the restored personal offer")
	check(not Lan.submit_upgrade("guest-only", "guest-2"), "pending choice cannot be sent twice before ack")

func _chosen(seat: int, offer_id: String, card_id: String) -> void:
	check(role == "host" and seat == 1 and offer_id == "guest-only" and card_id == "guest-2" and not chosen, "one validated choice dispatched once")
	chosen = true
	_finish.call_deferred()

func _finish() -> void:
	check(Lan.publish_match_end({"win": true, "wave": 12, "badge": "Проверка"}), "host alone publishes result")
	check(not Lan.publish_match_end({"win": true}), "result cannot be duplicated")
	await get_tree().create_timer(0.28).timeout
	check(Lan.return_to_lobby(), "host rematch route available when result exists")

func _acked(offer_id: String, card_id: String) -> void:
	check(role == "return" and offer_id == "guest-only" and card_id == "guest-2", "guest sees ack for exactly their restored choice")
	ack = true

func _result(result: Dictionary) -> void:
	prior_lobby_revision = int(Lan.lobby().get("revision", -1))
	check(result.win and result.wave == 12 and result.has("match_id") and result.arena_id == "frostkeep", "reliable complete shared result with same arena")
	if role == "return":
		check(ack and Lan.current_offer().is_empty(), "choice ack before result, no replay")
		print("RESUMED_CHOICE_AND_RESULT")

func _returned() -> void:
	if role in ["return", "host"]:
		var lobby := Lan.lobby()
		check(not lobby.players[0].ready and not lobby.players[1].ready
			and int(lobby.revision) > prior_lobby_revision and not lobby.get("finished", true),
			"return event already presents the new revision with both old Ready flags cleared")
	if role == "return":
		check(not Lan.is_running(), "guest receives rematch/lobby reliably")
		print("GUEST_PASS")
		get_tree().quit(0)
	elif role == "host":
		check(not Lan.is_running() and not Lan.lobby().players[0].ready, "host resumes lobby without inherited ready")
		print("HOST_PASS")
		get_tree().quit(0)

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("LAN TEST FAIL [", role, "]: ", label)
		get_tree().quit(1)
