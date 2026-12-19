extends Node

const Preview := preload("res://scripts/menu_vista.gd")
const Match = preload("res://scripts/network_match.gd")
const Solo = preload("res://scripts/solo_session.gd")
const LanRules = preload("res://autoload/lan_session.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const MENU_PATH := "res://ui/main_menu.tscn"
const AUDIO_PATH := "res://addons/boss_audio/runtime.gd"
const Profile = preload("res://scripts/progression/profile_store.gd")

var lan: Node
var real_menu: Node
var active_match: Node3D
var _solo_session: Node
var _profile: RefCounted
var _preferences: Dictionary = {}
var _audio_runtime: Node
var _quitting := false
var _application_has_focus := true

var backdrop: Node3D
var shell: CanvasLayer

func _ready() -> void:
	get_tree().auto_accept_quit = false
	lan = get_node_or_null("/root/Lan")
	_profile = Profile.new("user://boss_profile.json", is_instance_valid(lan) and lan.has_method("set_draft_unlocks"))
	if is_instance_valid(lan):
		_profile.call("load_from_disk")
	_initialize_optional_audio()
	_show_menu()
	if is_instance_valid(lan):
		lan.connect("match_started", _match_started)
		lan.connect("room_closed", _room_closed)
		if lan.has_signal("previous_result_received"):
			lan.connect("previous_result_received", _record_returned_result)
		if lan.has_signal("lobby_returned"):
			lan.connect("lobby_returned", _lobby_returned)
	print("BOSS BROTHERS: project entry loaded")

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			if is_inside_tree() and is_node_ready():
				request_quit()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_application_has_focus = what == NOTIFICATION_APPLICATION_FOCUS_IN
			if not _quitting and is_instance_valid(active_match):
				active_match.call("set_local_window_focus", _application_has_focus)

func request_quit() -> void:
	if _quitting or not is_inside_tree():
		return
	_quitting = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_audio_runtime) and _audio_runtime.has_method("shutdown"):
		_audio_runtime.call("shutdown")
	if is_instance_valid(_solo_session):
		_finish_solo(_solo_session)
	elif is_instance_valid(lan):
		lan.call("leave", true)
	# The mixer retires its streaming playbacks on its own thread.
	await get_tree().create_timer(0.24, true, false, true).timeout
	get_tree().quit()

func _initialize_optional_audio() -> void:
	if not ResourceLoader.exists(AUDIO_PATH, "GDScript"):
		return
	var script := load(AUDIO_PATH) as GDScript
	if script == null or not script.can_instantiate():
		return
	var module: Object = script.new()
	if module is Node and module.has_method("play") and module.has_method("set_music"):
		_audio_runtime = module
		_audio_runtime.name = "LocalSoundscape"
		add_child(_audio_runtime)
	elif module is Node:
		module.free()

func _mix_audio(prefs: Dictionary) -> void:
	if is_instance_valid(_audio_runtime) and _audio_runtime.has_method("set_mix"):
		_audio_runtime.call("set_mix", clampf(float(prefs.get("master_volume", 0.8)), 0.0, 1.0),
			clampf(float(prefs.get("music_volume", 0.65)), 0.0, 1.0), clampf(float(prefs.get("effects_volume", 0.8)), 0.0, 1.0))

func _menu_confirmed() -> void:
	if not _quitting and is_instance_valid(_audio_runtime):
		_audio_runtime.call("play", "ui_confirm")

func _calm_menu() -> void:
	if is_instance_valid(_audio_runtime):
		_audio_runtime.call("set_music", "menu")

