extends SceneTree
## Paired old/new native scene probe. Excludes purely cosmetic nodes from the
## fingerprint and separately validates the new scenery with --expect-wayfinding.
const MAP := preload("res://arena/astral_borough.tscn")
const CATALOG := preload("res://scripts/progression/boss_catalog.gd")
const HEROES := ["vulkan","mortis","gromm","zevron","drakar","glups"]
const RAILS := [[Vector2(.05,-29.4),Vector2(.05,-9.6),Vector2(-.18,7.3),Vector2(.16,23.4),Vector2(.10,29.4)],
	[Vector2(-2.2,5.55),Vector2(-7.85,5.77),Vector2(-14.18,4.35),Vector2(-17.72,3.98),Vector2(-19.288,5.344)],
	[Vector2(2.15,7.31),Vector2(4.35,10.98),Vector2(10.49,14.21),Vector2(12.93,17.33),Vector2(11.38,20.625)]]
var realm: Variant
var space: PhysicsDirectSpaceState3D
var actor: CharacterBody3D
var checks := 0
var failures := 0

func _initialize()->void: call_deferred("_run")
func _check(satisfied:bool,label:String)->void:
	checks+=1
	if not satisfied:
		failures+=1
		push_error("ASTRAL OPENING "+label)
func _settle()->void:
	await physics_frame
	await physics_frame
func _run()->void:
	realm=MAP.instantiate()
	realm.set_ambient_effects(false)
	root.add_child(realm)
	space=realm.get_world_3d().direct_space_state
	var width:=0.0
	var height:=0.0
	for id:String in HEROES:
		var info:Dictionary=CATALOG.get_character(id)
		width=maxf(width,float(info.physical_radius))
		height=maxf(height,float(info.height)*.68)
	actor=CharacterBody3D.new();actor.name="SweptProbe"
	actor.collision_layer=0;actor.collision_mask=1
	var probe:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=width;capsule.height=height
	probe.shape=capsule;probe.position.y=height*.5+.026
	actor.add_child(probe);root.add_child(actor)
	actor.position=Vector3(0,20,0)
	await _settle()
	var anchors:Array=[]
	for i in 2:
		var start:Vector3=realm.player_spawn(i)
		anchors.append([str(start),realm.is_clear_ground(start,.88)])
		_check(anchors[-1][1],"ordinary player starts remain free")
	for at:Vector3 in realm.build_spots():
		anchors.append([str(at),realm.is_clear_ground(at,.88)])
		_check(anchors[-1][1],"each actual workshop remains free")
	var ribbon:Array=[]
	for lane in 8:
		for count in range(1,13):
			for slot in count:
				var at:Vector3=realm.spawn_at(lane,slot,count)
				ribbon.append([str(at),realm.is_clear_ground(at,.88)])
	_check(ribbon.size()==624,"exact full wave spawn ribbon sampled")
	var anchor_path:Node=realm.get_node("Anchors")
	for item:Node3D in anchor_path.get_children(): anchors.append([str(item.name),str(item.transform)])
	var locked_counts:=0
	var native:Array=[]
	for mask:int in [0,1,2,3]:
		realm.reset_props()
		for i in range(2):
			if mask & (1<<i):
				var gate_pos:Vector3=realm.get_node("CoveredMarket/Ward%d"%(i+1)).global_position
				var correct: Array = realm.damage_at(gate_pos,.5,500.0)
				_check(correct==[i+1],"shutter still spends only its linked authoritative id")
		await _settle()
		var bodies:=_solid_state()
		if mask==0: locked_counts=bodies.size()
		_check(locked_counts==49 and bodies.size()==locked_counts,"exactly the same 49 physical bodies for every gate state")
		var transects:=_ray_state()
		var detours:=_detour_state(mask)
		native.append([mask,bodies,transects,detours])
		for path:Array in RAILS:
			_check(_sweep(path,false) and _sweep(path,true),"each signed stone approach is already clear for the widest capsule in both directions")
		for i in 2:
			var gate:Node3D=realm.get_node("CoveredMarket/Ward%d"%(i+1))
			var ought_open:=bool(mask & (1<<i))
			for direction:float in [-1.0,1.0]:
				var front:=gate.to_global(Vector3(0,.035,3.6*direction))
				var back:=gate.to_global(Vector3(0,.035,-3.6*direction))
				_check(actor.test_move(Transform3D(Basis.IDENTITY,front),back-front)!=ought_open,
					"actual central walk-through changes only on linked break")
	if "--expect-wayfinding" in OS.get_cmdline_user_args(): _verify_decor()
	var encoded:=JSON.stringify([anchors,ribbon,native])
	print("ASTRAL COLLISION SHA256 ",encoded.sha256_text()," bodies=",locked_counts," spawn_positions=",ribbon.size()," gates=4")
	print("ASTRAL OPENING ",checks," checks, ",failures," failures; signed approaches, exact collider transforms, original shutters, detours and workshop/spawn regions.")
	root.remove_child(actor);actor.queue_free()
	root.remove_child(realm);realm.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)

