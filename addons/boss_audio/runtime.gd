extends Node
## Local-only optional mixer. Scene and action decisions remain in the host game.

const ROOT := "res://addons/boss_audio/"
const VOICES := 7
const BED_VOICES := 2
const FADE_SECONDS := 0.52
const FLOOR_DB := -80.0
const SCORE := {
	"menu": [ROOT+"music/menu.ogg", -5.4, true],
	"calm": [ROOT+"music/calm.ogg", -5.7, true],
	"battle": [ROOT+"music/battle.ogg", -6.6, true],
	"boss": [ROOT+"music/boss.ogg", -6.3, true],
	"results": [ROOT+"music/results.ogg", -5.3, false],
}
# Files, trim dB, repeat interval ms, priority, lane (-1 = combat bed),
# score dip dB, combat bed dip dB, and hold ms. The two bed voices share
# priority; each other lane has one job and cannot steal a team cue.
const CUES := {
	"ui_confirm": [[ROOT+"sfx/ui_confirm_soft.wav"], -4.4, 110, 0, 2, 0.0, 0.0, 0],
	"ally_call": [[ROOT+"sfx/ally_call.wav"], -3.2, 180, 0, 3, -1.6, -6.0, 215],
	"revive": [[ROOT+"sfx/revive.wav"], -3.1, 260, 0, 4, -4.3, -10.0, 420],
	"pair_cast": [[ROOT+"sfx/pair_cast.wav"], -4.0, 285, 0, 5, -6.8, -8.0, 620],
	"run_end": [[ROOT+"sfx/run_end.wav"], -1.9, 650, 0, 6, -5.2, -8.0, 540],
	"hit": [[ROOT+"sfx/hit.wav",ROOT+"sfx/variants/hit_alt.wav"], -6.5, 93, 1, -1, 0.0, 0.0, 0],
	"wave_start": [[ROOT+"sfx/wave_start.wav"], -2.6, 330, 4, -1, -3.3, 0.0, 360],
	"wave_clear": [[ROOT+"sfx/wave_clear.wav"], -4.1, 330, 4, -1, -3.3, 0.0, 330],
	"phase_up": [[ROOT+"sfx/phase_up.wav"], -5.8, 235, 5, -1, -4.8, 0.0, 460],
}

