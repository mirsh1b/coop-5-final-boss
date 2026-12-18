extends CanvasLayer

signal modal_changed(blocks_input: bool)
signal local_preference_requested(key: String, value: Variant)

const DuoStanceHints = preload("res://scripts/combat/duo_stances.gd")
const Recovery := preload("res://scripts/combat/recovery_rules.gd")
const UiSkin := preload("res://ui/skin.gd")
const TeamRoute := preload("res://ui/team_choice_panel.gd")
const Emblem := preload("res://ui/emblem.gd")
const CATALOG_PATH := "res://scripts/progression/boss_catalog.gd"
const GUIDE_PATH := "user://boss_controls_guide.cfg"
const FOCUS_KEY := &"hud_focus_key"
const GUIDE := [
	["Движение", "WASD · мышь — камера · Space — прыжок · Shift — рывок · колёсико — дистанция камеры"],
	["Приёмы", "ЛКМ/ПКМ · Q/E · R — личная ульта. Шкалы внизу показывают перезарядку."],
	["Дуэт", "Когда шкала «Конца света» заполнилась, нажмите T оба в течение трёх секунд."],
	["Сигналы", "G — позвать напарника к вашему месту. Если вы пали, G ставит метку помощи. V — ответить «Иду» на сигнал напарника."],
	["Помощь", "Рядом с павшим напарником держите F без укрытия между вами. Если вы пали, C переключает камеру на напарника и обратно. На передышке: B — постройки, 1–3 — улучшения."],
]
const ABILITIES := [["primary", "ЛКМ", "Атака"], ["special", "ПКМ", "Особая"], ["q", "Q", "Приём I"],
	["e", "E", "Приём II"], ["ultimate", "R", "Ульта"], ["dash", "SHIFT", "Рывок"]]
const MODE_LIMIT := {"quick": 15, "classic": 30, "endless": 0}
const ARENA_TITLE := {"citadel":"Вулканическая цитадель", "frostkeep":"Ледяная крепость", "sun_palace":"Дворец полудня", "sky_terrace":"Парящие сады", "astral_borough":"Звёздный квартал"}
const MODE_TITLE := {"quick": "Быстрый", "classic": "Классика", "endless": "Бесконечный"}
const RARITIES := {"common": "Обычное", "uncommon": "Необычное", "rare": "Редкое", "epic": "Эпическое", "legendary": "Легендарное"}
const PHASES := ["", "Фаза I", "Фаза II · Ярость", "Фаза III · Катаклизм"]
const FALLBACK := {
	"vulkan": {"name":"Вулкан","element":"fire","color":"#e88b67","ability_names":{"primary":"Огненный меч","special":"Огненная волна","q":"Прыжок","e":"Кольцо лавы","ultimate":"Метеоры","dash":"Рывок"}},
	"mortis": {"name":"Мортис","element":"death","color":"#94d2ae","ability_names":{"primary":"Кости","special":"Жатва","q":"Скелеты","e":"Восстание","ultimate":"Титан","dash":"Рывок"}},
}
const STATS := [
	["Урон", ["damage", "damage_dealt", "dmg"]],
	["Герои повержены", ["kills", "enemies_killed"]],
	["Лечение", ["healing", "healed"]],
	["Воскрешения", ["revives", "revived"]],
	["Падения", ["downs", "knockdowns", "deaths"]],
]

var _surface: Control
var _main: Control
var _overlay: ColorRect
var _dialog: PanelContainer
var _scroll: ScrollContainer
var _panel: VBoxContainer
var _wide_dialog_limit := 860.0
var _wave_label: Label
var _wave_kicker: Label
var _wave_info: Label
var _encounter_label: Label
var _tactic_hint: Label
var _gold: Label
var _boosts: Label
var _power: Label
var _minions: Label
var _help: Label
var _build_hint: Label
var _pair_bar: ProgressBar
var _pair_status: Label
var _network: Label
var _local_sync_wait := false
var _watching_partner := false
var _guide: CenterContainer
var _reticle: Control
var _combo_line: Label
var _modal_note: Label
var _draft_shop_button: Button
var _route_banner: Label
var _route_link: Button
var _route_view: TeamRoute
var _route_card: Dictionary = {}
var _route_pending: Dictionary = {}
var _route_note := ""
var _hero_widgets: Array[Dictionary] = []
var _skills: Dictionary = {}
var _catalog: Script
var _model: Dictionary = {}
var _config: Dictionary = {}
var _combat: Dictionary = {}
var _waves: Dictionary = {}
var _economy: Dictionary = {}
var _players: Dictionary = {}
var _draft: Dictionary = {}
var _result: Dictionary = {}
var _lookup_cache: Dictionary = {}
var _ability_labels: Dictionary = {}
var _upgrade_labels: Dictionary = {}
var _relic_labels: Dictionary = {}
var _local_build: Dictionary = {}
var _pending_pick := ""
var _draft_cursor: Dictionary = {}
var _drawn_offer_id := ""
var _last_pick := ""
var _used_default := false
var _local_seat := 0
var _chosen_panel := ""
var _showing_modal := ""
var _modal_id := ""
var _active := false
var _held_pointer := false
var _offline := false
var _connection_code := ""
var _connection_detail := ""
var _boot_targets := true
var _event_seen: Dictionary = {}
var _combo_until := 0
var _local_reward: Dictionary = {}
var _shop_pending: Dictionary = {}
var _stats_widgets: Array[Dictionary] = []
var _reduced_motion := false
var _comfort: Dictionary = {}
var _guide_seen := false
var _guide_started := 0
var _guide_saved := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_catalog = load(CATALOG_PATH) if ResourceLoader.exists(CATALOG_PATH) else null
	_create_ui()
	var prefs := ConfigFile.new()
	if prefs.load(GUIDE_PATH) == OK:
		_guide_seen = bool(prefs.get_value("controls", "primer_seen", false))
	set_hud_visible(false)
	Lan.match_started.connect(start_match)
	Lan.lobby_returned.connect(_closed)
	Lan.room_closed.connect(func(_why: String) -> void: _closed())
	Lan.snapshot_received.connect(apply_snapshot)
	Lan.offer_received.connect(show_offer)
	Lan.offer_acknowledged.connect(_acknowledge)
	Lan.match_ended.connect(show_result)
	Lan.seat_status_changed.connect(_seat_changed)
	Lan.world_readiness_changed.connect(_world_status_changed)
	Lan.connection_status_changed.connect(_status_changed)
	_surface.resized.connect(_refit)


func set_hud_visible(enabled: bool) -> void:
	_active = enabled
	if is_instance_valid(_surface):
		_surface.visible = enabled
		if not enabled:
			_chosen_panel = ""
			_showing_modal = ""
			_modal_id = ""
			_overlay.hide()
			_held_pointer = false
			modal_changed.emit(false)
		else:
			_refresh_modal()


func apply_preferences(settings: Dictionary) -> void:
	_comfort = settings.duplicate()
	_reduced_motion = bool(settings.get("reduced_motion", false))


func blocks_gameplay_input() -> bool:
	return _active and not _showing_modal.is_empty()


func start_match(config: Dictionary) -> void:
	if _active and not str(config.get("match_id", "")).is_empty() and config.get("match_id") == _config.get("match_id"):
		return
	_config = config
	_watching_partner = false
	_reticle.visible = true
	var day := str(config.get("challenge_day", ""))
	_wave_kicker.text = "ИСПЫТАНИЕ ДНЯ" if not day.is_empty() else "КОРОЛЕВСКАЯ ОСАДА"
	_wave_kicker.tooltip_text = day + " UTC" if not day.is_empty() else ""
	_local_seat = maxi(0, Lan.local_seat())
	_players = config.get("players", {})
	_draft = {}
	_result = {}
	_local_reward = {}
	_local_build = {}
	_shop_pending = {}
	_stats_widgets.clear()
	_model = {}
	_draft_cursor.clear()
	_route_card.clear()
	_route_pending.clear()
	_route_note = ""
	_waves = {}
	_economy = {}
	_combat = {}
	_pending_pick = ""
	_last_pick = ""
	_used_default = false
	_chosen_panel = ""
	_offline = not Lan.seat_connected(1)
	_boot_targets = true
	_guide_started = 0
	_guide_saved = false
	_guide.hide()
	_event_seen.clear()
	_combo_until = 0
	_combo_line.hide()
	set_hud_visible(true)
	_draw_readings()


func _closed() -> void:
	_route_card.clear()
	_route_pending.clear()
	_route_note = ""
	_draft = {}
	_result = {}
	_config = {}
	_combo_until = 0
	_combo_line.hide()
	set_hud_visible(false)


func apply_snapshot(snapshot: Dictionary) -> void:
	if not _active or not _result.is_empty():
		return
	_model = snapshot
	var battle: Variant = snapshot.get("combat", snapshot)
	_combat = battle if battle is Dictionary else snapshot
	var timeline: Variant = snapshot.get("waves", snapshot.get("wave_state", snapshot.get("wave", snapshot)))
	_waves = timeline if timeline is Dictionary else snapshot
	_read_team_route(_waves.get("team_choice", {}))
	var treasury: Variant = snapshot.get("economy", snapshot)
	_economy = treasury if treasury is Dictionary else snapshot
	if not _shop_pending.is_empty():
		for rule: Variant in buildings():
			if rule is Dictionary and rule.get("id") == _shop_pending.get("id") and int(rule.get("level", 0)) != int(_shop_pending.get("level", 0)):
				_shop_pending = {}
				break
	_players = _combat.get("players", snapshot.get("players", _players))
	if _draft_expired(_draft):
		_draft = {}
		_last_pick = ""
		_pending_pick = ""
	for cue: Variant in _combat.get("events", []):
		if cue is Dictionary:
			present_event(cue)
	_draw_readings()
	_refresh_modal()


