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
	var host_action := _button("Создать сервер LAN")
	var join_action := _button("Подключиться по IP")
	_ok(host_action != null and join_action != null and _inside_scroll(host_action) and _inside_scroll(join_action), "both LAN launch paths fit immediately without scrolling")
	_ok(_inside_scroll(_button("Настройки")) and _inside_scroll(_button("Выбор персонажа")) and _inside_scroll(_button("Постоянная прокачка")), "loadout, career and preferences visible on the first screen")
	_ok(viewport.gui_get_focus_owner() == host_action and host_action.name == "HostRoom" and join_action.name == "JoinRoom", "native initial focus is a safe entry page, not an actual connection")
	await _keyboard_journey()
	await _click(_button("Подключиться по IP"))
	var address: LineEdit = menu._address
	var hint: Label = menu._join_status
	_ok(menu._page == "join" and viewport.gui_get_focus_owner() == address, "join opens focused on IP")
	var paste := _button("Вставить адрес")
	_ok(paste != null and not paste.disabled, "explicit paste button is available")
	_ok(_inside_scroll(address) and _inside_scroll(paste) and _inside_scroll(_button("Войти в комнату")), "address, paste and matching primary action visible on one screen")
	var back_join := _button("В главное меню")
	_ok(_inside_scroll(menu._nick) and _inside_scroll(back_join), "identity and exit visible; nick=%s back=%s scroll=%s vp=%s" % [menu._nick.get_global_rect(),back_join.get_global_rect(),menu._scroller.scroll_vertical,viewport.size])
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
	await _pack_journey()
	if failures == 0:
		print("PASS real menu input: local-only paste, explicit consent, validation, inline host/join status; checks=", checks, " viewport=", viewport.size, " clipboard=", clip)
	quit(0 if failures == 0 else 1)

func _keyboard_journey() -> void:
	await _click(_button("Настройки"))
	var sliders := menu.find_children("*", "HSlider", true, false) as Array
	_ok(sliders.size() == 4 and str(sliders[0].accessibility_name) == "Чувствительность", "sliders expose their actual names")
	await _key(KEY_ESCAPE)
	var settings := _button("Настройки")
	_ok(viewport.gui_get_focus_owner() == settings and _inside_scroll(settings), "Escape restores the same visible settings launcher")
	await _key(KEY_TAB)
	_ok(viewport.gui_get_focus_owner() == _button("Выход"), "Tab continues to the real next button rather than restarting at Host")
	await _key(KEY_TAB, true)
	_ok(viewport.gui_get_focus_owner() == settings, "Shift+Tab returns to the previous home action")
	await _key(KEY_ENTER)
	_ok(menu._page == "settings", "keyboard Enter activates the restored action")
	await _click(_button("В главное меню"))
	_ok(viewport.gui_get_focus_owner() == _button("Настройки"), "mouse Back also restores context")
	await _click(_button("Постоянная прокачка"))
	await _click(_button("Рекорды и достижения"))
	var picker: OptionButton = menu._content.find_children("*", "OptionButton", true, false)[0]
	picker.select(2)
	picker.item_selected.emit(2)
	await _frames()
	var refreshed: OptionButton = menu._content.find_children("*", "OptionButton", true, false)[0]
	_ok(viewport.gui_get_focus_owner() == refreshed and refreshed.get_selected_metadata() == "next" and _inside_scroll(refreshed), "rebuilt career filter stays focused and visible")
	await _key(KEY_ESCAPE)
	_ok(viewport.gui_get_focus_owner() == _button("Рекорды и достижения"), "nested Back restores the right profile action")
	await _click(_button("Стартовые приёмы"))
	var hero: OptionButton = menu._content.find_children("*", "OptionButton", true, false)[0]
	hero.select(1)
	hero.item_selected.emit(1)
	await _frames()
	var active: OptionButton = menu._content.find_children("*", "OptionButton", true, false)[0]
	_ok(viewport.gui_get_focus_owner() == active and active.selected == 1, "changing a hero keeps the chooser focused")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_ok(viewport.gui_get_focus_owner() == _button("Постоянная прокачка"), "nested Esc returns to the initiating home action")

