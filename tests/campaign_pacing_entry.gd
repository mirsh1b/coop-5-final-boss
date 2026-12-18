extends Node
## Drives unmodified main.tscn with legal ENet input. These are bots, not two human players.
const APP := preload("res://main.tscn")
const Pattern = preload("res://enemies/attack_pattern.gd")
const ACTIONS := ["primary", "special", "q", "e", "ultimate", "dash", "jump", "pair"]
var _app: Node
var _mode := "quick"
var _arena_id := "citadel"
var _expected_path := "res://arena/stronghold.tscn"
var _detected_arena := false
var _saw_live_duo := false
var _broken_seen := {}
var _draft_input_count := 0
var _role := "host"
var _difficulty := 2
var _goal := 5
var _local := -1
var _joined := false
var _ready_sent := false
var _start_sent := false
var _latest: Dictionary = {}
var _elapsed := 0.0
var _clock := 0.0
var _wall := 0
var _last_sim := -1.0
var _start_wall := -1
var _sequence := 0
var _yaw := 0.0
var _throttle := 0.0
var _last_report := 0
var _press := {}
var _offered := {}
var _big := {}
var _phases := {}
var _attestations := {}
var _max_enemies := 0
var _min_health: Dictionary = {0: 9999.0, 1: 9999.0}
var _stopping := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args == PackedStringArray(["--check-fixture"]):
		print("PACER fixture loaded with normal project autoloads")
		get_tree().quit(0)
		return
	if args.size() != 5:
		push_error("BENCH arguments: role port mode checkpoint difficulty")
		get_tree().quit(2)
		return
	_role = args[0]
	var port := int(args[1])
	_mode = args[2]
	_goal = int(args[3])
	_difficulty = int(args[4])
	var selected: String = OS.get_environment("BB_TEST_ARENA")
	if selected in ["frostkeep", "sun_palace", "sky_terrace", "astral_borough"]:
		_arena_id = selected
		_expected_path = "res://arena/%s.tscn" % selected
	elif selected not in ["", "citadel"]:
		push_error("Unknown test arena")
		get_tree().quit(2)
		return
	_wall = Time.get_ticks_msec()
	_app = APP.instantiate()
	add_child(_app)
	Lan.match_started.connect(_match_started)
	Lan.snapshot_received.connect(_sample)
	Lan.offer_received.connect(_offer)
	Lan.match_ended.connect(_result)
	for k in ACTIONS:
		_press[k] = 0
	var code: int
	if _role == "host":
		if _arena_id == "citadel":
			code = Lan.start_host("Стенд — ведущий", "vulkan", _mode, _difficulty, "127.0.0.1", port)
		else:
			code = int(Lan.call("start_host", "Стенд — ведущий", "vulkan", _mode, _difficulty, "127.0.0.1", port, _arena_id))
		if code == OK:
			print("PACER OPEN")
	else:
		code = Lan.join_host("127.0.0.1:%d" % port, "Стенд — напарник", "mortis")
	if code != OK:
		push_error("PACER setup failed %d" % code)
		get_tree().quit(2)
	var speed: float = float(OS.get_environment("BB_TEST_SPEED"))
	Engine.time_scale = clampf(speed if speed > 0 else 3.0, 1.0, 3.0)


func _match_started(config: Dictionary) -> void:
	_local = Lan.local_seat()
	var match_scene: Node = _app.get_node_or_null("LanMatch")
	if _local not in [0, 1] or match_scene == null or str(config.get("arena_id", "citadel")) != _arena_id or str(config.get("mode", "")) != _mode or int(config.get("difficulty", -1)) != _difficulty:
		push_error("PACER did not receive expected main app match/config")
		get_tree().quit(2)
		return
	var loaded: Node = match_scene.get("_arena") as Node
	_detected_arena = loaded != null and loaded.scene_file_path == _expected_path
	if not _detected_arena:
		push_error("PACER did not load the requested physical arena scene")
		get_tree().quit(2)
		return
	_joined = true
	print("PACER_ENTRY ", _role, " ", _arena_id, " ", loaded.scene_file_path)


func _process(delta: float) -> void:
	if _stopping:
		return
	_clock += delta
	if Time.get_ticks_msec() - _wall > 4_800_000:
		push_error("PACER exceeded test budget")
		get_tree().quit(2)
		return
	if not _joined:
		var lobby: Dictionary = Lan.lobby()
		var players: Dictionary = lobby.get("players", {})
		var me: Dictionary = players.get(Lan.local_seat(), {})
		if not _ready_sent and bool(me.get("connected", false)):
			_ready_sent = Lan.set_ready(true)
		if _role == "host" and not _start_sent and bool(players.get(0, {}).get("ready", false)) and bool(players.get(1, {}).get("ready", false)):
			_start_sent = Lan.request_start()
		return
	if _last_sim >= 0.0:
		_elapsed += delta
	_throttle += delta
	if _throttle >= 0.093 and str(_latest.get("phase", "")) in ["wave", "endless"]:
		_throttle = 0.0
		_drive()


