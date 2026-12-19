extends SceneTree
## External Release-only fixture. All links use the real local ENet transport.
## `restore-*` discards real packets after a departure through a test-owned
## loopback relay. Both ENet engines poll continuously as the link disappears.
var lan: Variant
var game: Node
var viewport: SubViewport
var menu: Variant
var mode := ""
var folder := ""
var address := ""
var port := 7777
var failed := false
var complete := false
var admissions := 0
var starts := 0
var reports: Array[Dictionary] = []
var checks := 0

func _initialize() -> void: _boot.call_deferred()

func _ok(yes: bool, label: String) -> bool:
	checks += 1
	if not yes and not failed:
		failed = true
		if is_instance_valid(lan):
			print("LAN REPORT DIAG ", mode, " status=", lan.status(), " peers=", root.multiplayer.get_peers().size(), " recent=", reports.slice(maxi(0, reports.size() - 8)))
		push_error("LAN REPORT FAIL [" + mode + "]: " + label)
		if is_instance_valid(game): game.call("request_quit")
		create_timer(.265, true, false, true).timeout.connect(func(): quit(1))
	return yes

func _mark(name: String) -> void:
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	if file: file.store_8(1)

func _has(name: String) -> bool: return FileAccess.file_exists(folder.path_join(name))

func _until(test: Callable, label: String, ms := 6500) -> bool:
	var until := Time.get_ticks_msec() + ms
	while not bool(test.call()):
		if failed or Time.get_ticks_msec() >= until: return _ok(false, label)
		await process_frame
	return _ok(true, label)

func _key(k: Key) -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = on
		viewport.push_input(e, true)

func _click_key(b: Button) -> bool:
	if not _ok(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled, "real actionable control"): return false
	b.grab_focus()
	_key(KEY_ENTER)
	await process_frame
	return true

func _report(operation: String, state: String, stage: String, code: String, retry: bool) -> bool:
	return lan.connection_report() == {"operation":operation, "state":state, "stage":stage, "code":code, "retry":retry}

func _observe(r: Dictionary) -> void:
	if not r.is_empty():
		var keys := r.keys()
		keys.sort()
		var wire := JSON.stringify(r)
		if not _ok(keys == ["code", "operation", "retry", "stage", "state"] and wire.length() <= 132 and not wire.contains(address) and not wire.contains("Private-"), "only bounded enum/boolean report fields, no address or personal data"): return
	reports.append(r.duplicate())
	r["address"] = "observers cannot inject fields"

func _seen(code: String) -> bool:
	return reports.any(func(row: Dictionary) -> bool: return row.get("code", "") == code)

func _ticket() -> PackedByteArray:
	return FileAccess.get_file_as_bytes("user://lan-seat.cfg") if FileAccess.file_exists("user://lan-seat.cfg") else PackedByteArray()

func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	if not _ok(args.size() == 3, "mode, port, fixture folder"): return
	mode = args[0]
	port = int(args[1])
	folder = args[2]
	address = "127.0.0.1:%d" % port
	create_timer(63.0, true, false, true).timeout.connect(func():
		if not complete: _ok(false, "external timeout"))
	lan = root.get_node("Lan")
	if mode != "old-host":
		if not _ok(lan.has_method("retry_connection") and lan.has_signal("connection_report_changed"), "actual typed LAN report and retry"): return
		lan.connection_report_changed.connect(_observe)
		lan.match_started.connect(func(_r: Dictionary) -> void: starts += 1)
		lan.seat_status_changed.connect(func(seat: int, online: bool) -> void:
			if seat == 1 and online: admissions += 1)
	viewport = SubViewport.new()
	viewport.size = Vector2i(680, 440)
	root.add_child(viewport)
	game = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	viewport.add_child(game)
	menu = game.get("real_menu")
	await process_frame
	await process_frame
	var passed := false
	match mode:
		"timeout": passed = await _timeout()
		"timeout-host", "old-host", "restore-host": passed = await _host()
		"restore-guest": passed = await _restore_guest()
		"full", "version": passed = await _refused()
	if not passed: return
	complete = true
	print("LAN REPORT PASS ", mode, " checks=", checks, " reports=", reports.size(), " seats=", admissions)
	game.call("request_quit")

