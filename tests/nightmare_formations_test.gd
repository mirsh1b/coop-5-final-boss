extends SceneTree
## The higher tiers gain tactics, not extra health/count/speed. Verify the physical spawn clock.
const Plan = preload("res://waves/wave_plan.gd")
const Director = preload("res://waves/wave_director.gd")

var errors: Array[String] = []
var checks := 0
var measured := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and errors.size() < 15: errors.append(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for wave: int in [1,5,6,9,10,15,16,19,25,30,35,55,65]:
		for salt: int in [19,2026,77061]:
			var tiers: Array[Dictionary] = []
			for difficulty: int in range(1,5):
				var plan: Dictionary = Plan.make_plan(wave,30,difficulty,salt)
				tiers.append(plan)
				var squads: Array = (plan.batches as Array).filter(func(b: Dictionary) -> bool: return b.has("tactic_hint"))
				var count: int = 0 if wave < 6 else maxi(0,difficulty-2)
				check(squads.size() == count, "one Hard/two Nightmare, no early or low-tier surprises")
				for b: Dictionary in squads:
					check(b.lead > 1.3 and str(b.tactic_hint).contains("\n") and str(b.tactic_hint).begins_with(b.label), "actual enemy warning includes the tactic and response")
					var units: Array = b.units
					if b.group == "pressure_relay":
						check(units[0].kind == "shieldbearer" and units[1].kind == "healer", "shield and healer really spawn in one squad")
					else:
						check(b.group == "pressure_crossfire" and units[0].kind == "frost_mage" and units[1].kind == ("hunter" if wave>=16 else "archer"), "real frost/ranged crossfire, no late hunter early")
			var hard: Dictionary = tiers[2]; var nightmare: Dictionary = tiers[3]
			check(hard.planned == nightmare.planned and hard.batches.size() == nightmare.batches.size(), "Nightmare does not add bodies to Hard's planned group sizes")
			for i: int in range(hard.batches.size()):
				var a: Dictionary = hard.batches[i]; var b: Dictionary = nightmare.batches[i]
				check(a.at == b.at and a.lane == b.lane and a.units.size() == b.units.size(), "unchanged arrival schedule, main gate, population")
				for j: int in range(a.units.size()):
					var x: Dictionary = a.units[j]; var y: Dictionary = b.units[j]
					if b.group == "pressure_crossfire":
						var flank := j % 2 != 0
						check(int(y.lane) != int(b.lane) if flank else int(y.lane) == int(b.lane), "exactly the announced ranged wing flanks")
						var wing_size := floori(b.units.size()*.5) if flank else ceili(b.units.size()*.5)
						check(y.pos == Plan.point_in_lane(int(y.lane), floori(j*.5), wing_size), "each half-squad keeps its registered physical gate footprint")
						check(float(b.lead) >= 1.7 and str(b.tactic_hint).contains("Два фланга"), "both wings have extra reading time and an explicit callout")
					else:
						check(x.pos == y.pos, "all other positions are unchanged")
					check(x.legend == y.legend and x.elite == y.elite and x.gold == y.gold, "no hidden elite, boss or bounty change")
					check(is_equal_approx(y.hp_scale / x.hp_scale, 1.36/1.18) and is_equal_approx(y.damage_scale / x.damage_scale, 1.32/1.18), "no hidden pressure multiplier")
	var director := Director.new()
	director.configure(30,4,4519)
	director.start_endless()
	var warning_at := {}; var warned_positions := {}; var arrivals := {}; var serial := -1; var sample := {}; var expired := false
	for i: int in range(5200):
		var chart_before := director.snapshot()
		if int(chart_before.wave) > 6: break
		var now: float = i*.1
		for event: Dictionary in director.advance(.1,0):
			if not str(event.get("group", "")).begins_with("pressure_"): continue
			var tag: int = event.batch_id
			if event.type == "spawn_warning":
				warning_at[tag] = now
				warned_positions[tag] = event.positions
				check(director.snapshot().tactic_hint.contains(event.label) and event.positions.size() > 1, "both worded hint and world floor warning start before either role can strike")
				serial = tag; sample = director.snapshot()
				var stable := director.snapshot()
				director.advance(0.0,0)
				check(director.snapshot() == stable, "disconnect/pause cannot eat a warning")
			elif event.type == "spawn":
				check((warned_positions.get(tag,[]) as Array).has(event.pos), "actual actor appears on its advertised floor marker in either gate")
			if event.type == "spawn" and not arrivals.has(tag):
				arrivals[tag] = now
				check(now - float(warning_at.get(tag,now)) >= 1.34 and director.snapshot().tactic_hint != "", "warned at least 1.35 simulated seconds before actual squad")
		if serial != -1 and arrivals.has(serial) and now - float(arrivals[serial]) > 3.45:
			expired = true
			check(director.snapshot().tactic_hint == "", "hint clears after the real arrival; no sticky banner")
			serial = -1
		if director.phase == "break": director.accept_break()
	check(arrivals.size()==2 and expired, "observed both real Nightmare formations in wave six")
	# Fit the exact production HUD's hint into a compact logical surface without
	# occupying the objective, reticle or local status row. No game state is simulated here.
	var hud: CanvasLayer = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	root.add_child(hud)
	for size: Vector2i in [Vector2i(680,440),Vector2i(800,550),Vector2i(1280,720),Vector2i(1920,1080)]:
		hud._surface.set_size(Vector2(size)); hud._active = true; hud._surface.show(); hud._showing_modal = ""; hud._offline = false
		hud.apply_snapshot({"waves":sample,"combat":{"players":{}}}); hud._combo_line.hide(); hud._network.hide(); hud._overlay.hide(); hud._showing_modal = ""
		await process_frame; await process_frame
		var label: Label = hud._tactic_hint
		var bounds := label.get_rect()
		check(label.text == sample.get("tactic_hint", "missing") and label.is_visible_in_tree() and bounds.position.x >= 170 and bounds.end.x <= size.x-190, "real readable local text within side panels: " + str(size))
		check(bounds.position.y >= 99 and bounds.end.y < float(size.y)*.45, "reticle remains uncovered: " + str(size))
		measured[str(size)] = str(bounds.size)
	hud.queue_free(); await process_frame
	if errors.is_empty(): print("Hardcore squads PASS: %d checks; 1 Hard/2 Nightmare pressure crews, full lead, no added stats/counts/pacing/warning loss; compact-to-wide HUD %s." % [checks,measured])
	else:
		for msg: String in errors: push_error(msg)
	quit(int(not errors.is_empty()))