func _draft_expired(offer: Dictionary) -> bool:
	# A private reliable offer and a replaceable world frame travel separately.
	# An old offer must never open the chooser over the next combat wave.
	var offered_wave := int(offer.get("wave", 0))
	return offered_wave > 0 and int(_waves.get("wave", 0)) > offered_wave


func show_offer(offer: Dictionary) -> void:
	if not _active or not _result.is_empty() or _draft_expired(offer):
		return
	var different_offer: bool = offer.get("offer_id") != _draft.get("offer_id")
	if different_offer or offer.is_empty():
		_draft_cursor.clear()
		_pending_pick = ""
		_last_pick = ""
		_used_default = false
	_draft = offer
	var selected := str(offer.get("chosen_id", ""))
	if not selected.is_empty() and _last_pick.is_empty():
		_used_default = _pending_pick.is_empty()
		_pending_pick = ""
		_last_pick = selected
	if not _draft.is_empty() and not _chosen_panel.is_empty() and _chosen_panel != "leave":
		# A genuinely new private choice takes priority. A retransmission of the
		# same choice must not tear down the shop the player deliberately opened.
		if _chosen_panel not in ["build", "route"] or different_offer:
			_chosen_panel = ""
	_refresh_modal()


func _acknowledge(offer_id: String, card_id: String) -> void:
	if _draft.get("offer_id") == offer_id:
		_pending_pick = ""
		_last_pick = card_id
		_refresh_modal()


func show_result(result: Dictionary) -> void:
	if not _active:
		return
	_result = result
	_draft = {}
	# No world frames are accepted after a terminal result. Retire the last
	# live objective/pending vote now, not on a next snapshot that never comes.
	_route_card.clear()
	_route_pending.clear()
	_route_note = ""
	_sync_route_widgets()
	_chosen_panel = ""
	_combo_until = 0
	_combo_line.hide()
	_refresh_modal()


func set_local_reward(receipt: Dictionary) -> void:
	_local_reward = receipt.duplicate(true)
	if not _result.is_empty():
		_modal_id = ""
		_refresh_modal()


func _seat_changed(_seat: int, _connected: bool) -> void:
	if _active:
		_offline = not Lan.seat_connected(1) or not Lan.seat_connected(0)
		_draw_readings()
		_refresh_modal()


func _world_status_changed(_seat: int, _ready: bool) -> void:
	if _active:
		_draw_readings()


func _status_changed(code: String, detail: String) -> void:
	_connection_code = code
	_connection_detail = detail
	if _active:
		_offline = not Lan.seat_connected(1) or not Lan.seat_connected(0) or code in ["recovering", "unreachable"]
		_draw_readings()
		_refresh_modal()


func _style_ignore(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control and not child is Button:
			_style_ignore(child)


func _create_ui() -> void:
	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.theme = UiSkin.palette()
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_main = Control.new()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(_main)
	var top := UiSkin.row(8)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 17
	top.offset_right = -17
	top.offset_top = 13
	_main.add_child(top)
	top.add_child(_make_boss_panel(0))

	var wave := UiSkin.column(0)
	wave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_wave_kicker = UiSkin.label("КОРОЛЕВСКАЯ ОСАДА", 11, UiSkin.GOLD)
	_wave_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave.add_child(_wave_kicker)
	_wave_label = UiSkin.title("ВОЛНА  1", 22)
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave.add_child(_wave_label)
	_wave_info = UiSkin.label("Ожидаем героев", 13, UiSkin.DIM)
	_wave_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave.add_child(_wave_info)
	_encounter_label = UiSkin.label("", 13, UiSkin.GOLD)
	_encounter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_encounter_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	wave.add_child(_encounter_label)
	var ward := UiSkin.card(wave, Color("#1b172bea"), Color("#ad805e"), 9, 4)
	ward.custom_minimum_size.x = 155
	ward.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(ward)
	top.add_child(_make_boss_panel(1))

	var left := UiSkin.column(5)
	_minions = UiSkin.label("", 15, UiSkin.PAPER)
	_minions.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(UiSkin.label("СВИТА", 11, UiSkin.GOLD))
	left.add_child(_minions)
	var followers := UiSkin.card(left, Color("#181528e6"), Color("#5e5369"), 8, 2)
	followers.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	followers.position = Vector2(17, 108)
	followers.custom_minimum_size.x = 119
	_main.add_child(followers)

	var right := UiSkin.column(4)
	_gold = UiSkin.label("0 золота", 16, UiSkin.GOLD)
	_boosts = UiSkin.label("", 13, UiSkin.DIM)
	_power = UiSkin.label("", 13, UiSkin.TEAL, true)
	_power.visible = false
	_build_hint = UiSkin.label("", 13, UiSkin.TEAL)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boosts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_gold)
	right.add_child(_boosts)
	right.add_child(_power)
	right.add_child(_build_hint)
	_route_banner = UiSkin.label("", 13, UiSkin.GOLD, true)
	_route_banner.name = "TeamRouteStatus"
	_route_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_route_banner.hide()
	right.add_child(_route_banner)
	var treasury := UiSkin.card(right, Color("#181528e6"), Color("#7c6259"), 8, 2)
	treasury.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	treasury.offset_top = 108
	treasury.offset_right = -17
	treasury.offset_left = -198
	_main.add_child(treasury)

	_network = UiSkin.outlined(UiSkin.label("", 16, UiSkin.CINDER), 6)
	_network.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_network.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_network.offset_top = 118
	_main.add_child(_network)

	_tactic_hint = UiSkin.outlined(UiSkin.label("", 16, UiSkin.GOLD, true), 6)
	_tactic_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tactic_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tactic_hint.offset_left = 176
	_tactic_hint.offset_right = -199
	_tactic_hint.offset_top = 102
	_main.add_child(_tactic_hint)
	_tactic_hint.hide()

	_guide = CenterContainer.new()
	_guide.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_guide.offset_top = 127
	_guide.offset_left = 174
	_guide.offset_right = -198
	_main.add_child(_guide)
	var primer := UiSkin.column(3)
	var primer_title := UiSkin.label("Ваша цель — защитить трон вдвоём", 15, UiSkin.GOLD, true)
	primer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	primer.add_child(primer_title)
	var primer_keys := UiSkin.label("WASD · ЛКМ — удар · Shift — рывок · F1 — управление", 13, UiSkin.PAPER, true)
	primer_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	primer.add_child(primer_keys)
	_guide.add_child(UiSkin.card(primer, Color("#171425ef"), Color("#94745d"), 8, 3))
	_guide.hide()

	var foot := UiSkin.column(4)
	var bottom := CenterContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_top = -155
	bottom.offset_bottom = -8
	bottom.use_top_left = false
	bottom.add_child(foot)
	_main.add_child(bottom)

	var pair_panel := UiSkin.column(2)
	_pair_status = UiSkin.label("T вместе · Конец света", 13, UiSkin.GOLD)
	_pair_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pair_panel.add_child(_pair_status)
	_pair_bar = UiSkin.bar(Color("#de9cee"), 6.0)
	pair_panel.add_child(_pair_bar)
	var pair_card := UiSkin.card(pair_panel, Color("#171427ec"), Color("#926885"), 5, 2)
	pair_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pair_card.custom_minimum_size.x = 240
	foot.add_child(pair_card)

	var abilities := UiSkin.row(5)
	foot.add_child(abilities)
	for config: Array in ABILITIES:
		abilities.add_child(_ability_card(config))

	_help = UiSkin.outlined(UiSkin.label("F  Взаимодействие    ·    TAB  Характеристики    ·    ESC  Меню", 13, UiSkin.PAPER), 5)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(_help)

	_reticle = Control.new()
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	for dims: Vector2 in [Vector2(10, 1.0), Vector2(1.0, 10)]:
		var beam := ColorRect.new()
		beam.color = Color("#f2ddc68a")
		beam.position = -dims * .5
		beam.size = dims
		_reticle.add_child(beam)
	_main.add_child(_reticle)

	_combo_line = UiSkin.outlined(UiSkin.title("", 22, UiSkin.GOLD), 5)
	_combo_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_combo_line.offset_top = 144
	_main.add_child(_combo_line)
	_combo_line.hide()
	_style_ignore(_main)

	_overlay = ColorRect.new()
	_overlay.color = Color("#0a0714cf")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel = UiSkin.column(13)
	_dialog = UiSkin.card(_panel, Color("#1e172e"), Color("#b1896c"), 20, 10)
	_scroll.add_child(_dialog)
	center.add_child(_scroll)
	_overlay.hide()
	_refit()


