extends Node
## Abrupt loss of a live guest at the last instant of a real run. The tester
## shortens wave one and triggers a regular party defeat in the disconnect
## detection window. Main, receipts, controls, ENet and profiles are unmodified.
const MAIN := preload("res://main.tscn")
const Profile := preload("res://scripts/progression/profile_store.gd")
var role: String
var port: int
var box: String
var game: Node
var room: Variant
var result: Dictionary = {}
var latest: Dictionary = {}
var failed := false
var starts := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	box = args[2]
	game = MAIN.instantiate()
	add_child(game)
	Lan.match_started.connect(func(_cfg: Dictionary) -> void: starts += 1)
	Lan.match_ended.connect(func(value: Dictionary) -> void: result = value)
	Lan.snapshot_received.connect(func(frame: Dictionary) -> void: latest = frame)
	_drive.call_deferred()

func _mark(key: String) -> void:
	var f := FileAccess.open(box.path_join(key), FileAccess.WRITE)
	if f:
		f.store_string("ok")

func _marked(key: String) -> bool:
	return FileAccess.file_exists(box.path_join(key))

func _check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed = true
		push_error("LATE RESULT FAIL [%s] %s" % [role, why])
		get_tree().quit(1)
	return ok

func _until(test: Callable, why: String, ms := 20000) -> bool:
	var end := Time.get_ticks_msec() + ms
	while not bool(test.call()):
		if Time.get_ticks_msec() >= end:
			return _check(false, why)
		await get_tree().process_frame
	return true

func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = k
		e.physical_keycode = k
		get_viewport().push_input(e, true)

func _enter_button(title: String) -> bool:
	for item: Node in find_children("*", "Button", true, false):
		if item is Button and item.is_visible_in_tree() and not item.disabled and item.text == title:
			item.grab_focus()
			_key(KEY_ENTER)
			return true
	return _check(false, "native button missing: " + title)

func _has_notice() -> bool:
	for node: Node in game.real_menu.find_children("*", "Label", true, false):
		if node is Label and node.is_visible_in_tree() and "Награда за прошлый забег" in node.text:
			return true
	return false

func _ledger() -> Dictionary:
	return Profile.new("user://boss_profile.json", true).load_from_disk()

func _drive() -> void:
	if role == "host":
		if not _check(Lan.start_host("Ведущий", "vulkan", "quick", 1, "127.0.0.1", port) == OK, "open a loopback room"):
			return
		_mark("host-open")
	elif role in ["return", "again"]:
		if _locked():
			var lock_path := ProjectSettings.globalize_path("user://boss_profile.json.lock")
			if not _check(DirAccess.make_dir_absolute(lock_path) == OK, "temporarily hold only the isolated test profile lock"):
				return
		if not _check(Lan.can_reconnect() and _enter_button("Переподключиться"), "resume via real home control"):
			return
	else:
		if not _check(Lan.join_host("127.0.0.1:%d" % port, "Новый" if role == "replacement" else "Напарник", "mortis") == OK, "join the original room by IP"):
			return
	if not await _until(func() -> bool: return Lan.seat_connected(1), "second seat admitted"):
		return
	if role in ["return", "again", "replacement"]:
		await _return_or_replace()
		return
	if not _check(Lan.set_ready(true), "mark our seat ready"):
		return
	if role == "host":
		if not await _until(func() -> bool: return bool(Lan.lobby().players[1].get("ready")), "second player's consent"):
			return
		if not _check(Lan.request_start(), "start pair"):
			return
	if not await _until(func() -> bool: return Lan.world_pair_ready() and starts == 1, "both main scenes loaded"):
		return
	room = game.get_node("LanMatch")
	if not await _until(func() -> bool: return bool(room._battle_active), "initial active wave"):
		return
	if role == "host":
		while room.run.director.phase == "wave" and room.run.director.wave == 1:
			for _tick in 10:
				if room.run.director.phase != "wave":
					break
				for enemy: Node3D in room.opponents.values():
					if enemy.call("is_alive"):
						enemy.call("receive_hit", 99999.0, enemy.position, 0.0, 0, "fire")
				room.run.advance(0.25, room.opponents.size(), true)
			await get_tree().process_frame
	if not await _until(func() -> bool: return room.hud._showing_modal == "draft", "first earned private offer"):
		return
	_key(KEY_1)
	if not await _until(func() -> bool: return int(latest.get("wave", {}).get("wave", 0)) == 2 and room._battle_active, "second normal wave"):
		return
	if role == "guest":
		if _check(int(_ledger().total_runs) == 0, "no terminal profile credit before the crash"):
			_mark("guest-eligible")
		return # Python now kills this genuine guest process.
	if not await _until(func() -> bool: return _marked("guest-killed"), "guest process really exited"):
		return
	if not _check(Lan.seat_connected(1), "end occurs before host has detected the absent process"):
		return
	if not _check(room.combat.damage_player(0, 99999.0) and room.combat.damage_player(1, 99999.0), "both actual bosses fell"):
		return
	if not await _until(func() -> bool: return not result.is_empty() and room.hud._showing_modal == "result", "native results screen"):
		return
	if not _check(int(result.completed_waves) == 1 and not result.victory and int(_ledger().total_runs) == 1, "host received and banked the exact finished run"):
		return
	var tx := FileAccess.open(box.path_join("run-id"), FileAccess.WRITE)
	tx.store_string(str(result.run_id))
	tx.close()
	if not _enter_button("Вернуться в лобби"):
		return
	if not await _until(func() -> bool: return not Lan.seat_connected(1) and not Lan.is_running() and game.active_match == null, "same host is now in the lobby with a reserved seat"):
		return
	_mark("host-back")
	if not await _until(func() -> bool: return _marked("return-read"), "original seat received its missed result", 22000):
		return
	if not await _until(func() -> bool: return not Lan.seat_connected(1), "original seat disconnected a second time"):
		return
	_mark("again-allowed")
	if not await _until(func() -> bool: return not Lan.seat_connected(1) and Lan.lobby().players[1].is_empty(), "ordinary lobby exit released the seat"):
		return
	_mark("replacement-allowed")
	if not await _until(func() -> bool: return _marked("replacement-done"), "new guest got no old reward"):
		return
	print("LATE RESULT PASS host")
	game.request_quit()