var _mix_value := Vector3(1.0, 0.77, 0.88)
var _score_lanes: Array[AudioStreamPlayer] = []
var _lane_trims: Array[float] = [0.0, 0.0]
var _voices: Array[AudioStreamPlayer] = []
var _voice_prio: Array[int] = []
var _voice_started: Array[int] = []
var _voice_trim: Array[float] = []
var _sfx_cache: Dictionary = {}
var _score_cache: Dictionary = {}
var _last_cue: Dictionary = {}
var _next_clip: Dictionary = {}
var _mix_bus := StringName()
var _music_bus := StringName()
var _sfx_bus := StringName()
var _stage := ""
var _queued_stage := ""
var _active_lane := -1
var _old_lane := -1
var _fade_t := -1.0
var _duck_value := 0.0
var _bed_duck_value := 0.0
var _duck_until_by_cue: Dictionary[String, int] = {}
var _installed := false
var _closing := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var own := str(get_instance_id())
	_mix_bus = StringName("BB Local Output "+own)
	_music_bus = StringName("BB Local Score "+own)
	_sfx_bus = StringName("BB Local Effects "+own)
	_new_bus(_mix_bus, &"Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.5
	limiter.pre_gain_db = 0.0
	limiter.release = 0.12
	AudioServer.add_bus_effect(AudioServer.get_bus_index(_mix_bus), limiter, 0)
	_new_bus(_music_bus, _mix_bus)
	_new_bus(_sfx_bus, _mix_bus)
	for i in 2:
		_score_lanes.append(_player("Score%d" % i, _music_bus))
	for i in VOICES:
		_voices.append(_player("Cue%d" % i, _sfx_bus))
		_voice_prio.append(0)
		_voice_started.append(0)
		_voice_trim.append(FLOOR_DB)
	# These short one-shots are ready from entry, not first loaded during combat.
	for spec: Array in CUES.values():
		for path: String in spec[0]:
			_load_cue(path)
	_installed = true
	_apply_mix_levels()
	if not _queued_stage.is_empty():
		var initial := _queued_stage
		_queued_stage = ""
		_begin_score(initial)

## The owner may call this before closing and let the audio server settle.
func shutdown() -> void:
	if _closing:
		return
	_closing = true
	_queued_stage = ""
	_fade_t = -1.0
	set_process(false)
	if _installed:
		for bus in [_sfx_bus, _music_bus, _mix_bus]:
			var index := AudioServer.get_bus_index(bus)
			if index > 0:
				AudioServer.set_bus_mute(index, true)
	for p in _score_lanes:
		p.stop()
		p.stream = null
	_stop_effects()
	_score_cache.clear()
	_sfx_cache.clear()

func _stop_effects() -> void:
	for p in _voices:
		p.stop()
		p.stream = null
	_voice_prio.fill(0)
	_voice_started.fill(0)
	_voice_trim.fill(FLOOR_DB)
	_duck_until_by_cue.clear()
	_duck_value = 0.0
	_bed_duck_value = 0.0

func _exit_tree() -> void:
	shutdown()
	for bus in [_sfx_bus, _music_bus, _mix_bus]:
		var index := AudioServer.get_bus_index(bus)
		if index > 0:
			AudioServer.remove_bus(index)
	_installed = false

func _new_bus(key: StringName, parent: StringName) -> void:
	AudioServer.add_bus()
	var at := AudioServer.bus_count - 1
	AudioServer.set_bus_name(at, key)
	AudioServer.set_bus_send(at, parent)

func _player(label: String, bus: StringName) -> AudioStreamPlayer:
	var result := AudioStreamPlayer.new()
	result.name = label
	result.bus = bus
	result.volume_db = FLOOR_DB
	add_child(result)
	return result

func _gain(value: float) -> float:
	return maxf(FLOOR_DB, linear_to_db(maxf(0.0001, value)))

func _set_level(bus: StringName, amount: float, offset: float = 0.0) -> void:
	var at := AudioServer.get_bus_index(bus)
	if at < 0:
		return
	AudioServer.set_bus_mute(at, amount <= 0.0)
	AudioServer.set_bus_volume_db(at, maxf(FLOOR_DB, _gain(amount) + offset))

func _apply_mix_levels() -> void:
	if _installed and not _closing:
		_set_level(_mix_bus, _mix_value.x)
		_set_level(_music_bus, _mix_value.y, _duck_value)
		_set_level(_sfx_bus, _mix_value.z)

func set_mix(master: float, music: float, effects: float) -> void:
	if is_finite(master):
		_mix_value.x = clampf(master, 0.0, 1.0)
	if is_finite(music):
		_mix_value.y = clampf(music, 0.0, 1.0)
	if is_finite(effects):
		_mix_value.z = clampf(effects, 0.0, 1.0)
	# Muting never queues cues or leaves one-shot tails to reappear on unmute.
	# Leave the score running, so muting it or Master never restarts a track.
	if _installed and not _closing and (_mix_value.x <= 0.0 or _mix_value.z <= 0.0):
		_stop_effects()
	_apply_mix_levels()

func set_music(stage: String) -> void:
	if _closing or not SCORE.has(stage):
		return
	if not _installed:
		_queued_stage = stage
		return
	if stage == _stage:
		_queued_stage = ""
		return
	if _fade_t >= 0.0:
		_queued_stage = stage
	else:
		_begin_score(stage)

## Local state for the owner and headless package checks; no control side effects.
func music_status() -> Dictionary:
	var playing := false
	var position := 0.0
	if _installed and not _closing and _active_lane >= 0:
		var lane := _score_lanes[_active_lane]
		playing = lane.is_playing()
		if playing:
			position = lane.get_playback_position()
	return {"stage":_stage, "playing":playing, "position":position, "closed":_closing}

func _load_score(stage: String) -> AudioStreamOggVorbis:
	if _score_cache.has(stage):
		return _score_cache[stage] as AudioStreamOggVorbis
	var spec: Array = SCORE[stage]
	var path := str(spec[0])
	var source: AudioStreamOggVorbis
	if ResourceLoader.exists(path, "AudioStreamOggVorbis"):
		source = load(path) as AudioStreamOggVorbis
	if source != null:
		source = source.duplicate() as AudioStreamOggVorbis
		source.loop = bool(spec[2])
		source.loop_offset = 0.0
	_score_cache[stage] = source
	return source

func _begin_score(stage: String) -> void:
	var stream := _load_score(stage)
	if stream == null:
		return
	var other := (1 - _active_lane) if _active_lane >= 0 else 0
	_old_lane = _active_lane
	_active_lane = other
	_stage = stage
	var lane := _score_lanes[other]
	lane.stop()
	lane.stream = stream
	lane.volume_db = FLOOR_DB
	_lane_trims[other] = float(SCORE[stage][1])
	_fade_t = 0.0
	lane.play()

func _score_fade(delta: float) -> void:
	_fade_t = minf(FADE_SECONDS, _fade_t + delta)
	var angle := (PI * 0.5) * (_fade_t / FADE_SECONDS)
	_score_lanes[_active_lane].volume_db = _gain(sin(angle)) + _lane_trims[_active_lane]
	if _old_lane >= 0:
		_score_lanes[_old_lane].volume_db = _gain(cos(angle)) + _lane_trims[_old_lane]
	if _fade_t >= FADE_SECONDS:
		if _old_lane >= 0:
			var previous := _score_lanes[_old_lane]
			previous.stop()
			previous.stream = null
			_old_lane = -1
		_fade_t = -1.0
		var pending := _queued_stage
		_queued_stage = ""
		if not pending.is_empty() and pending != _stage:
			_begin_score(pending)

func _find_bed_voice(priority: int) -> int:
	var replace := -1
	for i in BED_VOICES:
		if not _voices[i].is_playing():
			return i
		if _voice_prio[i] < priority and (replace < 0 or _voice_prio[i] < _voice_prio[replace] or (
				_voice_prio[i] == _voice_prio[replace] and _voice_started[i] < _voice_started[replace])):
			replace = i
	return replace

func _load_cue(path: String) -> AudioStream:
	if not _sfx_cache.has(path):
		_sfx_cache[path] = load(path) if ResourceLoader.exists(path, "AudioStream") else null
	return _sfx_cache[path] as AudioStream

func play(event_id: String) -> void:
	# Only the host application's confirmed action identifiers arrive here;
	# there is no raw input listener and never a queue of rejected cues.
	if _closing or not _installed or _mix_value.x <= 0.0 or _mix_value.z <= 0.0 or not CUES.has(event_id):
		return
	var spec: Array = CUES[event_id]
	var now := Time.get_ticks_msec()
	if now - int(_last_cue.get(event_id, -10000)) < int(spec[2]):
		return
	var priority := int(spec[3])
	var at := int(spec[4])
	if at < 0:
		at = _find_bed_voice(priority)
		if at < 0:
			return
	elif _voices[at].is_playing():
		# An overlapping repeat may not restart or stack a protected cue.
		return
	var choices: Array = spec[0]
	var pos := int(_next_clip.get(event_id, 0)) % choices.size()
	var stream := _load_cue(str(choices[pos]))
	if stream == null:
		return
	_last_cue[event_id] = now
	_next_clip[event_id] = (pos + 1) % choices.size()
	var voice := _voices[at]
	voice.stop()
	voice.stream = stream
	_voice_prio[at] = priority
	_voice_started[at] = now
	_voice_trim[at] = float(spec[1])
	voice.volume_db = _voice_trim[at] + (_bed_duck_value if at < BED_VOICES else 0.0)
	if int(spec[7]) > 0:
		_duck_until_by_cue[event_id] = now + int(spec[7])
		# Clear just enough space before the first block; the following frames
		# ease into the full dip. Never turn down another protected voice.
		_set_bed_dip(minf(_bed_duck_value, float(spec[6]) * 0.45))
	voice.play()

func _strongest_live_duck(now: int) -> Vector2:
	if _duck_until_by_cue.is_empty():
		return Vector2.ZERO
	# Expire each event separately. A weaker cue cannot extend an older,
	# stronger dip. The map is bounded by the configured cue keys.
	var target := Vector2.ZERO
	for event_id: String in _duck_until_by_cue.keys():
		if now >= _duck_until_by_cue[event_id]:
			_duck_until_by_cue.erase(event_id)
		else:
			target.x = minf(target.x, float(CUES[event_id][5]))
			target.y = minf(target.y, float(CUES[event_id][6]))
	return target

func _set_bed_dip(offset: float) -> void:
	if offset == _bed_duck_value:
		return
	_bed_duck_value = offset
	for i in BED_VOICES:
		if _voices[i].is_playing():
			_voices[i].volume_db = _voice_trim[i] + offset

func _ease_dip(value: float, target: float, delta: float, attack: float, release: float) -> float:
	var speed := attack if target < value else release
	var next := lerpf(value, target, 1.0 - exp(-delta * speed))
	return target if absf(next - target) < 0.020 else next

func _process(delta: float) -> void:
	var elapsed := clampf(delta, 0.0, 0.10)
	if _fade_t >= 0.0:
		_score_fade(elapsed)
	var target := _strongest_live_duck(Time.get_ticks_msec())
	var score_dip := _ease_dip(_duck_value, target.x, elapsed, 19.0, 4.0)
	if score_dip != _duck_value:
		_duck_value = score_dip
		_set_level(_music_bus, _mix_value.y, _duck_value)
	_set_bed_dip(_ease_dip(_bed_duck_value, target.y, elapsed, 32.0, 9.0))
