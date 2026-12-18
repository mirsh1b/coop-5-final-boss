extends SceneTree
## A stationary co-op player either side of the optional cut cannot strand a
## wave. The largest grown production bodies can take both permanent outside
## tracks without breaking it, or save the loop by breaking just the curtain.
const MAP := preload("res://arena/frostkeep.tscn")
const CUT := preload("res://arena/frost_pressure_pass.gd")
const ENEMY := preload("res://enemies/enemy_agent.gd")
const WORLD := preload("res://scripts/combat/combat_world.gd")
const CATALOG := preload("res://scripts/progression/boss_catalog.gd")
const HEROES := ["vulkan","mortis","gromm","zevron","drakar","glups"]
var checks:=0
var failed:=0
var rows:Array[Dictionary]=[]
func _initialize() -> void: call_deferred("_run")
func _check(condition: bool, reason: String) -> void:
	checks+=1
	if not condition: failed+=1;push_error(reason)
func _settle() -> void:
	await physics_frame
	await physics_frame
func _walk(body:CharacterBody3D,to:Vector3) -> bool:
	var step:=to-body.global_position
	var n:=maxi(1,ceili(step.length()/.16))
	for i in n:
		if body.move_and_collide(step/float(n)) != null: return false
	return body.global_position.distance_squared_to(to)<.001
func _pos(cut:Node3D,x:float,z:float) -> Vector3: return cut.to_global(Vector3(x,0,z))
func _sight(realm:Node3D,cut:Node3D,x:float) -> Dictionary:
	var query:=PhysicsRayQueryParameters3D.create(_pos(cut,x,-3.3)+Vector3.UP*1.35,_pos(cut,x,3.3)+Vector3.UP*1.35,1)
	return realm.get_world_3d().direct_space_state.intersect_ray(query)

func _run() -> void:
	await _walkers()
	await _pursuit(false)
	await _pursuit(true)
	await _mid_fracture()
	await _accessibility_and_restoration()
	print("Frost pressure pass: %d checks, %d failures; permanent bypasses, widest/tallest fully grown heroes, both approaches and physical restored ice."%[checks,failed])
	quit(0 if failed==0 else 1)

