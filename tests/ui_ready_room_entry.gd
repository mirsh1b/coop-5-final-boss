extends SceneTree
## Actual host and guest, actual PCK menu. Deliberately stall only the guest's
## poll after two ready marks; do not forge room events, snapshots or flags.

var lan: Variant
var menu: Variant
var view: SubViewport
var role := ""
var marks := ""
var port := 0
var checks := 0
var failed := false
var saw_recovery := false
var lobby_updates := 0
const PACK_A := "draft.ember_ledger"
const PACK_B := "draft.bone_registry"
const PACK_C := "draft.half_throne"

func _initialize() -> void:
	_drive.call_deferred()

func _drive() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	marks = args[2]
	lan = root.get_node("Lan")
	view = SubViewport.new()
	view.size = Vector2i(680, 440)
	root.add_child(view)
	menu = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	view.add_child(menu)
	lan.connection_status_changed.connect(_status)
	lan.lobby_updated.connect(func(_value: Dictionary) -> void: lobby_updates += 1)
	if role == "guest":
		# Isolated earnings fixture, using ordinary bank/purchase functions. The
		# host has a fresh career and must never display the guest's owned packs.
		for i in range(3):
			if not _ok(menu._profile.award_run({"run_id":"prep-pack-%d" % i,"boss":"mortis","waves_cleared":15,"mode":"quick","difficulty":2,"outcome":"win"}).ok,"bank disposable pack fixture"): return
		if not _ok(menu._profile.draft_unlocks().is_empty() and menu._profile.summary().crystals == 117, "starts with currency earned from receipts and no owned packs"): return
	await _frames()
	if role == "host":
		if not _ok(lan.start_host("Ведущий", "vulkan", "quick", 2, "127.0.0.1", port) == OK, "host a local room"): return
		await _frames()
		if not _ok("только на этом компьютере" in menu._lobby_caption.text and not "Пришлите адрес" in menu._lobby_caption.text, "never recommend sending an unusable loopback address"): return
		if not _ok(_visible(menu._check_ready) and _visible(menu._leader_lobby) and _visible(_button("Скопировать адрес")), "new compact room exposes Copy, Ready and Start on entry without scrolling"): return
		await _activate("Скопировать адрес")
		var copy_feedback: Label = menu._content.find_child("CopyFeedback", true, false)
		if not _ok(copy_feedback != null and _visible(copy_feedback) and lan.invite_address() in copy_feedback.text, "copy feedback (or honest no-clipboard fallback) is next to the button"): return
		_mark("opened")
	else:
		if not _ok(lan.join_host("127.0.0.1:%d" % port, "Напарник", "mortis") == OK, "join local room"): return
	if not await _until(func() -> bool: return menu._page == "lobby" and lan.seat_connected(1) and "0 из 2" in menu._lobby_caption.text, "both peers see initial 0/2"): return
	await _frames()
	if not _ok(_visible(menu._check_ready) and _visible(menu._lobby_caption), "both guests and hosts can read and act immediately"): return
	var left := (menu._content as VBoxContainer).find_child("Seat0ReadyStatus", true, false) as Label
	var right := (menu._content as VBoxContainer).find_child("Seat1ReadyStatus", true, false) as Label
	var kit := (menu._content as VBoxContainer).find_child("RoomBoss", true, false) as Control
	if not _ok(_visible(left) and _visible(right) and _visible(kit) and left.text == "Не готов" and right.text == "Не готов", "same screen exposes both status labels and boss; left=%s right=%s kit=%s scroll=%s view=%s" % [_shape(left),_shape(right),_shape(kit),menu._scroller.scroll_vertical,view.size]): return
	if not _ok(not menu._rules_panel.visible and _visible(menu._rules_toggle), "less common room settings do not obscure Ready"): return
	await _activate("Параметры комнаты")
	if not _ok(menu._rules_panel.visible and _visible(menu._rules_title), "opening room rules shows its title; panel=%s title=%s scroll=%s vp=%s" % [_shape(menu._rules_panel),_shape(menu._rules_title),menu._scroller.scroll_vertical,view.size]): return
	var rule_view: Dictionary = lan.lobby().get("players", {})
	if not _ok(menu._check_ready.text == "Я готов" and not rule_view.get(0, {}).get("ready", false) and not rule_view.get(1, {}).get("ready", false), "opening room rules does not mark either authoritative seat ready"): return
	if not _ok(menu._match_mode.disabled == (not lan.is_host()) and menu._match_difficulty.disabled == (not lan.is_host()), "all room rules continue to be host authority only"): return
	await _activate("Закрыть параметры")
	if not _ok(not menu._rules_panel.visible and view.gui_get_focus_owner() == menu._rules_toggle and _visible(menu._check_ready), "closing rules restores launcher and Ready; ready=%s toggle=%s scroll=%s focus=%s" % [_shape(menu._check_ready),_shape(menu._rules_toggle),menu._scroller.scroll_vertical,str(view.gui_get_focus_owner())]): return
	_mark(role + "-zero")
	if role == "host":
		# Identical periodic lobby snapshots are intentionally coalesced by the
		# guest. Force two genuine peer edits rather than depending on ping jitter.
		if not await _until(func() -> bool: return _marked("guest-in-manager"), "guest opened its personal manager"): return
		await _activate("Я готов")
		if not await _until(func() -> bool: return _marked("guest-saw-refresh"), "guest observed host change while managing its own build"): return
		await _activate("Снять готовность")
		if not await _until(func() -> bool: return _marked("guest-packs") and lan.call("_match_player",1).get("draft_unlocks",[]) == [PACK_A,PACK_C], "existing ENet loadout reached authority without recreating the room"): return
		if not _ok(_button("Мои наборы") == null and not lan.lobby().players[1].has("draft_unlocks"), "fresh host has no copy of guest's private pack list in lobby UI or public snapshot"): return
		if not await _until(func() -> bool: return "1 из 2" in menu._lobby_caption.text, "guest's readiness reached host"): return
		if not _ok("Второй игрок готов" in menu._lobby_caption.text and "Нажмите" in menu._lobby_caption.text, "host invited to mark their own Ready"): return
		if not _ok(_visible(left) and _visible(right) and left.text == "Не готов" and right.text == "✓ Готов", "confirmed teammate readiness updates only their own stable card"): return
		if not await _until(func() -> bool: return _marked("guest-one"), "guest saw its own mark"): return
		await _activate("Я готов")
		if not await _until(func() -> bool: return "2 из 2" in menu._lobby_caption.text and not menu._leader_lobby.disabled, "host can start only after both marks"): return
		if not _ok("Нажмите «Начать забег»" in menu._lobby_caption.text, "host sees the exact action available"): return
		await _activate("Выйти из комнаты")
		if not _ok(lan.is_host() and view.gui_get_focus_owner() == _button("Остаться в комнате"), "an accidental host Leave focuses safe cancel, without disconnecting the other seat"): return
		await _key(KEY_ENTER)
		if not _ok(lan.is_host() and _button("Закрыть комнату") == null and view.gui_get_focus_owner() == _button("Выйти из комнаты"), "safe Enter cancels and returns focus to original button"): return
		if not await _until(func() -> bool: return _marked("guest-gap"), "guest holding its poll"): return
		# Shorten ENet's normal disconnect detection only in this test, so no
		# long wall-clock sleep is needed. Production timeout is untouched.
		var transport := root.get_multiplayer().multiplayer_peer as ENetMultiplayerPeer
		var peer := transport.get_peer(root.get_multiplayer().get_peers()[0])
		peer.ping_interval(60)
		peer.set_timeout(4, 240, 1100)
		peer.ping()
		if not await _until(func() -> bool: return not lan.seat_connected(1) and menu._release_seat.visible, "actual abrupt loss reserves partner's original seat"): return
		if not _ok("Место сохранено" in menu._lobby_caption.text and "Напарник" in menu._lobby_caption.text and "Освободить место" in menu._lobby_caption.text and menu._leader_lobby.disabled, "reserved slot describes reconnect instead of inviting a new player"): return
		await _activate("Освободить место")
		if not _ok(view.gui_get_focus_owner() == _button("Сохранить место") and not lan.lobby().players[1].is_empty(), "opening release confirmation does not actually release the ticket"): return
		_mark("reserved")
		if not await _until(func() -> bool: return lan.seat_connected(1) and not menu._release_seat.visible and "0 из 2" in menu._lobby_caption.text, "same guest rejoined with cleared ready marks"): return
		if not _ok(_button("Сбросить бронь") == null and _button("Выйти из комнаты") != null, "returning guest invalidates stale reservation confirmation"):
			return
		menu._confirm_room_action()
		if not _ok(lan.seat_connected(1) and not lan.lobby().players[1].is_empty(), "even a stale activation cannot evict the returning guest"): return
		_mark("host-rejoined")
		if not await _until(func() -> bool: return _marked("guest-left") and not lan.seat_connected(1) and lan.lobby().players[1].is_empty(), "intentional departure frees original seat"): return
		if not _ok(not menu._release_seat.visible and not "Место сохранено" in menu._lobby_caption.text, "free and reserved seats have different instructions"): return
		_mark("fresh-room")
		if not await _until(func() -> bool: return lan.seat_connected(1) and _marked("fresh-guest"), "fresh voluntary rejoin"): return
		await _activate("Выйти из комнаты")
		await _activate("Закрыть комнату")
		if not _ok(menu._page == "home", "deliberate host confirmation closes local room"): return
		if not await _until(func() -> bool: return _marked("guest-closed"), "guest received close after explicit confirmation"): return
	else:
		if not await _until(func() -> bool: return _marked("host-zero"), "host sees both seats"): return
		var room_id := str(lan.lobby().room_id)
		if not _ok(_button("Мои наборы") != null and not _button("Мои наборы").disabled, "zero-owned player can open the same personal panel when a pack is affordable"): return
		await _activate("Мои наборы")
		if not _ok(menu._page == "packs" and lan.seat_connected(1), "open only personal pack manager without leaving seat"): return
		var before_updates := lobby_updates
		_mark("guest-in-manager")
		if not await _until(func() -> bool: return lobby_updates > before_updates and lan.lobby().players[0].ready, "observed real host ready update while managing personal packs"): return
		if not _ok(menu._page == "packs", "host refresh doesn't dismiss the local manager"): return
		_mark("guest-saw-refresh")
		if not await _until(func() -> bool: return not lan.lobby().players[0].ready, "host again cleared its own mark without dismissing the manager"): return
		for id in [PACK_B, PACK_A, PACK_C]:
			if not await _buy_room_pack(id, 38 if id == PACK_C else 22, id == PACK_B): return
		if not _ok(menu._profile.draft_unlocks() == [PACK_A,PACK_B] and menu._profile.summary().crystals == 35, "three confirmed purchases use exactly 82 personal crystals; third remains reserve"): return
		await _activate_node(_pack_action(PACK_C))
		if not _ok(menu._page == "swap" and view.gui_get_focus_owner() == _button("Оставить как есть"), "same safe atomic exchange opens inside room"): return
		await _activate_node(_pack_action(PACK_B))
		if not _ok(menu._page == "packs" and menu._profile.draft_unlocks() == [PACK_A,PACK_C] and menu._profile.summary().crystals == 35, "outgoing choice changes one owned slot, never money"): return
		# Model a late save notice arriving while this private page is open; real
		# terminal/retry handling is covered by the separate late_result cases.
		menu.show_recovered_reward({"ok":false,"error":"profile_busy"}, func() -> void: pass)
		await _activate("Вернуться в комнату")
		if not _ok(menu._page == "lobby" and str(lan.lobby().room_id) == room_id and view.gui_get_focus_owner() == _button("Мои наборы"), "restores same room and own original action"): return
		if not _ok(_button("Повторить сохранение") != null, "queued private receipt retry still available after pack management"): return
		menu.show_recovered_reward({"ok":false,"error":"duplicate_receipt"}, Callable())
		# Simulate a later game version changing this disposable profile while
		# the current instance still has its working pair in the real room.
		var path: String = menu._profile.get("_path")
		var original := FileAccess.get_file_as_bytes(path)
		var pending := FileAccess.open(path, FileAccess.WRITE)
		pending.store_string('{"version":88,"private":"never rewrite"}')
		pending.close()
		await _activate("Мои наборы")
		var stayed: bool = menu._page == "lobby" and lan.call("_wire_loadout","mortis") == [PACK_A,PACK_C] and FileAccess.get_file_as_string(path) == '{"version":88,"private":"never rewrite"}'
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_buffer(original)
		restore.close()
		if not _ok(stayed, "failed profile refresh does not erase the accepted live pack wire or touch a future save"): return
		await _activate("Мои наборы")
		if not _ok(menu._page == "packs", "same button retries after the previous profile is available again"): return
		await _activate("Вернуться в комнату")
		_mark("guest-packs")
		await _activate("Я готов")
		if not await _until(func() -> bool: return "1 из 2" in menu._lobby_caption.text and "Вы готовы" in menu._lobby_caption.text, "guest told to wait, not to click Ready again"): return
		if not _ok(_button("Мои наборы").disabled, "Ready locks personal loadout management"): return
		menu._open_room_packs()
		if not _ok(menu._page == "lobby", "a stale manager activation cannot bypass Ready"): return
		_mark("guest-one")
		if not await _until(func() -> bool: return "2 из 2" in menu._lobby_caption.text and "Ожидаем ведущего" in menu._lobby_caption.text, "guest waits for host Start"): return
		multiplayer_poll = false
		_mark("guest-gap")
		if not await _until(func() -> bool: return _marked("reserved"), "host detected the interrupted link"): return
		multiplayer_poll = true
		if not await _until(func() -> bool: return saw_recovery and _marked("host-rejoined") and lan.seat_connected(1) and "0 из 2" in menu._lobby_caption.text, "guest sees outage and restored seat"): return
		await _activate("Выйти из комнаты")
		if not _ok(lan.local_seat() < 0 and not lan.can_reconnect(), "intentional exit clears the ticket"): return
		_mark("guest-left")
		if not await _until(func() -> bool: return _marked("fresh-room"), "host sees vacant room"): return
		await create_timer(1.0).timeout
		if not _ok(lan.join_host("127.0.0.1:%d" % port, "Напарник", "mortis") == OK, "fresh rejoin after deliberate leave"): return
		if not await _until(func() -> bool: return menu._page == "lobby" and lan.seat_connected(1), "fresh guest admitted"): return
		_mark("fresh-guest")
		if not await _until(func() -> bool: return menu._page == "home" and lan.status() == "closed", "confirmed host closure is delivered to guest"): return
		await _frames()
		if not _ok(menu._home_status.visible and _visible(menu._home_status), "host-closed message still appears by the compact home masthead"): return
		_mark("guest-closed")
	print("PASS real compact ready-room ", role, ": checks=", checks)
	quit()

