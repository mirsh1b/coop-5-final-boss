extends RefCounted
## Only the host advances this clock. Caller spawns returned units synchronously.
const TeamRoute = preload("res://waves/team_route.gd")
const Plan = preload("res://waves/wave_plan.gd")
const MIN_BREAK_SECONDS := 4.2

var wave: int = 0
var max_waves: int = 15
var phase: String = "idle"
var endless: bool = false
var completed_waves: int = 0
var difficulty_key: String = "normal"
var session_seed: int = 1
var active_elapsed: float = 0.0
var wave_elapsed: float = 0.0
var _recipe: Dictionary = {}
var _batches: Array = []
var _batch_index: int = 0
var _living: int = 0
var _not_spawned: int = 0
var _last_spawn: float = -20.0
var _warning_due: float = -1.0
var _tactic_until := -1.0
var _tactic_hint := ""
var _warning_token: int = 0
var _break_elapsed: float = 0.0
var _break_requested: bool = false
var _timeout_fired: bool = false
var _queued: Array[Dictionary] = []
var _charter_wave := 0


func configure(limit: int = 15, difficulty: Variant = "normal", seed: int = 1) -> void:
	max_waves = Plan.normalize_limit(limit)
	difficulty_key = Plan.normalize_difficulty(difficulty)
	session_seed = seed
	wave = 0
	completed_waves = 0
	endless = false
	phase = "idle"
	active_elapsed = 0.0
	wave_elapsed = 0.0
	_recipe = {}
	_batches = []
	_batch_index = 0
	_living = 0
	_not_spawned = 0
	_warning_due = -1.0
	_warning_token = 0
	_queued.clear()
	_charter_wave = 0


func reserve_charter(number: int) -> bool:
	if phase != "break" or number != wave + 1 or _charter_wave != 0:
		return false
	_charter_wave = number
	return true


func start_run() -> bool:
	if phase != "idle":
		return false
	_begin_wave(1)
	return true


func start_endless() -> bool:
	if phase != "idle":
		return false
	endless = true
	_begin_wave(1)
	return true

func accept_break() -> bool:
	if phase != "break" or _break_requested:
		return false
	_break_requested = true
	return true


func choose_endless() -> bool:
	if phase != "win" or max_waves < 15 or endless:
		return false
	endless = true
	_begin_wave(completed_waves + 1)
	return true


func fail_run() -> bool:
	if phase not in ["wave", "endless", "break"]:
		return false
	phase = "defeat"
	_warning_due = -1.0
	_queued.append({"type": "run_failed", "wave": wave, "endless": endless})
	return true


func _begin_wave(number: int) -> void:
	wave = number
	phase = "endless" if endless else "wave"
	_tactic_until = -1.0
	_tactic_hint = ""
	_recipe = Plan.make_plan(number, max_waves, difficulty_key, session_seed)
	if _charter_wave == number:
		TeamRoute.add_squad(_recipe, difficulty_key, session_seed)
		_charter_wave = 0
	_batches = _recipe["batches"]
	_batch_index = 0
	_living = 0
	_not_spawned = int(_recipe["planned"])
	wave_elapsed = 0
	_last_spawn = -20
	_warning_due = -1
	_warning_token = 0
	_break_elapsed = 0
	_break_requested = false
	_timeout_fired = false
	_queued.append({
		"type": "wave_started", "wave": wave, "max_waves": max_waves, "endless": endless,
		"milestone": _recipe["milestone"], "encounter_name": _recipe["encounter_name"],
		"planned": _not_spawned, "nominal_active_seconds": _recipe["nominal_active_seconds"],
		"event": (_recipe.get("event", {}) as Dictionary).duplicate(true),
	})


func _finish_wave(events: Array[Dictionary]) -> void:
	completed_waves = wave
	events.append({"type": "wave_cleared", "wave": wave, "max_waves": max_waves, "endless": endless, "active_seconds": wave_elapsed})
	if not endless and wave == max_waves:
		phase = "win"
		events.append({"type": "run_won", "wave": wave, "endless_available": max_waves >= 15})
	else:
		phase = "break"
		_break_elapsed = 0
		_break_requested = false
		_timeout_fired = false
		events.append({"type": "break_started", "wave": wave, "max_waves": max_waves, "seconds": _recipe["draft_seconds"], "min_seconds": MIN_BREAK_SECONDS, "endless": endless})


func _advance_break(delta: float, events: Array[Dictionary]) -> void:
	_break_elapsed += delta
	var seconds := float(_recipe.get("draft_seconds", 10.0))
	if not _timeout_fired and _break_elapsed >= seconds:
		_timeout_fired = true
		events.append({"type": "break_timeout", "wave": wave, "max_waves": max_waves, "endless": endless})
		# The owner has a full tick to finalize any unchosen cards before the next combat.
		return
	if (_break_requested and _break_elapsed >= MIN_BREAK_SECONDS) or _break_elapsed >= seconds + 0.45:
		events.append({"type": "break_finished", "wave": wave, "max_waves": max_waves})
		_begin_wave(wave + 1)
		events.append_array(_queued)
		_queued.clear()


