extends Control

signal preferences_changed(preferences: Dictionary)
signal exit_requested
signal ui_confirmed

const UiSkin := preload("res://ui/skin.gd")
const Emblem := preload("res://ui/emblem.gd")
const Regalia := preload("res://scripts/combat/local_regalia.gd")
const NAV_ANCHOR := &"menu_anchor"
const PREF_PATH := "user://boss_menu.cfg"
const CATALOG_PATH := "res://scripts/progression/boss_catalog.gd"
const PROFILE_PATH := "res://scripts/progression/profile_store.gd"
const ROOM_PACK_SHOP_PATH := "res://ui/lobby_pack_purchase.gd"
const FALLBACK := [
	{"id":"vulkan","name":"Вулкан","role":"Повелитель огня","description":"Раскалённый меч, лавовое кольцо и огненная волна.","element":"fire","color":"#ef936c","enabled":true,"starter":true},
	{"id":"mortis","name":"Мортис","role":"Король нежити","description":"Костяные снаряды, похищение жизни и армия прислужников.","element":"death","color":"#9cceaa","enabled":true,"starter":true},
	{"id":"gromm","name":"Громм","role":"Каменный титан","element":"stone","color":"#dbb48a","enabled":false},
	{"id":"zevron","name":"Зеврон","role":"Повелитель грозы","element":"lightning","color":"#82c4eb","enabled":false},
	{"id":"drakar","name":"Дракар","role":"Древний дракон","element":"dragon","color":"#ff9575","enabled":false},
	{"id":"glups","name":"Глупс","role":"Король слизи","element":"slime","color":"#abcf74","enabled":false},
]
const MODES := [
	["quick", "Быстрый · 15 волн"],
	["classic", "Классика · 30 волн (стандарт)"],
	["endless", "Бесконечный · без лимита"],
]
const ARENA_NAMES := {"citadel": "Вулканическая цитадель", "frostkeep": "Ледяная крепость", "sun_palace": "Дворец полудня", "sky_terrace":"Парящие сады", "astral_borough":"Звёздный квартал"}
const DIFFICULTIES := ["Лёгкая", "Нормальная", "Высокая", "Кошмарная"]
const KEYBOARD := "WASD движение · мышь камера · ЛКМ атака · ПКМ особая · Q E способности · R ульта · Shift рывок · Space прыжок · F взаимодействие · Tab характеристики · T совместная ульта"

var _page := "home"
var _scroller: ScrollContainer
var _body: VBoxContainer
var _content: VBoxContainer
var _message: Label
var _focus: Control
var _restored_focus := false
var _home_masthead: Control
var _home_status: Label
var _nick: LineEdit
var _address: LineEdit
var _join_status: Label
var _host_status: Label
var _setup_report_status := false
var _bind: OptionButton
var _match_mode: OptionButton
var _match_difficulty: OptionButton
var _arena_choice: OptionButton
var _daily_toggle: CheckButton
var _daily_hint: Label
var _leader_lobby: Button
var _check_ready: Button
var _release_seat: Button
var _lobby_caption: Label
var _room_guard: Dictionary = {}
var _seat_widgets: Array[Dictionary] = []
var _lobby_shop: Dictionary = {}
var _lobby_roster_version := 0
var _lobby_choice_serial := 0
var _responsive: Array[BoxContainer] = []
var _nick_value := "Босс"
var _boss_id := "vulkan"
var _address_value := ""
var _bind_value := ""
var _mode_value := "classic"
var _arena_value := "citadel"
var _difficulty_value := 2
var _lobby_data: Dictionary = {}
var _ready_feedback: Dictionary = {}
var _catalog: Script
var _room_pack_shop: Script
var _profile: Variant
var _profile_info: Dictionary = {}
var _career_filter := "all"
var _swap_pack: Dictionary = {}
var _pack_room := ""
var _room_pack_link: Dictionary = {}
var _room_receipt: Dictionary = {}
var _profile_feedback: Label
var _opening_hero := ""
var _settings: Dictionary = {"camera_sensitivity": 1.0, "master_volume": 0.8, "music_volume": 0.65, "effects_volume": 0.8,
	"shake": true, "reduced_motion": false, "damage_numbers": true, "quality": "balanced", "fullscreen": false, "regalia": "original"}
var _status_code := "offline"
var _status_message := ""
var _note := ""
var _setup_buttons: Array[Button] = []
var _external_audio_mix := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiSkin.palette()
	_catalog = load(CATALOG_PATH) if ResourceLoader.exists(CATALOG_PATH) else null
	_room_pack_shop = load(ROOM_PACK_SHOP_PATH) if ResourceLoader.exists(ROOM_PACK_SHOP_PATH) else null
	if not _profile and ResourceLoader.exists(PROFILE_PATH):
		_profile = load(PROFILE_PATH).new()
	_link_profile()
	_load_preferences()
	Lan.connection_status_changed.connect(_on_status)
	Lan.lobby_updated.connect(_on_lobby)
	Lan.match_started.connect(func(_config: Dictionary) -> void:
		_pack_room = ""
		_swap_pack.clear()
		_room_receipt.clear()
		set_menu_visible(false))
	Lan.room_closed.connect(_on_room_closed)
	Lan.lobby_returned.connect(func() -> void:
		set_menu_visible(true)
		_sync_lobby_profile()
		_show_page("lobby"))
	_create_shell()
	resized.connect(_fit)
	_show_page("home")
	_apply_preferences()


func set_menu_visible(enabled: bool) -> void:
	var needs_initial_focus := enabled and not visible
	visible = enabled
	if enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if needs_initial_focus and is_instance_valid(_focus):
			_grab_menu_focus.call_deferred()


## An installed game audio runtime owns its own buses, including its output gain.
## Set this before entering the tree so saved volume never also attenuates Master.
func set_external_audio_mix(enabled: bool) -> void:
	_external_audio_mix = enabled


func bind_profile(profile: RefCounted) -> void:
	if _profile == profile:
		return
	if _profile and _profile.changed.is_connected(_profile_changed):
		_profile.changed.disconnect(_profile_changed)
	_profile = profile
	if is_node_ready():
		_link_profile()
		if visible and _page in ["home", "heroes", "profile", "host"]:
			_show_page(_page)


func _link_profile() -> void:
	if _profile:
		_profile.load_from_disk()
		_profile_info = _profile.summary()
		if not _profile.changed.is_connected(_profile_changed):
			_profile.changed.connect(_profile_changed)
		_sync_lobby_profile()


func _sync_lobby_profile() -> void:
	var readable := str(_profile_info.get("read_error", "")).is_empty()
	if _profile and _profile.has_method("storage_readable"):
		readable = readable and bool(_profile.storage_readable())
	# A temporarily unreadable/future profile is not proof that an earned room
	# loadout or difficulty was revoked. Keep the last accepted room state.
	if not readable and Lan.local_seat() >= 0:
		return
	if _profile and _profile.has_method("draft_unlocks"):
		var packs: Array[String] = []
		if readable:
			packs.assign(_profile.draft_unlocks())
		var starts: Dictionary = _profile.opening_styles() if readable and _profile.has_method("opening_styles") else {}
		Lan.set_local_loadout(packs, starts)
	Lan.set_nightmare_unlocked(readable and bool(_profile_info.get("nightmare_unlocked", false)))
	Lan.set_endless_unlocked(readable and int(_profile_info.get("wins", 0)) > 0)


func preferences() -> Dictionary:
	var view := _settings.duplicate()
	view["regalia"] = Regalia.allowed(_profile_info, _settings.regalia)
	return view


func _create_shell() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	_scroller = ScrollContainer.new()
	_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroller.follow_focus = true
	_scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_scroller)
	var frame := CenterContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroller.add_child(frame)
	_body = UiSkin.column(10)
	frame.add_child(_body)


func _fit() -> void:
	if not is_instance_valid(_body):
		return
	_body.custom_minimum_size.x = clampf(size.x - 50.0, 310.0, 1140.0)
	for box in _responsive:
		if is_instance_valid(box):
			box.vertical = size.x < 855.0
	queue_redraw()


func _draw() -> void:
	# Translucent shadows make the menu readable over the actual 3D throne room.
	draw_rect(Rect2(Vector2.ZERO, size), Color("#100b1b45"))
	var edge := Vector2(size.x, 0)
	var shape := PackedVector2Array([Vector2.ZERO, Vector2(size.x * .84, 0), Vector2(size.x * .58, size.y), Vector2(0, size.y)])
	draw_polygon(shape, PackedColorArray([Color("#100b1be5"), Color("#100b1b08"), Color("#100b1b0b"), Color("#100b1bdc")]))
	draw_line(Vector2(0, 6), edge + Vector2(0, 6), Color("#d59c6a82"), 1.0, true)
	draw_line(Vector2(0, size.y - 6), size - Vector2(0, 6), Color("#d59c6a55"), 1.0, true)
	var corner := Color("#ca96733c")
	for x in [17.0, size.x - 17.0]:
		draw_line(Vector2(x, 7), Vector2(x, size.y - 7), corner, 1.0, true)


func _show_page(page: String, restore_key := "") -> void:
	if not is_instance_valid(_body):
		_page = page
		return
	_page = page
	if page not in ["packs", "swap"]:
		_pack_room = ""
	if page not in ["lobby", "packs", "swap"]:
		_room_receipt.clear()
	_room_pack_link.clear()
	_note = ""
	_focus = null
	_restored_focus = false
	_home_masthead = null
	_home_status = null
	_nick = null
	_address = null
	_join_status = null
	_host_status = null
	_setup_report_status = false
	_bind = null
	_lobby_caption = null
	_responsive.clear()
	_setup_buttons.clear()
	_seat_widgets.clear()
	_lobby_shop.clear()
	_match_mode = null
	_match_difficulty = null
	_arena_choice = null
	_daily_toggle = null
	_daily_hint = null
	_leader_lobby = null
	_check_ready = null
	_release_seat = null
	_room_guard.clear()
	for existing in _body.get_children():
		_body.remove_child(existing)
		existing.queue_free()
	var head := UiSkin.row(16)
	_body.add_child(head)
	head.add_child(UiSkin.tag("ТРОННЫЙ ЗАЛ", UiSkin.GOLD))
	UiSkin.flex(head)
	var build := UiSkin.label("BOSS BROTHERS   ·   LAN / UDP", 13, UiSkin.DIM)
	build.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(build)
	_content = UiSkin.column(11)
	_body.add_child(_content)
	_message = UiSkin.label("", 15, UiSkin.GOLD, true)
	_message.custom_minimum_size.y = 24.0
	_body.add_child(_message)
	match _page:
		"home": _home()
		"host": _setup(true)
		"join": _setup(false)
		"lobby": _lobby_page()
		"heroes": _heroes()
		"profile": _profile_page()
		"packs": _packs_page()
		"swap": _pack_swap_page()
		"career": _career_page()
		"openings": _openings_page()
		"settings": _settings_page()
		"help": _help_page()
	if _page == "lobby" and not _room_receipt.is_empty():
		if _room_receipt.room == str(_lobby_data.get("room_id", "")):
			show_recovered_reward(_room_receipt.reward, _room_receipt.retry)
		else:
			_room_receipt.clear()
	if not restore_key.is_empty():
		# Controls are rebuilt, so native NodePaths/old instances would be stale.
		# Look up a semantic target, never a button index or a translated caption.
		for node in _content.find_children("*", "Control", true, false):
			if node is Control and str(node.get_meta(NAV_ANCHOR, "")) == restore_key and node.is_visible_in_tree() and node.focus_mode != Control.FOCUS_NONE:
				if not node is BaseButton or not node.disabled:
					_focus = node
					_restored_focus = true
					break
	_fit()
	_update_message()
	_scroller.set_deferred("scroll_vertical", 0)
	if visible and is_instance_valid(_focus):
		_grab_menu_focus.call_deferred()


func _grab_menu_focus() -> void:
	var target := _focus
	if _page == "home" and not _restored_focus and size.x < 855.0 and is_instance_valid(_home_masthead):
		# On the stacked layout, focusing Play first can scroll the entire title
		# out of view on launch. Tab from the visible masthead still reaches Play.
		target = _home_masthead
		target.focus_mode = Control.FOCUS_ALL
	if not visible or not is_instance_valid(target) or not target.is_inside_tree() or not target.is_visible_in_tree():
		return
	target.grab_focus()
	# New forms can inherit the old scroll offset while their containers reflow.
	# Ensure only the still-focused control is shown; do not steal a later Tab.
	await get_tree().process_frame
	if visible and is_instance_valid(target) and target.is_inside_tree() and get_viewport().gui_get_focus_owner() == target:
		_scroller.ensure_control_visible(target)


func _page_link(title: String, page: String, primary := false) -> Button:
	var button := UiSkin.button(title, _show_page.bind(page), primary)
	button.set_meta(NAV_ANCHOR, "page:" + page)
	return button


func _back_to(page: String) -> void:
	# Only explicit Back/Escape restores the originating action. Server-forced
	# transitions retain their own fresh focus and visible connection notice.
	_show_page(page, "page:" + _page)


func _heading(title: String, description: String = "") -> void:
	var heading := UiSkin.title(title, 34)
	heading.focus_mode = Control.FOCUS_ALL
	_content.add_child(heading)
	if not is_instance_valid(_focus):
		_focus = heading
	if not description.is_empty():
		_content.add_child(UiSkin.label(description, 16, UiSkin.DIM, true))


