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

func _sample(peer: Node, id: int, phase: String, mark: int) -> void:
	peer.call("_receive_snapshot", {"seq": id, "wave": {"phase": phase, "milestone": mark}})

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
	_sample(peer, 1, "wave", 5)
	assert(sound.stages == ["boss"] and sound.cues.is_empty())
	_sample(peer, 2, "wave", 5)
	_sample(peer, 3, "wave", 0)
	_sample(peer, 4, "wave", 10)
	assert(sound.stages == ["boss","battle","boss"] and sound.cues.is_empty())
	_sample(peer, 5, "break", 10)
	_sample(peer, 6, "endless", 0)
	_sample(peer, 7, "endless", 15)
	_sample(peer, 7, "break", 15)
	assert(sound.stages == ["boss","battle","boss","calm","battle","boss"])
	assert(sound.cues == ["wave_clear","wave_start"])
	# Reliable result comes before a newer-in-sequence battle snapshot in flight.
	peer.call("_result_received", {"victory":false})
	_sample(peer, 8, "endless", 15)
	_sample(peer, 9, "defeat", 15)
	peer.call("_result_received", {"victory":false})
	assert(sound.stages == ["boss","battle","boss","calm","battle","boss","results"])
	assert(sound.cues == ["wave_clear","wave_start","run_end"])
	print("Music bridge PASS: missing breaks, Endless milestones, quiet rejoin, final audio wins over in-flight snapshots.")
	quit()