func _make_boss_panel(seat: int) -> PanelContainer:
	var card := UiSkin.column(2)
	var head := UiSkin.row(7)
	card.add_child(head)
	var portrait := Emblem.new()
	portrait.custom_minimum_size = Vector2(39, 40)
	head.add_child(portrait)
	var names := UiSkin.column(0)
	head.add_child(names)
	var nickname := UiSkin.title("Ведущий" if seat == 0 else "Напарник", 18)
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(nickname)
	var status := UiSkin.label("Подготовка", 12, UiSkin.DIM)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(status)
	var numbers := UiSkin.label("— / —", 12, UiSkin.PAPER)
	numbers.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(numbers)
	var bar := UiSkin.bar(UiSkin.CINDER if seat == 0 else UiSkin.TEAL, 10.0)
	card.add_child(bar)
	_hero_widgets.append({"nickname": nickname, "status": status, "hp": numbers, "bar": bar, "portrait": portrait, "target": 1.0, "hero": ""})
	var panel := UiSkin.card(card, Color("#1b162bea"), Color("#86645c") if seat == 0 else Color("#597e77"), 8, 5)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


func _ability_card(entry: Array) -> PanelContainer:
	var column := UiSkin.column(0)
	var key := UiSkin.label(str(entry[1]), 14, UiSkin.GOLD)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(key)
	var action := UiSkin.label(str(entry[2]), 13, UiSkin.PAPER)
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(action)
	var seconds := UiSkin.label("Готово", 12, UiSkin.TEAL)
	seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(seconds)
	var bar := UiSkin.bar(Color("#a882da"), 4)
	column.add_child(bar)
	var caption := UiSkin.card(column, Color("#211936ec"), Color("#77618c"), 5, 3)
	caption.custom_minimum_size = Vector2(86, 67)
	_skills[entry[0]] = {"name": action, "time": seconds, "bar": bar, "base": str(entry[2]), "target": .0}
	return caption


func _refit() -> void:
	if not is_instance_valid(_scroll):
		return
	var viewport_size := _surface.size
	if viewport_size.x <= 0:
		viewport_size = get_viewport().get_visible_rect().size
	var width := clampf(viewport_size.x - 42, 430, _wide_dialog_limit)
	_scroll.custom_minimum_size = Vector2(width, minf(viewport_size.y - 36, 490))
	_dialog.custom_minimum_size.x = width - 39


func _lookup(id: String) -> Dictionary:
	if not _lookup_cache.has(id):
		_lookup_cache[id] = _catalog.get_character(id) if _catalog else FALLBACK.get(id, {})
	return _lookup_cache[id]


func _ability_label(boss: String, slot: String, variant: String, fallback: String, info: Dictionary) -> String:
	var key := "%s/%s/%s" % [boss, slot, variant]
	if not _ability_labels.has(key):
		var supplied: Dictionary = _catalog.get_ability(boss, slot, variant) if _catalog else {}
		var ability: Dictionary = info.get("abilities", {}).get(slot, {})
		_ability_labels[key] = str(supplied.get("label", ability.get("label", info.get("ability_names", {}).get(slot, fallback))))
	return str(_ability_labels[key])


func _upgrade_label(id: String) -> String:
	if not _upgrade_labels.has(id):
		var entry: Dictionary = _catalog.get_upgrade(id) if _catalog else {}
		_upgrade_labels[id] = str(entry.get("name", "Временное усиление"))
	return str(_upgrade_labels[id])


func _state(seat: int) -> Dictionary:
	var found: Dictionary = _players.get(seat, _players.get(str(seat), {}))
	if found.is_empty():
		found = _config.get("players", {}).get(seat, {})
	return found


func set_partner_view(watching: bool) -> void:
	_watching_partner = watching
	if is_instance_valid(_reticle):
		_reticle.visible = _showing_modal.is_empty() and not watching
	if _active:
		_draw_readings()


func set_local_sync_wait(waiting: bool) -> void:
	_local_sync_wait = waiting
	if _active:
		_draw_readings()


func _draw_readings() -> void:
	for seat in [0, 1]:
		var hero := _state(seat)
		var controls: Dictionary = _hero_widgets[seat]
		var id := str(hero.get("boss", hero.get("hero", "")))
		var spec := _lookup(id)
		if id != controls.hero:
			controls.hero = id
			controls.portrait.show_boss(spec)
		controls.nickname.text = str(hero.get("nickname", hero.get("nick", "Ведущий" if seat == 0 else "Напарник")))
		var hp := maxf(0, float(hero.get("hp", hero.get("max_hp", 1.0))))
		var cap := maxf(1, float(hero.get("max_hp", 1.0)))
		controls.hp.text = "%d / %d" % [ceili(hp), roundi(cap)] if hero.has("max_hp") else "— / —"
		var paused := not Lan.seat_connected(seat)
		var down := bool(hero.get("down", hero.get("dead", false)))
		var progress := float(hero.get("revive_progress", 0))
		var phase := clampi(int(hero.get("phase", 1)), 1, 3)
		controls.status.text = "%s · %s" % [str(spec.get("name", "Босс")), "Нет связи" if paused else (
			"Воскрешение %d%%" % roundi(progress * 100.0) if down and progress > 0 else ("Пал · держите F рядом" if down else PHASES[phase]))]
		controls.status.add_theme_color_override("font_color", UiSkin.CINDER if down or paused else (UiSkin.GOLD if phase > 1 else UiSkin.DIM))
		controls.target = clampf(hp / cap, 0, 1)
		if _boot_targets:
			controls.bar.value = controls.target

	var player := _state(_local_seat)
	var boss := str(player.get("boss", player.get("hero", "")))
	var mine := _lookup(boss)
	var builds: Dictionary = _model.get("builds", _waves.get("builds", {}))
	_local_build = builds.get(_local_seat, builds.get(str(_local_seat), player.get("build", {})))
	var variants: Dictionary = _local_build.get("variants", player.get("variants", {}))
	var left: Dictionary = player.get("cooldown_seconds", {})
	var load: Dictionary = player.get("cooldowns", {})
	for id: String in _skills:
		var skill: Dictionary = _skills[id]
		var variant := str(variants.get(id, ""))
		skill.name.text = _ability_label(boss, id, variant, str(skill.base), mine)
		var frac := clampf(float(load.get(id, .0)), .0, 1.0)
		skill.target = frac
		var t := float(left.get(id, .0))
		skill.time.text = "%.1f с" % t if t >= .045 else ("…" if frac > .02 else "Готово")
		var hint: Dictionary = player.get("stance_hint", {})
		var why := str(DuoStanceHints.HINTS.get(str(hint.get("reason", "")), "")) if hint.get("slot", "") == id else ""
		if not why.is_empty():
			skill.time.text = why
		skill.time.add_theme_color_override("font_color", UiSkin.GOLD if not why.is_empty() else (UiSkin.DIM if frac > .02 else UiSkin.TEAL))
		if _boot_targets or frac > float(skill.bar.value) + .45:
			skill.bar.value = frac
	_boot_targets = false

	var wave := maxi(1, int(_waves.get("wave", 1)))
	var limit := int(_waves.get("max_waves", MODE_LIMIT.get(str(_config.get("mode", "quick")), 15)))
	var phase := str(_waves.get("phase", "idle"))
	_wave_label.text = "ВОЛНА  %d / %s" % [wave, ("∞" if limit <= 0 or bool(_waves.get("endless", false)) else str(limit))]
	var remain := int(_waves.get("enemies_remaining", _waves.get("remaining", 0)))
	var clock := maxf(0, float(_waves.get("seconds_left", .0)))
	if phase in ["break", "draft", "intermission"]:
		_wave_info.text = "Передышка · %ds" % ceili(clock) if clock > .0 else "Передышка"
	elif phase in ["victory", "win", "complete"]:
		_wave_info.text = "Осада отражена"
	elif phase in ["wave", "endless", "combat"]:
		_wave_info.text = "Героев осталось: %d" % remain
	else:
		_wave_info.text = "Готовимся к осаде"
	var encounter := str(_waves.get("encounter_name", ""))
	_encounter_label.text = encounter if phase in ["wave", "endless", "combat"] else ""
	_encounter_label.visible = not _encounter_label.text.is_empty()
	_tactic_hint.text = str(_waves.get("tactic_hint", "")) if phase in ["wave", "endless", "combat"] else ""

	var gold := int(_economy.get("team_gold", _economy.get("gold", _model.get("team_gold", 0))))
	_gold.text = "%d золота" % gold
	var perks: Variant = player.get("upgrades", _local_build.get("upgrades", []))
	var boost_count := int(player.get("upgrades_count", _local_build.get("picks", perks.size() if perks is Array or perks is Dictionary else 0)))
	_boosts.text = "Усилений: %d" % boost_count
	var links: Array = _local_build.get("resonances", [])
	var boon_value: Variant = _local_build.get("active_boon", "")
	var boon := str(boon_value.get("id", "")) if boon_value is Dictionary else (str(boon_value) if boon_value is String else "")
	if not boon.is_empty():
		_power.text = "Дар: " + _upgrade_label(boon)
	elif not links.is_empty() and links[0] is Dictionary:
		_power.text = "Связка: " + str(links[0].get("name", ""))
	else:
		_power.text = ""
	_power.visible = not _power.text.is_empty()
	var counts: Dictionary = _combat.get("minion_counts", {})
	var minion_count: Variant = counts.get(_local_seat, player.get("minion_count", player.get("minions", _combat.get("minion_count", 0))))
	if minion_count is Array or minion_count is Dictionary:
		minion_count = minion_count.size()
	_minions.text = "%d в бою" % int(minion_count)
	var theirs := int(counts.get(1 - _local_seat, 0))
	if theirs > 0:
		_minions.text += " · союзник %d" % theirs
	if _showing_modal == "stats":
		_update_stats_widgets()
	_build_hint.text = "B · Постройки" if _construction_available() else ""
	_build_hint.visible = not _build_hint.text.is_empty()
	_sync_route_widgets()
	if _offline:
		_network.text = "Напарник потерял связь" if Lan.is_host() else _connection_detail
	elif not Lan.world_pair_ready():
		_network.text = "Напарник загружает арену…" if Lan.is_world_ready(_local_seat) else "Загружаем арену…"
	elif _local_sync_wait or bool(_model.get("state_sync_wait", false)):
		_network.text = "Сверяем поле боя с напарником… Бой на паузе."
	elif float(_model.get("rejoin_seconds", 0.0)) > 0.0:
		_network.text = "Снова вместе! Бой через %d…" % ceili(float(_model.rejoin_seconds))
	else:
		_network.text = ""
	_network.visible = not _network.text.is_empty() and not _overlay.visible
	if not _local_sync_wait and not bool(_model.get("state_sync_wait", false)) and Lan.world_pair_ready() and float(_model.get("rejoin_seconds", 0.0)) <= 0.0 and phase in ["wave", "endless"] and wave == 1 and not _guide_seen and _guide_started == 0:
		_guide_started = Time.get_ticks_msec()
	var power := clampf(float(_combat.get("destruction", _model.get("destruction", 0.0))), 0, 1)
	_pair_bar.value = power
	var timer := float(_combat.get("pair_window", 0))
	var armed_by := int(_combat.get("pair_armed", -1))
	if timer > .0:
		_pair_status.text = "%s · T · %.1f с" % ["Вы готовы" if armed_by == _local_seat else "Напарник готов", timer]
	elif bool(_combat.get("pair_ready", false)):
		_pair_status.text = "КОНЕЦ СВЕТА · нажмите T оба"
	else:
		_pair_status.text = "Конец света · %d%%" % roundi(power * 100)
	var partner := _state(1 - _local_seat)
	var calls: Dictionary = _model.get("rally_calls", {})
	var mine_call: Dictionary = calls.get(_local_seat, {})
	var other_call: Dictionary = calls.get(1 - _local_seat, {})
	if bool(player.get("down", false)):
		_help.text = "Вы пали · G — позвать на помощь"
		if float(player.get("revive_progress", 0.0)) > 0.0:
			_help.text = "Напарник поднимает вас · %d%%" % mini(99, ceili(float(player.revive_progress) * 100.0))
		elif bool(mine_call.get("help", false)):
			_help.text = "Напарник спешит на помощь" if bool(mine_call.get("answered", false)) else "Вы позвали на помощь · ждите напарника"
		if not bool(partner.get("down", false)) and bool(partner.get("connected", true)):
			_help.text += " · C — к себе" if _watching_partner else " · C — вид напарника"
	elif bool(partner.get("down", false)):
		_help.text = _rescue_hint(player, partner, other_call)
	elif not other_call.is_empty():
		_help.text = ("К месту сбора: " if bool(other_call.get("answered", false)) else "Напарник зовёт: ") + _rally_bearing(other_call.pos, player.get("pos", Vector3.ZERO))
		if not bool(other_call.get("answered", false)):
			_help.text += " · V — иду"
	elif not mine_call.is_empty():
		_help.text = "Напарник идёт к вашей метке" if bool(mine_call.get("answered", false)) else "Метка сбора поставлена"
	else:
		_help.text = "G  Сбор    ·    F  Помощь    ·    TAB  Характеристики    ·    ESC  Меню"


