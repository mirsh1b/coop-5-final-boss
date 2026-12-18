extends SceneTree
## Production encounter actors, phased hit guards, Glups' actual RMB windup,
## host damage, heal, kill/growth. Only setup positions and prior damage are fixtures.
const Combat = preload("res://scripts/combat/combat_world.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
const Enemies = preload("res://enemies/enemy_catalog.gd")
const Plan = preload("res://waves/wave_plan.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const ROSTER := {0:{"boss":"glups"},1:{"boss":"mortis"}}
var room: Node3D
var world: Variant
var checks := 0
var failures: Array[String] = []
var serial := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: failures.append(why)

func _wave_spec(king: bool, tier: int) -> Dictionary:
	var choice := {}
	var largest := 0.0
	for batch: Dictionary in Plan.make_plan(30,30,tier,1729).batches:
		for unit: Dictionary in batch.units:
			if king and unit.kind == "king": return unit.duplicate(true)
			if king or bool(unit.legend) or not bool(unit.elite): continue
			var actual: float = float(Enemies.get_profile(str(unit.kind)).hp) * float(unit.hp_scale)
			if actual > largest:
				choice = unit.duplicate(true)
				largest = actual
	return choice

func _trial(tier: int, king: bool, fraction: float, geared := false, last_mouthful := false) -> float:
	world.setup(ROSTER,true,0,tier)
	world.set_active(true)
	world.set_input_enabled(false)
	var p: Dictionary = world.players[0]
	if geared:
		var saved := Build.new("glups")
		check(saved.apply_upgrade("hungry_edge"), "an ordinary earned damage card installs")
		world.set_player_build(0,saved.snapshot())
	var spec: Dictionary = _wave_spec(king,tier)
	check(not spec.is_empty(), "actual wave-30 opponent found")
	if spec.is_empty(): return -1
	spec.pos = Vector3(p.pos) + Vector3(0,0,3.8)
	serial += 1
	spec.id = serial
	var actor := Enemy.new()
	actor.configure(spec)
	room.add_child(actor)
	check(actor.legend == king and (king or actor.elite), "real classification, including an elite ordinary opponent")
	# Drive the actual middle and final state machines; no invented phase flag or missing immunity.
	if king:
		for stage: int in [2,3]:
			check(actor.receive_hit(actor.max_hp*2,Vector3(p.pos),0,1,"acid") and actor.boss_phase == stage, "ordinary hits cross the authored phase threshold")
			check(not actor.receive_hit(actor.max_hp,Vector3(p.pos),0,1,"acid"), "immediate second blow is correctly phase guarded")
			for _i: int in range(13): actor.step_host(.14)
	var desired := 26.0 if last_mouthful else actor.max_hp * fraction
	check(actor.receive_hit(actor.hp-desired,Vector3(p.pos),0,1,"acid") and is_equal_approx(actor.hp,desired),"controlled damage sets the intended real health fraction")
	check(world.damage_player(0,85) and p.phase == 1, "wounded but not transformed, so ability comparison is matched")
	var before: float = actor.hp
	var before_heal: float = p.hp
	var power := 70.0 * (1.13 if geared else 1.0)
	var normal_execute := before <= 39.0 or fraction <= .24
	var legacy := maxf(before+3.0,power) if normal_execute else power*.57
	var expected := legacy
	if king and tier>=3 and normal_execute and before>39.0: expected = minf(legacy,1.8*power)
	var expected_dealt := minf(expected,before)
	check(world._cast(0,"special"),"real RMB activation starts")
	for _i: int in range(22): await physics_frame
	var dealt := before-actor.hp
	var expect_death := is_equal_approx(expected_dealt,before)
	check(is_equal_approx(dealt,expected_dealt),"tier %d %s actual damage %.2f equals %.2f" % [tier,str(spec.kind),dealt,expected_dealt])
	check(is_equal_approx(float(p.stats.damage),dealt) and int(p.stats.kills) == int(expect_death) and actor.is_alive() != expect_death,"actual loss/kill credited once, no inflated damage")
	var heal := minf(85.0,dealt * (.46 if normal_execute else .18))
	check(is_equal_approx(float(p.stats.healing),heal) and is_equal_approx(float(p.hp)-before_heal,heal+(3.0 if expect_death and normal_execute else 0.0)),"recovery comes only from actual damage and genuine growth")
	check(float(p.growth) == (1.0 if expect_death and normal_execute else 0.0),"growth occurs only on confirmed finish")
	actor.queue_free()
	await physics_frame
	return dealt

func _run() -> void:
	room = Node3D.new()
	root.add_child(room)
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60,.8,60)
	collision.shape = box
	floor_body.add_child(collision)
	room.add_child(floor_body)
	floor_body.position.y=-.4
	world = Combat.new()
	room.add_child(world)
	for tier: int in [1,2,3,4]:
		var bite: float = await _trial(tier,true,.23)
		if tier <= 2: check(bite>1000,"easier difficulties retain the original large finish")
		else: check(is_equal_approx(bite,126.0),"hard legends still take a meaningful low-health strike")
		await _trial(tier,false,.23)
		await _trial(tier,true,.27)
		await _trial(tier,true,.01,false,true)
	var geared_bite: float = await _trial(4,true,.23,true)
	check(is_equal_approx(geared_bite,142.38),"earned damage still increases the high-tier wounded bite instead of an immunity")
	if failures.is_empty(): print("HARD LEGEND DEVOUR PASS: %d checks; real wave-30 phases; unchanged ordinary elite / lower modes, 126 vs 142.38 geared, exact heal and genuine final kill." % checks)
	else:
		for why: String in failures: push_error(why)
	quit(0 if failures.is_empty() else 1)
