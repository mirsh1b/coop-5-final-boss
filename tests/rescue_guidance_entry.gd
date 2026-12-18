extends Node
## The normal LAN match, a real citadel pillar and ordinary validated inputs.
## Set up just one fall; no simulation shortcuts after the helper approaches.
const Main := preload("res://main.tscn")
const Recovery := preload("res://scripts/combat/recovery_rules.gd")
var role: String
var port: int
var markers: String
var game: Node
var room: Variant
var fight: Variant
var hud: Variant
var local := -1
var failed := false
var seq := 0
var pressing := false
var moving := false
var send_left := 0.0
var pillar: Vector3

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	markers = args[2]
	game = Main.instantiate()
	add_child(game)
	_run.call_deferred()

func _mark(key: String) -> void:
	var file := FileAccess.open(markers.path_join(key), FileAccess.WRITE)
	if file:
		file.store_string("ok")

func _marked(key: String) -> bool:
	return FileAccess.file_exists(markers.path_join(key))

func _check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed = true
		push_error("RESCUE FLOW FAIL %s: %s" % [role, why])
		get_tree().quit(1)
	return ok

func _until(test: Callable, why: String, ms := 11000) -> bool:
	var end := Time.get_ticks_msec() + ms
	while not bool(test.call()):
		if Time.get_ticks_msec() >= end:
			return _check(false, why)
		await get_tree().process_frame
	return true

func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = k
		key.pressed = down
		get_viewport().push_input(key, true)

func _run() -> void:
	if role == "host":
		if not _check(Lan.start_host("Ведущий", "vulkan", "quick", 1, "127.0.0.1", port) == OK, "host room"):
			return
		_mark("host-open")
	elif not _check(Lan.join_host("127.0.0.1:%d" % port, "Напарник", "mortis") == OK, "join host"):
		return
	if not await _until(func() -> bool: return Lan.seat_connected(1), "two seats"):
		return
	if not _check(Lan.set_ready(true), "my consent"):
		return
	if role == "host":
		if not await _until(func() -> bool: return bool(Lan.lobby().players[1].get("ready")), "guest consent") or not _check(Lan.request_start(), "start"):
			return
	if not await _until(func() -> bool: return game.get_node_or_null("LanMatch") != null and Lan.world_pair_ready(), "both native worlds loaded"):
		return
	room = game.get_node("LanMatch")
	fight = room.combat
	hud = room.hud
	local = Lan.local_seat()
	pillar = room._arena.get_node("Breakables/Prop1").global_position
	if not await _until(func() -> bool: return bool(room._last_input_enabled) and room._battle_active, "first wave"):
		return
	if role == "host":
		await _host()
	else:
		await _guest()
	if failed:
		return
	_mark(role + "-finished")
	if not await _until(func() -> bool: return _marked("host-finished") and _marked("guest-finished"), "both saw success"):
		return
	print("RESCUE FLOW PASS %s" % role)
	game.request_quit()

func _place(seat: int, where: Vector3) -> void:
	var p: Dictionary = fight.players[seat]
	p.body.global_position = where
	p.pos = where
	p.motion_serial += 1