func _home() -> void:
	var layout := _split()
	var heading := UiSkin.column(2)
	heading.size_flags_stretch_ratio = 1.28
	layout.add_child(heading)
	var crown := Emblem.new()
	crown.custom_minimum_size = Vector2(68, 68)
	crown.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	crown.ink = UiSkin.GOLD
	heading.add_child(crown)
	var game_title := UiSkin.outlined(UiSkin.title("BOSS\nBROTHERS", 61), 7)
	game_title.add_theme_constant_override("line_spacing", -6)
	_home_masthead = game_title
	heading.add_child(game_title)
	heading.add_child(UiSkin.outlined(UiSkin.title("Мы финальные боссы", 25), 5))
	_home_status = UiSkin.outlined(UiSkin.label("", 16, UiSkin.GOLD, true), 4)
	_home_status.hide()
	heading.add_child(_home_status)
	var lead := UiSkin.outlined(UiSkin.label("Соберите дуэт. Защитите трон.\nПусть герои сами о вас рассказывают.", 19, UiSkin.PAPER, true), 5)
	heading.add_child(lead)
	var nav := UiSkin.column(9)
	var card := UiSkin.card(nav, Color("#171325ed"), Color("#a47d65"), 19)
	layout.add_child(card)
	nav.add_child(UiSkin.label("НАЧАТЬ С НАПАРНИКОМ", 14, UiSkin.GOLD))
	_focus = _page_link("Создать сервер LAN", "host", true)
	_focus.custom_minimum_size.y = 53
	nav.add_child(_focus)
	nav.add_child(_page_link("Подключиться по IP", "join"))
	if Lan.can_reconnect():
		var resume := UiSkin.button("Переподключиться", _resume)
		resume.tooltip_text = Lan.reconnect_address()
		nav.add_child(resume)
	nav.add_child(HSeparator.new())
	nav.add_child(_page_link("Выбор персонажа", "heroes"))
	nav.add_child(_page_link("Постоянная прокачка", "profile"))
	var controls := UiSkin.row()
	nav.add_child(controls)
	controls.add_child(_page_link("Настройки", "settings"))
	controls.add_child(UiSkin.button("Выход", _quit_dialog))
	nav.add_child(_page_link("Как подключиться через Radmin VPN", "help"))


func _split() -> BoxContainer:
	var layout := BoxContainer.new()
	layout.add_theme_constant_override("separation", 19)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(layout)
	_responsive.append(layout)
	return layout


func _setup(host: bool) -> void:
	_heading("Создать сервер LAN" if host else "Подключиться по IP",
		"Подготовьте комнату: второй игрок войдёт по вашему адресу." if host else "Вставьте приглашение или введите IP ведущего из Radmin VPN.")
	var layout := _split()
	var form := UiSkin.column(8)
	var side := UiSkin.column(9)
	layout.add_child(UiSkin.card(form, Color("#171325f8"), Color("#826563")))
	layout.add_child(UiSkin.card(side, Color("#171325ea"), UiSkin.LINE))
	_nick = LineEdit.new()
	_nick.accessibility_name = "Ваш никнейм"
	_nick.placeholder_text = "Как вас увидит напарник"
	_nick.text = _nick_value
	_nick.max_length = 24
	_nick.custom_minimum_size.y = 43
	_nick.text_changed.connect(func(value: String) -> void:
		_nick_value = value
		_setup_edited())
	form.add_child(UiSkin.label("Никнейм", 15, UiSkin.GOLD))
	form.add_child(_nick)
	form.add_child(UiSkin.label("Ваш босс", 15, UiSkin.GOLD))
	var selector := _boss_picker(_boss_id)
	form.add_child(selector)
	selector.item_selected.connect(func(index: int) -> void:
		_boss_id = str(selector.get_item_metadata(index))
		_save_preferences())
	if host:
		var address_title := UiSkin.row()
		address_title.add_child(UiSkin.label("IP этой комнаты", 15, UiSkin.GOLD))
		UiSkin.flex(address_title)
		var refresh := UiSkin.button("Обновить", _refresh_addresses)
		refresh.size_flags_horizontal = Control.SIZE_SHRINK_END
		refresh.custom_minimum_size.y = 34
		address_title.add_child(refresh)
		form.add_child(address_title)
		_bind = OptionButton.new()
		_bind.accessibility_name = "IP этой комнаты"
		_bind.custom_minimum_size.y = 43
		form.add_child(_bind)
		_bind.item_selected.connect(func(index: int) -> void:
			_bind_value = str(_bind.get_item_metadata(index))
			_setup_edited())
		_refresh_addresses()
		_arena_choice = _arena_picker(_arena_value, true)
		form.add_child(_field("Арена", _arena_choice))
		_arena_choice.item_selected.connect(func(index: int) -> void: _arena_value = str(_arena_choice.get_item_metadata(index)))
		var environment := UiSkin.row()
		_match_mode = _mode_picker(_mode_value)
		_match_difficulty = _difficulty_picker(_difficulty_value)
		environment.add_child(_field("Режим", _match_mode))
		environment.add_child(_field("Сложность", _match_difficulty))
		form.add_child(environment)
		_match_mode.item_selected.connect(func(index: int) -> void: _mode_value = str(_match_mode.get_item_metadata(index)))
		_match_difficulty.item_selected.connect(func(index: int) -> void: _difficulty_value = index + 1)
		_host_status = UiSkin.label("", 15, UiSkin.DIM, true)
		_host_status.name = "HostAddressHint"
		_host_status.accessibility_live = AccessibilityServer.LIVE_POLITE
		form.add_child(_host_status)
		var run := UiSkin.button("Открыть комнату", _host, true)
		form.add_child(run)
		_focus = _nick
		side.add_child(UiSkin.tag("ВЕДУЩИЙ · 7777 / UDP", UiSkin.GOLD))
		side.add_child(UiSkin.title("Один запускает.\nДругой входит.", 25))
		side.add_child(UiSkin.label("Для игры на двух компьютерах сначала войдите в одну сеть Radmin VPN. Выберите IP из Radmin и передайте адрес из лобби.", 17, UiSkin.PAPER, true))
		side.add_child(UiSkin.label("Адрес 127.0.0.1 работает только на этом компьютере. Игра не меняет настройки сети или брандмауэра.", 15, UiSkin.DIM, true))
	else:
		_address = LineEdit.new()
		_address.accessibility_name = "IP ведущего"
		_address.placeholder_text = "Например, 26.17.42.51:7777"
		_address.custom_minimum_size.y = 45
		_address.max_length = 32
		_address.text = _address_value
		_address.text_changed.connect(func(value: String) -> void:
			_address_value = value
			_setup_edited())
		_address.text_submitted.connect(func(_value: String) -> void: _join())
		form.add_child(UiSkin.label("IP ведущего", 15, UiSkin.GOLD))
		var address_row := UiSkin.row(8)
		form.add_child(address_row)
		_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		address_row.add_child(_address)
		var paste := UiSkin.button("Вставить адрес", _paste_invite)
		paste.name = "PasteInvite"
		paste.tooltip_text = "Вставить IP и порт из буфера обмена. Подключение начнётся только после входа."
		paste.size_flags_horizontal = Control.SIZE_SHRINK_END
		address_row.add_child(paste)
		_setup_buttons.append(paste)
		# Keep transport feedback visible alongside the focused address even
		# when the side instructions and common footer are below the viewport.
		_join_status = UiSkin.label("", 15, UiSkin.DIM, true)
		_join_status.name = "JoinAddressHint"
		_join_status.accessibility_live = AccessibilityServer.LIVE_POLITE
		_join_status.custom_minimum_size.y = 40
		form.add_child(_join_status)
		var join := UiSkin.button("Войти в комнату", _join, true)
		form.add_child(join)
		_setup_buttons.append(join)
		if Lan.can_reconnect():
			var resume := UiSkin.button("Вернуться на прежнее место", _resume)
			form.add_child(resume)
			_setup_buttons.append(resume)
		_focus = _address
		side.add_child(UiSkin.tag("НАПАРНИК · 7777 / UDP", UiSkin.TEAL))
		side.add_child(UiSkin.title("Ваш компьютер\nне создаёт сервер.", 25))
		side.add_child(UiSkin.label("Откройте Radmin VPN и убедитесь, что ведущий виден в вашей сети. Затем начните игру по переданному им адресу.", 17, UiSkin.PAPER, true))
		side.add_child(UiSkin.label("Если порт не указан, используется 7777. Имя сайта или внешняя ссылка не подходят.", 15, UiSkin.DIM, true))
	var back := UiSkin.button("В главное меню", _cancel_setup)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _field(caption: String, field: Control) -> VBoxContainer:
	field.accessibility_name = caption
	var column := UiSkin.column(5)
	column.add_child(UiSkin.label(caption, 15, UiSkin.GOLD))
	column.add_child(field)
	return column


func _refresh_addresses() -> void:
	if not is_instance_valid(_bind):
		return
	var shortlist := Lan.local_addresses()
	var suggested := _bind_value if not _bind_value.is_empty() else Lan.recommended_bind()
	_bind.clear()
	_bind.add_item("Выберите локальный IP")
	_bind.set_item_metadata(0, "")
	_bind.select(0)
	for item: Dictionary in shortlist:
		_bind.add_item("%s · %s" % [item.ip, item.label])
		var index := _bind.item_count - 1
		_bind.set_item_metadata(index, item.ip)
		_bind.get_popup().set_item_tooltip(index, str(item.get("interface", "")))
		if str(item.ip) == suggested:
			_bind.select(index)
	_bind_value = str(_bind.get_selected_metadata())
	_setup_edited()


func _setup_edited() -> void:
	# A corrected field must replace the previous attempt's error. Do not mask a
	# real connection in progress with a local hint.
	if _status_code in ["connecting", "recovering"]:
		return
	_setup_report_status = false
	_note = ""
	_update_message()


func _paste_invite() -> void:
	if _page != "join" or _status_code in ["connecting", "recovering"] or not is_instance_valid(_address):
		return
	# Read the clipboard ONLY on the player's explicit button press, never on
	# focus, page entry or a frame tick. Never display or save arbitrary text.
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		_set_note("Буфер обмена недоступен. Введите IP ведущего в поле адреса.")
		return
	_fill_invite(DisplayServer.clipboard_get())


func _fill_invite(raw: String) -> void:
	if _page != "join" or _status_code in ["connecting", "recovering"] or not is_instance_valid(_address):
		return
	var endpoint := Lan.parse_endpoint(raw) if raw.length() <= 96 else {}
	if endpoint.is_empty():
		_set_note("В буфере нет адреса комнаты. Попросите ведущего нажать «Скопировать адрес» или введите IP вручную.")
		return
	_address_value = "%s:%d" % [endpoint.ip, endpoint.port]
	_address.text = _address_value
	_address.grab_focus()
	_address.caret_column = _address_value.length()
	_setup_edited()


func _setup_address_hint(host: bool) -> String:
	if host:
		match Lan.address_kind(_bind_value):
			"loopback": return "Этот адрес работает только на вашем компьютере. Для игры с другого ПК выберите IP из окна Radmin VPN или общей локальной сети."
			"radmin": return "Сверьте %s с IP в вашем Radmin VPN. После открытия комнаты её адрес можно скопировать в лобби." % _bind_value
			"local": return "Выбран IP локальной сети: %s. Если напарник в Radmin VPN, выберите IP из окна VPN." % _bind_value
		return "Выберите IP, который видит напарник. Если только что включили Radmin VPN, нажмите «Обновить»."
	if _address_value.strip_edges().is_empty():
		return "Попросите ведущего скопировать адрес из лобби, затем нажмите «Вставить адрес»."
	var endpoint := Lan.parse_endpoint(_address_value)
	if endpoint.is_empty():
		return "Нужен IPv4 из Radmin VPN или локальной сети, при необходимости с портом. Пример: 26.17.42.51:7777."
	var target := "%s:%d" % [endpoint.ip, endpoint.port]
	match Lan.address_kind(str(endpoint.ip)):
		"loopback": return "%s ведёт на этот же компьютер. Если ведущий на другом ПК, попросите его адрес Radmin или локальной сети." % target
		"radmin": return "%s · оба игрока должны быть в одной сети Radmin VPN. Для подключения нажмите «Войти в комнату»." % target
	return "%s · адрес локальной сети. Для подключения нажмите «Войти в комнату»." % target


func _host() -> void:
	_save_preferences()
	if _bind_value.is_empty():
		_set_note("Выберите локальный IP. Для Radmin сверьте адрес в окне VPN.")
		return
	Lan.start_host(_nick_value, _boss_id, _mode_value, _difficulty_value, _bind_value, Lan.PORT, _arena_value)


func _join() -> void:
	if Lan.status() in ["connecting", "recovering"]:
		return
	if Lan.status() == "unreachable" and Lan.local_seat() >= 0:
		Lan.leave()
		_show_page("join")
	_save_preferences()
	Lan.join_host(_address_value, _nick_value, _boss_id)


func _resume() -> void:
	if _page != "join":
		_show_page("join")
	Lan.reconnect_last()


func _cancel_setup() -> void:
	var source := _page
	if Lan.local_seat() >= 0:
		Lan.leave()
	_show_page("home", "page:" + source)


