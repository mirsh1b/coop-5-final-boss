extends SceneTree
## Physical and visual contract for the quarter. Door checks use the real 3D
## physics world and the largest production hero capsule; no pathfinding mock.
const SCENE := preload("res://arena/astral_borough.tscn")
const Combat := preload("res://scripts/combat/combat_world.gd")
const Skyline := preload("res://arena/borough_skyline.gd")
const WORKSHOP := preload("res://scripts/citadel/workshop.gd")
var checks := 0
var failures := 0
var realm: Variant
var physics: PhysicsDirectSpaceState3D
var grown: CharacterBody3D

func _initialize() -> void: call_deferred("_run")

func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BOROUGH: " + why)

func settle() -> void:
	await physics_frame
	await physics_frame

func ray_at(gate: Node3D, dx: float = 0.0) -> Dictionary:
	var p := gate.global_position + gate.global_basis.x*dx + Vector3.UP*.80
	var offset := gate.global_basis.z * 2.62
	return physics.intersect_ray(PhysicsRayQueryParameters3D.create(p-offset,p+offset,1))

func grown_blocked(gate: Node3D) -> bool:
	var axis := gate.global_basis.z
	var start := gate.global_position - axis * 2.43 + Vector3.UP*.055
	return grown.test_move(Transform3D(Basis.IDENTITY,start),axis*4.86)