func _walkers() -> void:
	var realm: Variant=MAP.instantiate()
	root.add_child(realm)
	var pass_body: Node3D=realm.get_node("Breakables/Prop15")
	var widest: String=""
	var tallest: String=""
	var size_x: float=0.0
	var size_y: float=0.0
	for id: String in HEROES:
		var stats: Dictionary=CATALOG.get_character(id)
		if float(stats.physical_radius)>size_x: widest=id;size_x=float(stats.physical_radius)
		if float(stats.height)>size_y: tallest=id;size_y=float(stats.height)
	var world:=WORLD.new()
	realm.add_child(world)
	world.setup({0:{"boss":widest},1:{"boss":tallest}},true,0)
	for seat in 2: world.apply_build(seat,{"scale":5.1,"awakened":true,"evolution":2})
	await _settle()
	_check(realm.broken_prop_ids().is_empty() and _sight(realm,pass_body,0.0).get("collider")==pass_body,"unopened centre is actual projectile cover")
	for sample: Array in [[1.75,2.55,false],[-1.71,2.52,false],[.32,2.79,true],[-.73,2.75,true]]:
		var sx:float=sample[0]
		var sy:float=sample[1]
		var ray:=PhysicsRayQueryParameters3D.create(_pos(pass_body,sx,-3.0)+Vector3.UP*sy,_pos(pass_body,sx,3.0)+Vector3.UP*sy,1)
		var reaches:bool=not realm.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		_check(reaches==bool(sample[2]),"aiming just above a low edge or just below a raised ice crest honors the actual silhouette")
		var aim:Vector3=_pos(pass_body,sx,0.0)+Vector3.UP*sy
		_check(bool(pass_body.call("extra_terrain_hit_region",aim,.025))==bool(sample[2]),"a narrow spell near the uneven crest agrees with the physical line of sight")
	for slot in realm.build_spots(): _check(realm.is_clear_ground(slot,.88),"unchanged workshop has real elbow room")
	for seat in 2: _check(realm.is_clear_ground(realm.player_spawn(seat),.88),"unchanged player start has real elbow room")
	for lane in 8:
		for slot in 8: _check(realm.is_clear_ground(realm.spawn_at(lane,slot,8),.88),"full enemy wave lane remains clear")
	for opened: bool in [false,true]:
		if opened:
			# Adjacent bank, distant/roof hits and repeated damage cannot secretly open an unrelated blocker.
			_check(realm.damage_at(_pos(pass_body,-3.3,0),.18,999).is_empty(),"hard moraine is not an alias for the curtain")
			_check(realm.damage_at(pass_body.global_position+Vector3.UP*5.2,.20,999).is_empty(),"hitting the air above the curtain does not shatter it")
			_check(realm.damage_at(_pos(pass_body,1.81,-.55)+Vector3.UP,.23,40).is_empty() and is_equal_approx(float(pass_body.get("hp")),96.0),"legal edge hit reaches same core once")
			_check(realm.damage_at(_pos(pass_body,-1.79,.57)+Vector3.UP,.23,99)==[CUT.ID],"other face shatters the single ordinary replicated id")
			await _settle()
		for seat in 2:
			var p: Dictionary=world.players[seat]
			var actor:CharacterBody3D=p.body
			_check(int(p.evolution)==2 and is_equal_approx(float(p.scale),3.72),"actual maximum grown production body")
			for direction: int in [-1,1]:
				var from:=_pos(pass_body,0.0,direction*5.35)
				var target:=_pos(pass_body,0.0,-direction*5.35)
				actor.global_position=from
				_check(_walk(actor,target)==opened,"direct route changes only when the curtain breaks")
				for x: float in [-6.4,5.88]:
					actor.global_position=from
					var via: bool=_walk(actor,_pos(pass_body,x,direction*2.85)) and _walk(actor,_pos(pass_body,x,-direction*2.85)) and _walk(actor,target)
					_check(via,"full-size body can take outside track in either direction, intact or shattered")
			for side: float in [-3.23,2.77]:
				actor.global_position=_pos(pass_body,side,-3.0)
				_check(not _walk(actor,_pos(pass_body,side,3.0)),"permanent moraine cannot disappear with the curtain")
		_check(_sight(realm,pass_body,0.0).is_empty()==opened,"local real ray changes with direct route")
		_check(not _sight(realm,pass_body,-3.23).is_empty()and not _sight(realm,pass_body,2.77).is_empty(),"both permanent banks still give sight cover")
		_check(bool(pass_body.get_node("StandingIce").get("visible"))!=opened and bool(pass_body.get_node("BrokenIce").get("visible"))==opened,"visible state agrees with real floor")
	_check((pass_body.get_node("StandingIce/PressureCurtain") as Node3D).scene_file_path.ends_with("/icefall_plug.glb"),"original closed sculpture is actually mounted")
	_check((pass_body.get_node("BrokenIce/LowChips") as Node3D).scene_file_path.ends_with("/broken_bluefall.glb"),"open form is low fractured terrain, not an invisible tall wall")
	var track:MeshInstance3D=pass_body.get_node("SledTrails/EtchedSledgeRunners")
	_check(track.mesh is ArrayMesh and (track.mesh as ArrayMesh).surface_get_array_len(0)>550,"the single local draw contains all three staggered trail meshes, not only the 189-vertex background ice")
	_check(track.mesh.get_surface_count()==1 and track.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"basin and both paths use one quiet static, nonshadowed surface")
	var frozen:Dictionary=realm.snapshot()
	_check(frozen.broken_props==[CUT.ID],"only a normal breakable id enters the existing contract")
	root.remove_child(realm);realm.queue_free();await process_frame
	var guest:Variant=MAP.instantiate()
	guest.set_host_mode(false);root.add_child(guest);await _settle()
	var gate:Node3D=guest.get_node("Breakables/Prop15")
	_check(not _sight(guest,gate,0.0).is_empty() and guest.damage_at(gate.global_position,2.0,999.0).is_empty(),"new nonauthority cannot change fresh physics")
	guest.apply_snapshot(frozen);await _settle()
	_check(_sight(guest,gate,0.0).is_empty()and not _sight(guest,gate,-3.23).is_empty(),"returning copy reconstructs shortcut, not a fully erased icebank")
	guest.apply_snapshot({"arena_id":"citadel","broken_props":[]});await _settle()
	_check(_sight(guest,gate,0.0).is_empty(),"other map state cannot reseal Frostkeep")
	guest.apply_snapshot({"arena_id":"frostkeep","broken_props":[]});await _settle()
	_check(_sight(guest,gate,0.0).get("collider")==gate,"a distinct fresh unbroken instance can be restored")
	root.remove_child(guest);guest.queue_free();await process_frame