func _warn(batch: Dictionary, events: Array[Dictionary]) -> void:
	_warning_token += 1
	var lead: float = float(batch["lead"])
	_warning_due = wave_elapsed + lead
	if batch.has("tactic_hint"):
		_tactic_hint = str(batch.tactic_hint)
		_tactic_until = _warning_due + 3.2
	var centers: Array[Vector3] = []
	for unit: Dictionary in batch["units"]:
		centers.append(unit["pos"])
	events.append({
		"type": "spawn_warning", "wave": wave, "batch_id": batch["batch_id"], "token": _warning_token,
		"label": batch["label"], "lane": batch["lane"], "group": batch["group"],
		"pos": Plan.point_in_lane(int(batch["lane"]), 0, 1), "positions": centers, "duration": lead,
	})


func _advance_combat(delta: float, living: int, events: Array[Dictionary]) -> void:
	wave_elapsed += delta
	active_elapsed += delta
	_living = maxi(0, living)
	if _batch_index >= _batches.size():
		if _living == 0:
			_finish_wave(events)
		return
	var batch: Dictionary = _batches[_batch_index]
	var units: Array = batch["units"]
	var space: bool = _living + units.size() <= int(_recipe["max_alive"])
	if _warning_due >= 0.0:
		if wave_elapsed < _warning_due:
			return
		if not space:
			# A boss may have summoned support while this marker was visible.
			_warning_due = -1
			if batch.has("tactic_hint"):
				_tactic_until = -1.0
			return
		if batch.has("tactic_hint"):
			_tactic_until = wave_elapsed + 3.2
		for i in units.size():
			var spawn: Dictionary = (units[i] as Dictionary).duplicate(true)
			spawn["type"] = "spawn"
			spawn["wave"] = wave
			spawn["batch_id"] = batch["batch_id"]
			spawn["spawn_id"] = int(batch["batch_id"]) * 100 + i + 1
			spawn["group"] = batch["group"]
			spawn["token"] = _warning_token
			events.append(spawn)
		_batch_index += 1
		_not_spawned -= units.size()
		_living += units.size()
		_last_spawn = wave_elapsed
		_warning_due = -1
		return
	if not space or wave_elapsed - _last_spawn < float(_recipe["min_between_batches"]):
		return
	var expected: float = maxf(0.0, float(batch["at"]) - float(batch["lead"]))
	var catch_up: bool = _batch_index > 0 and _living == 0 and wave_elapsed - _last_spawn >= float(_recipe["empty_gap"])
	if wave_elapsed >= expected or catch_up:
		_warn(batch, events)


func advance(delta: float, live_count: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	events.append_array(_queued)
	_queued.clear()
	if not is_finite(delta) or delta <= 0.0:
		return events
	var step: float = minf(delta, 0.25)
	if phase == "break":
		_advance_break(step, events)
	elif phase in ["wave", "endless"]:
		_advance_combat(step, live_count, events)
	return events


func snapshot() -> Dictionary:
	var seconds_left := 0.0
	if phase == "break":
		seconds_left = maxf(0.0, float(_recipe.get("draft_seconds", 10.0)) - _break_elapsed)
	elif phase in ["wave", "endless"] and _batch_index < _batches.size():
		var batch: Dictionary = _batches[_batch_index]
		seconds_left = maxf(0.0, (_warning_due if _warning_due >= 0.0 else float(batch["at"])) - wave_elapsed)
	var remaining: int = _not_spawned + _living
	var event: Dictionary = _recipe.get("event", {})
	return {
		"wave": wave, "max_waves": max_waves, "phase": phase, "endless": endless,
		"endless_available": phase == "win" and max_waves >= 15,
		"tactic_hint": _tactic_hint if phase in ["wave", "endless"] and wave_elapsed < _tactic_until else "",
		"remaining": remaining, "enemies_remaining": remaining, "planned_remaining": _not_spawned,
		"live_remaining": _living, "seconds_left": seconds_left, "minimum_break_left": maxf(0.0, MIN_BREAK_SECONDS - _break_elapsed) if phase == "break" else 0.0, "completed_waves": completed_waves,
		"milestone": _recipe.get("milestone", 0), "encounter_name": _recipe.get("encounter_name", ""),
		"active_elapsed": active_elapsed, "wave_elapsed": wave_elapsed,
		"difficulty": difficulty_key, "max_alive": _recipe.get("max_alive", 0),
		"event_id": event.get("id", ""), "event_label": event.get("label", ""), "event_hint": event.get("hint", ""),
	}