func _pack_journey() -> void:
	var profile: Variant = menu._profile
	var path: String = profile.get("_path")
	# Fixtures are restricted to this runner's disposable XDG data folder. They
	# use the real public receipt/pricing methods; no free-credit writes.
	for i in range(3):
		var reward: Dictionary = profile.award_run({"run_id":"nav-receipt-%d" % i,"boss":"mortis","waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"})
		_ok(reward.ok, "accepted disposable progression fixture")
	var a := "draft.ember_ledger"
	var b := "draft.bone_registry"
	var c := "draft.half_throne"
	for id in [b, a, c]: _ok(profile.purchase(id).ok, "paid pack in isolated profile")
	await _click(_button("Постоянная прокачка"))
	await _click(_button("Мои наборы"))
	_ok(menu._page == "packs" and _pack_button(c).text == "Заменить набор", "two active and a reserve pack have an explicit replacement path")
	var before := FileAccess.get_file_as_string(path)
	await _click(_pack_button(c))
	_ok(menu._page == "swap" and FileAccess.get_file_as_string(path) == before, "opening a swap cannot change either slot")
	_ok(viewport.gui_get_focus_owner() == _button("Оставить как есть"), "destructive-by-accident Enter cannot choose an outgoing pack")
	await _key(KEY_ENTER)
	_ok(menu._page == "packs" and FileAccess.get_file_as_string(path) == before, "keyboard cancel leaves exact profile bytes unchanged")
	_ok(viewport.gui_get_focus_owner() == _pack_button(c) and _inside_scroll(_pack_button(c)), "cancel returns to the original reserve pack, even in a compact scroller")
	await _click(_pack_button(c))
	await _click(_pack_button(b))
	_ok(menu._page == "packs" and _pack_button(c).text == "Снять набор" and _pack_button(b).text == "Заменить набор", "real button exchanges exactly the chosen two labels")
	_ok(profile.draft_unlocks() == [a,c] and profile.summary().crystals == 35, "pack swap is free; all 3 packs remain owned")
	var reopened: Dictionary = profile.load_from_disk()
	_ok(reopened.equipped_packs == [a,c] and reopened.unlocks.has(b), "swap persisted, outgoing pack still owned")
	var local_wire: Array = root.get_node("Lan").call("_wire_loadout", "mortis")
	_ok(local_wire == [a,c], "production LAN synchronizer now carries only the chosen pair")
	_ok(not menu._profile_feedback.text.is_empty() and _inside_scroll(menu._profile_feedback), "compact viewport communicates which two packs moved")
	await _shop_journey(profile, path)

func _shop_journey(profile: Variant, path: String) -> void:
	await _key(KEY_ESCAPE)
	_ok(menu._page == "profile" and _inside_scroll(_button("Магазин")), "redesigned career hub exposes its separate store")
	if not (profile.summary().get("next_steps", []) as Array).is_empty():
		var goals: Node = (menu._content as VBoxContainer).find_child("NextCareerSteps", true, false)
		_ok(goals != null and goals.get_child(0).get_child_count() in [2,3,4], "local profile roadmap has only one to three verified actionable rows")
	await _click(_button("Магазин"))
	var cost := 32
	var id := "hero.gromm"
	var buy := _shop_button("shop:buy:"+id)
	if not is_instance_valid(buy): return
	var original := FileAccess.get_file_as_string(path)
	var balance: int = profile.summary().crystals
	await _click(buy)
	var cancel := (menu._content as VBoxContainer).find_child("ShopQuoteCancel", true, false) as Button
	var quote := (menu._content as VBoxContainer).find_child("ShopQuoteAmount", true, false) as Label
	_ok(menu._page == "shopbuy" and quote != null and str(cost) in quote.text and str(balance-cost) in quote.text, "shop quotes exact price and post-purchase balance")
	_ok(viewport.gui_get_focus_owner() == cancel and FileAccess.get_file_as_string(path) == original, "opening price sheet focuses Cancel, never spends")
	await _key(KEY_ENTER)
	_ok(menu._page == "shop" and FileAccess.get_file_as_string(path) == original and viewport.gui_get_focus_owner() == _shop_button("shop:buy:"+id), "Enter safely backs out to the same offer")
	await _click(_shop_button("shop:buy:"+id))
	var reward: Dictionary = profile.award_run({"run_id":"nav-new-balance","boss":"mortis","waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"})
	_ok(reward.ok and profile.summary().crystals > balance, "second real receipt changes balance while quote is open")
	var newest := FileAccess.get_file_as_string(path)
	await _click(_button("Подтвердить покупку"))
	_ok(not profile.is_unlocked(id) and FileAccess.get_file_as_string(path) == newest and not menu._profile_feedback.text.is_empty(), "old quote cannot spend at a changed balance")
	balance = int(profile.summary().crystals)
	await _click(_shop_button("shop:buy:"+id))
	await _click(_button("Подтвердить покупку"))
	_ok(profile.is_unlocked(id) and int(profile.summary().crystals) == balance - cost and _inside_scroll(menu._profile_feedback),"same genuine shop purchase only deducts the re-confirmed quote")

func _shop_button(anchor: String) -> Button:
	for node in menu.find_children("*", "Button", true, false):
		if node is Button and node.is_visible_in_tree() and str(node.get_meta("menu_anchor", "")) == anchor:
			return node
	_ok(false, "missing shop navigation: " + anchor)
	return null

func _pack_button(id: String) -> Button:
	for node in menu.find_children("*", "Button", true, false):
		if node is Button and node.is_visible_in_tree() and str(node.get_meta("pack_id", "")) == id:
			return node
	_ok(false, "missing pack action: " + id)
	return null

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