func _timeout() -> bool:
	if not await _click_key(menu.find_child("JoinRoom", true, false) as Button): return false
	if not await _until(func() -> bool: return menu.get("_page") == "join", "actual join menu opens"): return false
	if not _ok(lan.join_host("https://Private-fake.example/" + "x".repeat(800), "Private-guest", "mortis") == ERR_INVALID_PARAMETER and _report("join", "failed", "address", "invalid_address", false) and lan.retry_connection() == ERR_UNAVAILABLE and root.multiplayer.get_peers().is_empty(), "invalid/non-LAN address fails before network without any replay"): return false
	var input: LineEdit = menu.get("_address")
	input.text = address
	input.text_changed.emit(address)
	if not _ok(lan.connection_report().is_empty(), "editing clears only the old report"): return false
	var before := Time.get_ticks_msec()
	if not await _click_key(menu.find_child("ConnectRoom", true, false) as Button): return false
	if not _ok(_report("join", "pending", "transport", "connecting", false) and lan.retry_connection() == ERR_BUSY, "while dialing only a pending single flight exists"): return false
	if not await _until(func() -> bool: return lan.status() == "error", "actual unbound localhost transport fails rather than inventing a room answer", 9000): return false
	if not _ok(_report("join", "failed", "transport", "no_response", true) and Time.get_ticks_msec() - before < 9100 and not lan.can_reconnect() and not _seen("checking_room"), "bounded no-listener stage and safe explicit retry, no fake seat"): return false
	_mark("listener-missing")
	if not await _until(func() -> bool: return _has("host-open"), "same endpoint becomes available"): return false
	var explanation := menu.find_child("JoinAddressHint", true, false) as Label
	if not _ok(is_instance_valid(explanation) and "Связь:" in explanation.text and not address in explanation.text, "actual panel identifies transport without copying endpoint"): return false
	if not await _click_key(menu.find_child("RetryConnection", true, false) as Button): return false
	if not await _until(func() -> bool: return lan.status() == "lobby", "actual UI retry joins now-open original address, no re-entry"): return false
	if not _ok(lan.local_seat() == 1 and lan.connection_report().is_empty() and _seen("checking_room") and lan.can_reconnect(), "real room acknowledgment clears reporting and stores first actual seat"): return false
	_mark("normal-admitted")
	return await _until(func() -> bool: return _has("visitor-finished"), "normal original guest stays seated during full-room test")

func _host() -> bool:
	if not _ok(lan.start_host("Private-host", "vulkan", "quick", 1, "127.0.0.1", port) == OK, "actual authority opens local room"): return false
	_mark("host-open")
	if mode == "old-host":
		if not await _until(func() -> bool: return _has("visitor-finished"), "different-version peer received a real refusal"): return false
		return _ok(admissions == 0 and not lan.seat_connected(1), "older host stayed vacant on mismatch")
	if mode == "timeout-host":
		if not await _until(func() -> bool: return _has("visitor-finished"), "retry and third connection use same host"): return false
		return _ok(admissions == 1, "normal retry admitted precisely one seat")
	if not await _until(func() -> bool: return lan.seat_connected(1) and bool(lan.lobby().players[1].get("ready", false)), "original guest has accepted the real room"): return false
	if not _ok(lan.set_ready(true) and lan.request_start(), "original two seats start the real battle once"): return false
	if not await _until(func() -> bool: return _has("deliberate-drop") and bool(lan.world_pair_ready()), "both actual native worlds loaded"): return false
	var peers := root.multiplayer.get_peers()
	if not _ok(peers.size() == 1, "one real guest socket before deliberate cable cut"): return false
	var net := root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	net.disconnect_peer(peers[0])
	net.get_host().flush()
	if not await _until(func() -> bool: return _has("guest-lost") and not lan.seat_connected(1), "both sides observed actual transport loss before dropping packets", 10000): return false
	_mark("drop-traffic")
	if not await _until(func() -> bool: return _has("restore-server"), "guest reached real 33-second deadline with no delivered packets", 42000): return false
	# The tester relay discards outage datagrams rather than queuing dozens of
	# abandoned ENet CONNECTs in the OS. Neither game's event loop is paused.
	_mark("resume-traffic")
	if not await _until(func() -> bool: return _has("guest-restored") and lan.seat_connected(1) and lan.is_running(), "manual retry returns same reserved guest to same run", 10000): return false
	if not _ok(admissions == 2 and starts == 1, "one original admission and one restore, no second run/replacement guest"): return false
	_mark("host-saw-restored")
	return true

