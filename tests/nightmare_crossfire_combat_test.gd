extends SceneTree
## Same-seed Nightmare crew: compare the previous single-gate footprint to two warned wings.
## Real heroes cast through input; real enemy HP and real arena static clearance are inspected.
const Match = preload("res://scripts/network_match.gd")
const Plan = preload("res://waves/wave_plan.gd")
const Combat = preload("res://scripts/combat/combat_world.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
var checks:=0
var errors: Array[String]=[]

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var recipe: Dictionary=Plan.make_plan(6,30,4,4519)
	var cross: Dictionary=(recipe.batches as Array).filter(func(b: Dictionary) -> bool: return b.group=="pressure_crossfire")[0]
	var wave_actors: Array=cross.units
	var previous: Dictionary=await _trial(cross,true)
	var wings: Dictionary=await _trial(cross,false)
	_check(previous.hit_by_host==wave_actors.size(),"former single-gate footprint fits inside the default ring")
	_check(wings.hit_by_host>0 and wings.hit_by_host<wave_actors.size(),"a lone local AoE cannot disable both warned wings")
	_check(wings.remote_hits_after_host==0 and wings.remote_hits_after_guest>0, "second player can damage that wing with a real separately aimed ranged attack")
	var maps: Array[String]=[]
	for scene: String in Match.ARENAS:
		var path: String=Match.ARENAS[scene]
		var arena: Node3D=(load(path) as PackedScene).instantiate()
		root.add_child(arena)
		for _i: int in range(3): await physics_frame
		maps.append(scene)
		# Every possible half-squad size, in each of the eight already authored lanes.
		for lane: int in range(8):
			for count: int in range(1,4):
				for slot: int in range(count):
					var pos: Vector3=Plan.point_in_lane(lane,slot,count)
					var sphere:=SphereShape3D.new(); sphere.radius=.69
					var q:=PhysicsShapeQueryParameters3D.new(); q.shape=sphere; q.collision_mask=1
					q.transform=Transform3D(Basis(),pos+Vector3.UP*.78)
					_check(arena.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty(),scene+": real safe gate "+str([lane,slot,count]))
		arena.queue_free(); await process_frame; await physics_frame
	if not errors.is_empty():
		for why: String in errors: push_error(why)
	else: print("Nightmare two-gate combat PASS: %d checks; one native ring touched %d/%d before, %d/%d after; partner hit the other wing; physically clear on %s." % [checks,previous.hit_by_host,wave_actors.size(),wings.hit_by_host,wave_actors.size(),maps])
	quit(int(not errors.is_empty()))

func _trial(batch: Dictionary, old_positions: bool) -> Dictionary:
	var arena:=Node3D.new(); root.add_child(arena)
	var ground:=StaticBody3D.new(); var collider:=CollisionShape3D.new(); var box:=BoxShape3D.new()
	box.size=Vector3(66,.8,66); collider.shape=box; ground.add_child(collider); arena.add_child(ground); ground.position.y=-.4
	var world:=Combat.new(); arena.add_child(world)
	world.setup({0:{"boss":"vulkan"},1:{"boss":"mortis"}},true,0); world.configure_seed(415); world.set_active(true); world.set_input_enabled(false)
	var actors: Array[Node3D]=[]
	var original: Vector3=Plan.point_in_lane(int(batch.lane),0,1)
	var second: Vector3=original
	for ix: int in range(batch.units.size()):
		var unit: Dictionary=batch.units[ix].duplicate(true)
		if old_positions: unit.pos=Plan.point_in_lane(int(batch.lane),ix,batch.units.size())
		unit["id"]=ix+101
		var enemy:=Enemy.new(); enemy.configure(unit); arena.add_child(enemy); actors.append(enemy)
		if int(unit.lane)!=int(batch.lane): second=unit.pos
	_place(world,0,original-original.normalized()*2.2)
	# Face the actual chosen ranged unit from inward, not through an arena boundary.
	var guest_pos:=second-second.normalized()*5.0
	_place(world,1,guest_pos)
	for _i: int in range(3): await physics_frame
	world.handle_input(0,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":0,"e":1})
	for _i: int in range(100): await physics_frame
	var host_ids: Array[int]=[]; var remote_before:=0
	for ix: int in range(actors.size()):
		if float(actors[ix].hp)<float(actors[ix].max_hp):
			host_ids.append(ix)
			if int(batch.units[ix].lane)!=int(batch.lane): remote_before+=1
	var direction: Vector3=(second-guest_pos).normalized()
	world.handle_input(1,{"seq":1,"move":Vector2.ZERO,"yaw":atan2(direction.x,direction.z),"pitch":0.0,"held":0,"primary":1})
	for _i: int in range(66): await physics_frame
	var remote_after:=0
	for ix: int in range(actors.size()):
		if int(batch.units[ix].lane)!=int(batch.lane) and float(actors[ix].hp)<float(actors[ix].max_hp): remote_after+=1
	arena.queue_free(); await process_frame; await physics_frame
	return {"hit_by_host":host_ids.size(),"remote_hits_after_host":remote_before,"remote_hits_after_guest":remote_after}

func _place(world: Node3D, seat: int, pos: Vector3) -> void:
	var player: Dictionary=world.players[seat]
	player.body.global_position=pos; player.pos=pos; player.body.velocity=Vector3.ZERO

func _check(ok: bool, why: String) -> void:
	checks+=1
	if not ok: errors.append(why)
