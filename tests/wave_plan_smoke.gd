extends SceneTree
const Plan = preload("res://waves/wave_plan.gd")
const Director = preload("res://waves/wave_director.gd")
var passed := 0
var failed := 0

func expect(value: bool, desc: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		if failed < 12:
			push_error(desc)

func _init() -> void:
	_recipes()
	for limit in [5, 15, 30]:
		_run(limit)
	_failure()
	_warning_pressure()
	_events()
	_workshop_breath()
	print("Wave clock: %d checks, %d failures" % [passed, failed])
	quit(1 if failed else 0)

func _recipes() -> void:
	for level in range(1, 5):
		for w in range(1, 46):
			var p: Dictionary = Plan.make_plan(w, 30, level, 1357)
			expect(p == Plan.make_plan(w, 30, level, 1357), "reproducible plan")
			var total := 0
			var previous := 0.0
			for g: Dictionary in p["batches"]:
				expect(float(g["at"]) > previous, "monotone group schedule")
				previous = g["at"]
				var units: Array = g["units"]
				expect(not units.is_empty() and units.size() <= p["max_alive"], "pressure-limited group")
				for x: Dictionary in units:
					var point: Vector3 = x["pos"]
					expect(point.length() <= 30 and point.length() >= 20 and point.y == 0, "valid terrain ring")
				total += units.size()
			expect(total == p["planned"], "plan accounts for entire wave")
	for w in [5, 10, 15, 20, 25, 30]:
		var p: Dictionary = Plan.make_plan(w)
		expect(p["milestone"] == w and not str(p["encounter_name"]).is_empty(), "distinct legend")
	expect(Plan.make_plan(35)["milestone"] == 5, "endless rotation")

func _run(limit: int) -> void:
	var d = Director.new()
	d.configure(limit, 2, 32)
	expect(d.start_run() and not d.start_run(), "single run start")
	var now := 0.0
	var warned := {}
	var seen := {}
	var deaths: Array[float] = []
	for _frame in 22_000:
		now += 0.12
		var alive: Array[float] = []
		for at in deaths:
			if at > now:
				alive.append(at)
		deaths = alive
		for event: Dictionary in d.advance(0.12, deaths.size()):
			match event["type"]:
				"spawn_warning":
					warned[int(event["batch_id"])] = now + float(event["duration"])
				"spawn":
					expect(warned.has(event["batch_id"]) and now + 0.001 >= warned.get(event["batch_id"], INF), "announced spawn")
					expect(not seen.has(event["spawn_id"]), "unique spawn ids")
					seen[event["spawn_id"]] = true
					var life := 21.0 if event["legend"] else (9.1 if event["elite"] else 5.8)
					deaths.append(now + life)
				"run_won":
					expect(event["wave"] == limit and deaths.is_empty(), "cleared configured end")
		var s: Dictionary = d.snapshot()
		expect(int(s["remaining"]) >= deaths.size(), "remaining includes alive")
		if s["phase"] == "win":
			break
	expect(d.snapshot()["phase"] == "win", "finished within test budget")
	print("Proxy clear %d waves: %.1f min, %d enemies" % [limit, now / 60.0, seen.size()])
	expect(d.choose_endless() == (limit >= 15), "endless gate")
	if limit >= 15:
		var follow: Array[Dictionary] = d.advance(0.01, 0)
		expect(d.snapshot()["phase"] == "endless" and follow[0]["wave"] == limit + 1, "continued wave numbers")

func _failure() -> void:
	var d = Director.new()
	d.start_run()
	var a: Dictionary = d.snapshot()
	expect(a == d.snapshot(), "read-only snapshot")
	d.advance(0.0, 100)
	expect(a == d.snapshot(), "paused host does not advance combat")
	expect(d.fail_run() and not d.fail_run(), "idempotent defeat")
	expect(d.advance(0.1, 90)[0]["type"] == "run_failed", "single defeat event")
	expect(d.advance(0.1, 0).is_empty() and not d.choose_endless(), "defeat cannot spawn or continue")


func _warning_pressure() -> void:
	var d = Director.new()
	d.configure(5, 2, 7)
	expect(d.start_run(), "start pressure test")
	var cap: int = int(d.snapshot()["max_alive"])
	for i in 20:
		for e: Dictionary in d.advance(0.2, cap):
			expect(e["type"] != "spawn_warning" and e["type"] != "spawn", "no overflow")
	var first: Array[Dictionary] = d.advance(0.10, cap - 2)
	expect(first.size() == 1 and first[0]["type"] == "spawn_warning", "one pressure-aware gate marker")
	for i in 8:
		for e: Dictionary in d.advance(0.20, cap):
			expect(e["type"] != "spawn", "stale warning is not an unannounced spawn")
	var again: Array[Dictionary] = d.advance(0.10, cap - 2)
	expect(again.size() == 1 and again[0]["token"] > first[0]["token"], "fresh rebuilt warning")

func _events() -> void:
	var known := {}
	for w in range(1, 31):
		var result: Dictionary = Plan.make_plan(w, 15, 2, 32)
		var event: Dictionary = result["event"]
		expect(event.is_empty() == (w % 3 != 0), "optional modifier every third wave only")
		if event.is_empty():
			continue
		known[event["id"]] = true
		var regular: Array = (result["batches"] as Array).filter(func(batch: Dictionary) -> bool: return batch["group"] != "legend")
		var sample: Dictionary = regular[floori(float(regular.size()) * 0.5)]["units"][0]
		if event["id"] == "gold":
			expect(regular[0]["units"][0]["gold"], "reward event really spawns a gold foe")
		elif event["id"] == "opposite_gates":
			for i in range(1, regular.size()):
				expect(posmod(int(regular[i]["lane"]) - int(regular[i - 1]["lane"]), 8) == 4, "real alternating entry lanes")
		elif event["id"] == "cover":
			expect(sample["kind"] == "shieldbearer" and regular[1]["units"][0]["kind"] == "shieldbearer", "two actual shields supplied")
		elif event["id"] == "care":
			expect(sample["kind"] == ("healer" if w >= 6 else "shieldbearer"), "support unit not just a caption")
		elif event["id"] == "spotlight":
			expect(sample["elite"], "leader really has elite attributes")
		elif event["id"] == "quickstep":
			expect(float(regular[-1]["at"]) < float(result["tempo_target"]), "gameplay interval is shortened")
	expect(known.size() == Plan.EVENTS.size(), "rotation sees six actual modifiers")

func _workshop_breath() -> void:
	var d = Director.new()
	d.configure(5, 2)
	d.start_run()
	for i in 400:
		d.advance(0.20, 0)
		if d.phase == "break":
			break
	expect(d.phase == "break" and d.accept_break() and not d.accept_break(), "both choices create one early-ready signal")
	for i in 20:
		d.advance(0.20, 0)
	expect(d.phase == "break", "workshop is open for four seconds even after early choice")
	d.advance(0.23, 0)
	expect(d.phase == "wave" and d.wave == 2, "ready players resume after the minimum shared breath")