func _host() -> void:
	if not await _until(func() -> bool: return _marked("guest-here"), "guest inspected living seat"):
		return
	_place(0, pillar - Vector3(1.95, 0, 0))
	_place(1, pillar + Vector3(9.0, 0, 0))
	fight.camera_yaw = 0.67
	fight.camera_pitch = 0.41
	fight.camera_zoom = 12.35
	if not _check(fight.damage_player(0, 99999.0) and bool(fight.players[0].down), "normal fall"):
		return
	if not await _until(func() -> bool: return "вид напарника" in str(hud._help.text), "camera option discoverable while down"):
		return
	_key(KEY_F1)
	await get_tree().process_frame
	_key(KEY_C)
	if not _check(not fight._partner_view and hud._showing_modal == "controls", "modal owns C"):
		return
	_key(KEY_F1)
	await get_tree().process_frame
	_key(KEY_C)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _check(fight._partner_view and not hud._reticle.visible and "к себе" in str(hud._help.text), "physical C selects a local observer view, not a second attack reticle"):
		return
	_key(KEY_F1)
	await get_tree().process_frame
	_key(KEY_C)
	if not _check(fight._partner_view and hud._showing_modal == "controls" and not hud._reticle.visible, "guide cannot switch observer ownership"):
		return
	_key(KEY_F1)
	await get_tree().process_frame
	if not _check(fight._partner_view and hud._showing_modal.is_empty() and not hud._reticle.visible, "closing a local panel cannot create a controllable partner reticle"):
		return
	var camera: Camera3D = fight.camera
	var ally: Vector3 = fight.players[1].body.global_position + Vector3.UP * 2.2
	if not _check((-camera.global_basis.z).dot(camera.global_position.direction_to(ally)) > 0.94, "actual camera looks at standing partner"):
		return
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	fight._unhandled_input(wheel)
	if not _check(float(fight._partner_orbit.z) < 12.35 and is_equal_approx(float(fight.camera_zoom), 12.35), "spectator zoom cannot overwrite personal camera"):
		return
	_key(KEY_C)
	await get_tree().process_frame
	if not _check(not fight._partner_view and hud._reticle.visible, "fallen player can immediately return to their own view and reticle"):
		return
	_key(KEY_C)
	if not await _until(func() -> bool: return _marked("saw-bearing"), "guest saw direction without manual ping"):
		return
	_place(1, pillar + Vector3(1.95, 0, 0))
	if not await _until(func() -> bool: return _marked("blocked"), "guest saw a physical pillar block F"):
		return
	if not _check(float(fight.players[0].revive_progress) == 0.0 and str(hud._help.text).contains("к себе"), "no progress through intact scenery"):
		return
	_mark("walk")
	if not await _until(func() -> bool: return _marked("started-aid"), "guest went around existing cover and started F"):
		return
	if not _check(fight.damage_player(1, 5.0), "real interrupting hit on helper"):
		return
	if not await _until(func() -> bool: return _marked("saw-hit"), "guest saw authoritative interruption"):
		return
	if not await _until(func() -> bool: return not fight.players[0].down and not fight._partner_view, "rescue restores local combat camera", 9000):
		return
	if not _check(is_equal_approx(float(fight.camera_yaw), 0.67) and is_equal_approx(float(fight.camera_pitch), 0.41) and is_equal_approx(float(fight.camera_zoom), 12.35), "restores exact original aim, pitch and zoom"):
		return
	if not _check(int(fight.players[1].stats.revives) == 1 and int(fight.players[0].stats.revives) == 0, "credit given once and only to actual helper"):
		return

func _guest() -> void:
	_key(KEY_C)
	if not _check(not fight._partner_view, "living helper cannot borrow another camera"):
		return
	_mark("guest-here")
	if not await _until(func() -> bool: return _gate() == Recovery.Aid.TOO_FAR and "На помощь:" in str(hud._help.text), "distance and bearing on guest before any G"):
		return
	if not _check("м" in str(hud._help.text) and hud._model.get("rally_calls", {}).is_empty(), "guidance follows the fallen hero, not a ping"):
		return
	_mark("saw-bearing")
	if not await _until(func() -> bool: return _gate() == Recovery.Aid.COVER and "обойдите" in str(hud._help.text), "host reports cover despite close range"):
		return
	pressing = true
	await get_tree().create_timer(0.42).timeout
	if not _check(float(hud._state(0).get("revive_progress", 0.0)) == 0.0, "valid held F never revives through pillar"):
		return
	pressing = false
	_mark("blocked")
	if not await _until(func() -> bool: return _marked("walk"), "host confirmed blocked rescue"):
		return
	moving = true
	if not await _until(func() -> bool: return Vector3(hud._state(1).pos).z > pillar.z + 2.1, "walk around with real guest input"):
		return
	moving = false
	if not await _until(func() -> bool: return _gate() == Recovery.Aid.READY and "Удерживайте F" in str(hud._help.text), "clear sight gives actionable F before pressing it"):
		return
	pressing = true
	if not await _until(func() -> bool: return float(hud._state(0).revive_progress) > 0.17 and "Не отпускайте F" in str(hud._help.text), "replicated numeric progress"):
		return
	_mark("started-aid")
	if not await _until(func() -> bool: return _gate() == Recovery.Aid.HIT and float(hud._state(0).revive_progress) < 0.01 and "удар" in str(hud._help.text).to_lower(), "why the held F stopped"):
		return
	_mark("saw-hit")
	if not await _until(func() -> bool: return not bool(hud._state(0).down) and _gate() == Recovery.Aid.NONE, "clean resume without stale help arrow", 9000):
		return
	pressing = false
	if not _check(int(hud._state(1).stats.revives) == 1, "helper sees own rescue and not an auto-recovery"):
		return

func _gate() -> int:
	return int(hud._combat.get("aid_gate", Recovery.Aid.NONE))

func _physics_process(delta: float) -> void:
	if local != 1 or fight == null or not Lan.is_running() or not room._battle_active:
		return
	send_left -= delta
	if send_left > 0.0:
		return
	send_left = 0.045
	seq += 1
	Lan.submit_input({"seq": seq, "move": Vector2(0, 1) if moving else Vector2.ZERO, "held": 1 if pressing else 0, "yaw": 0.0})