func _refused() -> bool:
	var before := _ticket()
	if not _ok(lan.join_host(address, "Private-visitor", "mortis") == OK, "transport started toward real host"): return false
	if not await _until(func() -> bool: return lan.status() == "rejected", "actual host refusal"): return false
	var reason := "version_mismatch" if mode == "version" else "room_full"
	if not _ok(_seen("checking_room") and _report("join", "failed", "room", reason, true) and not lan.seat_connected(1) and _ticket() == before and not lan.connection_report().has("address"), "correct admitted-network stage and fixed refusal, no ticket changed or observer mutation"): return false
	_mark("visitor-finished")
	return true

func _restore_guest() -> bool:
	if not _ok(lan.join_host(address, "Private-guest", "mortis") == OK, "ordinary original guest transport"): return false
	if not await _until(func() -> bool: return lan.status() == "lobby", "original real seat admitted"): return false
	var original := _ticket()
	var room := str(lan.lobby().room_id)
	if not _ok(not original.is_empty() and lan.set_ready(true), "actual remembered seat and ready action"): return false
	if not await _until(func() -> bool: return lan.world_pair_ready() and game.get_node_or_null("LanMatch") != null and bool(game.get_node("LanMatch").get("_battle_active")), "genuine active run before drop", 11000): return false
	var live := game.get_node("LanMatch")
	var match_id := str(live.get("config").match_id)
	_mark("deliberate-drop")
	if not await _until(func() -> bool: return lan.status() == "recovering" and not lan.seat_connected(1), "genuine underlying disconnect", 10000): return false
	var at := Time.get_ticks_msec()
	if not _ok(_report("resume", "pending", "transport", "retry_wait", false) and lan.reconnect_last() == ERR_BUSY and lan.retry_connection() == ERR_BUSY and _ticket() == original, "repeated clicks cannot restart active deadline or discard seat"): return false
	_mark("guest-lost")
	if not await _until(func() -> bool: return lan.status() == "unreachable", "manual retry appears after actual bounded recovery", 39000): return false
	if not _ok(Time.get_ticks_msec() - at >= 31000 and _report("resume", "failed", "transport", "no_response", true) and _ticket() == original and game.get_node("LanMatch") == live and starts == 1, "terminal transport report holds the same running world and exact pre-existing ticket"): return false
	_mark("restore-server")
	if not await _until(func() -> bool: return _has("resume-traffic"), "original host link returns"): return false
	if not _ok(lan.retry_connection() == OK and lan.retry_connection() == ERR_BUSY, "one explicit retry of the existing reserved place"): return false
	if not await _until(func() -> bool: return lan.status() == "match" and lan.seat_connected(1) and lan.world_pair_ready(), "the original guest actually regains its loaded match", 11000): return false
	if not _ok(_seen("restoring") and lan.connection_report().is_empty() and starts == 1 and game.get_node("LanMatch") == live and str(live.get("config").match_id) == match_id and str(lan.lobby().room_id) == room and _ticket() == original, "same logical seat, same room/run/token, no duplicate start or leaked ticket"): return false
	_mark("guest-restored")
	# Keep the recovered socket alive until both observers witnessed the same
	# live seat; a test shutdown must not race the host assertion.
	return await _until(func() -> bool: return _has("host-saw-restored"), "both observers saw the restored seat before shutdown")