func _rescue_hint(helper: Dictionary, fallen: Dictionary, request: Dictionary) -> String:
	var gate := int(_combat.get("aid_gate", Recovery.Aid.NONE))
	match gate:
		Recovery.Aid.COVER:
			return "Между вами укрытие · обойдите его, затем держите F"
		Recovery.Aid.OTHER_LEVEL:
			return "Вы на разной высоте · подойдите к напарнику на его уровне"
		Recovery.Aid.HIT:
			return "После удара · держите F, чтобы продолжить помощь"
		Recovery.Aid.DASH:
			return "Дождитесь конца рывка, затем держите F"
		Recovery.Aid.READY:
			var amount := float(fallen.get("revive_progress", 0.0))
			return "Не отпускайте F · %d%%" % mini(99, ceili(amount * 100.0)) if amount > 0.0 else "Удерживайте F, чтобы воскресить напарника"
	var origin: Variant = helper.get("pos")
	var point: Variant = fallen.get("pos")
	if not origin is Vector3 or not point is Vector3:
		return "Подойдите к павшему напарнику"
	var text := "На помощь: " + _rally_bearing(point, origin)
	if bool(request.get("help", false)) and not bool(request.get("answered", false)):
		text += " · V — иду"
	return text


func _rally_bearing(target: Vector3, origin: Vector3) -> String:
	var offset := Vector2(target.x - origin.x, target.z - origin.z)
	var distance := roundi(offset.length())
	if distance <= 2:
		return "вы на месте"
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return "%d м до метки" % distance
	var right := Vector2(camera.global_basis.x.x, camera.global_basis.x.z).normalized()
	var ahead := Vector2(-camera.global_basis.z.x, -camera.global_basis.z.z).normalized()
	var angle := atan2(offset.dot(right), offset.dot(ahead))
	var compass := ["впереди", "впереди справа", "справа", "сзади справа", "сзади", "сзади слева", "слева", "впереди слева"]
	return "%s · %d м" % [compass[posmod(roundi(angle / (PI * 0.25)), 8)], distance]


func _process(delta: float) -> void:
	if not _active:
		return
	var a := 1.0 if _reduced_motion else 1.0 - exp(-delta * 15.0)
	var guide_elapsed := Time.get_ticks_msec() - _guide_started
	_tactic_hint.visible = not _tactic_hint.text.is_empty() and _showing_modal.is_empty() and not _combo_line.visible and not _network.visible
	_guide.visible = not _local_sync_wait and not bool(_model.get("state_sync_wait", false)) and _guide_started > 0 and guide_elapsed < 9200 and _showing_modal.is_empty() and Lan.world_pair_ready() and float(_model.get("rejoin_seconds", 0.0)) <= 0.0
	if _guide.visible and guide_elapsed > 2800 and not _guide_saved:
		_guide_saved = true
		_guide_seen = true
		var prefs := ConfigFile.new()
		prefs.set_value("controls", "primer_seen", true)
		prefs.save(GUIDE_PATH)
	for hero: Dictionary in _hero_widgets:
		hero.bar.value = lerpf(float(hero.bar.value), float(hero.target), a)
	for label: Dictionary in _skills.values():
		label.bar.value = lerpf(float(label.bar.value), float(label.target), a)
	if not _route_pending.is_empty() and Time.get_ticks_msec() >= int(_route_pending.get("until", 0)):
		_route_pending.clear()
		_route_note = "Подтверждения пока нет. Если голос не появился, можно повторить."
		_sync_route_widgets()
	if not _shop_pending.is_empty() and Time.get_ticks_msec() >= int(_shop_pending.get("expiry", 0)):
		_shop_pending = {}
		_refresh_modal()
	if _combo_until > 0 and Time.get_ticks_msec() >= _combo_until:
		_combo_line.hide()
		_combo_until = 0
	_update_note()


func _read_team_route(value: Variant) -> void:
	if value is Dictionary and value.is_empty() and _route_card.is_empty() and _route_pending.is_empty(): return
	var before: String = str(_route_card.get("id", ""))
	_route_card = TeamRoute.read(value)
	if not _route_card.is_empty():
		var wave := int(_waves.get("wave", 0))
		var at_break := str(_waves.get("phase", "")) in ["break", "draft", "intermission"]
		var ballot: bool = _route_card.state in ["open", "normal"] or (_route_card.state == "accepted" and at_break)
		# A complete but delayed ballot cannot become actionable on a later
		# break just because it still has a plausible ID and two empty seats.
		if (ballot and (not at_break or int(_route_card.target_wave) != wave + 1)) or (not ballot and int(_route_card.target_wave) != wave):
			_route_card = {}
	if _route_card.is_empty() or _route_card.id != before or _route_card.state != "open" or not str(_route_card.votes[_local_seat]).is_empty():
		_route_pending.clear()
		_route_note = ""


func _route_break() -> bool:
	return _active and _result.is_empty() and not _route_card.is_empty() and str(_waves.get("phase", "")) in ["break", "draft", "intermission"] and str(_route_card.state) in ["open", "normal", "accepted"]


func _route_connected() -> bool:
	return not _offline and not _local_sync_wait and not bool(_model.get("state_sync_wait", false)) and bool(_model.get("world_pair_ready", true)) and float(_model.get("rejoin_seconds", 0.0)) <= 0.0


func _open_team_route() -> void:
	if _route_break() and not _offline and _showing_modal in ["", "draft"]: _set_panel("route")


func _team_route_panel() -> void:
	_route_view = TeamRoute.new()
	_route_view.build(_route_card, _vote_team_route, _set_panel.bind(""))
	_panel.add_child(_route_view)


