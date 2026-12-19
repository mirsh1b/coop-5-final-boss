extends Node3D
## Host/guest bridge. Only the host steps waves, enemy AI and game rewards.
## The guest runs the same camera and replicated visuals, not a second simulation.

const HostRun = preload("res://scripts/run_host.gd")
const Cues = preload("res://scripts/wave_cues.gd")
const Rally = preload("res://scripts/rally_calls.gd")
const Workshop = preload("res://scripts/citadel/workshop.gd")
const WorkshopView = preload("res://scripts/citadel/workshop_view.gd")
const COMBAT_PATH := "res://scripts/combat/combat_world.gd"
const ENEMY_PATH := "res://enemies/enemy_agent.gd"
const ARENAS := {"citadel":"res://arena/stronghold.tscn", "frostkeep":"res://arena/frostkeep.tscn", "sun_palace":"res://arena/sun_palace.tscn", "sky_terrace":"res://arena/sky_terrace.tscn", "astral_borough":"res://arena/astral_borough.tscn"}
const HUD_PATH := "res://ui/hud.tscn"
const SNAP_PERIOD := 1.0 / 16.0
const REJOIN_GRACE_SECONDS := 3.0
const FrameWatch := preload("res://scripts/frame_watch.gd")
const MAX_ENEMIES := 86
# One controller faces the real schedule and roles, not two players' combined
# damage budget. All cooperative requests retain their original multipliers.
const SOLO_ENEMY_HEALTH := 0.70
const SOLO_ENEMY_ATTACK := 0.78

signal setup_failed(detail: String)
signal local_run_result(result: Dictionary)
signal local_preference_requested(key: String, value: Variant)

var config: Dictionary = {}
var lan: Node
var authority := false
var _solo := false
var seat_local := -1
var run: HostRun
var combat: Node3D
var cues: Node3D
var _rally: Rally
var _last_ally_call := -1
var _last_call_answer := -1
var enemy_space: Node3D
var audio: Node
var hud: Node
var fallback_label: Label
var opponents: Dictionary = {}
var _fallen: Dictionary = {}
var _charter_marks: Dictionary = {} # at most three; ordinary snapshots still use the original hot loop
var _charter_marks_retired := false
var _support_id := 1_000_000_000
var _arena: Node3D
var _workshop: Workshop
var _workshop_view: Node3D
var _last_order: Dictionary = {}
var ghosts: Dictionary = {}
var seat_online := {0: true, 1: true}
var _received_snapshot := -1
var _snapshot_id := 0
var _snapshot_wait := 0.0
var _cues_id := 0
var _peer_cue := 0
var _cue_retention: Array[Dictionary] = []
var _ready_delay := 1.4
var _rejoin_grace := 0.0
var _frame_watch := FrameWatch.new()
var _guest_last_frame_ms := -1
var _next_frame_ack_ms := 0
var _local_sync_wait := false
var _initialized := false
var _last_phase := "idle"
var _observed_visual_phase := "idle"
var _observed_visual_wave := 0
var _replica_actors_held := false
var _last_audio_wave := 0
var _last_music_stage := ""
var _received_result := false
var _failure_sent := false
var _configured := false
var _input_modal := false
var _local_window_focus := true
var _battle_active := false
var _preferences: Dictionary = {}
var _public_builds: Dictionary = {}
var _local_world_loaded := false
var _ready_retry := 0.0
var _last_input_enabled: Variant = null

func with_room(link: Node, params: Dictionary, soundtrack: Node = null) -> Node3D:
	lan = link
	config = params.duplicate(true)
	config.erase("solo") # Only the local launcher can request offline rules.
	audio = soundtrack
	_configured = true
	return self

func with_solo(link: Node, params: Dictionary, soundtrack: Node = null) -> Node3D:
	with_room(link, params, soundtrack)
	_solo = true
	config["solo"] = true
	seat_online = {0: true}
	return self

