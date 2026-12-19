extends SceneTree
## Verify actual digital audio in headless Godot, not speakers or Windows.
const Runtime = preload("res://addons/boss_audio/runtime.gd")
const SCORE_KEYS := ["menu", "calm", "battle", "boss"]
const CUES := ["ui_confirm", "ally_call", "hit", "wave_start", "wave_clear", "phase_up", "pair_cast", "revive", "run_end"]
var errors: Array[String] = []
var audio: Node
var capture: AudioEffectCapture
var captured := PackedVector2Array()
var check_count := 0

func _initialize() -> void:
	call_deferred("_main")

func _check(ok: bool, message: String) -> void:
	check_count += 1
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

func _pressure() -> void:
	# Two actual alternating strikes fill the bed. The next wave and phase
	# replace those; five separate protected playbacks must still be admitted.
	var saved_preference := Vector3(0.83, 0.67, 0.79)
	audio.set_mix(saved_preference.x, saved_preference.y, saved_preference.z)
	await _delay(0.81)
	var score_id := _active().get_stream_playback().get_instance_id()
	audio.play("hit")
	await _delay(0.12)
	audio.play("hit")
	var first_hit: AudioStreamPlayer = audio._voices[0]
	var second_hit: AudioStreamPlayer = audio._voices[1]
	_check(first_hit.is_playing() and second_hit.is_playing() and first_hit.stream != second_hit.stream,
		"real bed saturation uses both alternating hit streams")
	audio.play("phase_up")
	audio.play("wave_start")
	_check(first_hit.stream == audio._sfx_cache[Runtime.CUES["phase_up"][0][0]]
		and second_hit.stream == audio._sfx_cache[Runtime.CUES["wave_start"][0][0]],
		"only the two low-priority bed voices are replaced")
	var protected := ["ui_confirm", "ally_call", "revive", "pair_cast", "run_end"]
	for cue: String in protected:
		audio.play(cue)
	var playbacks: Dictionary = {}
	for at: int in Runtime.VOICES:
		var player: AudioStreamPlayer = audio._voices[at]
		if player.is_playing() and player.has_stream_playback():
			playbacks[at] = player.get_stream_playback().get_instance_id()
	_check(playbacks.size() == 7, "all seven slots occupied by actual playbacks")
	for i: int in protected.size():
		var cue: String = protected[i]
		var player: AudioStreamPlayer = audio._voices[i + 2]
		_check(player.is_playing() and player.stream == audio._sfx_cache[Runtime.CUES[cue][0][0]]
			and is_equal_approx(player.volume_db, float(Runtime.CUES[cue][1])),
			"protected cue keeps its distinct stream and trim: " + cue)
	var fired: Dictionary = audio._last_cue.duplicate()
	var holds: Dictionary = audio._duck_until_by_cue.duplicate()
	var variants: Dictionary = audio._next_clip.duplicate()
	var rescue_attack: float = first_hit.volume_db - float(Runtime.CUES["phase_up"][1])
	for _attempt: int in 10:
		for cue: String in protected:
			audio.play(cue)
		audio.play("hit")
		audio.play("wave_clear")
		audio.play("revive_cancel")
	_check(fired == audio._last_cue and holds == audio._duck_until_by_cue and variants == audio._next_clip,
		"same-frame duplicates, rejected bed events and canceled actions create no sound or holds")
	var busy := await _take(0.30)
	audio.play("hit")
	audio.play("wave_clear")
	_check(fired == audio._last_cue and variants == audio._next_clip,
		"even after hit cooldown, pressure drops rather than queues a low-priority cue")
	var bed_dip: float = audio._bed_duck_value
	var score_dip: float = audio._duck_value
	_check(rescue_attack < -4.4 and bed_dip < -9.0 and score_dip < -5.9,
		"rescue opens room immediately, then settles below the busy effects and score")
	_check(busy.x > 2000 and busy.y > 0.009 and busy.z < 0.88, "real bus pressure is audible and bounded")
	# Beyond the usual 260 ms cooldown but within the live rescue sample.
	audio.play("revive")
	var rescue: AudioStreamPlayer = audio._voices[4]
	_check(rescue.has_stream_playback() and rescue.get_stream_playback().get_instance_id() == playbacks.get(4, -1)
		and audio._last_cue.get("revive") == fired.get("revive"), "late overlap may not restart an audible rescue")
	audio.set_music("boss")
	_check(_active().get_stream_playback().get_instance_id() == score_id and audio._mix_value == saved_preference,
		"pressure leaves the ongoing track and linear preferences untouched")
	var effects: int = AudioServer.get_bus_index(audio._sfx_bus)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(effects), linear_to_db(saved_preference.z)),
		"mix hierarchy never writes the saved effects gain")
	# Cancel active tails with mute, then restore without queuing muted events.
	audio.set_mix(saved_preference.x, 0.0, 0.0)
	var before_muted: Dictionary = audio._last_cue.duplicate()
	for cue: String in CUES:
		audio.play(cue)
	audio.set_mix(saved_preference.x, 0.0, saved_preference.z)
	await _delay(0.10)
	var after_mute := await _take(0.18, false)
	_check(after_mute.z < 0.00005 and before_muted == audio._last_cue and audio._duck_until_by_cue.is_empty()
		and audio._duck_value == 0.0 and audio._bed_duck_value == 0.0,
		"muting flushes local tails and suppresses attempted cues without a backlog")
	audio.set_mix(saved_preference.x, saved_preference.y, saved_preference.z)
	_check(audio._mix_value == saved_preference and _active().get_stream_playback().get_instance_id() == score_id,
		"the previous music position and all user controls survive restoring mute")
	print("BOSS-AUDIO PRESSURE peak=", busy.z, " rms=", busy.y, " occupied=", playbacks.size(),
		" bed_attack_db=", rescue_attack, " bed_dip_db=", bed_dip, " score_dip_db=", score_dip,
		" canceled_and_muted_peak=", after_mute.z)