func _vote_team_route(id: String, option: String, origin: int) -> void:
	# A saved signal from an old screen or break cannot cast on a newer one.
	if not _route_break() or not _route_connected() or _showing_modal != "route" or not is_instance_valid(_route_view) or _route_view.get_instance_id() != origin or not _route_view.is_visible_in_tree() or id != _route_card.id or _route_card.state != "open" or option not in ["normal", "risk"] or not str(_route_card.votes[_local_seat]).is_empty() or not _route_pending.is_empty(): return
	_route_note = ""
	_route_pending = {"id":id, "option":option, "until":Time.get_ticks_msec() + 2300}
	if not _send_team_route_action(id, option):
		_route_pending.clear()
		_route_note = "Голос не отправлен. Проверьте связь; обычный путь остаётся доступен."
	_sync_route_widgets()


func _send_team_route_action(id: String, option: String) -> bool:
	return Lan.submit_action("team_choice", {"id":id, "choice":option})


func _sync_route_widgets() -> void:
	if is_instance_valid(_route_banner):
		var banner := ""
		if not _route_card.is_empty():
			banner = "M · Маршрут вдвоём" if _route_card.state == "open" and _route_break() else TeamRoute.compact(_route_card, _local_seat)
			if _route_card.state == "active" and not _route_connected(): banner += " · на паузе"
		if _route_banner.text != banner: _route_banner.text = banner
		_route_banner.visible = not banner.is_empty()
	if is_instance_valid(_route_link) and _route_link.is_inside_tree():
		_route_link.visible = _route_break()
		if _route_link.visible:
			var summary := TeamRoute.ballot_label(_route_card, _local_seat)
			if _route_link.text != summary: _route_link.text = summary
			_route_link.tooltip_text = "Посмотреть оба голоса отдельно от ваших личных карт."
			_route_link.accessibility_description = _route_link.tooltip_text
	if is_instance_valid(_route_view) and _route_view.is_inside_tree() and not _route_card.is_empty():
		var names: Array[String] = []
		for seat in [0, 1]:
			var who: Dictionary = _state(seat)
			names.append(str(who.get("nickname", who.get("nick", ""))).left(24))
		var vote_seconds := float(_route_card.seconds_left)
		var ordinary_seconds := float(_waves.get("seconds_left", -1.0))
		if ordinary_seconds >= 0.0: vote_seconds = minf(vote_seconds, ordinary_seconds)
		_route_view.show_state(_route_card, _local_seat, names, _route_connected(), str(_route_pending.get("option", "")), _route_note, vote_seconds)


func _construction_available() -> bool:
	return str(_waves.get("phase", "")) in ["break", "draft", "intermission"] and not buildings().is_empty()


func buildings() -> Array:
	var value: Variant = _economy.get("buildings", _model.get("buildings", []))
	if value is Dictionary:
		return value.values()
	return value if value is Array else []


func _panel_name() -> String:
	if not _result.is_empty():
		return "result"
	if _chosen_panel == "leave":
		return "leave"
	if _offline:
		return "lost"
	if _chosen_panel == "route":
		if _route_break(): return "route"
		_chosen_panel = "" # Combat never waits for someone to close a vote panel.
	if _chosen_panel == "build":
		if _construction_available():
			return "build"
		_chosen_panel = ""
	if not _draft.is_empty():
		return "draft"
	return _chosen_panel


func _refresh_modal() -> void:
	if not _active:
		return
	var next := _panel_name()
	var identity := next
	match next:
		"draft":
			identity += str(_draft.get("offer_id", "")) + _pending_pick + _last_pick
		"route":
			identity += str(_route_card.get("id", "")) # Votes refresh in place, not via a destructive rebuild.
		"lost":
			identity += _connection_code
		"result":
			identity += str(_result.get("match_id", ""))
		"build":
			identity += str(_economy.get("team_gold", _economy.get("gold", 0))) + str(buildings()) + str(_shop_pending.get("id", ""))
	if is_instance_valid(_draft_shop_button):
		_draft_shop_button.visible = next == "draft" and _construction_available()
	if identity == _modal_id:
		return
	var previous := _showing_modal
	var new_visible_offer := next == "draft" and _drawn_offer_id != str(_draft.get("offer_id", ""))
	_drawn_offer_id = str(_draft.get("offer_id", "")) if next == "draft" else ""
	var rebuild_focus := previous == next and next in ["build", "result"]
	var focus_key := ""
	if previous in ["build", "route"] and next == "draft" and not _draft_cursor.is_empty() and _draft_cursor.get("offer") == _draft.get("offer_id") and _pending_pick.is_empty() and _last_pick.is_empty():
		# B visits the shared shop, but it does not consume your own offer. Restore
		# only a card from this exact private offer, never a lookalike in a new draft.
		focus_key = "draft:" + str(_draft_cursor.card)
	if rebuild_focus:
		var focused := get_viewport().gui_get_focus_owner()
		if is_instance_valid(focused) and _panel.is_ancestor_of(focused):
			focus_key = str(focused.get_meta(FOCUS_KEY, ""))
	var scroll_y := _scroll.scroll_vertical
	var was_open := not previous.is_empty()
	_showing_modal = next
	_modal_id = identity
	var blocks := not next.is_empty()
	_overlay.visible = blocks
	_reticle.visible = not blocks and not _watching_partner
	_network.visible = not _network.text.is_empty() and not blocks
	if blocks and not was_open:
		_held_pointer = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		modal_changed.emit(true)
	elif was_open and not blocks:
		if _held_pointer and _active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_held_pointer = false
		modal_changed.emit(false)
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	_modal_note = null
	_draft_shop_button = null
	_route_link = null
	_route_view = null
	_stats_widgets.clear()
	if not blocks:
		return
	_scroll.set_deferred("scroll_vertical", scroll_y if previous == next else 0)
	match next:
		"stats": _stats_panel()
		"draft": _draft_panel()
		"route": _team_route_panel()
		"lost": _lost_panel()
		"result": _result_panel()
		"build": _build_panel()
		"leave": _leave_panel()
		"controls": _control_panel()
		"comfort": _comfort_panel()
		_: _pause_panel()
	_sync_route_widgets()
	if previous != next or rebuild_focus or new_visible_offer or next == "route":
		_focus_dialog.call_deferred(focus_key)


func _focus_dialog(focus_key: String = "") -> void:
	if not is_instance_valid(_panel) or not _overlay.visible or not _panel.is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and _panel.is_ancestor_of(focused):
		return
	var first: Button
	var safe_return: Button
	var route_fallback: Button
	for node: Node in _panel.find_children("*", "Button", true, false):
		var button := node as Button
		if not button or not button.is_visible_in_tree() or button.disabled:
			continue
		var key := str(button.get_meta(FOCUS_KEY, ""))
		if not focus_key.is_empty() and key == focus_key:
			button.grab_focus()
			return
		if key == "route:open" and _showing_modal == "draft":
			route_fallback = button
			continue # A fresh private offer always starts on a card, never a team decision.
		if key == "shop:return":
			safe_return = button
		if not first and key != "result:earned":
			first = button # Keep the existing return action first, not the optional badge list.
	# An updated or pending quote can invalidate the selected purchase.
	# In that case choose the safe back action, not a different purchase.
	if not focus_key.is_empty() and safe_return:
		safe_return.grab_focus()
	elif first:
		first.grab_focus()
	elif route_fallback:
		route_fallback.grab_focus()


func _panel_heading(kicker: String, title: String, subtitle: String) -> void:
	_panel.add_child(UiSkin.tag(kicker, UiSkin.GOLD))
	_panel.add_child(UiSkin.title(title, 29))
	_panel.add_child(UiSkin.label(subtitle, 16, UiSkin.DIM, true))


func _draft_panel() -> void:
	_panel_heading("ДАР ПОСЛЕ ВОЛНЫ", "Выберите одно улучшение", "Выбор личный: нажмите 1–3, в том числе на цифровом блоке, или выберите мышью. Если время истечёт, игра назначит карту по умолчанию.")
	_route_link = UiSkin.button("Маршрут вдвоём [M]", _open_team_route)
	_route_link.name = "TeamRouteLink"
	_route_link.set_meta(FOCUS_KEY, "route:open")
	_route_link.custom_minimum_size.y = 36
	_route_link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route_link.visible = _route_break()
	_panel.add_child(_route_link)
	if not _last_pick.is_empty():
		var selected := str(_last_pick)
		for card: Dictionary in _draft.get("cards", []):
			if card.get("id") == _last_pick:
				selected = str(card.get("title", card.get("name", _last_pick)))
		_panel.add_child(UiSkin.tag(selected, UiSkin.TEAL))
		_panel.add_child(UiSkin.label("Время истекло: применена карта по умолчанию." if _used_default else "Улучшение получено. Ожидаем напарника и следующую волну.", 17, UiSkin.PAPER, true))
	else:
		var grid := HFlowContainer.new()
		grid.add_theme_constant_override("h_separation", 9)
		grid.add_theme_constant_override("v_separation", 8)
		_panel.add_child(grid)
		var cards: Array = _draft.get("cards", [])
		for i in range(mini(3, cards.size())):
			grid.add_child(_upgrade_card(cards[i], i))
	_draft_shop_button = UiSkin.button("Постройки [B]", _set_panel.bind("build"))
	_draft_shop_button.visible = _construction_available()
	_panel.add_child(_draft_shop_button)
	_modal_note = UiSkin.label("", 15, UiSkin.GOLD, true)
	_panel.add_child(_modal_note)
	_update_note()