func _ready() -> void:
	if not _configured or not is_instance_valid(lan):
		return
	seat_local = int(lan.call("local_seat"))
	authority = seat_local == 0
	if seat_local not in [0, 1]:
		_fail("Не удалось определить место игрока.")
		return
	var combat_script := _script(COMBAT_PATH)
	if combat_script == null or _script(ENEMY_PATH) == null:
		_fail("В этой промежуточной сборке бой пока недоступен.")
		return
	if not _build_arena(String(config.get("arena_id", "citadel"))):
		_fail("В этой сборке нет выбранной арены." if _solo else "В этой сборке нет выбранной арены. Обоим нужна одинаковая версия игры.")
		return
	_workshop_view = WorkshopView.new()
	_workshop_view.name = "KeepWorkshop"
	add_child(_workshop_view)
	if authority:
		_workshop = Workshop.new()
		var marked: Variant = _call_if(_arena, &"build_spots")
		if marked is Array:
			_workshop.set_sites(marked)
	enemy_space = Node3D.new()
	enemy_space.name = "Enemies"
	add_child(enemy_space)
	cues = Cues.new()
	cues.name = "WorldTelegraphs"
	add_child(cues)
	_rally = Rally.new()
	_rally.name = "AlliedSignals"
	add_child(_rally)
	combat = combat_script.new()
	combat.name = "CombatWorld"
	add_child(combat)
	var profiles: Dictionary = config.get("players", {})
	if _solo:
		combat.call("setup", profiles, authority, seat_local, int(config.get("difficulty", 2)), true)
	else:
		combat.call("setup", profiles, authority, seat_local, int(config.get("difficulty", 2)))
	_call_if(combat, &"configure_seed", [int(config.get("seed", 1))])
	_set_combat_active(false)
	if combat.has_signal("input_sample"):
		combat.connect("input_sample", _input_sample)
	if combat.has_signal("combat_event"):
		combat.connect("combat_event", _combat_event)
	if combat.has_signal("all_players_down"):
		combat.connect("all_players_down", _team_fell)
	_set_music_stage("calm")
	apply_preferences(_preferences)
	_connect_lan()
	_add_hud()
	if _failure_sent:
		return
	if authority:
		run = HostRun.new()
		run.world_event.connect(_on_wave_event)
		run.build_changed.connect(_push_build)
		run.offer_changed.connect(_publish_offer)
		run.finished.connect(_run_finished)
		if not run.configure(config, false, _solo):
			_fail("Не удалось приготовить тренировку." if _solo else "Состав комнаты или режим не поддерживается этой сборкой.")
			return
	_initialized = true
	_ack_after_world_frame.call_deferred()

func _ack_after_world_frame() -> void:
	await get_tree().process_frame
	if is_inside_tree() and _initialized:
		_local_world_loaded = true
		_ack_world_when_possible(0.0)

func _ack_world_when_possible(delta: float) -> void:
	if not _local_world_loaded or not lan.has_method("is_world_ready"):
		return
	_ready_retry -= delta
	if _ready_retry > 0.0:
		return
	if bool(lan.call("is_running")) and bool(lan.call("seat_connected", seat_local)) and not bool(lan.call("is_world_ready", seat_local)):
		_ready_retry = 0.55
		lan.call("submit_action", "world_ready", {})

func _pair_available() -> bool:
	if _solo:
		return is_instance_valid(lan) and bool(lan.call("is_world_ready", 0))
	var online := bool(seat_online.get(0, false)) and bool(seat_online.get(1, false))
	return online and is_instance_valid(lan) and (not lan.has_method("world_pair_ready") or bool(lan.call("world_pair_ready")))

func _world_readiness(seat: int, ready: bool) -> void:
	if not _initialized:
		return
	if authority and run != null:
		_set_combat_active(_pair_available() and _frame_watch.hold_seq == 0 and _rejoin_grace <= 0.0 and run.director.phase in ["wave", "endless"])
		if ready:
			var offer := run.pending_offer(seat)
			if not offer.is_empty():
				_publish_offer(seat, offer)
		_snapshot_wait = 0.0
	elif not ready:
		_set_combat_active(false)

func _connect_lan() -> void:
	lan.connect("seat_status_changed", _seat_change)
	if lan.has_signal("world_readiness_changed"):
		lan.connect("world_readiness_changed", _world_readiness)
	lan.connect("snapshot_received", _receive_snapshot)
	lan.connect("match_ended", _result_received)
	if authority:
		lan.connect("input_received", _receive_input)
		lan.connect("upgrade_chosen", _choose)
	if lan.has_signal("action_received"):
		lan.connect("action_received", _action)

func _script(path: String) -> GDScript:
	return load(path) as GDScript if ResourceLoader.exists(path) else null

func _call_if(target: Object, method: StringName, argv: Array = []) -> Variant:
	return target.callv(method, argv) if is_instance_valid(target) and target.has_method(method) else null

func _fail(detail: String) -> void:
	if _failure_sent:
		return
	_failure_sent = true
	set_physics_process(false)
	_emit_failure.call_deferred(detail)

func _emit_failure(detail: String) -> void:
	setup_failed.emit(detail)

func _build_arena(arena_id: String) -> bool:
	var path := String(ARENAS.get(arena_id, ""))
	if path.is_empty():
		return false
	if ResourceLoader.exists(path, "PackedScene"):
		var arena_scene := load(path) as PackedScene
		if arena_scene != null:
			_arena = arena_scene.instantiate() as Node3D
			if not is_instance_valid(_arena):
				return false
			_call_if(_arena, &"set_ambient_effects", [_show_ambient_effects(_preferences)])
			add_child(_arena)
			_call_if(_arena, &"set_host_mode", [authority])
			return true
	if arena_id != "citadel":
		return false
	# The development fixture can use an independent floor before a default arena import.
	var arena := Node3D.new()
	_arena = arena
	arena.name = "ArenaFloor"
	add_child(arena)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#252440")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c5bfea")
	env.ambient_light_energy = 0.65
	env_node.environment = env
	arena.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -24, 0)
	sun.light_color = Color("#ffd397")
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	arena.add_child(sun)
	var ground := StaticBody3D.new()
	ground.position.y = -0.42
	ground.collision_layer = 1
	ground.collision_mask = 0
	arena.add_child(ground)
	var geom := CylinderMesh.new()
	geom.height = 0.82
	geom.top_radius = 34
	geom.bottom_radius = 34
	geom.radial_segments = 24
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = geom
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#514959")
	floor_mat.roughness = 0.92
	floor_mesh.material_override = floor_mat
	ground.add_child(floor_mesh)
	var shape := CylinderShape3D.new()
	shape.height = 0.83
	shape.radius = 34
	var collider := CollisionShape3D.new()
	collider.shape = shape
	ground.add_child(collider)
	return true