func _entry_confirmation() -> void:
	# Check the actual shipped wiring, beyond rejecting invalid mixer keys.
	# This stays a loopback foyer: no other seat, battle or profile reward.
	var scene := load("res://main.tscn") as PackedScene
	if scene == null:
		_check(false, "missing actual game entry")
		return
	var entry := scene.instantiate()
	root.add_child(entry)
	var mixer := entry.get_node_or_null("LocalSoundscape")
	var menu: Node = entry.get("real_menu")
	var lan := root.get_node_or_null("Lan")
	if mixer == null or menu == null or lan == null:
		_check(false, "actual game entry missed local mixer, menu or LAN")
		entry.queue_free()
		return
	var preferences: Dictionary = menu.call("preferences")
	var original_mix: Vector3 = mixer.get("_mix_value")
	mixer.call("set_mix", 1.0, 0.0, 1.0)
	await _delay(0.13)
	menu.call("_show_page", "host")
	menu.call("_cancel_setup")
	menu.call("_toggle_ready") # Rejected request without any room.
	menu.call("_quit_dialog")
	var dialog := menu.get_child(-1) as ConfirmationDialog
	var had_dialog := dialog != null
	if had_dialog:
		dialog.get_cancel_button().pressed.emit()
	await process_frame
	_check(had_dialog and not bool(entry.get("_quitting")), "real cancel button never requests exit")
	var rejected := await _take(0.16, false)
	_check(rejected.z < 0.00005 and (mixer.get("_last_cue") as Dictionary).is_empty(),
		"navigation, canceled quit, and rejected readiness are silent in the shipped entry")
	var socket := PacketPeerUDP.new()
	var bound := socket.bind(0, "127.0.0.1") == OK
	var port := socket.get_local_port() if bound else 0
	socket.close()
	if not bound or lan.call("start_host", "Audio QA", "vulkan", "quick", 2, "127.0.0.1", port) != OK:
		_check(false, "could not open disposable loopback foyer")
		entry.queue_free()
		return
	var ready: Button = menu.get("_check_ready")
	if ready == null or ready.disabled:
		_check(false, "normal loopback foyer has no Ready action")
	else:
		ready.pressed.emit()
		var acknowledged := await _take(0.24, false)
		var lobby: Dictionary = lan.call("lobby")
		var last: Dictionary = mixer.get("_last_cue")
		var accepted_tick := int(last.get("ui_confirm", -1))
		_check(bool(lobby.get("players", {}).get(0, {}).get("ready", false)) and accepted_tick >= 0
			and acknowledged.z > 0.016 and acknowledged.z < 0.15,
			"the real accepted Ready control emits exactly one soft local sound")
		# Replay real authoritative data beyond the mixer's own dedup window.
		menu.call("_on_lobby", lobby)
		var replay := await _take(0.17, false)
		_check(replay.z < 0.00005 and int(last.get("ui_confirm", -1)) == accepted_tick,
			"refresh or duplicate Ready delivery cannot emit another click")
		print("BOSS-AUDIO ENTRY canceled_peak=", rejected.z, " ready_peak=", acknowledged.z,
			" duplicate_peak=", replay.z)
	mixer.call("set_mix", original_mix.x, original_mix.y, original_mix.z)
	_check(menu.call("preferences") == preferences, "the real preferences dictionary is unchanged")
	lan.call("leave", false)
	mixer.call("shutdown")
	await _delay(0.15)
	entry.queue_free()
	await process_frame
	await process_frame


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
	var cue_peaks := {}
	for event in CUES:
		audio.set_mix(1.0, 0.0, 0.0)
		await _delay(0.06)
		audio.set_mix(1.0, 0.0, 1.0)
		audio.play(event)
		var signal_data := await _take(sfx_capture_secs)
		cue_peaks[event] = signal_data.z
		maximum = maxf(maximum, signal_data.z)
		_check(int(audio._last_cue.get(event,0)) > 0 and signal_data.y > 0.003 and signal_data.z < 0.95,
			"real decoded bounded sound " + event)
		print("BOSS-AUDIO CUE ",event," frames=",signal_data.x," rms=",signal_data.y," peak=",signal_data.z)
	_check(cue_peaks.ui_confirm < cue_peaks.ally_call * 0.44 and cue_peaks.ui_confirm < cue_peaks.revive * 0.49,
		"the quiet UI click leaves at least six decibels of headroom to team cues")
	await _delay(0.92)
	audio.play("hit")
	var hit_tick: int = audio._last_cue["hit"]
	var clip_index: int = audio._next_clip["hit"]
	audio.play("hit")
	_check(int(audio._last_cue["hit"]) == hit_tick and int(audio._next_clip["hit"]) == clip_index,
		"burst throttling preserves accepted hit")
	await _delay(0.11)
	audio.play("hit")
	_check(int(audio._next_clip["hit"]) != clip_index and audio._sfx_cache.size() == 10,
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
	await _delay(0.44)
	audio.play("phase_up")
	await _delay(0.25)
	audio.play("phase_up")
	await _delay(0.39)
	_check(audio._duck_value > -5.60 and audio._duck_value < -4.40,
		"a live weaker cue cannot extend the expired stronger score dip")
	_check(not audio._duck_until_by_cue.has("pair_cast") and audio._duck_until_by_cue.has("phase_up"),
		"strong and weak cues expire independently")
	await _pressure()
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
	_check(not audio._last_cue.has("wrong_key") and audio._sfx_cache.size() == 10, "unknown keys never load resources")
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
	await _entry_confirmation()
	_check(AudioServer.bus_count == original_count, "shipped entry also retires its complete graph")
	AudioServer.remove_bus_effect(0, marker)
	print("BOSS-AUDIO SUMMARY driver=",AudioServer.get_driver_name()," rate=",AudioServer.get_mix_rate(),
		" peak=",maximum," combined_peak=",combined.z," captured_samples=",captured.size()," errors=",errors.size())
	if errors.is_empty():
		print("PASS real audio hierarchy checks=", check_count, " quiet_peak=", cue_peaks.ui_confirm,
			" ally_peak=", cue_peaks.ally_call, " revive_peak=", cue_peaks.revive)
	quit(0 if errors.is_empty() else 1)