func _boss_picker(selected: String) -> OptionButton:
	var widget := OptionButton.new()
	widget.accessibility_name = "Ваш босс"
	widget.custom_minimum_size.y = 42
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry: Dictionary in _available():
		widget.add_item(str(entry.get("name", entry.id)))
		widget.set_item_metadata(widget.item_count - 1, entry.id)
		if entry.id == selected:
			widget.select(widget.item_count - 1)
	return widget


func _mode_picker(selected: String, govern: bool = true) -> OptionButton:
	var widget := OptionButton.new()
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	widget.custom_minimum_size.y = 42
	for item: Array in MODES:
		var disabled: bool = item[0] == "endless" and govern and int(_profile_info.get("wins", 0)) <= 0
		widget.add_item("Бесконечный · после победы" if disabled else item[1])
		widget.set_item_metadata(widget.item_count - 1, item[0])
		widget.set_item_disabled(widget.item_count - 1, disabled)
		if selected == item[0] and not disabled:
			widget.select(widget.item_count - 1)
	return widget


func _arena_picker(selected: String, govern: bool) -> OptionButton:
	var widget := OptionButton.new()
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	widget.custom_minimum_size.y = 42
	var allowed := Lan.available_arenas()
	for id in allowed:
		widget.add_item(str(ARENA_NAMES[id]))
		widget.set_item_metadata(widget.item_count - 1, id)
		if id == selected:
			widget.select(widget.item_count - 1)
	if not govern and ARENA_NAMES.has(selected) and not allowed.has(selected):
		widget.add_item(str(ARENA_NAMES[selected]) + " · нет в этой сборке")
		widget.set_item_metadata(widget.item_count - 1, selected)
		widget.select(widget.item_count - 1)
	widget.disabled = not govern or allowed.size() <= 1
	return widget


func _difficulty_picker(chosen: int, govern: bool = true) -> OptionButton:
	var widget := OptionButton.new()
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	widget.custom_minimum_size.y = 42
	for i in range(DIFFICULTIES.size()):
		widget.add_item("%d · %s" % [i + 1, DIFFICULTIES[i]])
	if govern and not _profile_info.get("nightmare_unlocked", false):
		widget.set_item_disabled(3, true)
		widget.set_item_text(3, "4 · Кошмарная (после победы)")
		chosen = mini(chosen, 3)
	widget.select(clampi(chosen - 1, 0, 3))
	return widget


func _lobby_page() -> void:
	if _lobby_data.is_empty():
		_lobby_data = Lan.lobby()
	_heading("Клятва у трона", "Оба игрока отмечают готовность. Забег запускает ведущий.")
	# Keep the existing actions, not duplicates: in a compact window neither
	# player should have to pass two character cards and the rules to say Ready.
	var foyer := UiSkin.column(6)
	var invitation_panel := UiSkin.card(foyer, Color("#171325f6"), Color("#8b705c"), 12, 4)
	invitation_panel.name = "LobbyActions"
	_content.add_child(invitation_panel)
	var seats := _split()
	for seat in [0, 1]:
		var card := _make_seat(seat)
		seats.add_child(card)
		if seat == Lan.local_seat() and _profile and _profile.has_method("replace_draft_pack"):
			_attach_room_packs(card.get_child(0) as VBoxContainer)
	var form := UiSkin.column(7)
	var panel := UiSkin.card(form, Color("#171325f6"), Color("#7c6067"), 13)
	_content.add_child(panel)
	form.add_child(UiSkin.label("ПРАВИЛА КОМНАТЫ · МЕНЯЕТ ВЕДУЩИЙ", 14, UiSkin.GOLD))
	var choices := UiSkin.row(12)
	form.add_child(choices)
	_match_mode = _mode_picker(str(_lobby_data.get("mode", _mode_value)), Lan.is_host())
	_match_difficulty = _difficulty_picker(int(_lobby_data.get("difficulty", _difficulty_value)), Lan.is_host())
	_match_mode.disabled = not Lan.is_host()
	_match_difficulty.disabled = not Lan.is_host()
	choices.add_child(_field("Режим", _match_mode))
	choices.add_child(_field("Сложность", _match_difficulty))
	_match_mode.item_selected.connect(func(index: int) -> void:
		_mode_value = str(_match_mode.get_item_metadata(index))
		if Lan.configure(_mode_value, _match_difficulty.selected + 1) == OK:
			_save_preferences())
	_match_difficulty.item_selected.connect(func(index: int) -> void:
		_difficulty_value = index + 1
		if Lan.configure(str(_match_mode.get_selected_metadata()), _difficulty_value) == OK:
			_save_preferences())
	_arena_choice = _arena_picker(str(_lobby_data.get("arena_id", "citadel")), Lan.is_host())
	form.add_child(_field("Арена", _arena_choice))
	_arena_choice.item_selected.connect(func(index: int) -> void:
		var id := str(_arena_choice.get_item_metadata(index))
		if Lan.configure_arena(id) == OK:
			_arena_value = id
			_save_preferences()
		else:
			_update_lobby()
			_set_note("Арена недоступна; готовность не изменилась."))
	var daily_row := UiSkin.row(9)
	form.add_child(daily_row)
	_daily_toggle = CheckButton.new()
	_daily_toggle.text = "Испытание дня"
	_daily_toggle.tooltip_text = "Одинаковые стартовые условия для текущей даты UTC; обычные правила и награды быстрого забега."
	_daily_toggle.toggled.connect(func(enabled: bool) -> void:
		if Lan.configure_daily(enabled) != OK:
			_update_lobby()
			_set_note("Испытание дня сейчас недоступно."))
	daily_row.add_child(_daily_toggle)
	_daily_hint = UiSkin.label("", 14, UiSkin.TEAL, true)
	_daily_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_daily_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	daily_row.add_child(_daily_hint)
	var address_row := UiSkin.row(10)
	foyer.add_child(address_row)
	var invitation := LineEdit.new()
	invitation.accessibility_name = "Адрес комнаты: IP и порт ведущего"
	invitation.text = str(_lobby_data.get("invite", ""))
	invitation.editable = false
	invitation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	invitation.custom_minimum_size.y = 39
	invitation.tooltip_text = "IP и порт ведущего"
	address_row.add_child(invitation)
	var copied := UiSkin.label("", 14, UiSkin.TEAL, true)
	copied.name = "CopyFeedback"
	copied.accessibility_live = AccessibilityServer.LIVE_POLITE
	copied.hide()
	foyer.add_child(copied)
	var clear_copy := Timer.new()
	clear_copy.one_shot = true
	clear_copy.wait_time = 4.0
	clear_copy.timeout.connect(copied.hide)
	foyer.add_child(clear_copy)
	var copy := UiSkin.button("Скопировать адрес" if Lan.is_host() else "Копировать IP", func() -> void:
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(invitation.text)
			copied.text = "Адрес скопирован: " + invitation.text
		else:
			invitation.grab_focus()
			invitation.select_all()
			copied.text = "Буфер обмена недоступен. Передайте этот адрес: " + invitation.text
		copied.show()
		clear_copy.start())
	copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	address_row.add_child(copy)
	_lobby_caption = UiSkin.label("", 15, UiSkin.DIM, true)
	_lobby_caption.accessibility_live = AccessibilityServer.LIVE_POLITE
	foyer.add_child(_lobby_caption)
	var actions := UiSkin.row()
	foyer.add_child(actions)
	_check_ready = UiSkin.button("Я готов", _toggle_ready, true)
	actions.add_child(_check_ready)
	if Lan.is_host():
		_leader_lobby = UiSkin.button("Начать забег", _start, true)
		actions.add_child(_leader_lobby)
		_release_seat = UiSkin.button("Освободить место", _arm_room_action.bind("release"))
		_release_seat.tooltip_text = "Сбросить бронь отключившегося напарника до начала забега."
		foyer.add_child(_release_seat)
	var leave := UiSkin.button("Выйти из комнаты", _leave_room)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_END
	actions.add_child(leave)
	if Lan.is_host():
		_create_room_guard(foyer, actions, leave)
	_update_lobby()


func show_recovered_reward(reward: Dictionary, retry: Callable) -> void:
	var room := str(_lobby_data.get("room_id", ""))
	if room.is_empty() or (_page != "lobby" and (_pack_room != room or _page not in ["packs", "swap"])):
		return
	var issue := str(reward.get("error", ""))
	var credited := bool(reward.get("ok", false))
	var retryable := issue in ["profile_busy", "profile_unreadable", "write_failed"]
	# Browsing local packs doesn't discard a missed/unsaved end-of-run notice.
	# Cache display fields only, never the wallet history or full profile view.
	if credited or retryable or issue in ["unsupported_profile", "receipt_history_full"]:
		_room_receipt = {"room":room, "reward":{"ok":credited, "error":issue, "crystals":int(reward.get("crystals",0)), "xp":int(reward.get("xp",0))}, "retry":retry if retryable else Callable()}
	else:
		_room_receipt.clear()
	if _page != "lobby" or not is_instance_valid(_content):
		return
	var old := _content.get_node_or_null("RecoveredRunReward")
	var focus_owner := get_viewport().gui_get_focus_owner()
	var replacing_focus := is_instance_valid(old) and is_instance_valid(focus_owner) and old.is_ancestor_of(focus_owner)
	if old:
		_content.remove_child(old)
		old.queue_free()
	if not credited and not retryable and issue not in ["unsupported_profile", "receipt_history_full"]:
		return # A previously banked run or a zero-wave loss is not a new award.
	var band := UiSkin.column(4)
	band.name = "RecoveredRunReward"
	var note := "Награда за прошлый забег сохранена: +%d крист. · +%d опыта" % [
		int(reward.get("crystals", 0)), int(reward.get("xp", 0))] if credited else "Награда за прошлый забег ещё не записана. Проверьте доступ к профилю и повторите сохранение."
	if issue == "unsupported_profile":
		note = "Награда за прошлый забег не записана: эта сборка не поддерживает версию профиля."
	elif issue == "receipt_history_full":
		note = "Награда за прошлый забег не записана: история наград заполнена."
	var notice := UiSkin.label(note, 15, UiSkin.TEAL if credited else UiSkin.GOLD, true)
	band.add_child(notice)
	var focus_target: Control = notice
	if retryable and retry.is_valid():
		var button := UiSkin.button("Повторить сохранение", retry)
		band.add_child(button)
		focus_target = button
	_content.add_child(band)
	_content.move_child(band, 1)
	if replacing_focus:
		# A retry rebuilt its own button. Keep keyboard focus here, not on Ready.
		focus_target.focus_mode = Control.FOCUS_ALL
		focus_target.grab_focus()



func _make_seat(seat: int) -> PanelContainer:
	var body := UiSkin.column(8)
	var heading := UiSkin.row()
	body.add_child(heading)
	var who := "ВЕДУЩИЙ" if seat == 0 else "НАПАРНИК"
	if Lan.local_seat() == seat:
		who += " · ВЫ"
	heading.add_child(UiSkin.label(who, 14, UiSkin.GOLD if seat == 0 else UiSkin.TEAL))
	UiSkin.flex(heading)
	var ping := UiSkin.label("—", 14, UiSkin.DIM)
	heading.add_child(ping)
	var occupant := UiSkin.row(13)
	body.add_child(occupant)
	var portrait := Emblem.new()
	portrait.custom_minimum_size = Vector2(64, 64)
	occupant.add_child(portrait)
	var names := UiSkin.column(2)
	occupant.add_child(names)
	var nickname := UiSkin.title("Свободное место", 22)
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(nickname)
	var identity := UiSkin.label("", 15, UiSkin.DIM)
	names.add_child(identity)
	var status := UiSkin.label("", 15, UiSkin.PAPER)
	body.add_child(status)
	var selector: OptionButton
	var opening: OptionButton
	if seat == Lan.local_seat():
		selector = _boss_picker(_boss_id)
		selector.fit_to_longest_item = false
		body.add_child(selector)
		selector.item_selected.connect(func(index: int) -> void: _lobby_boss(str(selector.get_item_metadata(index))))
		if _profile and _profile.has_method("purchase"):
			var details := UiSkin.column(4)
			details.hide()
			body.add_child(details)
			var caption := UiSkin.label("", 14, UiSkin.PAPER, true)
			details.add_child(caption)
			var actions := HFlowContainer.new()
			details.add_child(actions)
			var buy := UiSkin.button("Открыть и выбрать", _confirm_lobby_hero, true)
			actions.add_child(buy)
			var cancel := UiSkin.button("Отмена", _cancel_lobby_hero)
			actions.add_child(cancel)
			var feedback := UiSkin.label("", 14, UiSkin.TEAL, true)
			feedback.hide()
			body.add_child(feedback)
			_lobby_shop = {"picker":selector,"details":details,"caption":caption,"buy":buy,"cancel":cancel,"feedback":feedback,"id":"","room":"","cost":0,"balance":0,"pending":""}
		if _profile and _profile.has_method("set_opening_style"):
			opening = OptionButton.new()
			opening.fit_to_longest_item = false
			opening.custom_minimum_size.y = 36
			opening.hide()
			body.add_child(opening)
			opening.item_selected.connect(_lobby_opening_chosen.bind(opening))
	_seat_widgets.append({"ping": ping, "nickname": nickname, "identity": identity, "status": status, "selector": selector, "opening": opening, "portrait": portrait})
	return UiSkin.card(body, Color("#1b1629f5"), Color("#71566b") if seat == 1 else Color("#957458"), 14)