func _status(code: String, _detail: String) -> void:
	if role == "guest" and code == "recovering" and menu._page == "lobby":
		saw_recovery = "Связь потеряна" in menu._lobby_caption.text and menu._check_ready.disabled

func _shape(c: Control) -> String:
	if not is_instance_valid(c): return "<missing>"
	return "%s %s [%s]" % [str(c.name), str(c.get_global_rect()), str(c.text) if c is Label else ""]

func _visible(c: Control) -> bool:
	if not is_instance_valid(c) or not c.is_visible_in_tree(): return false
	var screen := Rect2(Vector2.ZERO, Vector2(view.size))
	return screen.intersection(menu._scroller.get_global_rect()).encloses(c.get_global_rect())

func _button(title: String) -> Button:
	for n in menu.find_children("*", "Button", true, false):
		if n is Button and n.is_visible_in_tree() and n.text == title: return n
	return null

func _buy_room_pack(id: String, cost: int, check_cancel: bool) -> bool:
	var store: Control = menu._content.find_child("RoomPackPurchase", true, false)
	if not _ok(store != null, "private paid pack selector is available"): return false
	var picker: OptionButton = store.get_node("PackPicker")
	var ix := -1
	for i in range(picker.item_count):
		if str(picker.get_item_metadata(i)) == id: ix = i
	if not _ok(ix > 0, "eligible personal catalogue contains quoted pack " + id): return false
	var before: int = menu._profile.summary().crystals
	var caption: Label = store.get_node("Quote/Caption")
	var confirm: Button = store.get_node("Quote/Actions/Confirm")
	var cancel: Button = store.get_node("Quote/Actions/Cancel")
	for attempt in range(2 if check_cancel else 1):
		picker.select(ix)
		picker.item_selected.emit(ix)
		await _frames()
		if not _ok(view.gui_get_focus_owner() == cancel and menu._profile.summary().crystals == before, "quote focuses Cancel and spends nothing before confirmation"): return false
		if not _ok(str(cost) in caption.text and str(before-cost) in caption.text, "visible quote includes exact cost and resulting balance"): return false
		if check_cancel and attempt == 0:
			await _key(KEY_ENTER)
			if not _ok(not confirm.is_visible_in_tree() and menu._profile.summary().crystals == before, "default Enter cancels without spending"): return false
	await _activate_node(confirm)
	return _ok(menu._page == "packs" and menu._profile.is_unlocked(id) and menu._profile.summary().crystals == before - cost and _inside_current_room(), "confirmed purchase subtracts only shown price and preserves the room")