func _show_menu() -> void:
	if _quitting:
		return
	if is_instance_valid(backdrop):
		backdrop.show()
	else:
		backdrop = Preview.new()
		backdrop.name = "MenuVista"
		add_child(backdrop)
	_refresh_preview_detail()
	if is_instance_valid(real_menu):
		if real_menu.has_method("set_menu_visible"):
			real_menu.call("set_menu_visible", true)
		_calm_menu()
		return
	if is_instance_valid(lan) and ResourceLoader.exists(MENU_PATH, "PackedScene"):
		var menu_layer := CanvasLayer.new()
		menu_layer.name = "LobbyLayer"
		menu_layer.layer = 12
		add_child(menu_layer)
		real_menu = (load(MENU_PATH) as PackedScene).instantiate()
		if real_menu.has_method("bind_profile"):
			real_menu.call("bind_profile", _profile)
		if real_menu.has_method("set_external_audio_mix"):
			real_menu.call("set_external_audio_mix", is_instance_valid(_audio_runtime) and _audio_runtime.has_method("set_mix"))
		if real_menu.has_method("set_solo_launcher"):
			real_menu.call("set_solo_launcher", start_solo)
		menu_layer.add_child(real_menu)
		if real_menu.has_method("preferences"):
			_preferences = real_menu.call("preferences")
			_mix_audio(_preferences)
			_refresh_preview_detail()
		if real_menu.has_signal("exit_requested"):
			real_menu.connect("exit_requested", request_quit)
		if real_menu.has_signal("ui_confirmed"):
			real_menu.connect("ui_confirmed", _menu_confirmed)
		if real_menu.has_signal("preferences_changed"):
			real_menu.connect("preferences_changed", _settings_changed)
		_calm_menu()
		return
	if not is_instance_valid(shell):
		_make_splash()
	else:
		shell.show()
	_calm_menu()

func start_solo(nickname: String, boss: String, mode: String, difficulty: int, arena_id: String) -> Error:
	if _quitting or not is_instance_valid(_profile) or is_instance_valid(active_match) or is_instance_valid(_solo_session):
		return ERR_BUSY
	if is_instance_valid(lan) and not bool(lan.call("can_start_local_practice")):
		return ERR_BUSY
	var clean := LanRules.sanitize_nickname(nickname)
	if clean.is_empty() or mode != "quick" or difficulty < 1 or difficulty > 3 or not Catalog.is_enabled(boss):
		return ERR_INVALID_PARAMETER
	if not bool(_profile.call("is_unlocked", "hero." + boss)):
		return ERR_UNAUTHORIZED
	if not LanRules.available_arenas().has(arena_id):
		return ERR_UNAVAILABLE
	var player := {"boss": boss, "nickname": clean, "connected": true, "draft_unlocks": _profile.call("draft_unlocks")}
	var starts: Dictionary = _profile.call("opening_styles")
	if starts.has(boss):
		player["opening_style"] = starts[boss]
	var cfg := {
		"match_id": "practice:" + Crypto.new().generate_random_bytes(12).hex_encode(),
		"solo": true, "mode": mode, "difficulty": difficulty, "arena_id": arena_id, "seed": randi(),
		"players": {0: player},
	}
	var session := Solo.new(cfg)
	_solo_session = session
	session.name = "LocalPractice"
	session.room_closed.connect(_solo_closed.bind(session))
	session.lobby_returned.connect(_solo_returned.bind(session))
	add_child(session)
	_mount_match(session, cfg, true)
	return OK

func _solo_returned(session: Node) -> void:
	_finish_solo.call_deferred(session)

func _solo_closed(_detail: String, session: Node) -> void:
	_finish_solo.call_deferred(session)

func _finish_solo(session: Node) -> void:
	if not is_instance_valid(session) or session != _solo_session:
		return
	_drop_match()
	_solo_session = null
	remove_child(session)
	session.queue_free()
	_show_menu()
	if not _quitting and is_instance_valid(real_menu) and real_menu.has_method("show_solo_setup"):
		real_menu.call("show_solo_setup")

func _match_started(config: Dictionary) -> void:
	if not _quitting and not is_instance_valid(_solo_session):
		_mount_match(lan, config)

func _mount_match(link: Node, config: Dictionary, solo := false) -> void:
	if is_instance_valid(active_match):
		_drop_match()
	if is_instance_valid(backdrop):
		backdrop.hide()
		# Remove the menu's camera/environment from the active game viewport.
		backdrop.queue_free()
		backdrop = null
	if is_instance_valid(real_menu):
		if real_menu.has_method("preferences"):
			_preferences = real_menu.call("preferences")
		if real_menu.has_method("set_menu_visible"):
			real_menu.call("set_menu_visible", false)
	if is_instance_valid(shell):
		shell.hide()
	var scene := Match.new()
	active_match = scene.with_solo(link, config, _audio_runtime) if solo else scene.with_room(link, config, _audio_runtime)
	active_match.name = "PracticeMatch" if solo else "LanMatch"
	active_match.connect("setup_failed", _match_failed)
	if not solo:
		active_match.connect("local_run_result", _record_result)
	active_match.connect("local_preference_requested", _change_local_preference)
	active_match.call("apply_preferences", _preferences)
	active_match.call("set_local_window_focus", _application_has_focus)
	add_child(active_match)