func _lobby_boss(boss: String) -> void:
	if not _lobby_can_choose():
		_update_lobby()
		return
	if boss.begins_with("hero."):
		_quote_lobby_hero(boss)
		return
	_cancel_lobby_hero(false)
	if _lobby_shop.is_empty():
		if Lan.set_identity(_nick_value, boss):
			_boss_id = boss
			_save_preferences()
		return
	_lobby_choice_serial += 1
	_lobby_shop.pending = boss
	_send_lobby_hero(boss, str(Lan.lobby().get("room_id", "")), _lobby_choice_serial, 0)


# A successful local send is not the host accepting a different hero. A quick
# ready/unready or another control input can briefly rate-limit the guest's
# request. Retry only this identity, never the purchase, and never in a new room.
func _send_lobby_hero(boss: String, room_id: String, serial: int, attempt: int) -> void:
	if _page != "lobby" or _lobby_shop.is_empty() or serial != _lobby_choice_serial or _lobby_shop.pending != boss:
		return
	var room := Lan.lobby()
	var me: Dictionary = room.get("players", {}).get(Lan.local_seat(), {})
	if room.get("room_id", "") != room_id or room.get("running", false) or room.get("finished", false) or not me.get("connected", false) or me.get("ready", false):
		_lobby_shop.pending = ""
		_update_lobby()
		return
	if me.get("boss", "") == boss:
		_update_lobby()
		return
	if attempt >= 4 or not Lan.set_identity(_nick_value, boss):
		_lobby_shop.pending = ""
		_lobby_shop.feedback.text += "\nКомната не подтвердила выбор босса. Можно выбрать его снова."
		_lobby_shop.feedback.show()
		_update_lobby()
		return
	_update_lobby()
	if _lobby_shop.get("pending", "") == boss:
		get_tree().create_timer(0.65 + 0.35 * attempt).timeout.connect(_send_lobby_hero.bind(boss, room_id, serial, attempt + 1), CONNECT_ONE_SHOT)


func _lobby_can_choose() -> bool:
	var room := Lan.lobby()
	var me: Dictionary = room.get("players", {}).get(Lan.local_seat(), {})
	return _page == "lobby" and visible and str(_lobby_shop.get("pending", "")).is_empty() and not room.get("running", false) and not room.get("finished", false) and me.get("connected", false) and not me.get("ready", false)


# The first win already pays for a different full kit. Keep that real choice
# here with the partner, rather than asking either player to close the room.
func _lobby_roster(picker: OptionButton) -> void:
	if _lobby_shop.is_empty() or picker.get_meta("roster_version", -1) == _lobby_roster_version:
		return
	picker.set_meta("roster_version", _lobby_roster_version)
	picker.clear()
	for hero: Dictionary in _available():
		picker.add_item(str(hero.name))
		picker.set_item_metadata(picker.item_count - 1, str(hero.id))
	if not str(_profile_info.get("read_error", "")).is_empty():
		return
	var first := true
	for item: Dictionary in _profile_info.get("catalog", []):
		if item.get("category") != "hero" or not item.get("can_purchase", false):
			continue
		if first:
			picker.get_popup().add_separator("Можно открыть навсегда")
			first = false
		picker.add_item("Открыть: %s · %d крист." % [item.name, item.cost])
		picker.set_item_metadata(picker.item_count - 1, str(item.id))
		picker.get_popup().set_item_tooltip(picker.item_count - 1, str(item.description))


func _quote_lobby_hero(id: String) -> void:
	if _lobby_shop.is_empty() or not _lobby_can_choose():
		return
	# Highlight the owned, active hero until the player explicitly confirms.
	_update_lobby()
	for item: Dictionary in _profile_info.get("catalog", []):
		if item.get("id") == id and item.category == "hero" and item.get("can_purchase",false):
			_lobby_shop.id = id
			_lobby_shop.cost = int(item.cost)
			_lobby_shop.balance = int(_profile_info.crystals)
			_lobby_shop.room = str(Lan.lobby().get("room_id", ""))
			_lobby_shop.feedback.hide()
			_lobby_shop.caption.text = "%s. %s\n%d крист. из ваших %d. Останется %d." % [item.name, item.description, item.cost, _profile_info.crystals, int(_profile_info.crystals) - int(item.cost)]
			_lobby_shop.details.show()
			# Safe first keyboard action: accidental double-accept never spends.
			_lobby_shop.cancel.grab_focus()
			return


func _cancel_lobby_hero(focus_picker := true) -> void:
	if _lobby_shop.is_empty():
		return
	_lobby_shop.id = ""
	_lobby_shop.details.hide()
	if focus_picker and is_instance_valid(_lobby_shop.picker) and _lobby_shop.picker.is_visible_in_tree() and not _lobby_shop.picker.disabled:
		_lobby_shop.picker.grab_focus()


func _confirm_lobby_hero() -> void:
	if _lobby_shop.is_empty() or not _lobby_can_choose() or not _lobby_shop.details.visible or _lobby_shop.id == "" or str(Lan.lobby().get("room_id", "")) != str(_lobby_shop.room):
		_cancel_lobby_hero(false)
		return
	var id := str(_lobby_shop.id)
	var quoted := int(_lobby_shop.cost)
	var balance := int(_lobby_shop.balance)
	_cancel_lobby_hero(false)
	for item: Dictionary in _profile_info.get("catalog", []):
		if item.get("id") != id or item.get("category") != "hero" or int(item.get("cost",-1)) != quoted or not item.get("can_purchase",false):
			continue
		var receipt: Dictionary = _profile.purchase(id, balance)
		if not receipt.get("ok",false):
			# Another running copy may have changed the wallet since the quote.
			var refreshed: Dictionary = _profile.load_from_disk()
			if str(refreshed.get("read_error", "")).is_empty():
				_profile_changed(refreshed)
				_lobby_shop.feedback.text = "Баланс изменился. Откройте предложение ещё раз; кристаллы не списаны." if receipt.get("error") == "stale_quote" else "Покупка не состоялась. Ваш босс не изменён."
			else:
				_lobby_shop.feedback.text = "Не удалось прочитать профиль. Покупки не было; босс и настройки комнаты не изменены."
			_lobby_shop.feedback.show()
			return
		_lobby_boss(str(item.target))
		var note := "Открыто: %s. Осталось %d крист." % [receipt.name, receipt.profile.crystals]
		for badge: Dictionary in receipt.get("new_achievements", []):
			note += " Достижение: %s." % badge.name
		_lobby_shop.feedback.text = note
		_lobby_shop.feedback.show()
		_lobby_shop.picker.grab_focus()
		return


## In a rematch neither player should need to abandon the room to use a move
## just earned. Rebuild only on a real option-list change, not on ping updates
## while a player is reading the dropdown.
func _lobby_opening_options(picker: OptionButton, hero: String, ready: bool, daily: bool) -> void:
	var record: Dictionary = _profile_info.get("mastery", {}).get(hero, {})
	var earned: Array = (record.get("openings", []) as Array).filter(func(choice: Dictionary) -> bool: return bool(choice.get("available", false)))
	picker.visible = not earned.is_empty()
	if not picker.visible:
		return
	var ids: Array = earned.map(func(choice: Dictionary) -> String: return str(choice.id))
	var signature := hero + ":" + ",".join(ids)
	if picker.get_meta("opening_list", "") != signature:
		picker.set_meta("opening_list", signature)
		picker.set_meta("opening_hero", hero)
		picker.clear()
		picker.add_item("Старт: обычный набор")
		picker.set_item_metadata(0, "")
		for choice: Dictionary in earned:
			picker.add_item("Старт: %s · %s" % [choice.key, choice.name])
			picker.set_item_metadata(picker.item_count - 1, str(choice.id))
			picker.get_popup().set_item_tooltip(picker.item_count - 1, str(choice.description))
	picker.disabled = ready or daily
	picker.tooltip_text = "В испытании дня старт всегда обычный." if daily else (
		"Снимите готовность, чтобы изменить личный стартовый приём." if ready else "Выберите одну замену с первой волны этого забега.")
	_select_metadata(picker, "" if daily else str(record.get("opening_style", "")))


func _lobby_opening_chosen(index: int, picker: OptionButton) -> void:
	var me: Dictionary = Lan.lobby().get("players", {}).get(Lan.local_seat(), {})
	var hero := str(me.get("boss", ""))
	if _page != "lobby" or not is_instance_valid(picker) or picker.disabled or index < 0 or index >= picker.item_count or hero != str(picker.get_meta("opening_hero", "")) or not bool(me.get("connected", false)) or bool(me.get("ready", false)) or bool(_lobby_data.get("daily", false)):
		_update_lobby()
		return
	var selection := str(picker.get_item_metadata(index))
	var result: Dictionary = _profile.set_opening_style(hero, selection)
	if not bool(result.get("ok", false)):
		_set_note("Стартовый приём не сохранён. Предыдущий выбор не изменился.")
	_update_lobby()


func _update_lobby() -> void:
	if not is_instance_valid(_check_ready) or _lobby_data.is_empty() or _seat_widgets.size() != 2:
		return
	var players: Dictionary = _lobby_data.get("players", {})
	var waiting_hero := str(_lobby_shop.get("pending", ""))
	if not waiting_hero.is_empty() and str(players.get(Lan.local_seat(), {}).get("boss", "")) == waiting_hero:
		_boss_id = waiting_hero
		_lobby_shop.pending = ""
		waiting_hero = ""
		_save_preferences()
	for seat in [0, 1]:
		var player: Dictionary = players.get(seat, {})
		var widgets: Dictionary = _seat_widgets[seat]
		var info := _lookup(str(player.get("boss", "")))
		var connected := bool(player.get("connected", false))
		var ready := connected and bool(player.get("ready", false))
		var ping := int(player.get("ping_ms", -1))
		widgets.nickname.text = str(player.get("nickname", "Свободное место"))
		widgets.identity.text = str(info.get("name", "Ждём второго игрока"))
		widgets.portrait.show_boss(info)
		widgets.ping.text = ("%d мс" % ping) if ping >= 0 and connected else "—"
		widgets.status.text = "Готов" if ready else ("Выбирает босса" if connected else ("Место зарезервировано" if not player.is_empty() else "Не подключён"))
		widgets.status.add_theme_color_override("font_color", UiSkin.TEAL if ready else UiSkin.DIM)
		if is_instance_valid(widgets.selector):
			_lobby_roster(widgets.selector)
			widgets.selector.disabled = ready or not connected or not waiting_hero.is_empty()
			if widgets.selector.disabled:
				_cancel_lobby_hero(false)
			_select_metadata(widgets.selector, str(player.get("boss", "")))
		if is_instance_valid(widgets.get("opening")):
			_lobby_opening_options(widgets.opening, str(player.get("boss", "")), ready or not connected or not waiting_hero.is_empty(), bool(_lobby_data.get("daily", false)))
		elif not str(player.get("opening_style", "")).is_empty() and _catalog and _catalog.has_method("mastery_openings"):
			for option: Dictionary in _catalog.mastery_openings(str(player.get("boss", ""))):
				if option.id == player.opening_style:
					widgets.identity.text += " · " + str(option.name)
					break
	_select_metadata(_match_mode, str(_lobby_data.get("mode", "")))
	_match_difficulty.select(clampi(int(_lobby_data.get("difficulty", 2)) - 1, 0, 3))
	var daily := bool(_lobby_data.get("daily", false))
	_match_mode.disabled = daily or not Lan.is_host()
	_match_difficulty.disabled = daily or not Lan.is_host()
	if is_instance_valid(_arena_choice):
		_select_metadata(_arena_choice, str(_lobby_data.get("arena_id", "citadel")))
		_arena_choice.disabled = daily or not Lan.is_host() or Lan.available_arenas().size() <= 1
	if is_instance_valid(_daily_toggle):
		_daily_toggle.set_pressed_no_signal(daily)
		_daily_toggle.disabled = not Lan.is_host()
		_daily_toggle.visible = Lan.is_host() or daily
		_daily_hint.text = "%s UTC · 15 волн · нормальная · Вулканическая цитадель" % str(_lobby_data.get("challenge_day", "")) if daily else ""
		_daily_hint.visible = daily
	var me: Dictionary = players.get(Lan.local_seat(), {})
	var guest: Dictionary = players.get(1, {})
	var paired := bool(guest.get("connected", false))
	var ready_count := int(bool(players.get(0, {}).get("ready", false))) + int(bool(guest.get("ready", false)))
	var own_record: Dictionary = _profile_info.get("mastery", {}).get(str(me.get("boss", "")), {})
	var synchronizing := not daily and bool(me.get("connected", false)) and str(own_record.get("opening_style", "")) != str(me.get("opening_style", ""))
	_check_ready.disabled = not me.get("connected", false) or Lan.status() == "recovering" or synchronizing or not waiting_hero.is_empty()
	_check_ready.text = "Согласуем босса…" if not waiting_hero.is_empty() else ("Согласуем приём…" if synchronizing else ("Снять готовность" if me.get("ready", false) else "Я готов"))
	if is_instance_valid(_leader_lobby):
		_leader_lobby.disabled = not paired or ready_count < 2
	if is_instance_valid(_release_seat):
		_release_seat.visible = not paired and not guest.is_empty()
	# Cached rows still describe the previous handshake while a guest recovers.
	# Never tell them to Ready on that disconnected seat or invite a stranger
	# into a host seat that is actually reserved for the original participant.
	if not Lan.is_host() and Lan.status() == "recovering":
		_lobby_caption.text = "Связь потеряна. Возвращаем вас в прежнюю комнату. Отметьте готовность после подключения."
	elif not paired and not guest.is_empty():
		_lobby_caption.text = "Место сохранено за «%s». Дождитесь переподключения. Для другого игрока сначала нажмите «Освободить место»." % str(guest.get("nickname", "напарником"))
	elif not paired:
		var loop := str(_lobby_data.get("invite", "")).begins_with("127.")
		_lobby_caption.text = "Комната открыта только на этом компьютере. Для другого ПК переоткройте её с адресом Radmin или локальной сети." if loop else "Пришлите адрес напарнику. Оба должны быть в одной локальной сети или сети Radmin VPN."
	elif ready_count < 2:
		var step := "Вы готовы. Ждём отметку второго игрока." if bool(me.get("ready", false)) else ("Второй игрок готов. Нажмите «Я готов»." if ready_count == 1 else "Выберите босса и нажмите «Я готов».")
		_lobby_caption.text = "Готовность: %d из 2. %s" % [ready_count, step]
	else:
		_lobby_caption.text = "Готовность: 2 из 2. " + ("Нажмите «Начать забег»." if Lan.is_host() else "Ожидаем ведущего.")
	_sync_room_guard()
	_sync_room_pack_link()


