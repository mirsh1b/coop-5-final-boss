extends Node

const Preview := preload("res://scripts/menu_vista.gd")
const Match = preload("res://scripts/network_match.gd")
const MENU_PATH := "res://ui/main_menu.tscn"
const Profile = preload("res://scripts/progression/profile_store.gd")

var lan: Node
var real_menu: Node
var active_match: Node3D
var _profile: RefCounted
var _preferences: Dictionary = {}

var backdrop: Node3D
var shell: CanvasLayer

func _ready() -> void:
	lan = get_node_or_null("/root/Lan")
	_profile = Profile.new("user://boss_profile.json", is_instance_valid(lan) and lan.has_method("set_draft_unlocks"))
	if is_instance_valid(lan):
		_profile.call("load_from_disk")
	_show_menu()
	if is_instance_valid(lan):
		lan.connect("match_started", _match_started)
		lan.connect("room_closed", _room_closed)
		if lan.has_signal("lobby_returned"):
			lan.connect("lobby_returned", _lobby_returned)
	print("BOSS BROTHERS: project entry loaded")

func _show_menu() -> void:
	if is_instance_valid(backdrop):
		backdrop.show()
	else:
		backdrop = Preview.new()
		backdrop.name = "MenuVista"
		add_child(backdrop)
	if is_instance_valid(real_menu):
		if real_menu.has_method("set_menu_visible"):
			real_menu.call("set_menu_visible", true)
		return
	if is_instance_valid(lan) and ResourceLoader.exists(MENU_PATH, "PackedScene"):
		var menu_layer := CanvasLayer.new()
		menu_layer.name = "LobbyLayer"
		menu_layer.layer = 12
		add_child(menu_layer)
		real_menu = (load(MENU_PATH) as PackedScene).instantiate()
		if real_menu.has_method("bind_profile"):
			real_menu.call("bind_profile", _profile)
		menu_layer.add_child(real_menu)
		if real_menu.has_method("preferences"):
			_preferences = real_menu.call("preferences")
		if real_menu.has_signal("preferences_changed"):
			real_menu.connect("preferences_changed", _settings_changed)
		return
	if not is_instance_valid(shell):
		_make_splash()
	else:
		shell.show()

func _match_started(config: Dictionary) -> void:
	if is_instance_valid(active_match):
		_drop_match()
	if is_instance_valid(backdrop):
		backdrop.hide()
		# Remove the menu's camera/environment from the active game viewport.
		backdrop.queue_free()
		backdrop = null
	if is_instance_valid(real_menu) and real_menu.has_method("set_menu_visible"):
		real_menu.call("set_menu_visible", false)
	if is_instance_valid(shell):
		shell.hide()
	active_match = Match.new().with_room(lan, config)
	active_match.name = "LanMatch"
	active_match.connect("setup_failed", _match_failed)
	active_match.connect("local_run_result", _record_result)
	active_match.call("apply_preferences", _preferences)
	add_child(active_match)

func _settings_changed(prefs: Dictionary) -> void:
	_preferences = prefs.duplicate()
	if is_instance_valid(active_match):
		active_match.call("apply_preferences", _preferences)

func _drop_match() -> void:
	if is_instance_valid(active_match):
		remove_child(active_match)
		active_match.queue_free()
		active_match = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _match_failed(detail: String) -> void:
	push_warning(detail)
	_drop_match()
	_show_menu()
	if is_instance_valid(lan):
		lan.call("leave")

func _room_closed(_detail: String = "") -> void:
	_drop_match()
	_show_menu()

func _lobby_returned(_data: Variant = null) -> void:
	_drop_match()
	_show_menu()

func _record_result(result: Dictionary) -> void:
	if not is_instance_valid(lan) or not is_instance_valid(_profile):
		return
	var seat := int(lan.call("local_seat"))
	var members: Dictionary = result.get("players", {})
	var member: Dictionary = members.get(seat, members.get(str(seat), {}))
	if seat not in [0, 1] or member.is_empty():
		return
	var receipt := {
		"run_id": String(result.get("run_id", "")),
		"boss": String(member.get("boss", "")),
		"waves_cleared": int(result.get("completed_waves", 0)),
		"mode": String(result.get("mode", "quick")),
		"difficulty": int(result.get("difficulty", 2)),
		"outcome": "win" if bool(result.get("victory", false)) else "defeat",
	}
	var local_reward: Dictionary = _profile.call("award_run", receipt)
	if is_instance_valid(active_match):
		var player_hud: Variant = active_match.get("hud")
		if is_instance_valid(player_hud) and player_hud.has_method("set_local_reward"):
			player_hud.call("set_local_reward", local_reward)

func _make_splash() -> void:
	shell = CanvasLayer.new()
	shell.name = "TitleShell"
	add_child(shell)
	var surface := Control.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_child(surface)
	var padding := MarginContainer.new()
	padding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	padding.add_theme_constant_override("margin_left", 54)
	padding.add_theme_constant_override("margin_right", 32)
	padding.add_theme_constant_override("margin_top", 36)
	padding.add_theme_constant_override("margin_bottom", 30)
	surface.add_child(padding)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 11)
	padding.add_child(column)
	var intro := _label("ТРОННЫЙ ЗАЛ · КООПЕРАТИВ НА ДВОИХ", 14, Color("#ffbd80"))
	column.add_child(intro)
	column.add_child(_label("BOSS\nBROTHERS", 54, Color("#fff2db")))
	column.add_child(_label("Мы финальные боссы", 23, Color("#d1c2d6")))
	var stretch := Control.new()
	stretch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stretch)
	column.add_child(_label("Сборка проекта · Godot 4", 13, Color("#c4adbd")))

func _label(value: String, pixels: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_outline_color", Color("#170f1b"))
	label.add_theme_constant_override("outline_size", 5)
	return label