func _sample(state: Dictionary) -> void:
	_latest = state
	var chart: Dictionary = state.get("wave", {})
	if chart.is_empty():
		return
	var alive_wave: int = int(chart.get("wave", 0))
	var phase: String = str(chart.get("phase", "idle"))
	if phase in ["wave", "endless"] and _last_sim < 0:
		_last_sim = _clock
		_start_wall = Time.get_ticks_msec()
		if _role == "host":
			print("PACER START ", _mode, " ", _difficulty)
	var views: Dictionary = state.get("players", {})
	for i in [0, 1]:
		var row: Dictionary = views.get(i, {})
		if not row.is_empty():
			_min_health[i] = minf(float(_min_health[i]), float(row.get("hp", 0.0)))
	var actors: Array = state.get("enemies", [])
	var arena: Dictionary = state.get("arena", {})
	var frame_map := str(arena.get("arena_id", ""))
	if not frame_map.is_empty() and frame_map != _arena_id:
		push_error("PACER received a different arena in the regular match snapshot")
		get_tree().quit(2)
		return
	for prop: int in arena.get("broken_props", []):
		_broken_seen[prop] = true
	if not _saw_live_duo and phase == "wave" and frame_map == _arena_id and not actors.is_empty() and views.has(0) and views.has(1):
		_saw_live_duo = true
		print("PACER_LIVE_DUO ", _role, " ", _arena_id)
	_max_enemies = maxi(_max_enemies, actors.size())
	for actor: Dictionary in actors:
		var kind := str(actor.get("kind", ""))
		if bool(actor.get("legend", false)) and not _big.has(kind):
			_big[kind] = true
			if _role == "host":
				print("PACER LEGEND ", kind, " at ", alive_wave)
		if bool(actor.get("legend", false)):
			var transitions: Array = _phases.get(kind, [])
			var current: int = int(actor.get("boss_phase", 1))
			if current not in transitions:
				transitions.append(current)
				_phases[kind] = transitions
		var pose := str(actor.get("mode", ""))
		if pose in ["retreat", "screen", "flank"]:
			_attestations[pose] = true
		if actor.has("ward"):
			_attestations["ward"] = true
		if kind == "turret":
			_attestations["turret"] = true
		if bool(actor.get("twin_down", false)):
			_attestations["twin_window"] = true
	var finished_wave: int = int(chart.get("completed_waves", 0))
	if finished_wave > _last_report:
		_last_report = finished_wave
		if _role == "host":
			print("PACER_WAVE ", JSON.stringify({
				"wave": finished_wave, "actual_sim_seconds": snappedf(_elapsed, 0.01),
				"active_seconds": snappedf(float(chart.get("active_elapsed", 0)), 0.01),
				"hp0": float((views.get(0, {}) as Dictionary).get("hp", 0)),
				"hp1": float((views.get(1, {}) as Dictionary).get("hp", 0)),
			}))
	if _role == "host" and _goal < int(chart.get("max_waves", 15)) and alive_wave > _goal and phase == "wave":
		_finish({"checkpoint": _goal, "victory": true, "stage": "checkpoint"})


func _offer(record: Dictionary) -> void:
	var cards: Array = record.get("cards", [])
	var id: String = String(record.get("offer_id", ""))
	if cards.size() != 3 or id.is_empty() or _offered.has(id) or not String(record.get("chosen_id", "")).is_empty():
		return
	var score := -1
	var choice := ""
	for card: Dictionary in cards:
		var name_lower := str(card.get("title", "")).to_lower()
		var caption := str(card.get("description", "")).to_lower()
		var v: int = {"legendary": 24, "epic": 18, "rare": 12, "uncommon": 6, "common": 1}.get(card.get("rarity"), 1)
		if caption.contains("восстанавли") or caption.contains("лечен") or name_lower.contains("вампир"):
			v += 25
		if caption.contains("урона") or caption.contains("перезаряд") or name_lower.contains("границ"):
			v += 12
		if caption.contains("здоров") or caption.contains("брон"):
			v += 8
		if v > score:
			score = v
			choice = String(card.get("id", ""))
	if not choice.is_empty() and Lan.submit_upgrade(id, choice):
		_offered[id] = true
		_draft_input_count += 1
		print("PACER_DRAFT_INPUT ", _role, " ", _draft_input_count)