func _add_hud() -> void:
	if ResourceLoader.exists(HUD_PATH, "PackedScene"):
		var panel := load(HUD_PATH) as PackedScene
		if panel != null:
			hud = panel.instantiate()
			if _solo:
				if not hud.has_method("bind_session"):
					hud.free()
					hud = null
					_fail("Не удалось открыть интерфейс тренировки.")
					return
				hud.call("bind_session", lan)
			add_child(hud)
			if combat.has_signal("partner_view_changed") and hud.has_method("set_partner_view"):
				combat.connect("partner_view_changed", Callable(hud, "set_partner_view"))
			if hud.has_signal("modal_changed"):
				hud.connect("modal_changed", _input_modal_changed)
			if hud.has_signal("local_preference_requested"):
				hud.connect("local_preference_requested", _relay_local_preference)
			_call_if(hud, &"start_match", [config])
			_call_if(hud, &"apply_preferences", [_preferences])
			return
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	fallback_label = Label.new()
	fallback_label.position = Vector2(24, 18)
	fallback_label.add_theme_font_size_override("font_size", 21)
	fallback_label.add_theme_color_override("font_outline_color", Color("#221a2b"))
	fallback_label.add_theme_constant_override("outline_size", 7)
	layer.add_child(fallback_label)

func _relay_local_preference(key: String, value: Variant) -> void:
	local_preference_requested.emit(key, value)

func _set_combat_active(enabled: bool) -> void:
	if enabled != _battle_active or not enabled:
		_battle_active = enabled
		var phase := str(run.director.phase) if authority and run != null else _observed_visual_phase
		var same_wave := not _received_result and phase in ["wave", "endless"]
		_call_if(combat, &"set_active", [enabled, same_wave])
		_call_if(cues, &"set_timeline", [enabled, same_wave])
		var hold := not enabled and same_wave
		if not authority and hold != _replica_actors_held:
			_replica_actors_held = hold
			for actor: Node3D in ghosts.values():
				_call_if(actor, &"set_replica_hold", [hold])
	_update_local_input()

func _update_local_input() -> void:
	var allowed := _battle_active and not _input_modal and _local_window_focus
	if is_instance_valid(combat) and _last_input_enabled != allowed:
		_last_input_enabled = allowed
		_call_if(combat, &"set_input_enabled", [allowed])

func set_local_window_focus(focused: bool) -> void:
	_local_window_focus = focused
	_update_local_input()

func _input_modal_changed(blocked: bool) -> void:
	_input_modal = blocked
	_update_local_input()

func _show_ambient_effects(settings: Dictionary) -> bool:
	return str(settings.get("quality", "balanced")) != "low" and not bool(settings.get("reduced_motion", false))

func apply_preferences(settings: Dictionary) -> void:
	_preferences = settings.duplicate()
	if is_instance_valid(_arena):
		var low_detail := str(settings.get("quality", "balanced")) == "low"
		# Only the local lights/effects change. This does not disable cover or telegraphs.
		_call_if(_arena, &"set_ambient_effects", [_show_ambient_effects(settings)])
		for child: Node in _arena.get_children():
			if child is DirectionalLight3D:
				child.shadow_enabled = not low_detail
	if is_instance_valid(combat):
		_call_if(combat, &"set_local_regalia", [str(settings.get("regalia", "original"))])
		var sensitivity := 0.00275 * clampf(float(settings.get("camera_sensitivity", 1.0)), 0.30, 2.30)
		if combat.has_method("set_camera_settings"):
			combat.call("set_camera_settings", sensitivity, bool(settings.get("reduced_motion", false)), bool(settings.get("damage_numbers", true)), bool(settings.get("shake", true)))
		else:
			combat.set("camera_sensitivity", sensitivity)
	_call_if(hud, &"apply_preferences", [_preferences])

func _exit_tree() -> void:
	_initialized = false

