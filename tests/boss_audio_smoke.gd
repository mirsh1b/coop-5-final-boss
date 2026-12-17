extends SceneTree
## Verify actual digital audio in headless Godot, not speakers or Windows.
const Runtime = preload("res://addons/boss_audio/runtime.gd")
const SCORE_KEYS := ["menu", "calm", "battle", "boss"]
const CUES := ["ui_confirm", "hit", "wave_start", "wave_clear", "phase_up", "pair_cast", "revive", "run_end"]
var errors: Array[String] = []
var audio: Node
var capture: AudioEffectCapture
var captured := PackedVector2Array()

func _initialize() -> void:
	call_deferred("_main")

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		printerr("BOSS-AUDIO-FAIL ", message)

func _delay(s: float) -> void:
	await create_timer(s).timeout

func _take(seconds: float, remember: bool = true) -> Vector3:
	capture.clear_buffer()
	await _delay(seconds)
	var n := capture.get_frames_available()
	var block: PackedVector2Array = capture.get_buffer(n) if n > 0 else PackedVector2Array()
	var energy := 0.0
	var peak := 0.0
	for pair in block:
		energy += pair.length_squared()
		peak = maxf(peak, maxf(absf(pair.x), absf(pair.y)))
	if remember:
		captured.append_array(block)
	return Vector3(float(block.size()), sqrt(energy / maxf(float(block.size()) * 2.0, 1.0)), peak)

func _active() -> AudioStreamPlayer:
	return audio._score_lanes[audio._active_lane] if audio._active_lane >= 0 else null

func _write_fixture_wave(path: String) -> void:
	if path.is_empty():
		return
	var save := FileAccess.open(path, FileAccess.WRITE)
	if save == null:
		_check(false, "could not store requested QA PCM")
		return
	var count := captured.size()
	var rate := int(AudioServer.get_mix_rate())
	save.store_buffer("RIFF".to_ascii_buffer())
	save.store_32(36 + 4 * count)
	save.store_buffer("WAVEfmt ".to_ascii_buffer())
	save.store_32(16)
	save.store_16(1)
	save.store_16(2)
	save.store_32(rate)
	save.store_32(rate * 4)
	save.store_16(4)
	save.store_16(16)
	save.store_buffer("data".to_ascii_buffer())
	save.store_32(4 * count)
	for sample in captured:
		save.store_16(roundi(clampf(sample.x, -1.0, 1.0) * 32767.0))
		save.store_16(roundi(clampf(sample.y, -1.0, 1.0) * 32767.0))
	save.close()

