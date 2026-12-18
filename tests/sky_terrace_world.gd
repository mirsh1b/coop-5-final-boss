extends SceneTree
## Loads the real playfield, asks the physics engine where its surface is, opens
## the working sluices, and reconstructs their visibility from a guest snapshot.
const TERRACE := preload("res://arena/sky_terrace.tscn")
const WORKSHOP := preload("res://scripts/citadel/workshop.gd")
var space:PhysicsDirectSpaceState3D
var checks:=0
var failures:=0
var ground_only:Array[RID]=[]
var realm:Variant

func _initialize() -> void:call_deferred("_run")

func verify(ok:bool,why:String) -> void:
	checks+=1
	if not ok:
		failures+=1;push_error("TERRACE WORLD: "+why)

func settled() -> void:
	await physics_frame
	await physics_frame

func ground(x:float,z:float) -> Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(Vector3(x,3.8,z),Vector3(x,-1.0,z),1,ground_only)
	return space.intersect_ray(q)

func outlet_flags() -> Array:
	var flags:Array=[]
	for i in range(1,4):flags.append((realm.get_node("SpringFalls/OpenedSpring%d"%i) as MeshInstance3D).visible)
	return flags

func _run() -> void:
	realm=TERRACE.instantiate()
	realm.set_ambient_effects(false);root.add_child(realm);await settled()
	space=realm.get_world_3d().direct_space_state
	verify(realm.arena_id()=="sky_terrace" and realm.get_node("Breakables").get_child_count()==12,"scene and cover layout")
	for prop:StaticBody3D in realm.get_node("Breakables").get_children():ground_only.append(prop.get_rid())
	var n_static:=0
	for child:Node in realm.get_node("TerraceLand").get_children():
		if child is StaticBody3D:n_static+=1
	verify(n_static==4 and not realm.has_node("CourtyardFloor"),"three separate real decks and one clipped island, no hidden fallback disk")
	for record:Array in [[-8.2,-9.1,"Bridge0"],[7.6,-9.1,"Bridge1"],[0.0,9.5,"Bridge2"]]:
		var x:float=record[0];var z:float=record[1];var name0:String=record[2]
		for dx:float in [-1.0,0.0,1.0]:
			for dz:float in [-1.01,0.0,1.01]:
				var probe:=ground(x+dx,z+dz)
				verify(probe.get("collider")==realm.get_node("TerraceLand/"+name0) and absf(probe.get("position",Vector3.INF).y)<.003,
					"%s supplies the deck surface at %s/%s"%[name0,dx,dz])
		for dz:float in [-1.55,1.55]:
			var bank:=ground(x,z+dz)
			verify(bank.get("collider")==realm.get_node("TerraceLand/Earth") and absf(bank.get("position",Vector3.INF).y)<.003,"seamless transition at both bridge ends")
	for x:float in [-14.,-3.,13.75]:
		for z:float in [-9.1,9.5]:
			var bed:=ground(x,z)
			verify(bed.get("collider")==realm.get_node("TerraceLand/Earth") and absf(bed.get("position",Vector3.INF).y+.055)<.003,"shallow contiguous riverbed, not a hole")
	# Low ray checks across a regular walkable grid. Excluding cover prevents walls from hiding a hole.
	for xi in range(-10,11):
		for zi in range(-10,11):
			var x:=xi*2.88+.12;var z:=zi*2.95+.13
			if Vector2(x,z).length()>30.95:continue
			var sample:=ground(x,z)
			verify(not sample.is_empty() and (sample.get("collider") as Node).get_parent().name=="TerraceLand" and
				float(sample.get("position",Vector3.INF).y)>=-.061,"walkable floor under %s/%s"%[x,z])
	verify(ground(35.0,4.35).is_empty(),"the air between the main island and horizon is really air")
	for lane in 8:
		for slot in 12:
			var spawn:Vector3=realm.spawn_at(lane,slot,12)
			verify(realm.is_clear_ground(spawn,.84) and not ground(spawn.x,spawn.z).is_empty(),"group footprint clear: %s/%s"%[lane,slot])
	for i in 2:
		var home:Vector3=realm.player_spawn(i)
		verify(realm.is_clear_ground(home,.85) and ground(home.x,home.z).collider==realm.get_node("TerraceLand/Earth"),"safe departure and revival")
	var sites:Array[Vector3]=realm.build_spots();var shop:=WORKSHOP.new();shop.set_sites(sites)
	verify(sites.size()==6 and sites!=WORKSHOP.DEFAULT_SITES,"dedicated six-site workshop layout")
	for i in 6:
		var at:=sites[i]
		var marker:Marker3D=realm.get_node("Anchors/Build%d"%i)
		var offer:Dictionary={}
		for row:Dictionary in shop.offers():
			if row.id==WORKSHOP.ORDER[i]:offer=row;break
		var bought:Dictionary=shop.buy(WORKSHOP.ORDER[i],0,int(offer.cost),9999,true,0)
		var placed:Dictionary={}
		for row:Dictionary in shop.offers():
			if row.id==WORKSHOP.ORDER[i]:placed=row;break
		verify(marker.position.is_equal_approx(at) and realm.is_clear_ground(at,.86) and not ground(at.x,at.z).is_empty(),"build marker available on ground")
		verify(bought.get("ok",false) and (placed.pos as Vector3).is_equal_approx(at),"actual purchase uses this site's transform")
	var vista:Node=realm.get_node("IslandHorizon")
	verify(vista.find_children("*","CollisionObject3D",true,false).is_empty() and vista.get_node("CloudSea").multimesh.instance_count==48,"cloudbank and suspended islands add no unseen collision")
	var islands:=0;var trees:=0;var gates:=0
	for child:Node in vista.get_children():
		if child.scene_file_path.ends_with("/hanging_islet.glb"):islands+=1
		elif child.scene_file_path.ends_with("/wind_tree.glb"):trees+=1
		elif child.scene_file_path.ends_with("/broken_waygate.glb"):gates+=1
	verify(islands==10 and trees==17 and gates==8,"original islands, groves and eight gateways mount")
	var steady:MeshInstance3D=realm.get_node("SpringFalls/PerennialFalls")
	var shade:=steady.material_override as ShaderMaterial
	verify(steady.visible and is_zero_approx(float(shade.get_shader_parameter("breeze"))) and outlet_flags()==[false,false,false],"reduced motion freezes falls without removing the channels")
	realm.set_ambient_effects(true)
	verify(is_equal_approx(float(shade.get_shader_parameter("breeze")),1.0),"optional water flow can restart")
	for item:MeshInstance3D in realm.get_node("SpringFalls").get_children():
		var arr:=item.mesh.surface_get_arrays(0);var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ns:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var bad_faces:=0
		for i in range(0,pts.size(),3):
			if (pts[i+1]-pts[i]).cross(pts[i+2]-pts[i]).dot(ns[i])>.00001:bad_faces+=1
		verify(bad_faces==0 and pts.size()>300 and item.mesh.get_surface_count()==1,"front-facing single-batch waterfall: "+item.name)
	for i in range(1,4):
		var prop:StaticBody3D=realm.get_node("Breakables/Prop%d"%i)
		var before:=prop.global_position+Vector3.UP
		var sight:=PhysicsRayQueryParameters3D.create(before+Vector3.BACK*2.0,before+Vector3.FORWARD*2.0,1)
		verify(space.intersect_ray(sight).get("collider")==prop,"the live sluice supplies solid cover")
		var opened:Array[int]=realm.damage_at(prop.global_position,.5,145.0)
		await settled()
		var flags:Array=[]
		for j in range(1,4):flags.append(j<=i)
		verify(opened==[i] and realm.is_clear_ground(prop.global_position,.68) and space.intersect_ray(sight).is_empty() and outlet_flags()==flags,"that single break clears movement/sight/stream")
	realm.set_host_mode(false)
	realm.apply_snapshot({"arena_id":"sun_palace","broken_props":[]})
	verify(outlet_flags()==[true,true,true],"a foreign map's snapshot does not close these outlets")
	realm.apply_snapshot({"arena_id":"sky_terrace","broken_props":[2,7],"milestone":10});await settled()
	verify(realm.broken_prop_ids()==[2,7] and outlet_flags()==[false,true,false] and realm.snapshot().milestone==10,"fresh client synchronizes physical bridges, opened spillways and stage")
	verify(realm.damage_at(realm.get_node("Breakables/Prop1").position,2.0,300.0).is_empty(),"only host changes cover")
	realm.reset_props();await settled()
	verify(realm.broken_prop_ids().is_empty() and outlet_flags()==[false,false,false],"new run restores every channel")
	print("Terrace world: %d checks, %d failures; physical bridges, continuous banks, clear spawns, workshop, three synchronized spillways."%[checks,failures])
	quit(0 if failures==0 else 1)