func _select_metadata(option: OptionButton, value: String) -> void:
	for index in range(option.item_count):
		if str(option.get_item_metadata(index)) == value and index != option.selected:
			option.select(index)
			return


func _toggle_ready() -> void:
	var mine: Dictionary = _lobby_data.get("players", {}).get(Lan.local_seat(), {})
	var wanted := not bool(mine.get("ready", false))
	# Capture the intent first: a host receives its own accepted state synchronously.
	_ready_feedback = {"wanted": wanted, "room_id": _lobby_data.get("room_id"),
		"revision": _lobby_data.get("revision"), "until": Time.get_ticks_msec() + 3000}
	if not Lan.set_ready(wanted):
		_ready_feedback.clear()
		_set_note("Пока нет соединения с комнатой.")
	_sync_room_pack_link()


func _ready_feedback_received(data: Dictionary, mine: Dictionary) -> void:
	if _ready_feedback.is_empty():
		return
	if (Time.get_ticks_msec() >= int(_ready_feedback.until)
			or data.get("room_id") != _ready_feedback.room_id or data.get("revision") != _ready_feedback.revision
			or data.get("running", false) or data.get("finished", false)):
		_ready_feedback.clear()
		return
	if mine.get("connected", false) and bool(mine.get("ready", false)) == _ready_feedback.wanted:
		_ready_feedback.clear()
		ui_confirmed.emit()


func _start() -> void:
	if not Lan.request_start():
		_set_note("Нужны два игрока и две отметки готовности.")


func _create_room_guard(foyer: VBoxContainer, actions: HBoxContainer, leave: Button) -> void:
	var sheet := UiSkin.column(6)
	sheet.name = "RoomConfirmation"
	var notice := UiSkin.label("", 15, UiSkin.GOLD, true)
	sheet.add_child(notice)
	var row := UiSkin.row(8)
	sheet.add_child(row)
	var keep := UiSkin.button("Остаться в комнате", _cancel_room_action, true)
	var confirm := UiSkin.button("Подтвердить", _confirm_room_action)
	row.add_child(keep)
	row.add_child(confirm)
	foyer.add_child(sheet)
	sheet.hide()
	_room_guard = {"sheet":sheet, "notice":notice, "keep":keep, "confirm":confirm, "actions":actions, "leave":leave, "intent":{}}


func _arm_room_action(kind: String) -> void:
	if _page != "lobby" or _room_guard.is_empty() or not Lan.is_host() or not _room_guard.intent.is_empty():
		return
	var room := Lan.lobby()
	var guest: Dictionary = room.get("players", {}).get(1, {})
	var connected := bool(guest.get("connected", false))
	if guest.is_empty() or room.get("running", false) or room.get("finished", false) or (kind == "release" and connected) or not kind in ["release", "leave"]:
		return
	_room_guard.intent = {"kind":kind, "room":str(room.get("room_id", "")), "guest":str(guest.get("nickname", "")), "connected":connected}
	if kind == "release":
		_room_guard.notice.text = "Освободить место игрока «%s»? Комната перестанет удерживать место за прежним напарником." % str(guest.get("nickname", ""))
		_room_guard.keep.text = "Сохранить место"
		_room_guard.confirm.text = "Сбросить бронь"
	else:
		_room_guard.notice.text = "Вы ведущий. Если закрыть комнату, напарнику понадобится новое приглашение."
		_room_guard.keep.text = "Остаться в комнате"
		_room_guard.confirm.text = "Закрыть комнату"
	_room_guard.actions.hide()
	_release_seat.hide()
	_room_guard.sheet.show()
	_room_guard.keep.grab_focus()


func _room_intent_valid() -> bool:
	if _page != "lobby" or _room_guard.is_empty() or _room_guard.intent.is_empty() or not Lan.is_host():
		return false
	var expected: Dictionary = _room_guard.intent
	var room := Lan.lobby()
	var guest: Dictionary = room.get("players", {}).get(1, {})
	return not guest.is_empty() and not room.get("running", false) and not room.get("finished", false) and str(room.get("room_id", "")) == expected.room and str(guest.get("nickname", "")) == expected.guest and bool(guest.get("connected", false)) == expected.connected


func _sync_room_guard() -> void:
	if _room_guard.is_empty() or _room_guard.intent.is_empty():
		return
	if _room_intent_valid():
		_release_seat.hide() # Periodic lobby updates must not unhide a second action.
		return
	var owner := get_viewport().gui_get_focus_owner()
	_cancel_room_action(is_instance_valid(owner) and _room_guard.sheet.is_ancestor_of(owner))


func _cancel_room_action(restore_focus := true) -> void:
	if _room_guard.is_empty() or _room_guard.intent.is_empty():
		return
	var origin: Button = _release_seat if _room_guard.intent.kind == "release" else _room_guard.leave
	_room_guard.intent = {}
	_room_guard.sheet.hide()
	_room_guard.actions.show()
	var guest: Dictionary = Lan.lobby().get("players", {}).get(1, {})
	_release_seat.visible = not guest.is_empty() and not bool(guest.get("connected", false))
	if restore_focus:
		if is_instance_valid(origin) and origin.is_visible_in_tree() and not origin.disabled:
			origin.grab_focus()
		elif is_instance_valid(_focus):
			_focus.grab_focus() # The original reserve button vanished; never pick Start.


func _confirm_room_action() -> void:
	if not _room_intent_valid():
		_cancel_room_action()
		return
	var kind := str(_room_guard.intent.kind)
	_cancel_room_action(false)
	if kind == "release":
		if Lan.release_disconnected_guest() and _focus:
			_focus.grab_focus()
	else:
		_leave_now()


func _leave_room() -> void:
	if Lan.is_host() and not (Lan.lobby().get("players", {}).get(1, {}) as Dictionary).is_empty():
		_arm_room_action("leave")
	else:
		_leave_now()


func _leave_now() -> void:
	Lan.leave()
	if _page == "lobby":
		_show_page("home")


func _on_lobby(data: Dictionary) -> void:
	_lobby_data = data
	var me: Dictionary = data.get("players", {}).get(Lan.local_seat(), {})
	_ready_feedback_received(data, me)
	if data.get("running", false) or data.get("finished", false):
		return
	if not me.is_empty():
		_nick_value = str(me.get("nickname", _nick_value))
		_boss_id = str(me.get("boss", _boss_id))
	if not _pack_room.is_empty() and _page in ["packs", "swap"] and _pack_room == str(data.get("room_id", "")) and _room_packs_openable(data):
		return # Ordinary ping/partner Ready updates do not dismiss a private loadout view.
	if _page != "lobby":
		_show_page("lobby")
	else:
		_update_lobby()


func _on_status(code: String, detail: String) -> void:
	_status_code = code
	_status_message = detail
	if not _pack_room.is_empty() and _page in ["packs", "swap"] and code in ["recovering", "unreachable"]:
		_show_page("lobby")
	if code == "unreachable" and _page == "lobby":
		_show_page("join")
	if _page in ["host", "join"]:
		_setup_report_status = true
		_note = ""
	if _page == "join":
		var editable := not code in ["connecting", "recovering"]
		if is_instance_valid(_address):
			_address.editable = editable
		if is_instance_valid(_nick):
			_nick.editable = editable
	for button in _setup_buttons:
		if is_instance_valid(button):
			button.disabled = code in ["connecting", "recovering"]
	if _page == "lobby":
		_update_lobby()
	_update_message()


func _on_room_closed(detail: String) -> void:
	_lobby_data = {}
	_ready_feedback.clear()
	if visible and _page in ["host", "join"] and not detail.is_empty():
		_update_message()
		return
	set_menu_visible(true)
	_show_page("home")
	_update_message()


func _set_note(value: String) -> void:
	_note = value
	_update_message()


func _update_message() -> void:
	if not is_instance_valid(_message):
		return
	var is_error := _status_code in ["error", "rejected", "unreachable", "closed"]
	var text := _note if not _note.is_empty() else _status_message
	var ink := UiSkin.CINDER if is_error else UiSkin.GOLD
	# The compact home page opens on the masthead, so a final room notice
	# must not be hidden below the navigation at the bottom of the scroller.
	var show_home_status := is_instance_valid(_home_status) and _status_code == "closed" and not text.is_empty()
	if is_instance_valid(_home_status):
		_home_status.text = text if show_home_status else ""
		_home_status.visible = show_home_status
	var setup_label := _host_status if is_instance_valid(_host_status) else _join_status
	if is_instance_valid(setup_label):
		var feedback := _note if not _note.is_empty() else (_status_message if _setup_report_status else "")
		setup_label.text = _setup_address_hint(_page == "host") if feedback.is_empty() else feedback
		setup_label.add_theme_color_override("font_color", UiSkin.DIM if feedback.is_empty() else ink)
		_message.text = ""
	elif show_home_status:
		_message.text = ""
	else:
		_message.text = text
		_message.add_theme_color_override("font_color", ink)


func _roster() -> Array:
	if _catalog:
		return _catalog.roster()
	return FALLBACK


func _lookup(id: String) -> Dictionary:
	for info: Dictionary in _roster():
		if info.get("id") == id:
			return info
	return {}


func _available() -> Array:
	return _roster().filter(func(info: Dictionary) -> bool:
		if not bool(info.get("enabled", false)):
			return false
		if _profile and _profile.has_method("can_select_boss") and str(_profile_info.get("read_error", "")).is_empty():
			return bool(_profile.can_select_boss(str(info.id)))
		return bool(info.get("starter", false)))

