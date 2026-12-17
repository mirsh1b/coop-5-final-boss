extends Node
## Clicks the real shared-menu scenes and player UI while two independent native Godot peers run.
## Combat snapshots here are controlled display fixtures; full gameplay QA is separate.

const Menu := preload("res://ui/main_menu.tscn")
const HudScene := preload("res://ui/hud.tscn")
var role := ""
var menu: Control
var hud: CanvasLayer
var had_match := false
var picks := {}
var result_seen := false
var quoted := false
var started_at := 0
var show_capture := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	show_capture = "--capture" in args
	var canvas := CanvasLayer.new()
	canvas.layer = 12
	add_child(canvas)
	menu = Menu.instantiate()
	canvas.add_child(menu)
	hud = HudScene.instantiate()
	add_child(hud)
	Lan.match_started.connect(_match)
	Lan.upgrade_chosen.connect(_chosen)
	Lan.action_received.connect(_purchase_quote)
	Lan.match_ended.connect(_results)
	_test.call_deferred()


func _test() -> void:
	await frames()
	check(test_label("Мы финальные боссы"), "front screen loaded")
	if show_capture:
		capture("title")
	if role == "host":
		await click_text("Настройки")
		check(test_label("Чувствительность") and test_label("Эффекты"), "settings actual controls")
		await click_text("В главное меню")
		await click_text("Создать сервер LAN")
		check(test_label("IP этой комнаты"), "setup is visible")
		var entries := descendants(menu, "OptionButton")
		check(entries.size() == 4, "boss, address, mode and difficulty")
		option(entries[1], "127.0.0.1")
		check(entries[2].is_item_disabled(2) and entries[3].is_item_disabled(3), "new profile sees locked Endless and Nightmare")
		await click_text("Открыть комнату")
		check(Lan.is_host(), "created host on the visible screen")
		check(test_label("Клятва у трона") and find_button("Начать забег").disabled, "run locked without guest")
		var invite := descendants(menu, "LineEdit")
		check(invite.size() == 1 and invite[0].text == "127.0.0.1:7777", "visible player invite contains only IP and port")
		await click_text("Я готов")
		print("UI_HOST_READY")
		await until(func() -> bool:
			var b := find_button("Начать забег")
			return b != null and not b.disabled, "two real players can launch")
		if show_capture:
			capture("paired-lobby")
		await click_text("Начать забег")
	else:
		await click_text("Выбор персонажа")
		check(test_label("Мортис") and test_label("Два босса у трона"), "complete visible roster")
		var hero_label := take_label("Мортис")
		var hero_card := hero_label.get_parent().get_parent().get_parent()
		var choose: Button
		for option_node: Variant in descendants(hero_card, "Button"):
			if option_node.text == "Выбрать":
				choose = option_node
		check(choose != null, "selected playable Mortis through hero UI")
		await click(choose)
		await click_text("В главное меню")
		await click_text("Подключиться по IP")
		var edits := descendants(menu, "LineEdit")
		check(edits.size() == 2, "nickname and address fields")
		edits[0].text = "Напарник"
		edits[0].text_changed.emit("Напарник")
		edits[1].text = "127.0.0.1:7777"
		edits[1].text_changed.emit("127.0.0.1:7777")
		await click_text("Войти в комнату")
		await until(func() -> bool: return test_label("Клятва у трона"), "connected guest sees lobby")
		check(test_label("Мортис") and test_label("Напарник"), "guest character retained")
		await click_text("Я готов")
		print("UI_GUEST_READY")
	await until(func() -> bool: return had_match and test_label("ВОЛНА  3 / 15"), "same wave in both HUDs")
	check(test_label("Тестовый ведущий") and test_label("Напарник"), "separate player portraits and names")
	check(test_label("Героев осталось: 8") and test_label("27 золота") and test_label("3 в бою · союзник 3"), "wave/HUD/stats values in visible labels")
	check(test_label("КОНЕЦ СВЕТА · нажмите T оба"), "cooperative charge visibly ready")
	if show_capture:
		capture("hud")
	send_key(KEY_TAB)
	await frames()
	check(test_label("Характеристики"), "TAB opens stats panel")
	send_key(KEY_TAB)
	await frames()
	check(not test_label("Характеристики"), "TAB closes stats panel")
	await until(func() -> bool: return test_label("Выберите одно улучшение"), "personal choice opened")
	var opponent := "Чужой талисман" if role == "host" else "Огненная руна"
	check(not test_label(opponent), "opponent's precise offer not shown")
	check(test_label("+15% к силе") and test_label("Связка: Союз"), "effective stat preview and synergy text")
	if show_capture:
		capture("draft")
	await click_text("Постройки [B]")
	check(test_label("Постройки") and test_label("Не хватает золота"), "shop explicitly marks disabled building during personal draft")
	check(find_button("Построить · 70").disabled, "unaffordable item cannot be selected")
	if role == "host":
		await click_text("Построить · 12")
		check(quoted, "native shop button submits precise visible quote")
	await click_text("К улучшениям")
	check(test_label("Выберите одно улучшение"), "returning from the shop does not consume a personal choice")
	send_key(KEY_2)
	await until(func() -> bool: return result_seen and test_label("Трон выстоял"), "both accepted choices and result table")
	check(test_label("Пройдено волн: 3 · Быстрый · 03:36") and test_label("93"), "final elapsed time and stats")
	if role == "host":
		await click_text("Вернуться в лобби")
	await until(func() -> bool: return test_label("Клятва у трона"), "rematch menu restored")
	check(test_label("Я готов", true), "rematch needs new ready")
	print("UI_PASS " + role)
	await get_tree().create_timer(.8).timeout
	get_tree().quit()