func _main() -> void:
	var original_count := AudioServer.bus_count
	var marker := AudioServer.get_bus_effect_count(0)
	capture = AudioEffectCapture.new()
	capture.buffer_length = 1.5
	AudioServer.add_bus_effect(0, capture)
	audio = Runtime.new()
	audio.set_mix(0.93, 0.8, 0.9)
	audio.set_music("menu")
	root.add_child(audio)
	_check(AudioServer.bus_count == original_count + 3, "isolated bus graph")
	var limiter := AudioServer.get_bus_effect(AudioServer.get_bus_index(audio._mix_bus), 0) as AudioEffectHardLimiter
	_check(limiter != null and limiter.ceiling_db <= -1.4, "limiter installed only on mixer output")
	var opening := await _take(0.78)
	_check(opening.x > 2000 and opening.y > 0.003 and opening.z < 0.95, "menu really emits bounded PCM")
	var menu := _active()
	var before := menu.get_playback_position()
	var active_id := menu.get_stream_playback().get_instance_id()
	audio.set_music("not_a_stage")
	audio.set_music("menu")
	# The headless mixer publishes whole blocks, not one playback cursor per
	# game frame. Check continuity by playback identity, then allow its next
	# actual block to arrive rather than assuming a fixed wall-clock cadence.
	var deadline := Time.get_ticks_msec() + 1800
	var progressed := false
	while Time.get_ticks_msec() < deadline:
		var playback := menu.get_stream_playback()
		if _active() != menu or playback == null or playback.get_instance_id() != active_id:
			break
		if menu.get_playback_position() > before + 0.1 or (before > menu.stream.get_length() - 0.4 and menu.get_playback_position() < before):
			progressed = true
			break
		await process_frame
	_check(progressed, "duplicate stage doesn't restart")
	var maximum := opening.z
	for key in SCORE_KEYS:
		audio.set_music(key)
		await _delay(0.68)
		var node := _active()
		var score := node.stream as AudioStreamOggVorbis
		_check(score != null and score.loop and audio._stage == key, "looped score really loaded for " + key)
		if score == null:
			continue
		var length := score.get_length()
		node.seek(length - 0.29)
		await _delay(0.12)
		var near_end := node.get_playback_position()
		var at_wrap := await _take(0.53)
		maximum = maxf(maximum, at_wrap.z)
		_check(near_end > length - 0.55 and node.is_playing() and node.get_playback_position() < 0.83 and at_wrap.y > 0.002,
			"actual loop boundary + nonzero PCM " + key)
		print("BOSS-AUDIO LOOP ",key," frames=",at_wrap.x," rms=",at_wrap.y," peak=",at_wrap.z)
	audio.set_music("battle")
	audio.set_music("calm")
	audio.set_music("boss")
	await _delay(1.14)
	_check(audio._stage == "boss" and audio._old_lane < 0, "rapid scene changes coalesce to newest")
	var sfx_capture_secs := 0.41
	audio.set_mix(1.0, 0.0, 1.0)
	for event in CUES:
		audio.play(event)
		var signal_data := await _take(sfx_capture_secs)
		maximum = maxf(maximum, signal_data.z)
		_check(int(audio._last_cue.get(event,0)) > 0 and signal_data.y > 0.003 and signal_data.z < 0.95,
			"real decoded bounded sound " + event)
		print("BOSS-AUDIO CUE ",event," frames=",signal_data.x," rms=",signal_data.y," peak=",signal_data.z)
	await _delay(0.92)
	audio.play("hit")
	var hit_tick: int = audio._last_cue["hit"]
	var clip_index: int = audio._next_clip["hit"]
	audio.play("hit")
	_check(int(audio._last_cue["hit"]) == hit_tick and int(audio._next_clip["hit"]) == clip_index,
		"burst throttling preserves accepted hit")
	await _delay(0.11)
	audio.play("hit")
	_check(int(audio._next_clip["hit"]) != clip_index and audio._sfx_cache.size() == 9,
		"alternate hit available after cooldown")
	audio.set_mix(1.0, 1.0, 1.0)
	await _delay(0.8)
	for event in CUES:
		audio.play(event)
	await _delay(0.11)
	var combined := await _take(0.53)
	maximum = maxf(maximum, combined.z)
	var playing := 0
	for node: AudioStreamPlayer in audio._voices:
		playing += int(node.is_playing())
	_check(playing <= 7 and combined.y > 0.006 and combined.z <= 0.88 and audio._duck_value < -1.2,
		"polyphony and ducking keep mixed peaks bounded")
	# The stronger pair accent expires even if overlapping phase cues continue.
	await _delay(0.96)
	audio.play("pair_cast")
	await _delay(0.34)
	for hit in 4:
		audio.play("phase_up")
		await _delay(0.27)
	_check(audio._duck_value > -5.15 and audio._duck_value < -4.40,
		"a live weaker cue cannot extend the expired stronger score dip")
	_check(not audio._duck_until_by_cue.has("pair_cast") and audio._duck_until_by_cue.has("phase_up"),
		"strong and weak cues expire independently")
	audio.set_mix(0.0, 1.0, 1.0)
	await _delay(0.15)
	var muted := await _take(0.28, false)
	_check(muted.z < 0.00005, "master zero really mutes score and effects")
	audio.set_mix(1.0, 0.68, 0.0)
	audio.set_music("results")
	await _delay(0.71)
	var outro := _active()
	var out_stream := outro.stream as AudioStreamOggVorbis
	_check(audio._stage == "results" and out_stream != null and not out_stream.loop,
		"results is a one-shot stream")
	if out_stream != null:
		outro.seek(out_stream.get_length() - 0.19)
		await _delay(0.50)
		audio.set_music("results")
		_check(not outro.is_playing(), "results finishes and duplicate stage never restarts it")
	for bad in ["wrong_key","http://ignored.example/cue","../hit"]:
		audio.play(bad)
	_check(not audio._last_cue.has("wrong_key") and audio._sfx_cache.size() == 9, "unknown keys never load resources")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_write_fixture_wave(args[0])
	var mix_bus: StringName = audio._mix_bus
	audio.set_mix(1.0, 1.0, 1.0)
	audio.set_music("battle")
	await _delay(0.22)
	audio.play("revive")
	audio.shutdown()
	audio.set_music("menu")
	audio.play("phase_up")
	audio.set_mix(1.0, 1.0, 1.0)
	await _delay(0.15)
	var after_close := await _take(0.20, false)
	_check(after_close.z < 0.00005 and not _active().is_playing() and _active().stream == null and
		audio._score_cache.is_empty() and audio._sfx_cache.is_empty(), "close detaches live cues and score")
	audio.queue_free()
	await process_frame
	await process_frame
	_check(AudioServer.get_bus_index(mix_bus) < 0 and AudioServer.bus_count == original_count, "all local buses removed cleanly")
	AudioServer.remove_bus_effect(0, marker)
	print("BOSS-AUDIO SUMMARY driver=",AudioServer.get_driver_name()," rate=",AudioServer.get_mix_rate(),
		" peak=",maximum," combined_peak=",combined.z," captured_samples=",captured.size()," errors=",errors.size())
	quit(0 if errors.is_empty() else 1)
