extends SceneTree
## Physical/visual contract for this authored map; no network or asset claims from stubs.
const SCENE := preload("res://arena/sun_palace.tscn")
const WORKSHOP := preload("res://scripts/citadel/workshop.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		errors+=1;push_error("PALACE WORLD: "+why)

func _wait_physics() -> void:
	await physics_frame
	await physics_frame

func _run() -> void:
	var realm: Variant = SCENE.instantiate()
	realm.set_ambient_effects(false)
	root.add_child(realm)
	await _wait_physics()
	var physics: PhysicsDirectSpaceState3D=realm.get_world_3d().direct_space_state
	expect(realm.arena_id()=="sun_palace" and realm.get_node("Breakables").get_child_count()==14,"new set of physical cover")
	for lane in 8:
		for slot in 12:
			var p: Vector3=realm.spawn_at(lane,slot,12)
			expect(realm.is_clear_ground(p,.84),"enemy group footprint entirely clear, lane %s slot %s"%[lane,slot])
	for p: Vector3 in [Vector3(-3,0,2),Vector3(3,0,2),Vector3(0,0,19),Vector3(0,0,-19),Vector3(11.6,0,0),Vector3(-11.6,0,0)]:
		var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*2.9,p+Vector3.DOWN*1.35,1)
		var grounded:=physics.intersect_ray(q)
		expect(not grounded.is_empty() and absf(float((grounded.get("position",Vector3.INF) as Vector3).y))<.035,
			"walkable boulevard/rills/respawn pad at floor height: "+str(p))
	var sites: Array[Vector3]=realm.build_spots()
	var shop := WORKSHOP.new(); shop.set_sites(sites)
	expect(sites.size()==6 and sites!=WORKSHOP.DEFAULT_SITES,"this map sets its own six wings")
	for i in 6:
		var marker: Marker3D=realm.get_node("Anchors/Build%d"%i)
		expect(marker.position.is_equal_approx(sites[i]) and realm.is_clear_ground(sites[i],.86),"visually indicated workshop anchor is physically open")
		var id: String=WORKSHOP.ORDER[i]
		var quote: Dictionary={}
		for row: Dictionary in shop.offers():
			if row.id==id:quote=row;break
		var bought: Dictionary=shop.buy(id,0,int(quote.cost),9999,true,0)
		var landed: Dictionary={}
		for r: Dictionary in shop.offers():
			if r.id==id:landed=r;break
		expect(bool(bought.get("ok",false)) and (landed.pos as Vector3).is_equal_approx(sites[i]),"actual production workshop consumes the same floor site")
	var horizon: Node=realm.get_node("PalaceHorizon")
	expect(horizon.find_children("*","CollisionObject3D",true,false).is_empty(),"skyline never blocks enemies, revival or movement")
	var gallery:=0;var palms:=0;var towers:=0;var halls:=0
	for child in horizon.get_children():
		if child.scene_file_path.ends_with("/shade_arcade.glb"):gallery+=1
		elif child.scene_file_path.ends_with("/date_palm.glb"):palms+=1
		elif child.scene_file_path.ends_with("/windcatcher.glb"):towers+=1
		elif child.scene_file_path.ends_with("/audience_hall.glb"):halls+=1
	expect([halls,gallery,towers,palms]==[2,6,4,16],"authored hall, side arcades, wind towers and date gardens really mount")
	var cloth: MeshInstance3D=realm.get_node("PalaceHorizon/GateBanners")
	var fabric:=cloth.material_override as ShaderMaterial
	expect(fabric!=null and is_zero_approx(float(fabric.get_shader_parameter("breeze"))),"reduced motion is respected even before scene attachment")
	realm.set_ambient_effects(true)
	expect(is_equal_approx(float(fabric.get_shader_parameter("breeze")),1.0),"local banner animation can be restored")
	for mesh: MeshInstance3D in realm.get_node("CourtStonework").get_children():
		var a:=mesh.mesh.surface_get_arrays(0);var coords:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var inverted:=0
		for i in range(0,coords.size(),3):
			if (coords[i+1]-coords[i]).cross(coords[i+2]-coords[i]).dot(normals[i])>0.00001:inverted+=1
		expect(inverted==0 and mesh.mesh.get_surface_count()==1,"single static batch faces outward: "+mesh.name)
	var screen: StaticBody3D=realm.get_node("Breakables/Prop7")
	var center:=screen.global_position+Vector3.UP*.90
	var normal:=screen.global_basis.z.normalized()
	var path:=PhysicsRayQueryParameters3D.create(center-normal*2.0,center+normal*2.0,1)
	expect(physics.intersect_ray(path).get("collider")==screen,"wide angled tile screen really interrupts a side lane")
	var changes: Array[int]=realm.damage_at(screen.position,.68,150)
	await _wait_physics()
	expect(changes==[7] and physics.intersect_ray(path).is_empty() and realm.is_clear_ground(screen.global_position),"breaking the screen opens the same actual corridor")
	realm.set_host_mode(false)
	realm.apply_snapshot({"arena_id":"frostkeep","broken_props":[],"milestone":30})
	expect(realm.broken_prop_ids()==[7] and realm.snapshot().milestone==0,"another map's geometry cannot overwrite this court")
	realm.apply_snapshot({"arena_id":"sun_palace","broken_props":[1,11],"milestone":10})
	await _wait_physics()
	expect(realm.broken_prop_ids()==[1,11] and physics.intersect_ray(path).get("collider")==screen,"authoritative IDs restore the screen and open the intended other props")
	var stamp: Node3D=realm.get_node("EncounterLivery")
	expect(is_equal_approx(stamp.rotation.y,TAU/16.0) and stamp.get("stage")==10,"stage emblems stay synchronized on the flanking piers")
	print("Court of Noon world: %d checks, %d failures; 8 lanes, 6 workshop positions, physical screen and regional art."%[checks,errors])
	quit(0 if errors==0 else 1)