func _match(config: Dictionary) -> void:
	had_match = true
	started_at = Time.get_ticks_msec()
	check(config.players[1].boss == "mortis", "selected character reached authoritative config")
	if role == "host":
		_broadcast.call_deferred()


func _broadcast() -> void:
	await get_tree().create_timer(.17).timeout
	var players := {
		0: {"nickname": "Тестовый ведущий", "boss": "vulkan", "hp": 42.0, "max_hp": 120.0, "phase": 2, "minion_count": 3, "cooldown_seconds": {"q": 7.0}, "cooldowns": {"q": .61}, "stats": {"damage": 93,"kills": 6}},
		1: {"nickname": "Напарник", "boss": "mortis", "hp": 68, "max_hp": 101, "phase": 1, "minion_count": 3, "cooldown_seconds": {"q": 7.0}, "cooldowns": {"q": .61}, "stats": {"damage": 44,"kills": 2}},
	}
	var timeline := {"wave": 3, "max_waves": 15, "phase": "wave", "remaining": 8, "encounter_name": "Проверка королевства"}
	var combat := {"players": players, "destruction": 1.0, "pair_ready": true, "minion_counts": {0: 3, 1:3}}
	for _i in range(12):
		Lan.publish_snapshot({"waves": timeline, "combat": combat, "economy": {"gold": 27}})
		await get_tree().create_timer(.18).timeout
	timeline.phase = "break"
	timeline.seconds_left = 16.0
	Lan.publish_snapshot({"waves": timeline, "combat": combat, "economy": {"gold": 27, "buildings": [{"id": "tower", "name": "Башня", "description": "Защищает трон", "level": 0, "cost": 12,
	"available": true, "slot": -1}, {"id": "altar", "name": "Алтарь", "description": "Лечит союзников", "level": 0, "cost": 70, "available": false,
	"disabled_reason": "Не хватает золота", "slot": -1}]}})
	for seat in [0, 1]:
		var cards: Array[Dictionary] = []
		for i in range(3):
			var title := ("Огненная руна" if seat == 0 else "Чужой талисман") if i == 1 else "%d · Награда" % i
			cards.append({"id": "%d:%d" % [seat, i], "title": title, "description": "Через огонь и пепел", "rarity": "rare", "rarity_label": "Редкое",
				"effect_text": "+15% к силе", "new_resonances": [{"name": "Союз"}]})
		Lan.publish_offer(seat, {"offer_id": "offer%d" % seat, "wave": 3, "cards": cards})


func _purchase_quote(seat: int, kind: String, data: Dictionary) -> void:
	check(role == "host" and seat == 0 and kind == "build" and data == {"id":"tower","level":0,"cost":12}, "quoted level/cost visible to player")
	quoted = true


func _chosen(seat: int, offer_id: String, card_id: String) -> void:
	check(not picks.has(seat) and offer_id == "offer%d" % seat and card_id == "%d:1" % seat, "each keyboard choice reached the exact seat")
	picks[seat] = true
	if picks.size() == 2:
		_emit_result.call_deferred()


func _emit_result() -> void:
	await get_tree().create_timer(.25).timeout
	Lan.publish_match_end({"run_id": "test-run", "victory": true, "completed_waves": 3, "active_seconds": 216.0,
		"players": {0: {"damage": 93, "kills": 6, "nickname": "Тестовый ведущий"}, 1: {"damage": 44, "kills": 2, "nickname": "Напарник"}}})


func _results(_result: Dictionary) -> void:
	result_seen = true


func descendants(root: Node, kind: String) -> Array:
	var found: Array = []
	for c: Node in root.get_children():
		if c.is_class(kind) and c is Control and c.is_visible_in_tree():
			found.append(c)
		found.append_array(descendants(c, kind))
	return found


func take_label(text: String) -> Label:
	for candidate: Variant in descendants(self, "Label"):
		if candidate.text == text:
			return candidate
	return null


func test_label(text: String, button: bool = false) -> bool:
	return (find_button(text) != null) if button else (take_label(text) != null)


func find_button(text: String) -> Button:
	for candidate: Variant in descendants(self, "Button"):
		if candidate.text == text:
			return candidate
	return null


func click_text(text: String) -> void:
	var b := find_button(text)
	check(b != null, "visible button: " + text)
	if b:
		await click(b)


func click(b: Button) -> void:
	check(b.is_visible_in_tree() and not b.disabled, "clickable control: " + b.text)
	var host_scroll := b.find_parent("*") as Control
	while host_scroll and not host_scroll is ScrollContainer:
		host_scroll = host_scroll.get_parent_control()
	if host_scroll is ScrollContainer:
		host_scroll.ensure_control_visible(b)
	await frames()
	var p := b.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.global_position = p
	get_viewport().push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)
		await frames()


func option(node: OptionButton, wanted: String) -> void:
	for i in range(node.item_count):
		if str(node.get_item_metadata(i)) == wanted:
			node.select(i)
			node.item_selected.emit(i)
			return
	check(false, "could not find option " + wanted)


func send_key(code: int) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		get_viewport().push_input(key, true)


func frames() -> void:
	for _i in range(3):
		await get_tree().process_frame


func until(condition: Callable, hint: String, ms: int = 9500) -> void:
	var limit := Time.get_ticks_msec() + ms
	while not condition.call() and Time.get_ticks_msec() <= limit:
		await get_tree().create_timer(.06).timeout
	check(condition.call(), hint)


func capture(name: String) -> void:
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("user://" + role + "-" + name + ".png")


func check(ok: bool, hint: String) -> void:
	if not ok:
		printerr("UI TEST FAIL [", role, "]: ", hint)
		get_tree().quit(1)
