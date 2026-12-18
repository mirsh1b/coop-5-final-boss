extends SceneTree
## External black-box driver shared unchanged by the old and new player PCKs.
## Synthetic living counts exercise the production director. This is not a
## substitute for actual two-peer consent, reward, enemy movement or human play.
const Director := preload("res://waves/wave_director.gd")

func _initialize() -> void:
	call_deferred("_run")

func _batch(opted: bool) -> Dictionary:
	var stream := HashingContext.new()
	stream.start(HashingContext.HASH_SHA256)
	var waves := 0
	var ticks := 0
	var spawned := 0
	var marked := 0
	var requests := 0
	for mode: String in ["quick", "classic", "endless"]:
		var goal := 15 if mode == "quick" else (30 if mode == "classic" else 35)
		for tier: String in ["story", "normal", "hard", "nightmare"]:
			for seed_value: int in [1193, 57891]:
				var runtime: RefCounted = Director.new()
				runtime.call("configure", 15 if mode == "quick" else 30, tier, seed_value)
				runtime.call("start_endless" if mode == "endless" else "start_run")
				var living := 0
				var step := 0
				var injected := false
				var finished := false
				stream.update(var_to_bytes([mode, tier, seed_value]))
				while not finished and step < 72000:
					step += 1
					ticks += 1
					# Sparse damage and then a faster cadence alternate; real director
					# still handles gates, warnings, caps, clocks and queued spawns.
					if step % (2 if int(runtime.get("wave")) % 3 == 0 else 3) == 0:
						living = maxi(0, living - 2)
					if str(runtime.get("phase")) == "break":
						var completed := int(runtime.get("completed_waves"))
						if opted and not injected and completed == (7 if mode == "quick" else 13):
							injected = bool(runtime.call("reserve_charter", completed+1))
							requests += int(injected)
						if completed % 2 == 0:
							runtime.call("accept_break")
					var emitted: Array = runtime.call("advance", 0.25, living)
					if not emitted.is_empty() or step % 19 == 0:
						stream.update(var_to_bytes([step, runtime.call("snapshot"), emitted]))
					for event: Dictionary in emitted:
						if event.type == "spawn":
							living += 1
							spawned += 1
							if bool(event.get("route_guard", false)):
								marked += 1
						elif event.type == "wave_cleared":
							waves += 1
							if int(event.wave) == goal:
								finished = true
				if not finished:
					return {"failed": "%s/%s/%d wedged" % [mode, tier, seed_value]}
	return {"sha256":stream.finish().hex_encode(), "waves":waves, "ticks":ticks, "spawns":spawned, "route_guards":marked,"route_requests":requests}

func _run() -> void:
	var direct: Dictionary = _batch(false)
	if direct.has("failed") or int(direct.get("waves",0)) != 640 or int(direct.get("route_guards",-1)) != 0:
		push_error("Default director fingerprint failed: " + JSON.stringify(direct))
		quit(1)
		return
	print("DEFAULT_ROUTE_FINGERPRINT ",JSON.stringify(direct))
	if "--positive-control" in OS.get_cmdline_user_args():
		var accepted: Dictionary = _batch(true)
		if int(accepted.get("waves",0)) != 640 or int(accepted.get("route_requests",0)) != 24 or int(accepted.get("route_guards",0)) != 72 or int(accepted.get("spawns",0)) != int(direct.spawns)+72 or str(accepted.get("sha256","")) == str(direct.sha256):
			push_error("Opt-in positive control failed: " + JSON.stringify(accepted))
			quit(1)
			return
		print("OPTED_ROUTE_FINGERPRINT ",JSON.stringify(accepted))
	print("PASS complete native director event/clock fingerprint")
	quit(0)