func _solid_state()->Array:
	var rows:= {}
	for body:StaticBody3D in realm.find_children("*","StaticBody3D",true,false):
		var shapes:Array=[]
		for child:Node in body.get_children():
			if child is CollisionShape3D:
				var shape:Shape3D=child.shape
				var spec: Variant ="unknown"
				if shape is BoxShape3D:spec=str(shape.size)
				elif shape is CylinderShape3D:spec=[shape.radius,shape.height]
				shapes.append([str(child.transform),child.disabled,shape.get_class(),spec])
		rows[str(realm.get_path_to(body))]=[str(body.transform),str(body.global_transform),body.collision_layer,body.collision_mask,shapes]
	var result:Array=[]
	var ordered:=rows.keys()
	ordered.sort()
	for key:String in ordered: result.append([key,rows[key]])
	return result

func _ray_state()->Array:
	var rows:Array=[]
	for i in 2:
		var gate:Node3D=realm.get_node("CoveredMarket/Ward%d"%(i+1))
		for y:float in [.58,1.11,1.84]:
			for x:float in [-5.0,-2.67,-1.34,0.0,1.34,2.67,5.0]:
				var a:=gate.to_global(Vector3(x,y,-4.2))
				var b:=gate.to_global(Vector3(x,y,4.2))
				for invert:bool in [false,true]:
					var result:=space.intersect_ray(PhysicsRayQueryParameters3D.create(b if invert else a,a if invert else b,1))
					rows.append("clear" if result.is_empty() else [str(realm.get_path_to(result.collider)),str(result.position),str(result.normal)])
	# A broad play grid also ensures new sceneries add no floor bumps or holes.
	for x in range(-10,11):
		for z in range(-10,11):
			var p:=Vector3(float(x)*2.99+.19,0,float(z)*2.99+.21)
			if p.length()>30.9:continue
			var result:=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*4.5,p-Vector3.UP*.32,1))
			rows.append("clear" if result.is_empty() else [str(realm.get_path_to(result.collider)),str(result.position)])
	return rows

func _detour_state(mask:int)->Array:
	var rows:Array=[]
	for id in 2:
		var gate:Node3D=realm.get_node("CoveredMarket/Ward%d"%(id+1))
		_check(bool(gate.get("opened"))==bool(mask & (1<<id)),"unchanged shutter state")
		for orientation:float in [-1.0,1.0]:
			for lateral:float in [-2.7,0.0,2.7]:
				var from:=gate.to_global(Vector3(lateral,0,orientation*3.25))
				var to:=gate.to_global(Vector3(lateral,0,-orientation*5.2))
				for radius:float in [.38,.85,1.25,1.40]:
					for key in 2: rows.append(str(gate.call("street_corners",from,to,radius,key)))
	return rows

func _sweep(path:Array,invert:bool)->bool:
	for i in range(path.size()-1):
		var j:int=path.size()-1-i if invert else i
		var k:int=j-1 if invert else j+1
		var a:Vector2=path[j]
		var b:Vector2=path[k]
		var origin:=Vector3(a.x,.043,a.y)
		if actor.test_move(Transform3D(Basis.IDENTITY,origin),Vector3(b.x-a.x,0,b.y-a.y)):return false
	return true

func _verify_decor()->void:
	var art:Node3D=realm.get_node_or_null("MarketWayfinding")
	_check(is_instance_valid(art),"market opening art exists in an actual load")
	if not is_instance_valid(art):return
	_check(art.find_children("*","CollisionObject3D",true,false).is_empty() and art.find_children("*","Light3D",true,false).is_empty(),
		"signs never hide a collider or add a fighting light")
	var art_mesh:=art.get_node("StoneAndPairedEnamel") as MeshInstance3D
	_check(art_mesh.mesh is ArrayMesh and art_mesh.mesh.get_surface_count()==1 and int(art_mesh.mesh.call("surface_get_array_len",0))>700,
		"all interrupted curbs and paired enamel plaques form one genuine baked opaque draw")
	var vertices:PackedVector3Array=(art_mesh.mesh.surface_get_arrays(0) as Array)[Mesh.ARRAY_VERTEX]
	var floor_high:=0.0
	for at:Vector3 in vertices:
		if at.y<.10:floor_high=maxf(at.y,floor_high)
	_check(floor_high>0.0 and floor_high<.040,"all new road markings sit under the established 0.045 m danger fill")
	for key:String in ["BinderySign","ExchangeSign"]:
		var art_model:Node3D=art.get_node(key)
		var art_meshes:=art_model.find_children("*","MeshInstance3D",true,false)
		_check(art_meshes.size()==1,"each skyline-facing civic sign is one original opaque mesh")
		if art_meshes.is_empty():continue
		var sign_mesh:=art_meshes[0] as MeshInstance3D
		var bounds:AABB=sign_mesh.mesh.get_aabb()
		var radius:=Vector2(art_model.global_position.x,art_model.global_position.z).length()
		var inward:=Vector3(-art_model.global_position.x,0,-art_model.global_position.z).normalized()
		var projected:=art_model.global_basis.z.dot(inward)
		_check(radius-bounds.size.z>32.52 and bounds.size.y>3.75 and projected>.998,
			"entire full-size sign behind arena wall, facing the normal ground camera")