func _change_local_preference(key: String, value: Variant) -> void:
	if not _quitting and is_instance_valid(real_menu) and real_menu.has_method("apply_quick_preference"):
		real_menu.call("apply_quick_preference", key, value)

func _settings_changed(prefs: Dictionary) -> void:
	_preferences = prefs.duplicate()
	_mix_audio(_preferences)
	_refresh_preview_detail()
	if is_instance_valid(active_match):
		active_match.call("apply_preferences", _preferences)

func _refresh_preview_detail() -> void:
	if is_instance_valid(backdrop):
		backdrop.call("set_low_detail", str(_preferences.get("quality", "balanced")) == "low")

func _drop_match() -> void:
	if is_instance_valid(active_match):
		remove_child(active_match)
		active_match.queue_free()
		active_match = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _match_failed(detail: String) -> void:
	push_warning(detail)
	if is_instance_valid(_solo_session):
		_finish_solo(_solo_session)
		return
	_drop_match()
	_show_menu()
	if is_instance_valid(lan):
		lan.call("leave")

func _room_closed(_detail: String = "") -> void:
	if is_instance_valid(_solo_session):
		return
	_drop_match()
	_show_menu()

func _lobby_returned(_data: Variant = null) -> void:
	if is_instance_valid(_solo_session):
		return
	_drop_match()
	_show_menu()

func _record_returned_result(result: Dictionary) -> void:
	if _quitting or is_instance_valid(active_match) or not is_instance_valid(lan) or int(lan.call("local_seat")) != 1:
		return
	var room := str((lan.call("lobby") as Dictionary).get("room_id", ""))
	if room.is_empty() or not str(result.get("match_id", "")).begins_with(room + ":"):
		return
	var reward := _record_result(result)
	if not reward.is_empty() and is_instance_valid(real_menu) and real_menu.has_method("show_recovered_reward"):
		real_menu.call("show_recovered_reward", reward, _record_returned_result.bind(result))


func _record_result(result: Dictionary) -> Dictionary:
	if bool(result.get("solo", false)) or not is_instance_valid(lan) or not is_instance_valid(_profile):
		return {}
	var seat := int(lan.call("local_seat"))
	var members: Dictionary = result.get("players", {})
	var member: Dictionary = members.get(seat, members.get(str(seat), {}))
	if seat not in [0, 1] or member.is_empty():
		return {}
	var receipt := {
		"run_id": String(result.get("run_id", "")),
		"boss": String(member.get("boss", "")),
		"waves_cleared": int(result.get("completed_waves", 0)),
		"mode": String(result.get("mode", "quick")),
		"difficulty": int(result.get("difficulty", 2)),
		"outcome": "win" if bool(result.get("victory", false)) else "defeat",
	}
	var other: Dictionary = members.get(1 - seat, members.get(str(1 - seat), {}))
	if other.get("boss") is String:
		receipt["partner_boss"] = other["boss"]
	var time: Variant = result.get("active_seconds")
	if time is float or time is int:
		if is_finite(float(time)):
			receipt["active_seconds"] = float(time)
	var stats: Dictionary = {}
	for key: String in ["kills", "damage", "healing", "revives", "downs"]:
		var value: Variant = member.get(key)
		if (value is int or value is float) and is_finite(float(value)):
			# The ledger validates count integrality. Do not silently turn a malformed
			# fractional down count into evidence for a flawless win.
			stats[key] = value
	if not stats.is_empty():
		receipt["stats"] = stats
	var teamwork: Dictionary = {}
	var casts: Variant = result.get("pair_casts")
	if casts is int or casts is float:
		teamwork["pair_casts"] = casts # Bounds and integrality are checked in the ledger.
	# One positive, manual helper record proves a rescue for both seats. Missing
	# optional fields, automatic returns and downs alone cannot prove one.
	for row: Dictionary in [member, other]:
		var helps: Variant = row.get("revives")
		if (helps is int or helps is float) and is_finite(float(helps)) and helps > 0 and helps <= 9_999_999 and floorf(float(helps)) == float(helps):
			teamwork["manual_rescue"] = true
	receipt["teamwork"] = teamwork
	var local_reward: Dictionary = _profile.call("award_run", receipt)
	if is_instance_valid(active_match):
		var player_hud: Variant = active_match.get("hud")
		if is_instance_valid(player_hud) and player_hud.has_method("set_local_reward"):
			player_hud.call("set_local_reward", local_reward)
	return local_reward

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
