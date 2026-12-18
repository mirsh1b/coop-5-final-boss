extends SceneTree
## External harness: --main-pack GAME.pck -s /absolute/path/to/this.gd. The
## shipped menu is unchanged; checks drive mouse and keyboard in a real viewport.

var menu: Variant
var viewport: SubViewport
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var narrow := not args.has("wide")
	viewport = SubViewport.new()
	viewport.size = Vector2i(680, 440) if narrow else Vector2i(1280, 720)
	root.add_child(viewport)
	menu = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	viewport.add_child(menu)
	await _frames()
	var lan: Variant = root.get_node("Lan")
	await _click(_button("Подключиться по IP"))
	var address: LineEdit = menu._address
	var hint: Label = menu._join_status
	_ok(menu._page == "join" and viewport.gui_get_focus_owner() == address, "join opens focused on IP")
	var paste := _button("Вставить адрес")
	_ok(paste != null and not paste.disabled, "explicit paste button is available")
	# With an isolated display this exercises the OS clipboard through the actual
	# mouse button. Headless checks both the honest fallback and the same parser.
	var clip := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if clip:
		DisplayServer.clipboard_set(" 26.17.42.51 ")
		await _click(paste)
	else:
		await _click(paste)
		_ok("недоступен" in hint.text, "headless never pretends that paste succeeded")
		menu._fill_invite(" 26.17.42.51 ")
	await _frames()
	_ok(address.text == "26.17.42.51:7777" and "Radmin VPN" in hint.text, "bare Radmin IP gets actual default port and live guidance")
	_ok(lan.local_seat() == -1 and lan.status() != "connecting", "paste never starts a connection")
	_ok(viewport.gui_get_focus_owner() == address, "pasting focuses the editable field")
	var secret := "not-an-address-PRIVATE"
	if clip:
		DisplayServer.clipboard_set(secret)
		await _click(paste)
	else:
		menu._fill_invite(secret)
	_ok(address.text == "26.17.42.51:7777" and not hint.text.contains(secret) and hint.text.contains("В буфере нет"), "invalid clipboard never shown and cannot replace a good address")
	menu._fill_invite("203.0.113.8:7777")
	_ok(address.text == "26.17.42.51:7777", "public address cannot be pasted by the shortcut")
	menu._fill_invite("127.0.0.1:7778")
	_ok("этот же компьютер" in hint.text and "7778" in hint.text, "loopback warning before connecting")
	# Actual Enter through the LineEdit, with an intentionally malformed field;
	# no connection, ticket or external peer is involved.
	await _click(address)
	address.text = "bad.local"
	address.text_changed.emit(address.text)
	await _key(KEY_ENTER)
	_ok("IPv4" in hint.text and lan.local_seat() == -1, "transport rejection appears next to the field")
	var saved := ConfigFile.new()
	if saved.load("user://boss_menu.cfg") == OK:
		_ok(str(saved.get_value("network", "address", "")) != "bad.local", "invalid raw form never persisted")
	await _click(_button("В главное меню"))
	await _click(_button("Создать сервер LAN"))
	var bind_picker: OptionButton = menu._bind
	var loop := -1
	for i in range(bind_picker.item_count):
		if bind_picker.get_item_metadata(i) == "127.0.0.1": loop = i
	_ok(loop >= 0, "host offers local-only adapter")
	if loop >= 0:
		bind_picker.select(loop)
		bind_picker.item_selected.emit(loop)
	_ok("только на вашем компьютере" in menu._host_status.text, "host receives loopback warning BEFORE opening room")
	bind_picker.select(0)
	bind_picker.item_selected.emit(0)
	await _click(_button("Открыть комнату"))
	_ok(menu._host_status.text.contains("Выберите локальный IP") and _inside_scroll(menu._host_status), "host field error by action is in compact viewport")
	await _click(_button("В главное меню"))
	if failures == 0:
		print("PASS real menu input: local-only paste, explicit consent, validation, inline host/join status; checks=", checks, " viewport=", viewport.size, " clipboard=", clip)
	quit(0 if failures == 0 else 1)

func _frames() -> void:
	for _i in range(4): await process_frame

func _button(title: String) -> Button:
	for node in menu.find_children("*", "Button", true, false):
		if node is Button and node.is_visible_in_tree() and node.text == title: return node
	_ok(false, "missing production button " + title)
	return null

func _key(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = down
		viewport.push_input(event, true)
	await _frames()

func _click(control: Control) -> void:
	if not is_instance_valid(control): return
	menu._scroller.ensure_control_visible(control)
	await _frames()
	var p := control.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	viewport.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)
		await _frames()

func _inside_scroll(control: Control) -> bool:
	var vis: Rect2 = menu._scroller.get_global_rect().intersection(Rect2(Vector2.ZERO, Vector2(viewport.size)))
	return vis.encloses(control.get_global_rect())

func _ok(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("UI NAV FAIL: " + message)
