extends SceneTree
## Native actors, accepted store receipts, private draft gates, real damage, push
## and control. No external save, synthetic cooldown mutation or UI-only flags.
const Combat = preload("res://scripts/combat/combat_world.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const Profile = preload("res://scripts/progression/profile_store.gd")
const RELAY := "half_throne.relay_seal"
const BELL := "bone_registry.wake_bell"
const WIRE := "storm_mason.storm_wire"
var arena: Node3D
var world: Combat
var actors: Array[Node3D] = []
var events: Array[Dictionary] = []
var errors: Array[String] = []
var count := 0
var serial := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> void:
	count += 1
	if not ok: errors.append(why)

func steps(n: int) -> void:
	for _i: int in range(n): await physics_frame

func block(center: Vector3,size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=size; shape.shape=box; body.add_child(shape); arena.add_child(body); body.global_position=center
	return body

func setup(a: String,b: String) -> void:
	for old: Node3D in actors:
		if is_instance_valid(old): old.queue_free()
	actors.clear()
	world.setup({0:{"boss":a},1:{"boss":b}},true,0,4)
	world.set_input_enabled(false); world.set_active(true); world.configure_seed(83211)
	await steps(3)
	events.clear()

func enemy(pos: Vector3, kind: String="swordsman") -> Enemy:
	serial += 1
	var e := Enemy.new()
	e.configure({"id":serial,"kind":kind,"wave":8,"hp_scale":5.5,"pos":pos,"authority":true})
	arena.add_child(e); e.global_position=pos; actors.append(e)
	return e

func hit(target: Enemy,seat: int,amount: float=2.0,source: String="") -> float:
	return world._hit_enemy(target,seat,world.players[seat].pos,amount,0.0,"","neutral",source)

func sequence(target: Enemy) -> void:
	hit(target,0); hit(target,1); hit(target,0)

func event_count(id: String, key: String="") -> int:
	var n := 0
	for e: Dictionary in events:
		if e.get("relic","")==id and (key.is_empty() or e.get(key,false)): n += 1
	return n

func collect(hero: String,card: String,pack: String,seat: int) -> Build:
	# A normal second break: exact real option/rarity, normal one-card consumption.
	for seed_value: int in range(500):
		var owned := Build.new(hero)
		owned.advance_evolution(2,15)
		var draft := Draft.new(); draft.configure(seed_value,"native-coop-relic")
		var offer := draft.open_offer(seat,2,owned,[pack])
		for row: Dictionary in offer.cards:
			if row.id!=card: continue
			var previously := owned.snapshot()
			check(not row.relic_change.is_empty() and not str(row.effect_text).is_empty() and offer.cards.size()==3,"actual private draft describes a real relic and remains a three-way choice")
			check(draft.choose(seat,offer.offer_id,card,owned).ok and not draft.choose(seat,offer.offer_id,card,owned).ok,"real pick accepted once")
			var now := owned.snapshot()
			for field: String in ["health","move","damage","armor","cooldown","lifesteal"]:
				check(now.get(field)==previously.get(field),"no passive stat minted: "+field)
			check(int(now.picks)==1 and now.relics.size()==1,"one real pick, one optional hook")
			return owned
	check(false,"no genuine earned card found: "+card)
	return Build.new(hero)

func _catalog() -> void:
	var folder := "user://qa-duet-relics-"+Crypto.new().generate_random_bytes(6).hex_encode()
	var path := folder.path_join("save.json")
	var store := Profile.new(path); store.load_from_disk()
	check(store.draft_unlocks().is_empty() and not FileAccess.file_exists(path),"existing/unplayed clean career has no paid cards and does not write on read")
	check(store.award_run({"run_id":"valid-first","boss":"vulkan","mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"}).ok,"actual first earned result")
	check(store.purchase("draft.half_throne").ok and store.summary().crystals==1 and store.draft_unlocks()==["draft.half_throne"],"real permanent deck costs 38 of the original 39")
	var sample := Build.new("vulkan"); sample.advance_evolution(2,15)
	var unseen := true
	for i: int in range(80):
		var d := Draft.new(); d.configure(i,"no-paid-deck")
		var o := d.open_offer(0,2,sample,[])
		for row: Dictionary in o.cards:
			if row.id in [RELAY,BELL,WIRE]: unseen=false
	check(unseen,"no paid deck means no new cards in 80 genuine offers")
	var reopened := Profile.new(path); reopened.load_from_disk()
	check(reopened.draft_unlocks()==["draft.half_throne"] and reopened.summary().crystals==1,"normal profile schema survives a cold reopen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path)); DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))

func _relay() -> void:
	await setup("vulkan","vulkan")
	var focus := enemy(Vector3(0,6,6)); var bystander := enemy(Vector3(1,6,6)); var lower := enemy(Vector3(1,0,6))
	sequence(focus); await steps(12)
	check(event_count("relay_seal")==0 and is_equal_approx(bystander.hp,bystander.max_hp),"ordinary default three hits have no unearned trigger")
	var mine := collect("vulkan",RELAY,"draft.half_throne",0)
	world.set_player_build(0,mine.snapshot())
	hit(focus,0); hit(bystander,1); hit(focus,0); hit(focus,1,2.0,"reaction"); hit(focus,0)
	check(event_count("relay_seal")==0,"changing targets or secondary damage cannot qualify another player's touch")
	hit(focus,1); world.set_active(false); world.set_active(true); hit(focus,0)
	check(event_count("relay_seal")==0,"a transport hold drops unfinished input, not a free completion")
	hit(focus,1); await steps(180); hit(focus,0)
	check(event_count("relay_seal")==0,"an expired owner/partner sequence cannot complete")
	hit(focus,1); hit(focus,0)
	check(event_count("relay_seal")==1,"a real owner-partner-owner same-body sequence fires once")
	var before: float = bystander.hp
	var center_before: float = focus.hp
	var expected_near := 46.0 * lerpf(1.0,0.68,1.0/3.7) # Production radial falloff one metre from the center.
	await steps(12)
	check(is_equal_approx(center_before-focus.hp,46.0) and is_equal_approx(before-bystander.hp,expected_near) and bystander._stun>0.0 and lower.hp==lower.max_hp,"real same-floor damage: center %.3f/46, bystander %.3f/%.3f with stun %.2f, lower %.2f damage"%[center_before-focus.hp,before-bystander.hp,expected_near,bystander._stun,lower.max_hp-lower.hp])
	world.set_player_build(0,mine.snapshot()); world.set_player_build(1,collect("vulkan",RELAY,"draft.half_throne",1).snapshot())
	sequence(focus); hit(focus,1); hit(focus,0); hit(focus,1)
	check(event_count("relay_seal")==1,"repeat build sync and second copy cannot create a second discharge during team cooldown")
	await steps(435); sequence(focus)
	check(event_count("relay_seal")==2,"after the real combat clock a fresh distinct sequence can fire")

func _bell() -> void:
	await setup("mortis","vulkan")
	world.set_player_build(0,collect("mortis",BELL,"draft.bone_registry",0).snapshot())
	var anchor: Vector3=world.players[1].pos
	var guard := enemy(anchor+Vector3(1.7,0,0)); var far := enemy(anchor+Vector3(0,0,9))
	hit(enemy(anchor+Vector3(0,0,2)),0,10000.0)
	check(event_count("wake_bell")==0,"standing ally never triggers an automatic per-kill control pulse")
	check(world.damage_player(1,10000.0) and world.players[1].down,"genuine ordinary damage downs the partner")
	hit(enemy(anchor+Vector3(0,0,2)),0,10000.0,"reaction"); hit(enemy(anchor+Vector3(0,0,8)),0,10000.0)
	var wall := block(Vector3(0,1.7,2),Vector3(.85,3.8,5.5)); await steps(3)
	hit(enemy(anchor+Vector3(0,0,2)),0,10000.0)
	check(event_count("wake_bell")==0 and guard._push.is_zero_approx(),"secondary, distant or physically covered ally cannot trigger")
	wall.queue_free(); await steps(3)
	var original := guard.global_position
	hit(enemy(anchor+Vector3(0,0,2)),0,10000.0)
	check(event_count("wake_bell")==1 and guard._push.x>1.0 and far._push.is_zero_approx(),"only real nearby live guards receive an outward impulse")
	guard.step_host(.10)
	check(guard.global_position.x>original.x and guard.hp==guard.max_hp,"real guard changed physical position without damage")
	check(world.players[1].down and is_zero_approx(float(world.players[1].hp)) and is_zero_approx(float(world.players[1].revive_progress)) and world.players[0].stats.revives==0 and world.players[0].stats.healing==0.0,"no health, F progress, invulnerability or personal rescue credit received")
	hit(enemy(anchor+Vector3(0,0,2)),0,10000.0)
	check(event_count("wake_bell")==1,"unrelated extra corpses cannot chain the push")

func _wire() -> void:
	await setup("gromm","zevron")
	var got := collect("gromm",WIRE,"draft.storm_mason",0)
	world.set_player_build(0,got.snapshot())
	var mover := enemy(Vector3(-.25,0,.8)); var beside := enemy(Vector3(1.5,0,2.17)); var side := enemy(Vector3(0,0,5.25))
	var further: Array[Node3D]=[enemy(Vector3(-2.51,0,2.2)),enemy(Vector3(2.62,0,2.15)),enemy(Vector3(-2.71,0,1.9))]
	var wall := block(Vector3(0,1.7,2),Vector3(.6,3.8,5.5)); await steps(62)
	check(event_count("storm_wire","armed")==0,"a solid wall between the seats cannot arm a cross-map trap")
	wall.queue_free(); await steps(70)
	check(event_count("storm_wire","armed")==1 and event_count("storm_wire","discharge")==0 and beside.hp==beside.max_hp,"line arms after a real brace, preexisting or stationary enemies are not free damage")
	var body: CharacterBody3D=world.players[1].body
	var original_pos:=body.global_position
	body.global_position=original_pos+Vector3(0,0,-3); world.players[1].pos=body.global_position; await steps(70)
	check(event_count("storm_wire","discharge")==0 and mover.hp==mover.max_hp,"sweeping an endpoint past a stationary enemy disarms; no fake crossing")
	body.global_position=original_pos; world.players[1].pos=original_pos; await steps(70)
	mover.global_position.z=3.05; await steps(16)
	check(event_count("storm_wire","discharge")==1 and is_equal_approx(mover.max_hp-mover.hp,52.0) and is_equal_approx(beside.max_hp-beside.hp,52.0) and side.hp==side.max_hp,"actual crossing actor and exposed corridor actor take shock; off-line actor unchanged")
	var also_hit:=0
	for extra: Variant in further:
		if extra.hp<extra.max_hp: also_hit+=1
	check(also_hit==1,"the crosser plus just two other real bodies, even with a packed formation")
	check(mover._stun>0.0 and world.players[0].stats.healing==0.0 and int(world.players[0].stats.revives)==0,"normal shock status without manufactured healing or revive")
	world.set_player_build(0,got.snapshot()); mover.global_position.z=.72; await steps(22)
	check(event_count("storm_wire","discharge")==1,"no duplicate on snapshot/build reapplication or early return across line")

func _physical_cross(actor: Enemy, travel: Vector3) -> void:
	var start := actor.global_position
	var middle: Vector3 = (Vector3(world.players[0].pos)+Vector3(world.players[1].pos))*.5
	check(actor.receive_impulse(start-travel*2.0,12.0),"the existing living actor accepted a normal physical impulse")
	for step: int in range(64):
		# Stop only after the actual body is on the other side, rather than
		# assuming that every collision backend travels the same distance.
		if step>0 and step%12==0: actor.receive_impulse(actor.global_position-travel*2.0,8.0)
		actor.step_host(1.0/60.0)
		await physics_frame
		if (actor.global_position-middle).dot(travel)>=1.0: break
	await steps(16)
	check((actor.global_position-start).dot(travel)>1.25 and (actor.global_position-middle).dot(travel)>.6,"character body actually traversed the line through collision-aware movement")

func _shared_wire() -> void:
	await setup("gromm","zevron")
	# Guest gets the rare card first. A host then independently acquires the
	# same card, real source build sync repeats it, but never claims both kills.
	var guest := collect("zevron",WIRE,"draft.storm_mason",1).snapshot()
	var host := collect("gromm",WIRE,"draft.storm_mason",0).snapshot()
	world.set_player_build(1,guest); world.set_player_build(0,host)
	world.set_player_build(0,host); world.set_player_build(1,guest)
	var mover := enemy(Vector3(-.25,0,1.20))
	await steps(65); await _physical_cross(mover,Vector3.BACK)
	check(event_count("storm_wire","discharge")==1 and is_equal_approx(float(world.players[1].stats.damage),52.0) and is_zero_approx(float(world.players[0].stats.damage)),"co-owned positional relic credits its first real holder, not always the host")
	world.set_player_build(1,guest); world.set_active(false,true); world.set_active(true,true)
	await steps(520); await _physical_cross(mover,Vector3.FORWARD)
	check(event_count("storm_wire","discharge")==2 and is_equal_approx(float(world.players[0].stats.damage),52.0) and is_equal_approx(float(world.players[1].stats.damage),52.0),"second whole real cooldown + crossing credits host once; unearned resync/hold did not take either turn")

func _run() -> void:
	arena=Node3D.new(); root.add_child(arena)
	block(Vector3(0,-.4,0),Vector3(72,.8,72))
	world=Combat.new(); arena.add_child(world)
	world.combat_event.connect(func(e: Dictionary) -> void: events.append(e.duplicate(true)))
	_catalog(); await _relay(); await _bell(); await _wire(); await _shared_wire()
	if errors.is_empty(): print("DUET RELIC COMBAT PASS: %d checks; real paid draft, actual six-way sequence guards, living-body impact, same-floor stun, physical rescue clearance, no free revive/HP, crossed versus stationary line, fair two-owner credit, cooldown and unchanged no-deck."%count)
	else:
		for why: String in errors: push_error(why)
	quit(0 if errors.is_empty() else 1)