func _heroes() -> void:
	_heading("Два босса у трона", "Выберите персонажа для следующего лобби. Набор приёмов меняет ваш стиль боя.")
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 11)
	grid.add_theme_constant_override("v_separation", 11)
	_content.add_child(grid)
	var open: Array = _available().map(func(info: Dictionary) -> String: return str(info.id))
	for boss: Dictionary in _roster():
		var details := UiSkin.column(5)
		var head := UiSkin.row()
		var art := Emblem.new()
		art.show_boss(boss)
		art.custom_minimum_size = Vector2(52, 52)
		head.add_child(art)
		var nameplate := UiSkin.column(1)
		nameplate.add_child(UiSkin.title(str(boss.name), 22))
		nameplate.add_child(UiSkin.label(str(boss.get("role", "")), 14, UiSkin.DIM))
		head.add_child(nameplate)
		details.add_child(head)
		details.add_child(UiSkin.label(str(boss.get("description", "")) if open.has(boss.id) else ("Открывается в постоянной прокачке." if boss.get("enabled", false) else "Не доступен в этой сборке."), 14, UiSkin.DIM, true))
		var selected: bool = boss.id == _boss_id
		var choose := UiSkin.button("Выбран" if selected else "Выбрать", _hero_chosen.bind(str(boss.id)), selected)
		choose.disabled = not open.has(boss.id) or selected
		choose.custom_minimum_size.y = 34
		details.add_child(choose)
		var card := UiSkin.card(details, Color("#1c162af5"), art.ink if selected else UiSkin.LINE, 10, 4)
		card.custom_minimum_size = Vector2(260, 140)
		grid.add_child(card)
	var chosen := _lookup(_boss_id)
	var moves: Dictionary = chosen.get("ability_names", {})
	if not chosen.is_empty() and not moves.is_empty():
		var card := UiSkin.column(4)
		card.add_child(UiSkin.label("НАБОР ПРИЁМОВ · " + str(chosen.get("name", "")).to_upper(), 14, UiSkin.GOLD))
		var names := HFlowContainer.new()
		names.add_theme_constant_override("h_separation", 9)
		names.add_theme_constant_override("v_separation", 6)
		card.add_child(names)
		for slot: Array in [["primary", "ЛКМ"], ["special", "ПКМ"], ["q", "Q"], ["e", "E"], ["ultimate", "R"], ["dash", "SHIFT"]]:
			var title := str(moves.get(slot[0], ""))
			if not title.is_empty():
				names.add_child(UiSkin.tag("%s · %s" % [slot[1], title], UiSkin.PAPER))
		_content.add_child(UiSkin.card(card, Color("#181224f2"), UiSkin.LINE, 11, 2))
	var back := UiSkin.button("В главное меню", _back_to.bind("home"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _hero_chosen(id: String) -> void:
	_boss_id = id
	_save_preferences()
	_show_page("heroes")
	_set_note("Выбран босс: " + str(_lookup(id).get("name", id)))


func _profile_page() -> void:
	if _profile:
		_profile.load_from_disk()
		_profile_info = _profile.summary()
		_sync_lobby_profile()
	_heading("Постоянная прокачка", "Кристаллы и мастерство хранятся на этом компьютере.")
	if not str(_profile_info.get("read_error", "")).is_empty():
		var broken := UiSkin.column(9)
		broken.add_child(UiSkin.title("Профиль недоступен", 23, UiSkin.CINDER))
		broken.add_child(UiSkin.label("Не удалось прочитать карьеру. Игра не меняла файл сохранения.", 16, UiSkin.PAPER, true))
		broken.add_child(UiSkin.button("Повторить чтение", func() -> void: _show_page("profile"), true))
		broken.add_child(UiSkin.button("В главное меню", _back_to.bind("home")))
		_content.add_child(UiSkin.card(broken, Color("#241926"), UiSkin.CINDER))
		return
	_profile_feedback = UiSkin.label("", 15, UiSkin.TEAL, true)
	_profile_feedback.accessibility_live = AccessibilityServer.LIVE_POLITE
	_profile_feedback.hide()
	_content.add_child(_profile_feedback)
	var career: Dictionary = _profile_info.get("career", {})
	if not career.is_empty():
		var snapshot := UiSkin.column(5)
		var brief := UiSkin.row()
		snapshot.add_child(brief)
		var ratio := "%d / %d" % [int(career.get("completed", 0)), int(career.get("total", 0))]
		brief.add_child(UiSkin.tag("ДОСТИЖЕНИЯ   " + ratio, UiSkin.GOLD))
		UiSkin.flex(brief)
		var open := _page_link("Рекорды и достижения", "career")
		open.size_flags_horizontal = Control.SIZE_SHRINK_END
		open.custom_minimum_size.y = 38
		brief.add_child(open)
		var upcoming: Array = career.get("next", [])
		for next: Variant in upcoming.slice(0, 2):
			if next is Dictionary:
				var current := str(next.get("progress_caption", "%d / %d" % [int(next.get("progress", 0)), int(next.get("target", 0))]))
				snapshot.add_child(UiSkin.label("%s · %s" % [str(next.get("name", "")), current],
					14, UiSkin.DIM, true))
		_content.add_child(UiSkin.card(snapshot, Color("#1b1529f8"), Color("#796153"), 9, 3))
	var summary := UiSkin.row()
	_content.add_child(summary)
	summary.add_child(UiSkin.tag("КРИСТАЛЛЫ ВЛАСТИ   %d" % int(_profile_info.get("crystals", 0)), UiSkin.GOLD))
	var by_hero: Dictionary = _profile_info.get("mastery", {})
	var mastery := UiSkin.column(6)
	var equipped_packs: Array = _profile_info.get("equipped_packs", [])
	summary.add_child(UiSkin.tag("НАБОРЫ   %d / 2" % equipped_packs.size(), UiSkin.TEAL))
	if _profile and _profile.has_method("replace_draft_pack"):
		var manage := _page_link("Мои наборы", "packs")
		manage.size_flags_horizontal = Control.SIZE_SHRINK_END
		manage.custom_minimum_size.y = 36
		summary.add_child(manage)
	_regalia_card()
	var mastery_card := UiSkin.card(mastery, Color("#171325f5"), UiSkin.LINE)
	_content.add_child(mastery_card)
	mastery.add_child(UiSkin.title("Мастерство", 23))
	if _profile and _profile.has_method("set_opening_style"):
		var start_button := _page_link("Стартовые приёмы", "openings")
		start_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mastery.add_child(start_button)
		mastery.add_child(UiSkin.label("Выберите одну замену способности с первой волны. Откройте её личным мастерством или опытом игры разными боссами.", 14, UiSkin.DIM, true))
	for entry: Dictionary in _available():
		var record: Dictionary = by_hero.get(entry.id, {})
		mastery.add_child(UiSkin.label("%s · Уровень %d / 50 · Лучшая волна %d" % [entry.name, int(record.get("level", 1)), int(record.get("best_wave", 0))], 15, UiSkin.PAPER, true))
		var milestone: Dictionary = record.get("milestone", {})
		var title := str(milestone.get("title", ""))
		var next_title := str(milestone.get("next_title", ""))
		if not title.is_empty():
			mastery.add_child(UiSkin.label("Титул · " + title, 14, UiSkin.GOLD, true))
		if not next_title.is_empty():
			mastery.add_child(UiSkin.label("Далее: %s · уровень %d · осталось %d опыта" % [next_title,
				int(milestone.get("next_level", 0)), int(milestone.get("xp_to_title", 0))], 13, UiSkin.DIM, true))
	var catalog: Array = _profile_info.get("catalog", [])
	for item: Dictionary in catalog:
		if not item.get("implemented", false):
			continue
		var row := UiSkin.row()
		var info := UiSkin.column(4)
		info.add_child(UiSkin.title(str(item.get("name", "")), 19))
		info.add_child(UiSkin.label(str(item.get("description", "")), 14, UiSkin.DIM, true))
		row.add_child(info)
		var requirement := str(item.get("requirement", ""))
		if not requirement.is_empty() and not item.get("unlocked", false):
			info.add_child(UiSkin.label(requirement, 13, UiSkin.GOLD, true))
		var cost := int(item.get("cost", 0))
		var unlocked := bool(item.get("unlocked", false))
		var equipped := bool(item.get("equipped", false))
		var is_pack: bool = item.get("category") == "draft_pack"
		if is_pack and unlocked:
			var verb := "Снять набор" if equipped else ("Заменить набор" if equipped_packs.size() >= 2 else "Взять набор")
			var toggle := UiSkin.button(verb, _equip_pack.bind(str(item.get("id")), not equipped), not equipped)
			toggle.set_meta(NAV_ANCHOR, "pack:" + str(item.id))
			toggle.accessibility_name = "%s: %s" % [verb, item.name]
			toggle.tooltip_text = "%s: %s" % [verb, item.name]
			toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
			row.add_child(toggle)
		else:
			var label := "Открыто" if unlocked else ("Нужна победа" if item.get("auto_unlock", false) else "%d кристаллов" % cost)
			var buy := UiSkin.button(label, _purchase.bind(str(item.get("id"))), true)
			buy.accessibility_name = "%s: %s" % [str(item.name), label]
			buy.size_flags_horizontal = Control.SIZE_SHRINK_END
			buy.disabled = not bool(item.get("can_purchase", false))
			row.add_child(buy)
		_content.add_child(UiSkin.card(row, Color("#1d172cef"), UiSkin.LINE, 10, 3))
	var back := UiSkin.button("В главное меню", _back_to.bind("home"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _regalia_card() -> void:
	var earned := Regalia.medal_earned(_profile_info)
	var panel := UiSkin.column(7)
	panel.add_child(UiSkin.title("Отделка своего босса", 20))
	var palette := OptionButton.new()
	palette.accessibility_name = "Отделка своего босса"
	palette.custom_minimum_size.y = 38
	palette.add_item("Оригинальная")
	palette.set_item_metadata(0, Regalia.ORIGINAL)
	palette.add_item("Лунное серебро" if earned else "Лунное серебро · после первой победы")
	palette.set_item_metadata(1, Regalia.SILVER)
	palette.set_item_disabled(1, not earned)
	_select_metadata(palette, preferences().get("regalia", Regalia.ORIGINAL))
	palette.item_selected.connect(func(index: int) -> void:
		var chosen: Variant = palette.get_item_metadata(index)
		_prefer("regalia", Regalia.allowed(_profile_info, chosen)))
	panel.add_child(palette)
	panel.add_child(UiSkin.label("Меняет цвет отделки только в вашем окне. На способности и урон не влияет.", 14, UiSkin.DIM, true))
	_content.add_child(UiSkin.card(panel, Color("#171325f5"), UiSkin.LINE, 10, 4))


func _purchase(id: String) -> void:
	if not _profile:
		return
	var receipt: Dictionary = _profile.purchase(id)
	if not receipt.get("ok", false):
		_profile_notice("Не удалось открыть награду. Проверьте кристаллы и доступность.", true)
		return
	_profile_notice(_purchase_result_text(id, receipt))


func _purchase_result_text(id: String, receipt: Dictionary) -> String:
	var message := "Открыто: %s." % str(receipt.get("name", id))
	if id.begins_with("draft."):
		message += " Набор уже взят на следующий забег." if bool(receipt.get("equipped", false)) else " Набор в запасе. Его можно выбрать в разделе «Мои наборы»."
	for opening: String in receipt.get("new_openings", []):
		message += " Доступен стартовый приём: %s." % opening
	for badge: Dictionary in receipt.get("new_achievements", []):
		message += " Достижение: %s." % str(badge.name)
	return message


func _profile_notice(message: String, is_error := false) -> void:
	# A successful transaction rebuilds the page at its top. Keep its confirmation
	# there instead of below the entire shop, particularly at 680 × 440.
	if _page in ["profile", "openings", "packs"] and is_instance_valid(_profile_feedback) and _profile_feedback.is_inside_tree():
		_profile_feedback.text = message
		_profile_feedback.add_theme_color_override("font_color", UiSkin.CINDER if is_error else UiSkin.TEAL)
		_profile_feedback.show()
	else:
		_set_note(message)


func _room_packs_openable(room: Dictionary) -> bool:
	if not _ready_feedback.is_empty() and bool(_ready_feedback.get("wanted", false)) and _ready_feedback.get("room_id") == room.get("room_id") and int(_ready_feedback.get("until",0)) > Time.get_ticks_msec():
		return false # Guest Ready can still be in flight on the reliable channel.
	var seat := Lan.local_seat()
	var me: Dictionary = room.get("players", {}).get(seat, {})
	return seat in [0,1] and Lan.seat_connected(seat) and bool(me.get("connected", false)) and not bool(me.get("ready", false)) and not bool(room.get("running", false)) and not bool(room.get("finished", false)) and not Lan.status() in ["connecting", "recovering", "unreachable"]


func _attach_room_packs(body: VBoxContainer) -> void:
	if not is_instance_valid(body):
		return
	var section := UiSkin.column(4)
	var status := UiSkin.label("", 14, UiSkin.DIM, true)
	section.add_child(status)
	var button := UiSkin.button("Мои наборы", _open_room_packs)
	button.custom_minimum_size.y = 36
	button.set_meta(NAV_ANCHOR, "lobby:packs")
	section.add_child(button)
	body.add_child(section)
	_room_pack_link = {"section":section, "status":status, "button":button}


func _sync_room_pack_link() -> void:
	if _room_pack_link.is_empty():
		return
	var owned := 0
	var affordable := false
	var active: Array[String] = []
	for item: Dictionary in _profile_info.get("catalog", []):
		if item.category != "draft_pack" or not bool(item.get("implemented", false)):
			continue
		if bool(item.get("unlocked", false)):
			owned += 1
			if bool(item.get("equipped", false)): active.append(str(item.name))
		elif bool(item.get("can_purchase", false)) and _room_pack_shop:
			affordable = true
	_room_pack_link.section.visible = (owned > 0 or affordable) and str(_profile_info.get("read_error", "")).is_empty()
	if not _room_pack_link.section.visible:
		return
	_room_pack_link.status.text = "Ваши наборы: " + (", ".join(active) if not active.is_empty() else "ничего не взято")
	if owned == 0 and affordable:
		_room_pack_link.status.text = "Уже можно открыть первый набор за свои кристаллы."
	if bool(_room_pack_link.get("read_failed", false)):
		_room_pack_link.status.text = "Не удалось прочитать профиль. Выбор не изменён. Нажмите «Мои наборы», чтобы повторить."
	_room_pack_link.button.disabled = not _room_packs_openable(_lobby_data)
	_room_pack_link.button.tooltip_text = "Снимите готовность, чтобы поменять свои наборы." if _room_pack_link.button.disabled else "Поменять уже открытые наборы, не покидая комнату."


func _open_room_packs() -> void:
	var room := Lan.lobby()
	if _page != "lobby" or _room_pack_link.is_empty() or not _room_pack_link.section.is_visible_in_tree() or not _room_packs_openable(room):
		return
	var refreshed: Dictionary = _profile.load_from_disk()
	if not str(refreshed.get("read_error", "")).is_empty():
		# Do not broadcast an empty loadout on a transient/future-file read error.
		_room_pack_link.read_failed = true
		_sync_room_pack_link()
		return
	_profile_info = refreshed
	_room_pack_link.read_failed = false
	_sync_lobby_profile()
	_pack_room = str(room.get("room_id", ""))
	_show_page("packs")


func _pack_edit_allowed() -> bool:
	if _pack_room.is_empty():
		return true
	var room := Lan.lobby()
	if _pack_room == str(room.get("room_id", "")) and _room_packs_openable(room):
		return true
	_swap_pack.clear()
	_show_page("lobby" if Lan.local_seat() >= 0 else "home")
	return false


func _packs_back() -> void:
	if _pack_room.is_empty():
		_back_to("profile")
	else:
		_show_page("lobby", "lobby:packs")


func _pack_item(id: String) -> Dictionary:
	for item: Dictionary in _profile_info.get("catalog", []):
		if str(item.id) == id and item.category == "draft_pack" and bool(item.get("implemented", false)):
			return item
	return {}


func _packs_page() -> void:
	_heading("Наборы на следующий забег", "Можно взять два открытых набора. Подходящие вашему боссу карты появятся среди вариантов на передышках, но выбирать их не обязательно.")
	_profile_feedback = UiSkin.label("", 15, UiSkin.TEAL, true)
	_profile_feedback.accessibility_live = AccessibilityServer.LIVE_POLITE
	_profile_feedback.hide()
	_content.add_child(_profile_feedback)
	var slots: Array = _profile_info.get("equipped_packs", [])
	var has_owned: bool = (_profile_info.get("catalog", []) as Array).any(func(item: Dictionary) -> bool: return item.get("category") == "draft_pack" and bool(item.get("implemented", false)) and bool(item.get("unlocked", false)))
	if not has_owned:
		_attach_room_pack_shop()
	var columns := _split()
	for active: bool in [true, false]:
		var list := UiSkin.column(8)
		var pane := UiSkin.card(list, Color("#171325f5"), UiSkin.TEAL.darkened(.45) if active else UiSkin.LINE, 14)
		pane.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		columns.add_child(pane)
		list.add_child(UiSkin.title(("Взяты: %d / 2" % slots.size()) if active else "В запасе", 21))
		var count := 0
		for item: Dictionary in _profile_info.get("catalog", []):
			if item.category != "draft_pack" or not bool(item.get("implemented", false)) or not bool(item.get("unlocked", false)) or bool(item.get("equipped", false)) != active:
				continue
			if count > 0:
				list.add_child(HSeparator.new())
			count += 1
			var title := UiSkin.title(str(item.name), 18)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(title)
			list.add_child(UiSkin.label(str(item.get("description", "")), 15, UiSkin.DIM, true))
			var verb := "Снять набор" if active else ("Заменить набор" if slots.size() >= 2 else "Взять набор")
			var button := UiSkin.button(verb, _equip_pack.bind(str(item.id), not active), not active)
			button.set_meta("pack_id", str(item.id))
			button.set_meta(NAV_ANCHOR, "pack:" + str(item.id))
			button.accessibility_name = "%s: %s" % [verb, item.name]
			button.tooltip_text = "%s: %s" % [verb, item.name]
			list.add_child(button)
		if count == 0:
			list.add_child(UiSkin.label("Ничего не взято. Обычные карты по-прежнему доступны." if active else "Здесь будут открытые наборы, которые вы пока не взяли.", 15, UiSkin.DIM, true))
	if has_owned:
		_attach_room_pack_shop()
	var back := UiSkin.button("К постоянной прокачке" if _pack_room.is_empty() else "Вернуться в комнату", _packs_back)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _attach_room_pack_shop() -> void:
	if _pack_room.is_empty() or not _room_pack_shop or not _room_pack_shop.has_method("attach"):
		return
	var room := _pack_room
	var seat := Lan.local_seat()
	var page_id := _content.get_instance_id()
	_room_pack_shop.call("attach", _content, _profile, _profile_info, _room_pack_quote_allowed.bind(room, seat, page_id), _room_pack_bought.bind(room, seat))


func _room_pack_quote_allowed(room: String, seat: int, page_id: int) -> bool:
	return _page == "packs" and _pack_room == room and not room.is_empty() and Lan.local_seat() == seat and is_instance_valid(_content) and _content.get_instance_id() == page_id and _pack_edit_allowed()


func _room_pack_bought(receipt: Dictionary, room: String, seat: int) -> void:
	if _page != "packs" or _pack_room != room or Lan.local_seat() != seat or not bool(receipt.get("ok", false)):
		return
	_show_page("packs")
	_profile_notice(_purchase_result_text(str(receipt.get("id", "")), receipt))


func _equip_pack(id: String, enabled: bool) -> void:
	if not _profile or _page not in ["profile", "packs"] or not _pack_edit_allowed():
		return
	var item := _pack_item(id)
	var slots: Array = _profile_info.get("equipped_packs", [])
	if item.is_empty() or not bool(item.get("unlocked", false)):
		return
	if enabled and slots.size() >= 2 and not slots.has(id) and _profile.has_method("replace_draft_pack"):
		_swap_pack = {"incoming": id, "shown": slots.duplicate(), "from": _page}
		_show_page("swap")
		return
	var receipt: Dictionary = _profile.set_draft_pack(id, enabled)
	if not bool(receipt.get("ok", false)):
		_pack_problem(str(receipt.get("error", "")))
		return
	if _page == "packs":
		_show_page("packs")
	_profile_notice(("Взят на следующий забег: %s." if enabled else "Оставлен в запасе: %s.") % item.name)


func _pack_swap_page() -> void:
	var incoming := _pack_item(str(_swap_pack.get("incoming", "")))
	_heading("Какой набор заменить?", "Оба места заняты. Меняется только одно место: прежний набор останется у вас в запасе. Кристаллы не тратятся.")
	var preview := UiSkin.column(6)
	preview.add_child(UiSkin.label("ВМЕСТО ВЫБРАННОГО НАБОРА", 14, UiSkin.TEAL))
	var title := UiSkin.title(str(incoming.get("name", "Набор недоступен")), 22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(title)
	preview.add_child(UiSkin.label(str(incoming.get("description", "")), 15, UiSkin.PAPER, true))
	_content.add_child(UiSkin.card(preview, Color("#171325f5"), UiSkin.TEAL.darkened(.4), 12))
	var cancel := UiSkin.button("Оставить как есть", _cancel_pack_swap)
	_content.add_child(cancel)
	_focus = cancel # Holding Enter on the previous screen never chooses a slot to replace.
	for id: String in _swap_pack.get("shown", []):
		var old := _pack_item(id)
		if old.is_empty() or incoming.is_empty():
			continue
		var confirm := UiSkin.button("Заменить «%s»" % str(old.name), _confirm_pack_swap.bind(id))
		confirm.set_meta("pack_id", id)
		confirm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(confirm)


func _cancel_pack_swap(restore_action := true) -> void:
	var origin := str(_swap_pack.get("from", "packs"))
	var incoming := str(_swap_pack.get("incoming", ""))
	_swap_pack = {}
	_show_page("profile" if origin == "profile" else "packs", "pack:" + incoming if restore_action else "")


func _confirm_pack_swap(outgoing: String) -> void:
	if _page != "swap" or _swap_pack.is_empty() or not _profile or not _pack_edit_allowed():
		return
	var incoming := str(_swap_pack.incoming)
	var name_in := str(_pack_item(incoming).get("name", incoming))
	var name_out := str(_pack_item(outgoing).get("name", outgoing))
	var result: Dictionary = _profile.replace_draft_pack(outgoing, incoming, _swap_pack.shown)
	_cancel_pack_swap(false) # On success the old button means the opposite; prefer a safe heading.
	if bool(result.get("ok", false)):
		_profile_notice("Взят набор «%s». «%s» остался в запасе." % [name_in, name_out])
	else:
		_pack_problem(str(result.get("error", "")))


func _pack_problem(code: String) -> void:
	var detail := "Не удалось сохранить выбор. Наборы не изменены."
	match code:
		"profile_busy": detail = "Профиль занят другим окном игры. Наборы не изменены; попробуйте ещё раз."
		"write_failed": detail = "Не удалось записать профиль. Проверьте доступ к файлу и свободное место. Наборы не изменены."
		"loadout_changed", "not_unlocked", "pack_slots_full":
			var refreshed: Dictionary = _profile.load_from_disk()
			if str(refreshed.get("read_error", "")).is_empty():
				_profile_info = refreshed
				_sync_lobby_profile()
				_show_page(_page)
				detail = "Состав наборов изменился. Проверьте обновлённый список и выберите снова."
			else:
				detail = "Не удалось перечитать профиль. Текущий состав наборов в комнате не изменён."
		"unsupported_profile", "profile_unreadable": detail = "Версию профиля нельзя прочитать. Файл сохранения не изменён."
	_profile_notice(detail, true)


func _profile_changed(profile: Dictionary) -> void:
	_profile_info = profile
	_lobby_roster_version += 1
	_sync_lobby_profile()
	if _page in ["profile", "career", "openings"]:
		_show_page(_page)
	elif _page == "lobby":
		_update_lobby()


func _openings_page() -> void:
	_heading("Стартовые приёмы", "Замените одну способность с первой волны следующего забега. Других бонусов нет. В испытании дня старт всегда обычный.")
	_profile_feedback = UiSkin.label("", 15, UiSkin.TEAL, true)
	_profile_feedback.accessibility_live = AccessibilityServer.LIVE_POLITE
	_profile_feedback.hide()
	_content.add_child(_profile_feedback)
	var chooser := OptionButton.new()
	chooser.set_meta(NAV_ANCHOR, "opening:hero")
	chooser.accessibility_name = "Босс для стартовых приёмов"
	chooser.custom_minimum_size.y = 40
	var owned: Array[String] = []
	for hero: Dictionary in _available():
		if _profile and _profile.can_select_boss(str(hero.id)):
			owned.append(str(hero.id))
			chooser.add_item(str(hero.name))
			chooser.set_item_metadata(chooser.item_count - 1, str(hero.id))
	if owned.is_empty():
		_content.add_child(UiSkin.button("К постоянной прокачке", _back_to.bind("profile")))
		return
	if _opening_hero not in owned:
		_opening_hero = _boss_id if _boss_id in owned else owned[0]
	_select_metadata(chooser, _opening_hero)
	chooser.item_selected.connect(func(index: int) -> void:
		_opening_hero = str(chooser.get_item_metadata(index))
		_show_page("openings", "opening:hero"))
	_content.add_child(chooser)
	var mastery: Dictionary = _profile_info.get("mastery", {}).get(_opening_hero, {})
	var style := str(mastery.get("opening_style", ""))
	var base := UiSkin.button("Обычный набор · выбран" if style.is_empty() else "Вернуть обычный набор", _pick_opening.bind(_opening_hero, ""))
	base.disabled = style.is_empty()
	_content.add_child(base)
	for option: Dictionary in mastery.get("openings", []):
		var box := UiSkin.column(5)
		box.add_child(UiSkin.title("%s · %s → %s" % [option.key, option.from, option.name], 17))
		box.add_child(UiSkin.label(str(option.description), 14, UiSkin.DIM, true))
		var selected := style == str(option.id)
		var available := bool(option.get("available", false))
		var detail := "Выбран с первой волны" if selected else "Взять с первой волны"
		var basis := str(option.get("basis", ""))
		var track: Dictionary = _profile_info.get("roster_school", {}).get(int(option.level), {})
		if not track.is_empty() and basis != "mastery":
			var track_info := "Школа совета · %s" % str(track.title)
			if basis == "school":
				track_info += ": зачтён ваш опыт разных боссов."
			elif track.active:
				track_info += ": пройдите %d волн этим боссом (рекорд: %d)." % [int(track.wave), int(mastery.get("best_wave", 0))]
			else:
				track_info += ": %d/%d опыта, %d/%d разных боссов. В зачёт идёт до %d опыта от каждого босса, которым вы прошли %d волн." % [mini(int(track.xp), int(track.xp_goal)), int(track.xp_goal), mini(int(track.heroes), int(track.heroes_goal)), int(track.heroes_goal), int(track.per_hero), int(track.wave)]
			box.add_child(UiSkin.label(track_info, 14, UiSkin.TEAL if basis == "school" else UiSkin.DIM, true))
		if not available:
			detail = "Мастерство %d / %d или школа совета" % [mini(int(mastery.get("level", 1)), int(option.level)), int(option.level)] if basis.is_empty() else "Нужен тематический набор"
			var pack := str(option.get("pack_missing", ""))
			if not pack.is_empty():
				box.add_child(UiSkin.label("Также нужен набор: " + pack, 14, UiSkin.GOLD, true))
		var pick := UiSkin.button(detail, _pick_opening.bind(_opening_hero, str(option.id)), available and not selected)
		pick.disabled = not available or selected
		box.add_child(pick)
		_content.add_child(UiSkin.card(box, Color("#1b1529f8"), UiSkin.TEAL if selected else UiSkin.LINE, 9, 3))
	var back := UiSkin.button("К постоянной прокачке", _back_to.bind("profile"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _pick_opening(hero: String, style: String) -> void:
	if not _profile or not _profile.has_method("set_opening_style"):
		return
	var result: Dictionary = _profile.set_opening_style(hero, style)
	if not bool(result.get("ok", false)):
		_profile_notice("Не удалось изменить стартовый приём. Проверьте мастерство и сохранение.", true)
		return
	_profile_notice("Обычный набор возвращён." if style.is_empty() else "Стартовый приём выбран для следующего забега.")


func _career_page() -> void:
	var data: Dictionary = _profile_info.get("career", {})
	_heading("Рекорды и достижения", "Здесь только ваши результаты, сохранённые на этом компьютере.")
	var split := _split()
	var record_body := UiSkin.column(8)
	var badges := UiSkin.column(9)
	var left := UiSkin.card(record_body, Color("#1a1528f6"), UiSkin.LINE)
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	split.add_child(left)
	split.add_child(UiSkin.card(badges, Color("#1a1528f6"), UiSkin.LINE))
	record_body.add_child(UiSkin.title("Рекорды", 23))
	var records: Array = data.get("records", [])
	if records.is_empty():
		record_body.add_child(UiSkin.label("Пока нет рекордов. Завершите забег, чтобы наполнить летопись.", 16, UiSkin.DIM, true))
	else:
		for record: Variant in records:
			if record is Dictionary:
				var row := UiSkin.row()
				var label := UiSkin.label(str(record.get("label", "")), 14, UiSkin.DIM, true)
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(label)
				row.add_child(UiSkin.label(_record_value(record), 16, UiSkin.GOLD))
				record_body.add_child(row)
	badges.add_child(UiSkin.title("Достижения · %d / %d" % [int(data.get("completed", 0)), int(data.get("total", 0))], 22))
	var filter := OptionButton.new()
	filter.set_meta(NAV_ANCHOR, "career:filter")
	filter.accessibility_name = "Фильтр достижений"
	filter.add_item("Все достижения")
	filter.set_item_metadata(0, "all")
	filter.add_item("Полученные")
	filter.set_item_metadata(1, "unlocked")
	filter.add_item("Ближайшие цели")
	filter.set_item_metadata(2, "next")
	filter.custom_minimum_size.y = 38
	_select_metadata(filter, _career_filter)
	filter.item_selected.connect(func(index: int) -> void:
		_career_filter = str(filter.get_item_metadata(index))
		_show_page("career", "career:filter"))
	badges.add_child(filter)
	var rows: Array = data.get("next", []) if _career_filter == "next" else data.get("achievements", [])
	var count := 0
	for item: Variant in rows:
		if not item is Dictionary or (_career_filter == "unlocked" and not item.get("unlocked", false)):
			continue
		count += 1
		var received := bool(item.get("unlocked", false))
		var goal := maxi(1, int(item.get("target", 1)))
		var progress := clampi(int(item.get("progress", 0)), 0, goal)
		var badge := UiSkin.column(3)
		var heading := UiSkin.row()
		badge.add_child(heading)
		var name := UiSkin.title(str(item.get("name", "")), 17, UiSkin.TEAL if received else UiSkin.PAPER)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		heading.add_child(name)
		heading.add_child(UiSkin.label("ПОЛУЧЕНО" if received else str(item.get("progress_caption", "%d / %d" % [progress, goal])), 12, UiSkin.GOLD))
		badge.add_child(UiSkin.label(str(item.get("description", "")), 14, UiSkin.DIM, true))
		if not str(item.get("detail", "")).is_empty():
			badge.add_child(UiSkin.label(str(item.detail), 13, UiSkin.GOLD, true))
		var bar := UiSkin.bar(UiSkin.TEAL if received else UiSkin.GOLD, 5)
		bar.value = 1.0 if received else float(progress) / goal
		badge.add_child(bar)
		badges.add_child(UiSkin.card(badge, Color("#251b34"), Color("#536c64") if received else UiSkin.LINE, 7, 1))
	if count == 0:
		badges.add_child(UiSkin.label("В этом разделе пока пусто.", 15, UiSkin.DIM, true))
	var back := UiSkin.button("К постоянной прокачке", _back_to.bind("profile"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


static func _record_value(record: Dictionary) -> String:
	var unit := str(record.get("unit", ""))
	var value: Variant = record.get("value")
	if value == null or str(value).is_empty():
		return "—"
	if unit in ["с", "сек", "сек.", "секунды"] and (value is int or value is float):
		var seconds := maxi(0, roundi(float(value)))
		if seconds <= 0:
			return "—"
		var minutes := floori(seconds / 60.0)
		if minutes >= 60:
			return "%d ч %02d мин" % [floori(minutes / 60.0), minutes % 60]
		return "%02d:%02d" % [minutes, seconds % 60]
	return "%s%s" % [str(value), " " + unit if not unit.is_empty() else ""]


func _settings_page() -> void:
	_heading("Настройки", "Камера, графика и звук на этом компьютере.")
	var layout := _split()
	var controls := UiSkin.column(8)
	var sound := UiSkin.column(8)
	layout.add_child(UiSkin.card(controls, Color("#171325f6"), UiSkin.LINE))
	layout.add_child(UiSkin.card(sound, Color("#171325f6"), UiSkin.LINE))
	controls.add_child(UiSkin.title("Экран и камера", 23))
	_add_slider(controls, "Чувствительность", "camera_sensitivity", 0.3, 2.3, 0.05)
	var quality := OptionButton.new()
	quality.custom_minimum_size.y = 40
	for option: Array in [["low", "Производительность"], ["balanced", "Баланс"], ["high", "Высокая"]]:
		quality.add_item(option[1])
		quality.set_item_metadata(quality.item_count - 1, option[0])
		_select_metadata(quality, str(_settings.quality))
	quality.item_selected.connect(func(index: int) -> void: _prefer("quality", quality.get_item_metadata(index)))
	controls.add_child(_field("Качество", quality))
	for info: Array in [["shake", "Тряска камеры"], ["reduced_motion", "Уменьшить движение"], ["damage_numbers", "Цифры урона"], ["fullscreen", "Полноэкранный режим"]]:
		var selector := CheckButton.new()
		var key: String = info[0]
		selector.text = info[1]
		selector.button_pressed = bool(_settings[key])
		selector.toggled.connect(func(on: bool) -> void: _prefer(key, on))
		controls.add_child(selector)
	sound.add_child(UiSkin.title("Громкость", 23))
	_add_slider(sound, "Общая", "master_volume", 0.0, 1.0, .02)
	_add_slider(sound, "Музыка", "music_volume", 0.0, 1.0, .02)
	_add_slider(sound, "Эффекты", "effects_volume", 0.0, 1.0, .02)
	sound.add_child(UiSkin.label("Изменения сохраняются автоматически.", 14, UiSkin.DIM, true))
	var back := UiSkin.button("В главное меню", _back_to.bind("home"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _add_slider(parent: VBoxContainer, caption: String, key: String, lower: float, upper: float, step: float) -> void:
	var row := UiSkin.row()
	parent.add_child(row)
	row.add_child(UiSkin.label(caption, 15, UiSkin.PAPER))
	UiSkin.flex(row)
	var value := UiSkin.label("%d%%" % roundi(float(_settings[key]) * 100.0), 15, UiSkin.GOLD)
	row.add_child(value)
	var slider := HSlider.new()
	slider.accessibility_name = caption
	slider.tooltip_text = caption
	slider.min_value = lower
	slider.max_value = upper
	slider.step = step
	slider.value = float(_settings[key])
	slider.custom_minimum_size.y = 25
	slider.value_changed.connect(func(v: float) -> void:
		value.text = "%d%%" % roundi(v * 100.0)
		_prefer(key, v))
	parent.add_child(slider)


## Same local preference store for the title and the in-match comfort panel.
func apply_quick_preference(key: String, raw: Variant) -> bool:
	var value: Variant
	match key:
		"quality":
			if not raw is String or not raw in ["low", "balanced", "high"]:
				return false
			value = raw
		"shake", "reduced_motion", "damage_numbers":
			if not raw is bool:
				return false
			value = raw
		"camera_sensitivity", "master_volume", "music_volume", "effects_volume":
			if not (raw is float or raw is int) or not is_finite(float(raw)):
				return false
			value = clampf(float(raw), 0.30, 2.30) if key == "camera_sensitivity" else clampf(float(raw), 0.0, 1.0)
		_:
			return false
	if _settings[key] != value:
		_prefer(key, value)
	return true


func _prefer(key: String, value: Variant) -> void:
	_settings[key] = value
	_apply_preferences()
	_save_preferences()


func _apply_preferences() -> void:
	var root_view := get_viewport()
	if root_view is Window:
		var quality := str(_settings.quality)
		root_view.msaa_3d = Viewport.MSAA_DISABLED if quality == "low" else (Viewport.MSAA_4X if quality == "high" else Viewport.MSAA_2X)
		root_view.scaling_3d_scale = .8 if quality == "low" else 1.0
	if not _external_audio_mix:
		for mapping: Array in [["Master", "master_volume"], ["Music", "music_volume"], ["SFX", "effects_volume"]]:
			var index := AudioServer.get_bus_index(mapping[0])
			if index >= 0:
				var gain := float(_settings[mapping[1]])
				AudioServer.set_bus_mute(index, gain <= .0)
				AudioServer.set_bus_volume_db(index, linear_to_db(maxf(.001, gain)))
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_settings.fullscreen) else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	preferences_changed.emit(preferences())


func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PREF_PATH) != OK:
		return
	_nick_value = Lan.sanitize_nickname(str(cfg.get_value("identity", "nickname", _nick_value)))
	_boss_id = str(cfg.get_value("identity", "boss", _boss_id))
	if not _available().any(func(info: Dictionary) -> bool: return info.id == _boss_id):
		_boss_id = "vulkan"
	_address_value = str(cfg.get_value("network", "address", _address_value))
	_bind_value = str(cfg.get_value("network", "bind", _bind_value))
	_mode_value = str(cfg.get_value("network", "mode", _mode_value))
	_arena_value = str(cfg.get_value("network", "arena_id", _arena_value))
	if not Lan.available_arenas().has(_arena_value):
		_arena_value = "citadel"
	_difficulty_value = clampi(int(cfg.get_value("network", "difficulty", _difficulty_value)), 1, 4 if _profile_info.get("nightmare_unlocked", false) else 3)
	if not Lan.MODES.has(_mode_value) or (_mode_value == "endless" and int(_profile_info.get("wins", 0)) <= 0):
		_mode_value = "classic"
	for key: String in _settings:
		var value: Variant = cfg.get_value("settings", key, _settings[key])
		if typeof(value) != typeof(_settings[key]):
			continue
		if value is float:
			_settings[key] = clampf(value, .30, 2.30) if key == "camera_sensitivity" else clampf(value, .0, 1.0)
		else:
			_settings[key] = value


func _save_preferences() -> void:
	var cfg := ConfigFile.new()
	# Preserve unrelated preferences written by another version of the game.
	cfg.load(PREF_PATH)
	cfg.set_value("identity", "nickname", _nick_value)
	cfg.set_value("identity", "boss", _boss_id)
	# Persist only an endpoint the LAN connection actually accepts, not arbitrary
	# text the player happened to paste into an unfinished form.
	if _address_value.is_empty() or not Lan.parse_endpoint(_address_value).is_empty():
		cfg.set_value("network", "address", _address_value)
	cfg.set_value("network", "bind", _bind_value)
	cfg.set_value("network", "mode", _mode_value)
	cfg.set_value("network", "arena_id", _arena_value)
	cfg.set_value("network", "difficulty", _difficulty_value)
	for key: String in _settings:
		cfg.set_value("settings", key, _settings[key])
	cfg.save(PREF_PATH)


func _help_page() -> void:
	_heading("Кооператив по Radmin VPN")
	var help := UiSkin.column(10)
	_content.add_child(UiSkin.card(help, Color("#171325fb"), UiSkin.LINE, 17))
	for row: Array in [
		["01 · Общая сеть", "Откройте Radmin VPN на обоих компьютерах и войдите в одну виртуальную сеть."],
		["02 · Ведущий", "Создайте сервер LAN, выберите IPv4 из Radmin и скопируйте адрес комнаты. Порт по умолчанию: UDP 7777."],
		["03 · Напарник", "Откройте «Подключиться по IP» и вставьте адрес. В лобби оба нажмите «Я готов»; ведущий запускает игру."],
		["04 · Если пропала связь", "Не закрывайте комнату ведущего. Игра попытается вернуть напарника на то же место. Если не получилось, нажмите «Переподключиться»."],
	]:
		help.add_child(UiSkin.title(row[0], 20))
		help.add_child(UiSkin.label(row[1], 16, UiSkin.DIM, true))
	help.add_child(HSeparator.new())
	help.add_child(UiSkin.label(KEYBOARD, 14, UiSkin.PAPER, true))
	var back := UiSkin.button("В главное меню", _back_to.bind("home"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _quit_dialog() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Покинуть тронный зал?"
	dialog.dialog_text = "Вы действительно хотите закрыть игру?"
	dialog.ok_button_text = "Выйти"
	dialog.cancel_button_text = "Остаться"
	dialog.confirmed.connect(func() -> void:
		if not get_signal_connection_list("exit_requested").is_empty():
			exit_requested.emit()
		else:
			Lan.leave(true)
			get_tree().quit())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(390, 150))


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if _page in ["host", "join"]:
		_cancel_setup()
	elif _page == "lobby":
		if _room_guard.is_empty() or _room_guard.intent.is_empty():
			return
		_cancel_room_action()
	elif _page == "swap":
		_cancel_pack_swap()
	elif _page == "packs":
		_packs_back()
	elif _page in ["career", "openings"]:
		_back_to("profile")
	elif _page != "home":
		_back_to("home")
	else:
		_quit_dialog()
	get_viewport().set_input_as_handled()