func _result(receipt: Dictionary) -> void:
	if _role == "host":
		_finish(receipt)


func _finish(data: Dictionary) -> void:
	if _stopping:
		return
	_stopping = true
	var packet: Dictionary = data.duplicate(true)
	packet["benchmark_elapsed"] = _elapsed
	packet["wall_elapsed"] = maxf(0.0, float(Time.get_ticks_msec() - _start_wall) / 1000.0)
	packet["time_scale"] = Engine.time_scale
	packet["verified_arena"] = _arena_id if _detected_arena else ""
	packet["min_hp"] = _min_health
	packet["observed_legend_kinds"] = _big.keys()
	packet["observed_legend_phases"] = _phases
	packet["observed_mechanics"] = _attestations.keys()
	packet["peak_replicated_enemies"] = _max_enemies
	packet["observed_broken_props"] = _broken_seen.keys()
	packet["host_submitted_drafts"] = _draft_input_count
	print("PACER_RESULT ", JSON.stringify(packet))
	get_tree().create_timer(0.7, true, false, true).timeout.connect(func(): get_tree().quit())

func _best_movement(own: Vector3, desired: Vector2, enemies: Array) -> Vector2:
	var options: Array[Vector2] = [desired, Vector2.ZERO]
	for i in 12:
		var a: float = float(i) * TAU / 12.0
		options.append(Vector2(sin(a), cos(a)))
	var best := desired
	var cost := INF
	for step in options:
		var predict := own + Vector3(step.x, 0, step.y) * 2.25
		var score: float = (step - desired).length_squared() * 0.55
		if Vector2(predict.x, predict.z).length() > 28.8:
			score += 3.1
		for actor: Dictionary in enemies:
			var hint: Dictionary = actor.get("telegraph", {})
			if not hint.is_empty() and not bool(hint.get("support", false)) and hint.has("pos"):
				if Pattern.contains(hint, predict, 0.45):
					score += 6.4 if float(actor.get("windup", 0)) < 0.78 else 2.9
			var loc: Vector3 = actor.get("pos", own)
			if not bool(actor.get("dead", false)) and predict.distance_squared_to(loc) < 1.8:
				score += 0.28
		if score < cost:
			cost = score
			best = step
	return best


func _drive() -> void:
	var players: Dictionary = _latest.get("players", {})
	var mine: Dictionary = players.get(_local, {})
	if mine.is_empty() or bool(mine.get("down", false)):
		return
	var own: Vector3 = mine.get("pos", Vector3.ZERO)
	var other: Dictionary = players.get(1 - _local, {})
	var enemies: Array = _latest.get("enemies", [])
	var nearest: Dictionary = {}
	var low := INF
	for foe: Dictionary in enemies:
		if bool(foe.get("dead", false)) or bool(foe.get("twin_down", false)):
			continue
		var at: Vector3 = foe.get("pos", own)
		var dist := own.distance_to(at)
		if bool(foe.get("legend", false)):
			dist -= 1.0
		if dist < low:
			low = dist
			nearest = foe
	var movement := Vector2.ZERO
	var held := 0
	if bool(other.get("down", false)):
		var ally: Vector3 = other.get("pos", own)
		var offset := ally - own
		movement = Vector2(offset.x, offset.z).normalized() if offset.length() > 2.1 else Vector2.ZERO
		held = 1
	elif not nearest.is_empty():
		var at: Vector3 = nearest.get("pos", own)
		var diff := at - own
		_yaw = atan2(diff.x, diff.z)
		var desired: float = 3.55 if _local == 0 else 7.3
		var unit := Vector2(diff.x, diff.z).normalized()
		movement = unit if diff.length() > desired + 0.40 else (
			-unit * 0.52 if diff.length() < desired - 1.14 else Vector2.ZERO)
		held = 2
	else:
		var drift := Vector2(-own.x, -own.z)
		if drift.length() > 9.0:
			movement = drift.normalized() * 0.74
	movement = _best_movement(own, movement, enemies)
	_sequence += 1
	if held == 2:
		for name: String in ["primary", "special", "q", "e", "ultimate", "dash", "pair"]:
			var interval: int = {"primary": 3, "special": 14, "q": 19, "e": 23, "ultimate": 37, "dash": 58, "pair": 27}[name]
			if _sequence % interval == 1:
				_press[name] = int(_press[name]) + 1
	var packet := {"seq": _sequence, "move": movement, "yaw": _yaw, "pitch": 0.2, "held": held}
	packet.merge(_press)
	Lan.submit_input(packet)
