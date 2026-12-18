extends SceneTree
## Matched loadout trials through the production ability input and real enemy HP.
## Target AI does not step in this test: each variant sees identical positions, health and seed.
const Combat = preload("res://scripts/combat/combat_world.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
const Plan = preload("res://waves/wave_plan.gd")
const SLOTS := {"vulkan":["e","forge_breath"],"mortis":["e","borrowed_breath"],"gromm":["e","siege_anchor"],"zevron":["q","grounded_step"],"drakar":["e","embers_nest"],"glups":["q","silt_field"]}
const OFFSETS := {"front":Vector3(0,0,12),"near":Vector3(0,0,4),"rear":Vector3(0,0,-3.6),"side":Vector3(4.0,0,0)}
var host: Node3D
var arena: Node3D
var errors: Array[String] = []
var checks := 0
var eid := 0
var observed: Dictionary = {}
var last_cast := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(66,.8,66)
	collider.shape=box
	floor_body.add_child(collider)
	arena.add_child(floor_body)
	floor_body.position.y=-.4
	host=Combat.new()
	arena.add_child(host)
	host.combat_event.connect(func(e: Dictionary) -> void:
		if e.kind=="cast" and int(e.seat)==0: last_cast=str(e.style))
	for tier: int in [3,4]:
		var unit: Dictionary = Plan.make_plan(1,15,tier,8220).batches[0].units[0]
		for hero: String in SLOTS:
			var fresh: Dictionary = await _trial(hero,"",unit)
			var earned: Dictionary = await _trial(hero,str(SLOTS[hero][1]),unit)
			var key := str(tier)+":"+hero
			observed[key] = {"standard":fresh,"mastery":earned}
			print("TRIAL ",key," ",JSON.stringify(observed[key]))
			_check(fresh.max_hp==earned.max_hp and fresh.body_hp==earned.body_hp and fresh.picks==0 and earned.picks==0, key+": no free HP/upgrade against same actual target")
			_check(fresh.style!=earned.style and float(fresh.damage)>0.0 and float(earned.damage)>0.0, key+": both distinct choices hit real combat targets")
			match hero:
				"vulkan": _check(fresh.rear>0 and fresh.front==0 and earned.front>0 and earned.rear==0, key+": surrounds versus aimed reach")
				"mortis": _check(fresh.minions==2 and earned.minions==0 and fresh.heal==0 and earned.heal>12, key+": two real raised corpses versus recovery")
				"gromm", "zevron": _check(fresh.displacement>4 and earned.displacement<.3 and earned.rear>0, key+": travel versus stationary coverage")
				"drakar": _check(fresh.altitude>1.5 and earned.altitude<.3 and earned.rear>0, key+": flight versus holding a site")
				"glups": _check(fresh.minions>=3 and earned.minions==0 and earned.rear>0, key+": mobile summons versus stationary area")
	_check(float(observed["4:vulkan"].standard.body_hp)>float(observed["3:vulkan"].standard.body_hp),"actual Nightmare enemy has more HP than Hard control")
	if not errors.is_empty():
		for why: String in errors: push_error(why)
	else: print("Mastery opening balance PASS: %d checks; 24 native W1 loadout trials across six bosses × Hard/Nightmare. Standard keeps a distinct strength for each rank-10 alternative." % checks)
	quit(0 if errors.is_empty() else 1)

func _trial(hero: String, variant: String, source: Dictionary) -> Dictionary:
	var slot: String=SLOTS[hero][0]
	host.setup({0:{"boss":hero},1:{"boss":"vulkan" if hero!="vulkan" else "mortis"}},true,0)
	host.configure_seed(8220)
	host.set_active(true)
	host.set_input_enabled(false)
	var build:=Build.new(hero)
	if not variant.is_empty(): _check(bool(build.call("install_mastery_opening", variant)), hero+": native earned entry switch installs")
	var values: Dictionary=build.snapshot()
	host.set_player_build(0,values)
	for _i: int in range(3): await physics_frame
	var before: Dictionary=host.boss_stats(0)
	var center: Vector3=before.pos
	var targets: Dictionary={}
	for marker: String in OFFSETS:
		targets[marker]=_unit(source,"golem",center+Vector3(OFFSETS[marker]))
	if hero=="mortis":
		for dx: int in [-2,2]:
			var body: Node3D=_unit(source,"swordsman",center+Vector3(dx,0,1.3))
			body.killed.connect(host.on_enemy_killed)
			body.receive_hit(float(body.max_hp)*2,center,0,1,"normal")
			body.queue_free()
		_check(host.corpses.size()==2,"native swordsmen produced two usable corpses")
	# Set the same modest wound for both modes (gold/innate lifesteal is not seeded).
	host.damage_player(0,float(before.max_hp)*.18)
	var wounded: float=host.boss_stats(0).hp
	last_cast=""
	var packet: Dictionary={"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":0}
	packet[slot]=1
	host.handle_input(0,packet)
	var height:=0.0
	var travel:=0.0
	var summons:=0
	for _frame: int in range(475):
		await physics_frame
		var point: Vector3=host.players[0].pos-center
		height=maxf(height,point.y)
		travel=maxf(travel,Vector2(point.x,point.z).length())
		summons=maxi(summons,host.minions.size())
	var result: Dictionary={"style":last_cast,"max_hp":before.max_hp,"picks":values.picks,"body_hp":targets.front.max_hp,
		"displacement":snappedf(travel,.01),"altitude":snappedf(height,.01),"minions":summons,
		"heal":snappedf(float(host.boss_stats(0).hp)-wounded,.01),"damage":0.0}
	for marker: String in targets:
		var enemy: Node3D=targets[marker]
		result[marker]=snappedf(float(enemy.max_hp)-float(enemy.hp),.01)
		result.damage+=float(result[marker])
		enemy.queue_free()
	result.damage=snappedf(result.damage,.01)
	await process_frame
	return result

func _unit(source: Dictionary, kind: String, pos: Vector3) -> Node3D:
	eid+=1
	var spec: Dictionary=source.duplicate(true)
	spec.merge({"kind":kind,"id":eid,"pos":pos,"wave":1,"elite":false,"legend":false},true)
	var unit:=Enemy.new()
	unit.configure(spec)
	arena.add_child(unit)
	return unit

func _check(ok: bool, why: String) -> void:
	checks+=1
	if not ok: errors.append(why)
