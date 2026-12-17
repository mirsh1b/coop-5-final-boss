extends SceneTree
## Release-only external diagnostic. This file is never shipped in the ZIP/PCK.

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	var scene := load("res://main.tscn") as PackedScene
	if scene == null:
		push_error("RELEASE ENTRY: missing production main")
		quit(2)
		return
	var game := scene.instantiate()
	root.add_child(game)
	var exit_owner: Variant = game.get("real_menu")
	if not is_instance_valid(exit_owner) or not exit_owner.has_signal("exit_requested") or not game.has_method("request_quit"):
		push_error("RELEASE ENTRY: missing actual menu exit route")
		quit(3)
		return
	var sound := game.get_node_or_null("LocalSoundscape")
	if OS.get_environment("BB_REQUIRE_AUDIO") == "1" or sound != null:
		if sound == null or not sound.has_method("music_status"):
			push_error("RELEASE ENTRY: missing expected optional audio")
			quit(4)
			return
		var until := Time.get_ticks_msec() + 4500
		var audible := false
		while Time.get_ticks_msec() < until:
			var status: Dictionary = sound.call("music_status")
			if status.get("stage") == "menu" and bool(status.get("playing")) and float(status.get("position",0.0)) > 0.12:
				audible = true
				break
			await process_frame
		if not audible:
			push_error("RELEASE ENTRY: packaged menu music did not advance")
			quit(5)
			return
		print("RELEASE ENTRY: menu stream playing")
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	# Synchronous stop after receiving the ordinary OS close notification; the
	# application itself now decides when AudioServer may finish and quit.
	if sound != null and not bool((sound.call("music_status") as Dictionary).get("closed", false)):
		push_error("RELEASE ENTRY: normal close did not stop audio")
		quit(6)
		return
	print("RELEASE ENTRY: normal close")
	await create_timer(4.0, true, false, true).timeout
	push_error("RELEASE ENTRY: normal close did not quit")
	quit(7)