func _upgrade_card(card: Dictionary, index: int) -> Button:
	var rarity := str(card.get("rarity", "common"))
	var ink := Color.from_string(str(card.get("color", "")), UiSkin.rarity_color(rarity))
	var button := UiSkin.button("", _choose_card.bind(index))
	var card_id := str(card.get("id", ""))
	button.set_meta(FOCUS_KEY, "draft:" + card_id)
	button.focus_entered.connect(_remember_card.bind(str(_draft.get("offer_id", "")), card_id))
	var width := clampf(_dialog.custom_minimum_size.x, 390, 830)
	button.custom_minimum_size = Vector2(maxf(165, (width - 70) / 3.0), 198)
	button.disabled = not _pending_pick.is_empty()
	button.add_theme_stylebox_override("normal", UiSkin.surface(Color("#272038"), ink.darkened(.23), 11, 5, 8))
	button.add_theme_stylebox_override("hover", UiSkin.surface(Color("#352742"), ink, 11, 5, 10))
	button.add_theme_stylebox_override("pressed", UiSkin.surface(Color("#482f44"), ink, 11, 5, 9))
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 10)
	button.add_child(margins)
	var info := UiSkin.column(5)
	margins.add_child(info)
	var heading := UiSkin.row(3)
	info.add_child(heading)
	heading.add_child(UiSkin.label(str(index + 1) + "   " + str(card.get("rarity_label", RARITIES.get(rarity, "Обычное"))), 13, ink))
	var icon := str(card.get("icon", ""))
	if not icon.is_empty() and icon.length() <= 10:
		UiSkin.flex(heading)
		heading.add_child(UiSkin.label(icon, 15, ink))
	var name := UiSkin.title(str(card.get("title", card.get("name", "?"))), 18)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name)
	info.add_child(UiSkin.label(str(card.get("description", "")), 14, UiSkin.DIM, true))
	var effect := str(card.get("effect_text", ""))
	if not effect.is_empty():
		info.add_child(UiSkin.label(effect, 13, UiSkin.PAPER, true))
	var res: Array = card.get("new_resonances", [])
	if not res.is_empty():
		info.add_child(UiSkin.label("Связка: " + str(res[0].get("name", "")), 13, UiSkin.TEAL, true))
	_style_ignore(margins)
	margins.minimum_size_changed.connect(func() -> void:
		if button.is_inside_tree():
			button.custom_minimum_size.y = maxf(198.0, margins.get_combined_minimum_size().y + 8.0))
	button.tooltip_text = "%s · %s" % [name.text, str(card.get("description", ""))]
	# The graphical card is built from child controls and Button.text is empty.
	# Give keyboard/screen-reader users the same rank, effect and combo preview.
	button.accessibility_name = "%d. %s. %s" % [index + 1, name.text, str(card.get("rarity_label", RARITIES.get(rarity, "Обычное")))]
	var spoken: Array[String] = []
	for detail: String in [str(card.get("description", "")), effect]:
		if not detail.is_empty(): spoken.append(detail)
	if not res.is_empty(): spoken.append("Связка: " + str(res[0].get("name", "")))
	button.accessibility_description = ". ".join(spoken)
	return button


func _remember_card(offer_id: String, card_id: String) -> void:
	if not offer_id.is_empty() and not card_id.is_empty() and _showing_modal == "draft" and _draft.get("offer_id") == offer_id:
		_draft_cursor = {"offer": offer_id, "card": card_id}


func _choose_card(index: int) -> void:
	var cards: Array = _draft.get("cards", [])
	if index < 0 or index >= cards.size() or not _pending_pick.is_empty() or not _last_pick.is_empty():
		return
	var card_id := str(cards[index].get("id", ""))
	var offer_id := str(_draft.get("offer_id", ""))
	if card_id.is_empty() or offer_id.is_empty():
		return
	_pending_pick = card_id
	if not Lan.submit_upgrade(offer_id, card_id):
		_pending_pick = ""
		if is_instance_valid(_modal_note):
			_modal_note.text = "Выбор не принят. Проверьте связь и попробуйте ещё раз."
		return
	_refresh_modal()


func _update_note() -> void:
	if not is_instance_valid(_modal_note):
		return
	if _showing_modal == "draft":
		var seconds := float(_waves.get("seconds_left", .0))
		if not _pending_pick.is_empty():
			_modal_note.text = "Ведущий подтверждает выбор…"
		else:
			_modal_note.text = "Следующая волна через %d с" % ceili(seconds) if seconds > 0 else ("Клавиши 1–3: выбрать карту" if _last_pick.is_empty() else "")
	elif _showing_modal == "build":
		var left := ceili(float(_waves.get("seconds_left", 0.0)))
		_modal_note.text = "Передышка ещё %d с" % left if left > 0 else ""
		if not _draft.is_empty() and _last_pick.is_empty():
			_modal_note.text += " · У вас ещё есть выбор улучшения" if left > 0 else "У вас ещё есть выбор улучшения"
	elif _showing_modal == "lost":
		_modal_note.text = _connection_detail if not Lan.is_host() else "Напарнику нужно вернуться в ту же комнату: " + Lan.invite_address()


func _lost_panel() -> void:
	_panel_heading("СЕТЕВАЯ ПАУЗА", "Напарник потерял связь" if Lan.is_host() else "Связь с ведущим потеряна",
		"Место в забеге сохранено. Закрывать комнату не нужно." if Lan.is_host() else "Если ведущий не закрыл комнату, можно вернуться к текущей волне.")
	_modal_note = UiSkin.label("", 15, UiSkin.GOLD, true)
	_panel.add_child(_modal_note)
	var actions := UiSkin.row()
	_panel.add_child(actions)
	if Lan.is_host():
		actions.add_child(UiSkin.button("Скопировать адрес", func() -> void: DisplayServer.clipboard_set(Lan.invite_address()), true))
	elif _connection_code == "unreachable":
		actions.add_child(UiSkin.button("Подключиться снова", func() -> void: Lan.reconnect_last(), true))
	actions.add_child(UiSkin.button("Покинуть забег", _set_panel.bind("leave")))
	_update_note()


func _set_panel(panel: String) -> void:
	_chosen_panel = panel
	_refresh_modal()


func _pause_panel() -> void:
	_panel_heading("МЕНЮ ЗАБЕГА", "Не отвлекайтесь от героев", "Открытое меню не останавливает бой у напарника.")
	_panel.add_child(UiSkin.label("WASD движение · мышь камера · ЛКМ/ПКМ атаки · Q E способности · R ульта · Shift рывок · Space прыжок · G позвать напарника · F возродить · T совместная ульта", 15, UiSkin.PAPER, true))
	_panel.add_child(UiSkin.button("Продолжить", _set_panel.bind(""), true))
	_panel.add_child(UiSkin.button("Характеристики", _set_panel.bind("stats")))
	_panel.add_child(UiSkin.button("Управление [F1]", _set_panel.bind("controls")))
	_panel.add_child(UiSkin.button("Экран и звук", _set_panel.bind("comfort")))
	if _construction_available():
		_panel.add_child(UiSkin.button("Постройки", _set_panel.bind("build")))
	_panel.add_child(UiSkin.button("Покинуть забег", _set_panel.bind("leave")))


func _comfort_panel() -> void:
	_panel_heading("ТОЛЬКО У ВАС", "Экран и звук", "Настройки применяются сразу. Напарник продолжает бой.")
	var details := UiSkin.column(6)
	_panel.add_child(details)
	for opt: Array in [["shake","Тряска камеры",true], ["reduced_motion","Уменьшить движение",false],
			["damage_numbers","Цифры урона",true]]:
		var toggle := CheckButton.new()
		var key: String = opt[0]
		toggle.text = opt[1]
		toggle.button_pressed = bool(_comfort.get(key, opt[2]))
		toggle.toggled.connect(_comfort_toggle.bind(key))
		details.add_child(toggle)
	var quality_line := UiSkin.row(10)
	details.add_child(quality_line)
	quality_line.add_child(UiSkin.label("Качество", 15, UiSkin.PAPER))
	var quality := OptionButton.new()
	quality.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for opt: Array in [["low","Производительность"], ["balanced","Баланс"], ["high","Высокая"]]:
		quality.add_item(opt[1])
		quality.set_item_metadata(quality.item_count - 1, opt[0])
		if opt[0] == _comfort.get("quality", "balanced"):
			quality.select(quality.item_count - 1)
	quality.item_selected.connect(func(index: int) -> void:
		local_preference_requested.emit("quality", quality.get_item_metadata(index)))
	quality_line.add_child(quality)
	_comfort_slider(details, "Чувствительность", "camera_sensitivity", .30, 2.30, .05, 1.0)
	_comfort_slider(details, "Общая громкость", "master_volume", 0.0, 1.0, .05, .8)
	_comfort_slider(details, "Музыка", "music_volume", 0.0, 1.0, .05, .65)
	_comfort_slider(details, "Эффекты", "effects_volume", 0.0, 1.0, .05, .8)
	_panel.add_child(UiSkin.button("Назад к меню забега", _set_panel.bind("pause"), true))


func _comfort_toggle(on: bool, key: String) -> void:
	local_preference_requested.emit(key, on)


