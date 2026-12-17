extends SceneTree
const Director = preload("res://waves/wave_director.gd")


func _init() -> void:
	var clock = Director.new()
	clock.configure(30, 4, 108553)
	if not clock.start_endless():
		push_error("could not select Endless from a fresh clock")
		quit(1)
		return
	var failures: int = 0
	var live: Array[float] = []
	var observed_waves: Array[int] = []
	var summoned: Dictionary = {}
	var used: Dictionary = {}
	var peak: int = 0
	var time: float = 0.0
	for frame in 40_000:
		time += 0.2
		var surviving: Array[float] = []
		for death_time in live:
			if death_time > time:
				surviving.append(death_time)
		live = surviving
		for event: Dictionary in clock.advance(0.2, live.size()):
			match str(event["type"]):
				"wave_started":
					var next: int = int(event["wave"])
					observed_waves.append(next)
					if int(event.get("milestone", 0)) != 0:
						summoned[next] = int(event["milestone"])
				"spawn":
					var id: int = int(event["spawn_id"])
					if used.has(id):
						failures += 1
					used[id] = true
					var life := 21.0 if bool(event["legend"]) else (5.5 if bool(event["elite"]) else 3.8)
					live.append(time + life)
				"run_won":
					failures += 1
		var snapshot: Dictionary = clock.snapshot()
		peak = maxi(live.size(), peak)
		if live.size() > int(snapshot["max_alive"]) or int(snapshot["remaining"]) < live.size():
			failures += 1
		if snapshot["phase"] == "break":
			clock.accept_break()
		if int(snapshot["completed_waves"]) == 65:
			break
	var finished: Dictionary = clock.snapshot()
	if int(finished["completed_waves"]) != 65 or observed_waves.size() != 65:
		failures += 1
	# Wave 55 mirrors the sky encounter; Wave 60 mirrors and repeats King;
	# Wave 65 begins the next cycle with Captain.
	if int(summoned.get(55, -1)) != 25 or int(summoned.get(60, -1)) != 30 or int(summoned.get(65, -1)) != 5:
		failures += 1
	if not clock.fail_run() or str(clock.snapshot()["phase"]) != "defeat":
		failures += 1
	print("Endless pressure: %d waves, %d unique spawn IDs, peak %d, %d failures" % [
		finished["completed_waves"], used.size(), peak, failures])
	quit(0 if failures == 0 else 1)