func _pursuit(opened: bool) -> void:
	rows.clear()
	var realm:Variant=MAP.instantiate()
	root.add_child(realm);await _settle()
	var gate:Node3D=realm.get_node("Breakables/Prop15")
	if opened: realm.damage_at(gate.global_position,.5,200.0);await _settle()
	for direction: int in [-1,1]:
		for lateral: float in [-.82,.82,-3.18,2.77]:
			for kind: String in ["swordsman","archer","golem"]:
				var label: String="centre" if absf(lateral)<1.0 else "buttress"
				_add_chase(realm,gate,Vector2(lateral,direction*5.25),Vector2(lateral,-direction*5.25),kind,label)
		# Players can also circle the whole outcrop lengthwise, not just shoot
		# across the sheet. No legal spot beyond the long axis may strand a wave.
		for lateral: float in [-.27,.27]:
			for kind: String in ["swordsman","golem"]:
				_add_chase(realm,gate,Vector2(direction*6.60,lateral),Vector2(-direction*6.60,lateral),kind,"long-axis")
		if opened:
			for kind: String in ["swordsman","golem"]:
				_add_chase(realm,gate,Vector2(direction*6.6,.18),Vector2(0,-.18),kind,"outside-to-open-sill")
	# Oblique legal camps span both ends of a permanent bank. The parity-specific
	# paths exercise the physical side slope rather than a symmetric mock wall.
	for parity in 2:
		for kind: String in ["swordsman","golem"]:
			_add_chase(realm,gate,Vector2(-6.9,.39),Vector2(4.10,-2.33),kind,"cross-cut-west",parity)
			_add_chase(realm,gate,Vector2(6.6,-.49),Vector2(-4.20,2.38),kind,"cross-cut-east",parity)
	var done:=0
	var elapsed:=0
	for frame in 720:
		await physics_frame;done=0;elapsed=frame+1
		for row:Dictionary in rows:
			var local:Vector3=gate.to_local(row.foe.global_position)
			row.max_side=maxf(float(row.max_side),absf(local.x))
			if bool(row.done): done+=1
			else:row.foe.step_host(1.0/60.0)
		if done==rows.size():break
	for row:Dictionary in rows:
		_check(bool(row.done),"stationary cooperative seat cannot strand %s in %s, from %s to %s; final %s"%[row.kind,row.case,row.origin,row.goal,gate.to_local(row.foe.global_position)])
		if str(row.kind)=="swordsman" and str(row.case)=="centre": _check(float(row.max_side) < 1.35 if opened else float(row.max_side)>3.85,"closed melee actually skirted a bank; open melee used the shortcut")
	print("Ice pursuit opened=",opened," ",done,"/",rows.size()," slowest=", snappedf(float(elapsed)/60,.01),"s")
	root.remove_child(realm);realm.queue_free();await process_frame

