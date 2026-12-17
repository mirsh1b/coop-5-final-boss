extends SceneTree
## Exercise the production snapshot/score bridge with dropped breaks and rejoin.
const Match := preload("res://scripts/network_match.gd")

class AudioLog extends Node:
	var stages: Array[String] = []
	var cues: Array[String] = []

	func set_music(stage: String) -> void:
		stages.append(stage)

	func play(cue: String) -> void:
		cues.append(cue)

class BattleStub extends Node3D:
	func apply_snapshot(_frame: Dictionary) -> void:
		pass

func _initialize() -> void:
	call_deferred("_run")

func _sample(peer: Node, id: int, phase: String, wave: int, mark: int) -> void:
	peer.call("_receive_snapshot", {"seq": id, "wave": {"phase": phase, "wave": wave, "milestone": mark}})

func _run() -> void:
	var sound := AudioLog.new()
	var peer := Match.new()
	root.add_child(sound)
	root.add_child(peer)
	var actor := BattleStub.new()
	peer.add_child(actor)
	peer.combat = actor
	peer.audio = sound
	# Fresh guest joins an already-playing wave. Old cues do not repeat.
	_sample(peer, 1, "wave", 5, 5)
	assert(sound.stages == ["boss"] and sound.cues.is_empty())
	_sample(peer, 2, "wave", 5, 5)
	# No intervening break snapshot: each new wave plays just its start, never
	# a fabricated clear. A late sequence and an unchanged wave are silent.
	_sample(peer, 3, "wave", 6, 0)
	_sample(peer, 4, "wave", 10, 10)
	_sample(peer, 3, "break", 6, 0)
	assert(sound.stages == ["boss","battle","boss"] and sound.cues == ["wave_start","wave_start"])
	_sample(peer, 5, "break", 10, 10)
	_sample(peer, 6, "break", 10, 10)
	_sample(peer, 7, "endless", 11, 0)
	_sample(peer, 8, "endless", 15, 15)
	_sample(peer, 8, "break", 15, 15)
	assert(sound.stages == ["boss","battle","boss","calm","battle","boss"])
	assert(sound.cues == ["wave_start","wave_start","wave_clear","wave_start","wave_start"])
	# Reliable result comes before a newer-in-sequence battle snapshot in flight.
	peer.call("_result_received", {"victory":false})
	_sample(peer, 9, "endless", 16, 0)
	_sample(peer, 10, "defeat", 16, 0)
	peer.call("_result_received", {"victory":false})
	assert(sound.stages == ["boss","battle","boss","calm","battle","boss","results"])
	assert(sound.cues == ["wave_start","wave_start","wave_clear","wave_start","wave_start","run_end"])
	print("Music bridge PASS: skipped-break cues, observed clear once, quiet rejoin, final audio beats late snapshots.")
	quit()