func _physics_process(delta: float) -> void:
	if not _initialized:
		return
	_ack_world_when_possible(delta)
	var now := Time.get_ticks_msec()
	if not authority:
		if _guest_last_frame_ms >= 0 and not _local_sync_wait and now - _guest_last_frame_ms >= FrameWatch.GAP_MS and _pair_available() and not _received_result:
			_set_local_sync_wait(true)
			_set_combat_active(false)
		return
	var connected := _pair_available()
	if not _solo and connected and run.director.phase in ["wave", "endless"]:
		if _frame_watch.tick(now, _snapshot_id):
			_set_combat_active(false)
			_snapshot_wait = 0.0
		connected = _frame_watch.hold_seq == 0
	elif _frame_watch.last_ms >= 0:
		_frame_watch.reset()
	if connected and _rejoin_grace > 0.0:
		# Let a returning player see the frozen battlefield before enemies,
		# attacks and both game clocks start again. Only the authority spends it.
		_rejoin_grace = maxf(0.0, _rejoin_grace - delta)
		if _rejoin_grace <= 0.0:
			_set_combat_active(run.director.phase in ["wave", "endless"])
			_snapshot_wait = 0.0
		else:
			connected = false
	if run.director.phase == "idle" and connected:
		_ready_delay -= delta
		if _ready_delay <= 0.0 and not run.begin():
			_fail("Не удалось запустить выбранный режим.")
			return
	for id: Variant in _fallen.keys():
		var entry: Dictionary = _fallen[id]
		var actor: Node3D = entry["actor"]
		entry["left"] = float(entry["left"]) - delta
		if not is_instance_valid(actor) or float(entry["left"]) <= 0.0:
			if is_instance_valid(actor):
				actor.queue_free()
			_fallen.erase(id)
			if not _charter_marks.is_empty():
				_charter_marks.erase(id)
		else:
			actor.call("step_host", delta)
	if connected and run.director.phase in ["wave", "endless"]:
		for key: Variant in opponents.keys():
			var enemy: Node3D = opponents[key]
			if is_instance_valid(enemy):
				enemy.call("step_host", delta)
	_step_workshop(delta, connected and run.director.phase in ["wave", "endless"])
	run.advance(delta, opponents.size(), connected)
	if connected:
		for packet: Dictionary in _cue_retention:
			packet["ttl"] = float(packet["ttl"]) - delta
		_cue_retention = _cue_retention.filter(func(packet: Dictionary): return float(packet["ttl"]) > 0.0)
	_snapshot_wait -= delta
	if _snapshot_wait <= 0.0:
		_snapshot_wait += SNAP_PERIOD
		_publish_snapshot()
		if not _solo and _frame_watch.needs_copy(now, _snapshot_id):
			lan.call("repeat_world_baseline")

func _set_local_sync_wait(waiting: bool) -> void:
	if waiting == _local_sync_wait:
		return
	_local_sync_wait = waiting
	_call_if(hud, &"set_local_sync_wait", [waiting])

func _publish_snapshot() -> void:
	_snapshot_id += 1
	var visible: Array[Dictionary] = []
	for enemy: Node3D in opponents.values():
		if is_instance_valid(enemy) and enemy.has_method("snapshot"):
			visible.append(enemy.call("snapshot"))
	for record: Dictionary in _fallen.values():
		var actor: Node3D = record["actor"]
		if is_instance_valid(actor) and visible.size() < MAX_ENEMIES:
			visible.append(actor.call("snapshot"))
	if not _charter_marks.is_empty():
		if run.team_route.state == "missed" and not _charter_marks_retired:
			_charter_marks_retired = true
			for key: Variant in _charter_marks:
				var survivor := opponents.get(key) as Node3D
				if is_instance_valid(survivor):
					(survivor.get_node("CharterSeal") as Label3D).hide()
		for figure: Dictionary in visible:
			var number := int(_charter_marks.get(int(figure.get("id", -1)), 0))
			if number > 0:
				figure["charter_mark"] = number
	var chart: Dictionary = run.snapshot()
	var player_data: Dictionary = combat.call("snapshot")
	var battle_cues: Array[Dictionary] = []
	for record: Dictionary in _cue_retention:
		battle_cues.append({"id": record["id"], "event": record["event"]})
	var arena_frame: Variant = _call_if(_arena, &"snapshot")
	var frame := {
		"seq": _snapshot_id, "wave": chart, "waves": chart, "combat": player_data, "players": player_data.get("players", {}),
		"enemies": visible, "connected": seat_online.duplicate(), "cues": battle_cues,
		"phase": chart.get("phase", "idle"), "team_gold": chart.get("team_gold", 0),
		"economy": {
			"gold": chart.get("team_gold", 0), "team_gold": chart.get("team_gold", 0),
			"buildings": _workshop.offers() if _workshop != null else [],
			"last_order": _last_order.duplicate(true),
		},
		"arena": arena_frame if arena_frame is Dictionary else {},
		"builds": _public_builds.duplicate(true),
		"world_pair_ready": _pair_available(),
		"rejoin_seconds": _rejoin_grace if _pair_available() else 0.0,
	}
	if _frame_watch.hold_seq > 0:
		frame["state_sync_wait"] = true
	var calls := _rally.public_calls(float(run.director.active_elapsed), player_data.get("players", {}))
	if not calls.is_empty():
		frame["rally_calls"] = calls
	lan.call("publish_snapshot", frame)