func _add_chase(realm:Node3D,gate:Node3D,origin:Vector2,to:Vector2,kind:String,region:String,parity: int=-1) -> void:
	var holder:=Node3D.new();realm.add_child(holder)
	var key:=rows.size();var foe:=ENEMY.new()
	var goal:=_pos(gate,to.x,to.y)
	var identity:int=6310+key if parity<0 else 7600+key*2+parity
	foe.configure({"id":identity,"kind":kind,"pos":_pos(gate,origin.x,origin.y)},func()->Array:return [{"id":0,"position":goal,"hp":300.0,"max_hp":300.0}],Callable())
	foe.enemy_event.connect(func(e: Dictionary)->void:
		if e.get("type","")=="attack_warning":rows[key].done=true)
	rows.append({"foe":foe,"done":false,"kind":kind,"case":region,"origin":origin,"goal":to,"max_side":0.0})
	holder.add_child(foe)

func _mid_fracture() -> void:
	var realm: Variant=MAP.instantiate()
	root.add_child(realm);await _settle()
	var gate: Node3D=realm.get_node("Breakables/Prop15")
	var foe:=ENEMY.new()
	var goal:=_pos(gate,0.0,-5.1)
	var result:Dictionary={"attack":false}
	foe.configure({"id":6263,"kind":"swordsman","pos":_pos(gate,0.0,4.2)},func()->Array:return [{"id":0,"position":goal,"hp":300.0,"max_hp":300.0}],Callable())
	foe.enemy_event.connect(func(e: Dictionary)->void:
		if e.get("type","")=="attack_warning":result.attack=true)
	realm.add_child(foe)
	var entered:=false
	for frame in 190:
		await physics_frame;foe.step_host(1.0/60.0)
		if not (foe.get("_walkaround") as PackedVector3Array).is_empty(): entered=true;break
	realm.damage_at(gate.global_position,.5,200.0);await _settle()
	var sideways:=0.0
	for frame in 260:
		await physics_frame;foe.step_host(1.0/60.0)
		sideways=maxf(sideways,absf(gate.to_local(foe.global_position).x))
		if bool(result.attack):break
	_check(entered and bool(result.attack) and sideways<.95,"a partner opening the ice while someone is being chased cancels the long detour")
	root.remove_child(realm);realm.queue_free();await process_frame

func _accessibility_and_restoration() -> void:
	var realm:Variant=MAP.instantiate()
	realm.set_host_mode(false)
	realm.set_ambient_effects(false)
	root.add_child(realm);await _settle()
	var cut:Node3D=realm.get_node("Breakables/Prop15")
	var shed:Node3D=cut.get_node("FrostShedding")
	var opened:Dictionary={"arena_id":"frostkeep","broken_props":[CUT.ID]}
	var closed:Dictionary={"arena_id":"frostkeep","broken_props":[]}
	realm.apply_snapshot(opened);await _settle()
	_check(int(shed.get("serial"))==0 and not shed.visible and shed.get_child_count()==0,"returned/low-motion peer reconstructs rubble without spawning or replaying falling ice")
	realm.set_ambient_effects(true);realm.apply_snapshot(opened);await _settle()
	_check(int(shed.get("serial"))==0 and not shed.is_processing(),"enabling effects never replays old events")
	realm.apply_snapshot(closed)
	for i in 12:await physics_frame
	realm.apply_snapshot(opened)
	_check(shed.visible and int(shed.get("serial"))==1 and shed.get_child_count()==1,"live replica gets exactly one quiet local fracture draw")
	realm.apply_snapshot(opened)
	_check(int(shed.get("serial"))==1 and shed.find_children("*","CollisionObject3D",true,false).is_empty(),"duplicate snapshot cannot replay debris or affect physics")
	realm.set_ambient_effects(false)
	_check(not shed.visible and not shed.is_processing(),"reduced motion or low graphics stops an in-flight effect immediately")
	realm.apply_snapshot(closed);realm.apply_snapshot(opened)
	_check(int(shed.get("serial"))==1 and not shed.visible,"later breaks while disabled leave only permanent readable rubble")
	root.remove_child(realm);realm.queue_free();await process_frame
