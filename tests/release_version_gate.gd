extends SceneTree
## External harness only; always instantiate the production entry from the selected PCK.

var game: Node
var lan: Node
var latest_detail := ""
var stayed_vacant := true

func _initialize() -> void:
	_drive.call_deferred()

func _status(_kind: String, detail: String) -> void:
	if "верси" in detail.to_lower() and "сборк" in detail.to_lower():
		latest_detail = detail

func _fail(reason: String) -> void:
	push_error("RELEASE GATE FAIL: " + reason)
	quit(2)

func _drive() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		_fail("expected role, port, result and stop marker")
		return
	var role := args[0]
	var port := int(args[1])
	var want_accept := args[2] == "accept"
	lan = root.get_node("Lan")
	lan.connect("connection_status_changed", _status)
	var entry := load("res://main.tscn") as PackedScene
	if entry == null:
		_fail("missing actual main scene")
		return
	game = entry.instantiate()
	root.add_child(game)
	await process_frame
	print("GATE PROTOCOL ", int(lan.get_script().get_script_constant_map().get("PROTOCOL", -1)))
	var until := Time.get_ticks_msec() + 18000
	if role == "host":
		if lan.call("start_host", "Ведущий", "vulkan", "quick", 1, "127.0.0.1", port) != OK:
			_fail("could not create room")
			return
		print("GATE HOST OPEN")
		while Time.get_ticks_msec() < until:
			if bool(lan.call("seat_connected", 1)):
				stayed_vacant = false
			if FileAccess.file_exists(args[3]):
				if want_accept == stayed_vacant:
					_fail("wrong host seat outcome")
					return
				print("GATE HOST CLOSED CLEANLY")
				break
			await process_frame
		if not FileAccess.file_exists(args[3]):
			_fail("no guest handshake outcome")
			return
	else:
		if lan.call("join_host", "127.0.0.1:%d" % port, "Напарник", "mortis") != OK:
			_fail("ordinary join action failed")
			return
		while Time.get_ticks_msec() < until:
			if bool(lan.call("seat_connected", 1)):
				if not want_accept:
					_fail("incompatible builds joined")
					return
				print("GATE GUEST ACCEPTED")
				break
			if not latest_detail.is_empty():
				if want_accept:
					_fail("matching build was rejected")
					return
				print("GATE GUEST REFUSED ", latest_detail)
				break
			await process_frame
		if Time.get_ticks_msec() >= until:
			_fail("no explicit compatibility answer")
			return
	# Allow initial audio block and room state to settle before normal menu exit.
	await create_timer(0.65, true, false, true).timeout
	game.call("request_quit")