func _receive_snapshot(frame: Dictionary) -> void:
	var serial := int(frame.get("seq", -1))
	if serial <= _received_snapshot:
		return
	var initial_snapshot := _received_snapshot < 0
	_received_snapshot = serial
	var chart: Dictionary = frame.get("wave", {})
	var phase := String(chart.get("phase", "idle"))
	_observed_visual_phase = phase
	var frame_wave := int(chart.get("wave", 0))
	if not authority and frame_wave > _observed_visual_wave:
		# Snapshots can skip the whole break. Drop the old wave's frozen
		# attacks before presenting the new wave's already-arrived events.
		if _observed_visual_wave > 0:
			_call_if(combat, &"discard_timed_visuals")
			_call_if(cues, &"set_timeline", [false, false])
		_observed_visual_wave = frame_wave
	var battle: Dictionary = frame.get("combat", {})
	var connected: Dictionary = frame.get("connected", {})
	var economy: Dictionary = frame.get("economy", {})
	# A delayed frame can arrive as presentation is mounting or being retired.
	# Optional position markers must not suppress the rest of the snapshot.
	var calls: Dictionary = frame.get("rally_calls", {}) if is_instance_valid(_rally) and _pair_available() else {}
	if is_instance_valid(_rally):
		_rally.present(calls)
	var allied_call: Dictionary = calls.get(1 - seat_local, {})
	var allied_id := int(allied_call.get("id", -1))
	var mine_call: Dictionary = calls.get(seat_local, {})
	var answer_id := int(mine_call.get("id", -1)) if bool(mine_call.get("answered", false)) else -1
	if allied_id > _last_ally_call or answer_id > _last_call_answer:
		_last_ally_call = maxi(_last_ally_call, allied_id)
		_last_call_answer = maxi(_last_call_answer, answer_id)
		_call_if(audio, &"play", ["ally_call"])
	if is_instance_valid(_workshop_view):
		_workshop_view.call("apply_offers", economy.get("buildings", []))
	if not authority:
		var now := Time.get_ticks_msec()
		_guest_last_frame_ms = now if not _received_result and phase in ["wave", "endless"] else -1
		_set_local_sync_wait(false)
		combat.call("apply_snapshot", battle)
		_call_if(_arena, &"apply_snapshot", [frame.get("arena", {})])
		var charter: Dictionary = chart.get("team_choice", {})
		_ghost_snapshot(frame.get("enemies", []), charter.get("state", "") == "active")
		for record: Dictionary in frame.get("cues", []):
			var event_id := int(record.get("id", 0))
			if event_id <= _peer_cue:
				continue
			_peer_cue = event_id
			_show_cue(record.get("event", {}))
		_set_combat_active(not _received_result and phase in ["wave", "endless"] and bool(connected.get(0, false)) and bool(connected.get(1, false)) and bool(frame.get("world_pair_ready", true)) and _pair_available() and not bool(frame.get("state_sync_wait", false)) and float(frame.get("rejoin_seconds", 0.0)) <= 0.0)
		if _guest_last_frame_ms >= 0 and now >= _next_frame_ack_ms and _pair_available():
			_next_frame_ack_ms = now + FrameWatch.ACK_PERIOD_MS
			lan.call("submit_action", "frame_seen", {"seq": serial})
	if not authority:
		_sync_guest_wave_audio(phase, int(chart.get("wave", 0)), initial_snapshot)
	# Unreliable snapshots may skip the phase in between waves. The score follows
	# the current authoritative chart, not the presence of an earlier break packet.
	if _received_result or phase in ["win", "defeat"]:
		_set_music_stage("results")
	elif phase in ["wave", "endless"]:
		_set_music_stage("boss" if int(chart.get("milestone", 0)) > 0 else "battle")
	else:
		_set_music_stage("calm")
	if is_instance_valid(fallback_label):
		if not _solo and not bool(connected.get(1, false)):
			fallback_label.text = "Ожидаем напарника"
		elif phase == "idle":
			fallback_label.text = "Арена готовится…"
		else:
			fallback_label.text = "Волна %s · Герои %s · Казна %s" % [chart.get("wave", 0), chart.get("remaining", 0), frame.get("team_gold", 0)]

## Follow wave identity even when no intervening unreliable break chart arrived.
func _sync_guest_wave_audio(phase: String, wave: int, initial_snapshot: bool) -> void:
	if _received_result or wave < _last_audio_wave:
		return
	var prior_wave := _last_audio_wave
	var was_battle := _last_phase in ["wave", "endless"]
	_last_audio_wave = wave
	_last_phase = phase
	if initial_snapshot:
		return
	if phase in ["wave", "endless"] and wave > prior_wave:
		_call_if(audio, &"play", ["wave_start"])
	elif phase == "break" and was_battle and wave > 0 and wave == prior_wave:
		_call_if(audio, &"play", ["wave_clear"])

func _spawn_enemy(request: Dictionary, inherited_attack := false) -> void:
	if not authority or opponents.size() >= MAX_ENEMIES:
		return
	var key := int(request.get("spawn_id", request.get("id", 0)))
	if key <= 0 or opponents.has(key):
		return
	var enemy: Node3D = _script(ENEMY_PATH).new()
	enemy.name = "Enemy_%s" % key
	var spec := request
	if _solo:
		spec = request.duplicate()
		spec["hp_scale"] = float(request.get("hp_scale", 1.0)) * SOLO_ENEMY_HEALTH
		if not inherited_attack:
			spec["damage_scale"] = float(request.get("damage_scale", 1.0)) * SOLO_ENEMY_ATTACK
	enemy.call("configure", spec, Callable(combat, "get_targets"), Callable(combat, "damage_player"))
	if enemy.has_signal("killed"):
		var gold := 0 if bool(request.get("route_guard", false)) else 2 + (3 if bool(request.get("elite", false)) else 0) + (15 if bool(request.get("legend", false)) else 0) + (10 if bool(request.get("gold", false)) else 0)
		enemy.connect("killed", _enemy_killed.bind(key, gold))
	if enemy.has_signal("enemy_event"):
		enemy.connect("enemy_event", _enemy_event)
	if bool(request.get("route_guard", false)):
		var number := int(request.get("slot", 0)) + 1
		_charter_marks[key] = number
		_add_charter_mark(enemy, number)
	opponents[key] = enemy
	enemy_space.add_child(enemy)