func _run() -> void:
	realm = SCENE.instantiate()
	realm.set_ambient_effects(false)
	root.add_child(realm)
	grown = CharacterBody3D.new()
	grown.collision_layer = 0
	grown.collision_mask = 1
	var shape := CapsuleShape3D.new()
	shape.radius = 1.25
	shape.height = 3.264
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.position.y = shape.height*.5
	grown.add_child(hit)
	grown.position = Vector3(0,20,0)
	realm.add_child(grown)
	await settle()
	physics = realm.get_world_3d().direct_space_state
	expect(realm.arena_id()=="astral_borough" and realm.get_node("Breakables").get_child_count()==10,"real quarter and ten breakable stalls/switches")
	var ground_only: Array[RID] = []
	for body in realm.find_children("*","StaticBody3D",true,false):
		if body.name != "PlazaFloor": ground_only.append((body as StaticBody3D).get_rid())
	for grid_x in range(-9,10):
		for grid_z in range(-9,10):
			var p := Vector3(grid_x*3.35+.19,0,grid_z*3.35+.21)
			if p.length() > 31.0: continue
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.74,p+Vector3.DOWN*.48,1,ground_only)
			var sample := physics.intersect_ray(query)
			expect(sample.get("collider")==realm.get_node("PlazaFloor") and absf(sample.get("position",Vector3.INF).y)<.003,"continuous court under the walking grid")
	for lane in 8:
		for slot in 12:
			expect(realm.is_clear_ground(realm.spawn_at(lane,slot,12),.86),"spawn ribbon %d/%d"%[lane,slot])
	var shop := WORKSHOP.new()
	var sites: Array[Vector3] = realm.build_spots()
	shop.set_sites(sites)
	expect(sites.size()==6 and sites!=WORKSHOP.DEFAULT_SITES,"six quarter-specific workshop sites")
	for i in 6:
		var at := sites[i]
		var id: String = WORKSHOP.ORDER[i]
		var quote: Dictionary = {}
		for r: Dictionary in shop.offers():
			if r.id==id: quote=r;break
		var result: Dictionary = shop.buy(id,0,int(quote.cost),9999,true,0)
		var actual: Dictionary = {}
		for r: Dictionary in shop.offers():
			if r.id==id: actual=r;break
		expect(realm.get_node("Anchors/Build%d"%i).position.is_equal_approx(at) and realm.is_clear_ground(at,.87),"walkable workshop marker")
		expect(result.get("ok",false) and (actual.pos as Vector3).is_equal_approx(at),"purchased workshop goes on that street")
	var gate1 := realm.get_node("CoveredMarket/Ward1") as Node3D
	var gate2 := realm.get_node("CoveredMarket/Ward2") as Node3D
	var lamp1 := realm.get_node("Breakables/Prop1") as StaticBody3D
	var lamp2 := realm.get_node("Breakables/Prop2") as StaticBody3D
	for gate in [gate1,gate2]:
		expect(grown_blocked(gate) and ray_at(gate).get("collider")==gate.get_node("ShutterBody") and gate.get_node("Shutters").visible,"closed door blocks movement and sight")
	var midway := (lamp1.global_position+gate1.global_position)*.5
	var before: float = lamp1.get("hp")
	var splash: Array = realm.damage_at(midway,4.35,25.0)
	expect(splash.is_empty() and is_equal_approx(lamp1.get("hp"),before-25.0) and is_equal_approx(lamp2.get("hp"),lamp2.get("max_hp")),"one AOE touching both ends causes exactly one hit")
	var changed: Array = realm.damage_at(gate1.global_position,.30,110)
	await settle()
	expect(changed==[1] and realm.broken_prop_ids()==[1],"hitting the SHUTTER at the other end pops exactly its lamp's normal map id")
	expect(not grown_blocked(gate1) and ray_at(gate1).is_empty() and not gate1.get_node("Shutters").visible,"whole grown capsule and shots now fit the actual opening")
	expect(ray_at(gate1,2.67).get("collider")==gate1.get_node("StallEast") and grown_blocked(gate2),"neighbor's cover survives; second street stays closed")
	expect(realm.damage_at(gate1.global_position,.7,800).is_empty(),"an open street cannot spend another id")
	var packet: Dictionary = realm.snapshot().duplicate(true)
	# Exercise the SAME scalar terrain-damage path used by real player combos,
	# separately from the arena damage_at() path used by enemy impact events.
	var combat := Combat.new()
	realm.add_child(combat)
	var bridge_center := (lamp2.global_position+gate2.global_position)*.5
	var old_hp: float = lamp2.get("hp")
	combat.call("_damage_terrain",0,bridge_center,4.0,11.0)
	expect(is_equal_approx(lamp2.get("hp"),old_hp-11.0),"player AOE applies exactly once across both ends")
	combat.call("_damage_terrain",0,gate2.global_position+Vector3.UP*11.5,.75,375.0)
	expect(not lamp2.get("broken"),"an attack over the rooftop does not hit the gate")
	combat.call("_damage_terrain",0,gate2.global_position+Vector3.UP*.76,.50,150.0)
	await settle()
	expect(lamp2.get("broken") and not grown_blocked(gate2),"player terrain blows can open the paired physical shutter at the far end")
	realm.remove_child(combat);combat.free()
	realm.reset_props();await settle()
	expect(grown_blocked(gate1) and grown_blocked(gate2),"new run restores both streets")
	var lamp_open: Array = realm.damage_at(lamp2.global_position,.35,150)
	await settle()
	expect(lamp_open==[2] and not grown_blocked(gate2) and grown_blocked(gate1),"hitting the LAMP opens only its street")
	realm.set_host_mode(false)
	realm.apply_snapshot({"arena_id":"sun_palace","broken_props":[1],"milestone":30});await settle()
	expect(realm.broken_prop_ids()==[2] and grown_blocked(gate1) and not grown_blocked(gate2),"other-map snapshots never change this world")
	realm.apply_snapshot(packet);await settle()
	expect(realm.broken_prop_ids()==[1] and not grown_blocked(gate1) and grown_blocked(gate2),"guest reconstructs the exact two physical doors from ordinary prop ids")
	expect(realm.damage_at(gate2.global_position,2,900).is_empty() and grown_blocked(gate2),"guest cannot open the other route")
	realm.apply_broken_props([2]);await settle()
	expect(grown_blocked(gate1) and not grown_blocked(gate2),"applying a standalone authoritative prop list restores both doors")
	var skyline := realm.get_node("DistrictSkyline") as Node3D
	expect(skyline.find_children("*","CollisionObject3D",true,false).is_empty(),"the skyline never contributes invisible collision")
	var outer: MeshInstance3D = skyline.get_node("OuterStreetsAndRooflines")
	expect(outer.mesh.get_surface_count()==1 and outer.mesh.get_aabb().size.x>215 and outer.mesh.get_aabb().size.z>215, "one visual batch roots the city blocks in actual receding streets")
	var house_rows := 0
	var exchanges := 0
	for batch in skyline.get_children():
		if batch is MultiMeshInstance3D and str(batch.name).begins_with("Housefronts"):
			expect(batch.multimesh.mesh.get_surface_count()==2 and batch.multimesh.instance_count==4,"sector batch preserves painted and lit house surfaces")
			house_rows += batch.multimesh.instance_count
		elif batch is MultiMeshInstance3D and str(batch.name).begins_with("Arcades"):
			expect(batch.multimesh.mesh.get_surface_count()==2 and batch.multimesh.instance_count==2,"each sector has a distinct arcaded glass exchange")
			exchanges += batch.multimesh.instance_count
	expect(house_rows==16 and exchanges==8 and skyline.has_node("ClockNorth") and skyline.has_node("ClockEast") and skyline.has_node("ClockSouthwest"),"16 house pairs, 8 arcades and all three geographic clock landmarks")
	var tram: Node3D = skyline.get_node("NightTram1")
	var parked := tram.position
	var instrument := skyline.get_node("MeridianHall/AstronomersWheel") as Node3D
	var bearing := instrument.rotation.y
	for n in 4: skyline.call("_process",.25)
	expect(not skyline.is_processing() and tram.position.is_equal_approx(parked) and is_equal_approx(bearing,instrument.rotation.y),"motion setting parks carriages even when applied before scene mounting")
	realm.set_ambient_effects(true)
	for n in 16: skyline.call("_process",.25)
	expect(skyline.is_processing() and tram.position.distance_to(parked)>.4 and absf(instrument.rotation.y-bearing)>.1,"trams actually travel, with the player-facing decorative motion control on")
	for spec: Array in Skyline.TRACKS:
		for i in 31:
			var at: Vector3 = skyline.call("_cable_at",spec,float(i)/30.0)
			expect(Vector2(at.x,at.z).length()>34.0 and at.y>10.9,"tram line stays outside playable ceiling and grounds")
	for batch in realm.get_node("StreetPlan").get_children():
		var mesh: Mesh = batch.mesh
		var arrays := mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var backfaces := 0
		for i in range(0,pts.size(),3):
			if (pts[i+1]-pts[i]).cross(pts[i+2]-pts[i]).dot(ns[i])>.00001: backfaces+=1
		expect(backfaces==0 and mesh.get_surface_count()==1,"one consistently wound draw surface for "+str(batch.name))
	print("Astral Borough: %d checks, %d failures; physical district shutters, largest capsule, replayed guest geometry, compact skyline and parked trams."%[checks,failures])
	quit(0 if failures==0 else 1)