func _comfort_slider(parent: VBoxContainer, caption: String, key: String, low: float, high: float, step: float,
		fallback: float) -> void:
	var row := UiSkin.row()
	parent.add_child(row)
	row.add_child(UiSkin.label(caption, 15, UiSkin.PAPER))
	UiSkin.flex(row)
	var initial := clampf(float(_comfort.get(key, fallback)), low, high)
	var amount := UiSkin.label("%d%%" % roundi(initial * 100.0), 15, UiSkin.GOLD)
	row.add_child(amount)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = initial
	slider.custom_minimum_size.y = 23
	slider.tooltip_text = caption
	slider.accessibility_name = caption
	slider.value_changed.connect(func(next: float) -> void:
		amount.text = "%d%%" % roundi(next * 100.0)
		local_preference_requested.emit(key, next))
	parent.add_child(slider)


func _control_panel() -> void:
	_panel_heading("ПАМЯТКА БОССА", "Управление", "Памятка открыта только у вас. Бой на стороне напарника продолжается.")
	for item: Array in GUIDE:
		var section := UiSkin.column(2)
		section.add_child(UiSkin.title(item[0], 19, UiSkin.GOLD))
		section.add_child(UiSkin.label(item[1], 15, UiSkin.PAPER, true))
		_panel.add_child(section)
	var difficulty := int(_config.get("difficulty", 2))
	if not Recovery.shares_break_heal(difficulty):
		var fraction := roundi(Recovery.unattended_fraction(difficulty) * 100.0)
		_panel.add_child(UiSkin.label("Подъём за 4 секунды вернёт %d%% здоровья. Если бросить напарника до конца волны, он встанет с %d%% и пропустит лечение передышки." % [roundi(Recovery.PARTNER_FRACTION * 100.0), fraction], 15, UiSkin.GOLD, true))
	_panel.add_child(UiSkin.button("Закрыть [F1]", _set_panel.bind(""), true))


func _leave_panel() -> void:
	_panel_heading("ВЫХОД ИЗ ЗАБЕГА", "Покинуть игру?",
		"Вы ведущий: закрытие комнаты завершит этот забег для обоих." if Lan.is_host() else "Ваше место останется в забеге. Пока ведущий держит комнату, можно переподключиться.")
	_panel.add_child(UiSkin.button("Остаться", _set_panel.bind(""), true))
	_panel.add_child(UiSkin.button("Выйти в главное меню", func() -> void: Lan.leave(true)))


func _stats_table(players: Dictionary, live: bool = false) -> void:
	var table := GridContainer.new()
	table.columns = 3
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("h_separation", 14)
	table.add_theme_constant_override("v_separation", 10)
	_panel.add_child(table)
	table.add_child(UiSkin.label("Показатель", 15, UiSkin.DIM))
	for seat in [0, 1]:
		var data: Dictionary = players.get(seat, players.get(str(seat), {}))
		var nickname := str(data.get("nickname", data.get("nick", _state(seat).get("nickname", "Босс %d" % (seat + 1)))))
		var label := UiSkin.title(nickname, 18, UiSkin.GOLD if seat == 0 else UiSkin.TEAL)
		label.clip_text = true
		label.custom_minimum_size.x = 125
		table.add_child(label)
	for line: Array in STATS:
		table.add_child(UiSkin.label(line[0], 16, UiSkin.PAPER))
		for seat in [0, 1]:
			var data: Dictionary = players.get(seat, players.get(str(seat), {}))
			var label := UiSkin.label(_stat_number(data, line[1]), 16, UiSkin.PAPER)
			table.add_child(label)
			if live:
				_stats_widgets.append({"label": label, "seat": seat, "keys": line[1]})


static func _stat_number(player: Dictionary, keys: Array) -> String:
	var stats: Dictionary = player.get("stats", player)
	for key: String in keys:
		if stats.has(key):
			return str(roundi(float(stats[key])))
	return "0"


func _update_stats_widgets() -> void:
	for node: Dictionary in _stats_widgets:
		if is_instance_valid(node.label):
			node.label.text = _stat_number(_state(int(node.seat)), node.keys)

func _stats_panel() -> void:
	_panel_heading("ЛЕТОПИСЬ ДУЭТА", "Характеристики", "У каждого босса свой вклад в оборону трона.")
	var form := str(_local_build.get("form_name", ""))
	if not form.is_empty():
		_panel.add_child(UiSkin.tag(form, UiSkin.TEAL))
	var resonance_rows: Array = _local_build.get("resonances", [])
	for link: Variant in resonance_rows.slice(0, 3):
		if link is Dictionary:
			_panel.add_child(UiSkin.label("%s · %s" % [str(link.get("name", "")), str(link.get("description", ""))], 15, UiSkin.TEAL, true))
	var relics := _visible_relics()
	if not relics.is_empty():
		_panel.add_child(UiSkin.title("Активные реликвии", 21))
		for relic: Dictionary in relics:
			_panel.add_child(UiSkin.label("%s · %s" % [relic.name, relic.summary], 15, UiSkin.PAPER, true))
	_stats_table(_players, true)
	_panel.add_child(UiSkin.button("Вернуться в бой [TAB]", _set_panel.bind(""), true))


func _visible_relics() -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	var claims: Variant = _local_build.get("relics", [])
	if not _catalog or not claims is Array:
		return selected
	for value: Variant in claims.slice(0, 8):
		if not value is String:
			continue
		var id := String(value).trim_prefix("relic.")
		if not _relic_labels.has(id):
			var catalogue: Dictionary = _catalog.get_relic(id) if _catalog.has_method("get_relic") else {}
			var upgrade: Dictionary = _catalog.get_upgrade("relic." + id)
			# Pack cards have their own upgrade IDs, not necessarily relic.<effect>.
			# Prefer the effect's explicit title; legacy effects use the old upgrade label.
			var title := str(catalogue.get("name", "")).strip_edges()
			if title.is_empty(): title = str(upgrade.get("name", ""))
			_relic_labels[id] = {"name": title, "summary": str(catalogue.get("summary", upgrade.get("description", "")))} if not title.is_empty() else {}
		if not _relic_labels[id].is_empty():
			selected.append(_relic_labels[id])
	return selected


func _result_panel() -> void:
	var win := bool(_result.get("victory", _result.get("win", _result.get("won", str(_result.get("outcome", "")) in ["victory", "win"]))))
	var finished := int(_result.get("completed_waves", _result.get("wave", _waves.get("wave", 1))))
	var elapsed := maxi(0, roundi(float(_result.get("active_seconds", _waves.get("active_elapsed", 0.0)))))
	var setting := str(MODE_TITLE.get(_result.get("mode", _config.get("mode", "quick")), "Локальный забег"))
	_panel_heading("ИТОГИ ОСАДЫ", ("Забег окончен" if bool(_result.get("retired", false)) else ("Трон выстоял" if win else "Трон пал")),
		"Пройдено волн: %d · %s · %02d:%02d" % [finished, setting, floori(elapsed / 60.0), elapsed % 60])
	var arena_id := str(_result.get("arena_id", _config.get("arena_id", "citadel")))
	var day := str(_result.get("challenge_day", _config.get("challenge_day", "")))
	if not day.is_empty():
		_panel.add_child(UiSkin.tag("ИСПЫТАНИЕ ДНЯ · " + day + " UTC", UiSkin.GOLD))
	_panel.add_child(UiSkin.label(str(ARENA_TITLE.get(arena_id, ARENA_TITLE.citadel)), 14, UiSkin.DIM, true))
	var players: Dictionary = _result.get("players", _result.get("stats", _players))
	var local: Dictionary = players.get(_local_seat, players.get(str(_local_seat), {}))
	var reward := int(_local_reward.get("crystals", local.get("crystals", _result.get("crystals", 0))))
	var xp := int(_local_reward.get("xp", 0))
	if reward > 0 or xp > 0:
		var personal := HFlowContainer.new()
		personal.add_theme_constant_override("h_separation", 10)
		personal.add_theme_constant_override("v_separation", 4)
		_panel.add_child(personal)
		if reward > 0:
			personal.add_child(UiSkin.tag("+%d КРИСТАЛЛОВ ВЛАСТИ" % reward, UiSkin.GOLD))
		if xp > 0:
			var level := int(_local_reward.get("mastery_level", 0))
			var level_text := " · уровень %d" % level if level > 0 else ""
			personal.add_child(UiSkin.label("+%d опыта мастерства%s" % [xp, level_text], 15, UiSkin.TEAL))
	var next_boss := _next_boss_hint(_local_reward)
	if not next_boss.is_empty():
		_panel.add_child(UiSkin.label(next_boss, 15, UiSkin.DIM, true))
	var reward_error := str(_local_reward.get("error", ""))
	if reward_error in ["profile_unreadable", "unsupported_profile", "profile_busy", "write_failed", "receipt_history_full"]:
		_panel.add_child(UiSkin.label("Не удалось сохранить награду. Существующий профиль не заменён.", 15, UiSkin.CINDER, true))
	if "difficulty.nightmare" in _local_reward.get("new_unlocks", []):
		_panel.add_child(UiSkin.label("Открыта кошмарная сложность для вашей комнаты.", 15, UiSkin.GOLD))
	var starts: Array = _local_reward.get("new_openings", [])
	var schools: Array = _local_reward.get("new_school", [])
	var progress_note := "Открыта школа совета: %s. " % str(schools.back()) if not schools.is_empty() else ""
	if starts.size() == 1:
		progress_note += "Новый стартовый приём: %s. Выберите его в лобби перед следующим забегом." % str(starts[0])
	elif starts.size() > 1:
		progress_note += "Новых стартовых приёмов: %d. Посмотрите их у освоенных боссов в лобби." % starts.size()
	elif not schools.is_empty():
		progress_note += "Теперь освоенным боссам проще открыть стартовые приёмы."
	if not progress_note.is_empty():
		_panel.add_child(UiSkin.label(progress_note, 15, UiSkin.TEAL, true))
	var earned: Array = _local_reward.get("new_achievements", [])
	if not earned.is_empty() and earned[0] is Dictionary:
		var first := str(earned[0].get("name", ""))
		if earned.size() == 1:
			_panel.add_child(UiSkin.label("Новое достижение: " + first, 15, UiSkin.TEAL, true))
		else:
			# More than one badge often arrives on a first victory. A native popup
			# gives every name without making a small results pane any longer.
			var more := MenuButton.new()
			more.text = "Достижения: %s  +%d ▾" % [first, earned.size() - 1]
			more.tooltip_text = "Все достижения, полученные в этом забеге"
			more.focus_mode = Control.FOCUS_ALL
			more.set_meta(FOCUS_KEY, "result:earned")
			more.add_theme_color_override("font_color", UiSkin.TEAL)
			more.add_theme_font_size_override("font_size", 15)
			more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var descriptions: Dictionary = {}
			for goal: Dictionary in _local_reward.get("profile", {}).get("career", {}).get("achievements", []):
				descriptions[str(goal.get("id", ""))] = str(goal.get("description", ""))
			for goal: Dictionary in earned:
				more.get_popup().add_item(str(goal.name))
				more.get_popup().set_item_tooltip(more.get_popup().item_count - 1, str(descriptions.get(str(goal.get("id", "")), "")))
			_panel.add_child(more)
	var row := UiSkin.row()
	_panel.add_child(row)
	if Lan.is_host():
		row.add_child(UiSkin.button("Вернуться в лобби", func() -> void: Lan.return_to_lobby(), true))
	else:
		_panel.add_child(UiSkin.label("Можно остаться в комнате и дождаться ведущего.", 15, UiSkin.DIM, true))
	row.add_child(UiSkin.button("В главное меню", func() -> void: Lan.leave(false)))
	# Informational only: action focus, private receipts and ordinary results
	# stay where they were. A returning player can trust the terminal record
	# even if they missed the objective's last world snapshot.
	var route_receipt := TeamRoute.result_caption(_result.get("team_route_receipt")) if day.is_empty() else ""
	if not route_receipt.is_empty():
		var recap := UiSkin.label(route_receipt, 14, UiSkin.PAPER, true)
		recap.name = "TeamRouteRecap"
		recap.focus_mode = Control.FOCUS_NONE
		_panel.add_child(recap)
	# Keep the earned total and actionable next reward in view even when keyboard focus
	# follows these actions. The shared statistics remain in the same scrollable pane.
	_stats_table(players)