func _add_charter_mark(actor: Node3D, number: int) -> void:
	if number < 1 or number > 3 or actor.has_meta(&"charter_mark"):
		return
	# Gold loot already exists in ordinary waves. Mark the contractor's three
	# *specific* actors on both clients without drawing them through cover.
	actor.set_meta(&"charter_mark", number)
	var badge := Label3D.new()
	badge.name = "CharterSeal"
	badge.text = "ОБОЗ · %d" % number
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.font_size = 43
	badge.outline_size = 8
	badge.pixel_size = 0.008
	badge.modulate = Color("ffe8ae")
	badge.outline_modulate = Color("46334b")
	badge.position.y = 3.25 if number == 2 else 2.8
	actor.add_child(badge)

func _enemy_killed(enemy: Node3D, player: int, key: int, reward: int) -> void:
	if not authority or not opponents.has(key):
		return
	opponents.erase(key)
	if enemy.has_meta(&"charter_mark"):
		(enemy.get_node("CharterSeal") as Label3D).hide()
	_fallen[key] = {"actor": enemy, "left": 0.74}
	run.record_kill(key, player, reward)
	_call_if(combat, &"on_enemy_killed", [enemy, player])

func _enemy_event(event: Dictionary) -> void:
	if not authority:
		return
	match String(event.get("type", "")):
		"spawn":
			_spawn_enemy(event)
		"summon":
			for candidate: Variant in event.get("units", []):
				if not candidate is Dictionary:
					continue
				var unit: Dictionary = candidate.duplicate()
				_support_id += 1
				unit["id"] = _support_id
				unit["spawn_id"] = _support_id
				_spawn_enemy(unit, true)
		"summon_warning":
			var cue := event.duplicate(true)
			cue["type"] = "spawn_warning"
			_queue_cue(cue)
		"terrain_impact":
			_call_if(_arena, &"impact_terrain", [event.get("pos", Vector3.ZERO), float(event.get("radius", 1.0)), float(event.get("strength", 0.7))])
			_queue_cue(event)
		"enemy_phase":
			_call_if(audio, &"play", ["phase_up"])
		"periodic_damage":
			var at: Variant = event.get("pos")
			if at is Vector3:
				_call_if(combat, &"record_periodic_damage", [int(event.get("source", -1)),
					float(event.get("amount", 0.0)), at, String(event.get("element", "fire")), int(event.get("enemy_id", -1))])
		"enemy_attack":
			if _workshop != null:
				var strikes: Dictionary = event.get("telegraph", {})
				var broken: Array[String] = _workshop.damage_from(strikes)
				if not broken.is_empty() and run != null:
					for index: int in range(1 if _solo else 2):
						_push_build(index, run.build_for(index))
					_last_order = {"broken": broken, "id": "", "level": 0}
		_:
			pass # The actor's replicated footprint draws actual enemy telegraphs, not generic circles.

func _on_wave_event(event: Dictionary) -> void:
	match String(event.get("type", "")):
		"wave_started":
			if _workshop != null:
				_workshop.begin_wave()
			_call_if(combat, &"begin_wave", [int(event.get("wave", 1))])
			_call_if(_arena, &"set_encounter", [int(event.get("milestone", 0))])
			_set_combat_active(_pair_available())
			_call_if(audio, &"play", ["wave_start"])
		"wave_cleared":
			_rally.clear_calls()
			_set_combat_active(false)
			_call_if(combat, &"settle_break", [int(config.get("difficulty", 2))])
			_call_if(audio, &"play", ["wave_clear"])
		"spawn":
			_spawn_enemy(event)
		"spawn_warning":
			_queue_cue(event)

func _queue_cue(event: Dictionary) -> void:
	_cues_id += 1
	_cue_retention.append({"id": _cues_id, "event": event.duplicate(true), "ttl": 0.55})
	while _cue_retention.size() > 32:
		_cue_retention.pop_front()
	_show_cue(event)

func _show_cue(event: Dictionary) -> void:
	cues.call("display", event)