func _inside_current_room() -> bool:
	return not str(menu._pack_room).is_empty() and str(lan.lobby().room_id) == str(menu._pack_room) and lan.seat_connected(1)

func _pack_action(id: String) -> Button:
	for n in menu.find_children("*", "Button", true, false):
		if n is Button and n.is_visible_in_tree() and str(n.get_meta("pack_id", "")) == id: return n
	return null

func _activate(title: String) -> void:
	var b := _button(title)
	if not _ok(b != null and not b.disabled, "enabled button: " + title): return
	await _activate_node(b)

func _activate_node(b: Button) -> void:
	if not _ok(b != null and not b.disabled, "enabled keyboard focus target"): return
	b.grab_focus()
	await _frames()
	await _key(KEY_ENTER)

func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		view.push_input(key, true)
	await _frames()

func _mark(key: String) -> void:
	var file := FileAccess.open(marks.path_join(key), FileAccess.WRITE)
	file.store_line("observed")
	file.close()

func _marked(key: String) -> bool:
	return FileAccess.file_exists(marks.path_join(key))

func _frames() -> void:
	for _i in range(4): await process_frame

func _until(condition: Callable, why: String) -> bool:
	var stop := Time.get_ticks_msec() + 18000
	while not failed and Time.get_ticks_msec() < stop and not condition.call(): await process_frame
	return not failed and _ok(condition.call(), why)

func _ok(ok: bool, why: String) -> bool:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("READY ROOM FAIL " + role + ": " + why)
		quit(1)
	return ok