static func _next_boss_hint(receipt: Dictionary) -> String:
	if not bool(receipt.get("ok", false)):
		return ""
	var profile: Dictionary = receipt.get("profile", {})
	var next: Dictionary = {}
	for candidate: Variant in profile.get("catalog", []):
		if not candidate is Dictionary or candidate.get("category") != "hero" or not candidate.get("implemented", false) or candidate.get("unlocked", false):
			continue
		if int(candidate.get("cost", 0)) <= 0 or str(candidate.get("name", "")).is_empty():
			continue
		if next.is_empty() or int(candidate.cost) < int(next.cost):
			next = candidate
	if next.is_empty():
		return ""
	var remaining := int(next.cost) - int(profile.get("crystals", 0))
	if remaining <= 0:
		return "Можно открыть: %s · %d крист." % [str(next.name), int(next.cost)]
	return "%s: ещё %d крист. до открытия." % [str(next.name), remaining]


func _build_panel() -> void:
	_panel_heading("КОРОЛЕВСТВО · ПЕРЕДЫШКА", "Постройки", "Оба игрока тратят общую казну. Цена подтверждается ведущим.")
	var gold := int(_economy.get("team_gold", _economy.get("gold", 0)))
	var slots := 0
	for item: Variant in buildings():
		if item is Dictionary and int(item.get("slot", -1)) >= 0:
			slots += 1
	_panel.add_child(UiSkin.label("%d золота · Мест занято: %d / 6" % [gold, slots], 17, UiSkin.GOLD))
	_modal_note = UiSkin.label("", 14, UiSkin.TEAL, true)
	_panel.add_child(_modal_note)
	for item: Variant in buildings():
		if not item is Dictionary:
			continue
		var cost := int(item.get("cost", item.get("next_cost", 0)))
		var level := int(item.get("level", 0))
		var limit := int(item.get("max_level", 5))
		var id := str(item.get("id", item.get("kind", "")))
		var row := UiSkin.row(9)
		var details := UiSkin.column(2)
		details.add_child(UiSkin.title(str(item.get("name", id)), 19))
		details.add_child(UiSkin.label(str(item.get("description", "")), 14, UiSkin.DIM, true))
		var durability := int(item.get("hp", 0))
		var max_hp := int(item.get("max_hp", 0))
		var health := " · Прочность %d / %d" % [durability, max_hp] if max_hp > 0 and level > 0 else ""
		details.add_child(UiSkin.label("Уровень %d / %d%s" % [level, limit, health], 13, UiSkin.PAPER, true))
		var reason := str(item.get("disabled_reason", ""))
		var can_buy := bool(item.get("available", true)) and cost >= 0 and gold >= cost and level < limit and not id.is_empty()
		var waiting: bool = _shop_pending.get("id") == id
		if not can_buy and not reason.is_empty():
			details.add_child(UiSkin.label(reason, 13, UiSkin.CINDER, true))
		row.add_child(details)
		var label := "На пределе" if level >= limit else ("Проверяем…" if waiting else "%s · %d" % ["Построить" if level == 0 else "Улучшить", cost])
		var purchase := UiSkin.button(label, _buy_building.bind(id, level, cost), false)
		purchase.set_meta(FOCUS_KEY, "shop:buy:" + id)
		purchase.tooltip_text = reason if not reason.is_empty() else "Потратить %d из общей казны" % cost
		purchase.accessibility_name = "%s. %s" % [str(item.get("name", id)), label]
		purchase.accessibility_description = purchase.tooltip_text
		purchase.disabled = waiting or not can_buy or not _shop_pending.is_empty()
		purchase.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(purchase)
		_panel.add_child(UiSkin.card(row, Color("#251d36"), UiSkin.LINE, 9, 3))
	var close := UiSkin.button("К улучшениям" if not _draft.is_empty() else "Закрыть постройки", _set_panel.bind(""), true)
	close.set_meta(FOCUS_KEY, "shop:return")
	_panel.add_child(close)
	_update_note()


func _buy_building(id: String, level: int, cost: int) -> void:
	if not _construction_available() or not _shop_pending.is_empty():
		return
	# Send the offer displayed on this button, never the price of a subsequent tier.
	# The host validates the quote again before spending any shared gold.
	if Lan.submit_action("build", {"id": id, "level": level, "cost": cost}):
		_shop_pending = {"id": id, "level": level, "expiry": Time.get_ticks_msec() + 750}
		_refresh_modal()

func present_event(event: Dictionary) -> void:
	if not _active or str(event.get("kind", "")) != "pair_combo":
		return
	if event.has("at") and float(_combat.get("t", event.at)) - float(event.at) > 1.5:
		return
	var event_id: Variant = event.get("id", 0)
	if event_id and _event_seen.has(event_id):
		return
	if event_id:
		if _event_seen.size() > 90:
			_event_seen.clear()
		_event_seen[event_id] = true
	_combo_line.text = str(event.get("label", "Конец света"))
	_combo_until = Time.get_ticks_msec() + 2400
	_combo_line.show()

func _input(event: InputEvent) -> void:
	if not _active or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if _showing_modal == "draft" and (code in [KEY_1, KEY_2, KEY_3] or code in [KEY_KP_1, KEY_KP_2, KEY_KP_3]):
		if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed:
			return # OS/accessibility chords are never a purchase or personal pick.
		if code in [KEY_KP_1, KEY_KP_2, KEY_KP_3] and event.keycode not in [0, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_1, KEY_2, KEY_3]:
			return # With Num Lock off the keypad can be a navigation key.
		_choose_card(code - KEY_KP_1 if code >= KEY_KP_1 else code - KEY_1)
	elif code == KEY_M and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed) and _showing_modal in ["", "draft", "route"] and _route_break():
		if _showing_modal == "route": _set_panel("")
		else: _open_team_route()
	elif code == KEY_ESCAPE:
		if _showing_modal in ["lost", "result", "draft"]:
			return
		_set_panel("pause" if _showing_modal.is_empty() else "")
	elif code == KEY_F1 and _showing_modal in ["", "pause", "controls"]:
		_set_panel("" if _showing_modal == "controls" else "controls")
	elif code == KEY_TAB and _showing_modal in ["", "stats"]:
		_set_panel("stats" if _showing_modal.is_empty() else "")
	elif code == KEY_B and _construction_available() and _showing_modal in ["", "build", "draft"]:
		_set_panel("build" if _showing_modal != "build" else "")
	else:
		return
	get_viewport().set_input_as_handled()