func _ghost_snapshot(frames: Array, show_charter := true) -> void:
	var living: Dictionary = {}
	for record: Dictionary in frames.slice(0, MAX_ENEMIES):
		var key := int(record.get("id", record.get("spawn_id", 0)))
		if key <= 0:
			continue
		living[key] = true
		if not ghosts.has(key):
			ghosts[key] = _make_ghost(record)
			if _replica_actors_held:
				_call_if(ghosts[key], &"set_replica_hold", [true])
		var ghost: Node3D = ghosts[key]
		if record.has("charter_mark"):
			if show_charter:
				_add_charter_mark(ghost, int(record.charter_mark))
			var badge := ghost.get_node_or_null("CharterSeal") as Label3D
			if badge != null:
				badge.visible = show_charter and not bool(record.get("dead", false))
		if ghost.has_method("apply_snapshot"):
			ghost.call("apply_snapshot", record)
		else:
			var point: Variant = record.get("pos", record.get("position", Vector3.ZERO))
			if point is Vector3:
				ghost.position = ghost.position.lerp(point, 0.58) if ghost.has_meta("seen") else point
				ghost.set_meta("seen", true)
			ghost.rotation.y = float(record.get("yaw", 0.0))
	for key: Variant in ghosts.keys():
		if not living.has(key):
			var node: Node3D = ghosts[key]
			node.queue_free()
			ghosts.erase(key)

func _make_ghost(record: Dictionary) -> Node3D:
	var enemy_script := _script(ENEMY_PATH)
	if enemy_script != null and enemy_script.get_script_method_list().any(func(d: Dictionary): return d.get("name") == "apply_snapshot"):
		var replica: Node3D = enemy_script.new()
		replica.call("apply_snapshot", record)
		enemy_space.add_child(replica)
		return replica
	var presentation := Node3D.new()
	var figure := MeshInstance3D.new()
	var helmet := CapsuleMesh.new()
	helmet.height = 1.84
	helmet.radius = 0.43
	helmet.radial_segments = 8
	figure.position.y = 0.92
	figure.mesh = helmet
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#8e5e70") if bool(record.get("elite", false)) else Color("#dbc099")
	figure.material_override = mat
	presentation.add_child(figure)
	enemy_space.add_child(presentation)
	return presentation

func _input_sample(data: Dictionary) -> void:
	if _initialized and not _failure_sent:
		lan.call("submit_input", data)

func _receive_input(seat: int, data: Dictionary) -> void:
	if authority and bool(seat_online.get(seat, false)):
		combat.call("handle_input", seat, data)

func _seat_change(seat: int, connected: bool) -> void:
	seat_online[seat] = connected
	_call_if(combat, &"set_connected", [seat, connected])
	if not _initialized:
		return
	if not connected:
		_guest_last_frame_ms = -1
		_next_frame_ack_ms = 0
		_set_local_sync_wait(false)
		_frame_watch.reset()
		_rally.clear_calls()
		_set_combat_active(false)
	if not authority:
		return
	if seat == 1 and not connected and run.director.phase in ["wave", "endless"]:
		_rejoin_grace = REJOIN_GRACE_SECONDS
	if connected and _pair_available():
		_set_combat_active(_rejoin_grace <= 0.0 and run.director.phase in ["wave", "endless"])
		var offer := run.pending_offer(seat)
		if not offer.is_empty():
			_publish_offer(seat, offer)
	_snapshot_wait = 0.0

func _team_fell() -> void:
	if authority and run != null:
		run.team_fell()

func _combat_event(event: Dictionary) -> void:
	match String(event.get("kind", "")):
		"phase": _call_if(audio, &"play", ["phase_up"])
		"pair_combo":
			_call_if(audio, &"play", ["pair_cast"])
			if authority and run != null:
				run.record_pair_cast()
		"revive":
			_call_if(audio, &"play", ["revive"])
			if authority and run != null:
				run.tally(int(event.get("helper", -1)), "revives", 1.0)
		"hit":
			if not bool(event.get("periodic", false)):
				_call_if(audio, &"play", ["hit"])
			if authority and run != null:
				run.tally(int(event.get("seat", -1)), "damage", float(event.get("damage", event.get("amount", 0.0))))
		"heal":
			# The free heal after clearing a wave is recovery, not a fighting feat.
			if authority and run != null and run.director.phase in ["wave", "endless"]:
				run.tally(int(event.get("seat", -1)), "healing", float(event.get("amount", 0.0)))
		"down":
			if authority and run != null:
				run.tally(int(event.get("seat", -1)), "downs", 1.0)

func _push_build(seat: int, stats: Dictionary) -> void:
	var effective := _workshop.with_auras(stats) if _workshop != null else stats
	_public_builds[seat] = {
		"picks": int(stats.get("picks", 0)),
		"form_name": String(stats.get("form_name", "")),
		"resonances": (stats.get("resonances", []) as Array).duplicate(true),
		"relics": (stats.get("relics", []) as Array).duplicate(),
		"active_boon": stats.get("active_boon", {}),
		"variants": (stats.get("variants", {}) as Dictionary).duplicate(true),
	}
	if combat.has_method("apply_build"):
		combat.call("apply_build", seat, effective)
	else:
		_call_if(combat, &"set_player_build", [seat, effective])

func _publish_offer(seat: int, offer: Dictionary) -> void:
	if offer.is_empty() or not String(offer.get("chosen_id", "")).is_empty():
		lan.call("publish_offer", seat, {})
	else:
		lan.call("publish_offer", seat, offer)

func _choose(seat: int, offer_id: String, card_id: String) -> void:
	if authority and run != null:
		run.choose(seat, offer_id, card_id)