func _locked() -> bool:
	return role == "return" and OS.get_environment("BB_TEST_RECOVERY_LOCKED") == "1"


func _return_or_replace() -> void:
	if not await _until(func() -> bool: return Lan.status() == "lobby" and game.real_menu._page == "lobby", "ordinary visible lobby"):
		return
	await get_tree().create_timer(0.28).timeout
	if _locked():
		if not _check(int(_ledger().total_runs) == 0 and _has_notice(), "busy profile never claims false credit"):
			return
		var lock_path := ProjectSettings.globalize_path("user://boss_profile.json.lock")
		if not _check(DirAccess.remove_absolute(lock_path) == OK and _enter_button("Повторить сохранение"), "release fixture lock and use the real Retry button"):
			return
		await get_tree().process_frame
		var focal := get_viewport().gui_get_focus_owner()
		if not _check(focal is Label and "сохранена" in focal.text, "success stays visible and focused after keyboard retry"):
			return
	var saved := _ledger()
	var people: Dictionary = Lan.lobby().get("players", {})
	if not _check(starts == 0 and game.active_match == null and Lan.local_seat() == 1 and not bool(people.get(1, {}).get("ready", true)), "no old battlefield, modal, or Ready consent reopened"):
		return
	if role == "replacement":
		if not _check(int(saved.total_runs) == 0 and not _has_notice(), "a replacement never inherits another player's result"):
			return
		_mark("replacement-done")
		print("LATE RESULT PASS replacement")
		game.request_quit()
		return
	if not _check(int(saved.total_runs) == 1 and int(saved.crystals) > 0 and int(saved.mastery.get("mortis", {}).get("runs", 0)) == 1,
			"the returning guest banked exactly the one missing run and their own boss"):
		return
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://boss_profile.json"))
	var wanted := FileAccess.get_file_as_string(box.path_join("run-id"))
	if not _check(on_disk.receipts == [wanted] and wanted.length() == 32, "both ledgers identify the same single completed run"):
		return
	if not _check(not Lan.lobby().has("_previous_result"), "private receipt never remains in the public-facing lobby cache"):
		return
	if role == "return":
		if not _check(_has_notice(), "newly recovered credit is shown in the lobby"):
			return
		_mark("return-read")
		return # A second abrupt exit exercises a duplicated recovery delivery.
	if not _check(not _has_notice(), "duplicate delivery neither repaid nor announced an already banked reward"):
		return
	if not _enter_button("Выйти из комнаты"):
		return
	if not await _until(func() -> bool: return not Lan.can_reconnect() and Lan.local_seat() < 0, "intentional lobby exit clears this private ticket"):
		return
	print("LATE RESULT PASS again")
	game.request_quit()