func _unhandled_key_input(event: InputEvent) -> void:
	if _solo or not _initialized or not _last_input_enabled or not _battle_active or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_G:
		lan.call("submit_action", "rally", {})
		get_viewport().set_input_as_handled()
	elif key == KEY_V:
		var marker_id := _rally.seen_unanswered(1 - seat_local)
		if marker_id > 0:
			lan.call("submit_action", "rally_reply", {"id": marker_id})
			get_viewport().set_input_as_handled()


func _action(seat: int, kind: String, data: Dictionary) -> void:
	if not authority or run == null:
		return
	if kind == "team_choice":
		if _pair_available() and run.vote_team_choice(seat, str(data.get("id", "")), str(data.get("choice", ""))):
			_snapshot_wait = 0.0
		return
	if kind == "frame_seen":
		if seat == 1 and _pair_available() and _frame_watch.observe(Time.get_ticks_msec(), int(data.get("seq", -1)), _snapshot_id):
			_rejoin_grace = REJOIN_GRACE_SECONDS
			_snapshot_wait = 0.0
		return
	if kind in ["rally", "rally_reply"]:
		if _battle_active and _pair_available():
			var actors: Array = combat.call("get_targets")
			var now := float(run.director.active_elapsed)
			var accepted := _rally.request(seat, actors, now) if kind == "rally" else _rally.answer(seat, int(data.get("id", -1)), actors, now)
			if accepted:
				_snapshot_wait = 0.0
		return
	if _workshop == null or kind != "build":
		return
	if not data.get("id") is String or not data.get("level") is int or not data.get("cost") is int:
		return
	var order := _workshop.buy(String(data["id"]), int(data["level"]), int(data["cost"]),
		run.team_gold, run.director.phase == "break", seat)
	if not bool(order.get("ok", false)):
		return
	run.team_gold -= int(order["paid"])
	_last_order = order
	_last_order["seat"] = seat
	for index: int in range(1 if _solo else 2):
		_push_build(index, run.build_for(index))
	_snapshot_wait = 0.0

func _step_workshop(delta: float, active: bool) -> void:
	if _workshop == null:
		return
	for effect: Dictionary in _workshop.advance(delta, active):
		var center: Vector3 = effect["pos"]
		match String(effect["type"]):
			"gold":
				run.team_gold = mini(HostRun.MAX_GOLD, run.team_gold + int(effect["amount"]))
			"minion", "elite":
				if bool(_call_if(combat, &"structure_summon", [int(effect["seat"]), center, effect["type"] == "elite", int(effect["level"])])):
					_queue_cue({"type":"structure_help","pos":center,"radius":1.8,"duration":0.55})
			"heal":
				_altar(effect, center)
			"bolt", "burn":
				_workshop_attack(effect, center)

func _altar(effect: Dictionary, where: Vector3) -> void:
	var targets: Variant = _call_if(combat, &"get_targets")
	if not targets is Array:
		return
	var target := -1
	var missing := 0.0
	for info: Dictionary in targets:
		var point: Variant = info.get("position", info.get("pos"))
		if not point is Vector3 or not bool(info.get("alive", true)) or where.distance_to(point) > float(effect["radius"]):
			continue
		var lost := float(info.get("max_hp", 0.0)) - float(info.get("hp", 0.0))
		if lost > missing:
			missing = lost
			target = int(info.get("id", -1))
	if target >= 0:
		var restored: Variant = _call_if(combat, &"structure_heal", [target, float(effect["amount"]), where])
		if restored != null and float(restored) > 0.0:
			_queue_cue({"type":"structure_help","pos":where,"radius":2.0,"duration":0.61})

func _workshop_attack(effect: Dictionary, center: Vector3) -> void:
	var limit := float(effect["radius"])
	var nearest: Node3D
	var best: float = limit * limit
	var burst := String(effect["type"]) == "burn"
	var count := 0
	for enemy: Node3D in opponents.values():
		if not is_instance_valid(enemy) or not bool(enemy.call("is_alive")) or bool(enemy.get("twin_down")):
			continue
		var sq := center.distance_squared_to(enemy.global_position)
		if sq > limit * limit:
			continue
		if burst and count < 12:
			if bool(enemy.call("receive_hit", float(effect["amount"]), center, 0.7, -1, "burn")):
				count += 1
		elif not burst and sq < best:
			best = sq
			nearest = enemy
	if not burst and is_instance_valid(nearest):
		if bool(nearest.call("receive_hit", float(effect["amount"]), center, 0.9, -1, "shock")):
			_queue_cue({"type":"structure_zap","pos":nearest.global_position,"radius":1.45,"duration":0.42})
	if burst and count > 0:
		_queue_cue({"type":"structure_burn","pos":center,"radius":limit,"duration":0.62})

func _run_finished(result: Dictionary) -> void:
	_set_combat_active(false)
	lan.call("publish_match_end", result)

func _set_music_stage(stage: String) -> void:
	if stage != _last_music_stage:
		_last_music_stage = stage
		_call_if(audio, &"set_music", [stage])

func _result_received(result: Dictionary) -> void:
	if _received_result:
		return
	_received_result = true
	if is_instance_valid(_rally):
		_rally.clear_calls()
	_set_combat_active(false)
	_set_music_stage("results")
	_call_if(audio, &"play", ["run_end"])
	if not _solo:
		local_run_result.emit(result)
