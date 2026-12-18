extends SceneTree
## Real starter projectiles through the native controller and world ray, without
## a network. The two-peer proof is separate. This fixture never damages a prop.
const MAP=preload("res://arena/frostkeep.tscn")
const WORLD=preload("res://scripts/combat/combat_world.gd")
const ENEMY=preload("res://enemies/enemy_agent.gd")
var checks:=0
var failures:=0
var sequence:=0
var aimed:=0
var impacts:=0
var last_end:=Vector3.INF
var caster: String=""
var world:Node3D
var room:Node3D
var realm:Node3D
var cut:Node3D
func _initialize()->void:call_deferred("_exercise")
func _check(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(caster+" "+reason)
func _frames(count:int)->void:
	for tick in count:await physics_frame
func _exercise()->void:
	for hero:String in ["mortis","zevron"]:await _hero(hero)
	print("Frost direct soft bolt: %d checks, %d failures; immutable banks and old cover, foreground enemies, centered real primary from both sides."%[checks,failures])
	quit(1 if failures>0 else 0)

func _hero(hero:String)->void:
	caster=hero
	room=Node3D.new();root.add_child(room)
	realm=MAP.instantiate();room.add_child(realm)
	cut=realm.get_node("Breakables/Prop15")
	world=WORLD.new();room.add_child(world)
	world.call(&"setup",{0:{"boss":caster},1:{"boss":"vulkan"}},true,0)
	world.call(&"set_active",true)
	world.connect(&"combat_event",_read_event)
	sequence=0
	var side:=1.0 if hero=="zevron" else -1.0
	var forward:Vector3=cut.global_basis.z*(-side)
	var yaw:=atan2(forward.x,forward.z)
	await _frames(4)
	var old:Node3D=realm.get_node("Breakables/Prop1")
	_put(old.global_position-Vector3(0,0,4.6))
	await _shoot(0.0)
	var past:=old.to_local(last_end)
	_check(aimed==1 and impacts==1 and absf(past.x)<.12 and absf(past.z)<.78 and absf(past.y-1.95)<.20,"native projectile ends on an old ice pillar")
	_check(is_equal_approx(float(old.get("hp")),float(old.get("max_hp"))),"old pillar HP is unchanged")

	# Find the real cross-section at the bolt's elevation, not a fictional point
	# in the purple sky over the shorter outer nose.
	var bank:Node3D=cut.get_node("WestMoraine")
	var bank_x:=INF
	for i in 45:
		var x:float=-1.94-float(i)*.035
		var ray:=PhysicsRayQueryParameters3D.create(cut.to_global(Vector3(x,1.96,side*3.5)),cut.to_global(Vector3(x,1.96,-side*3.5)),1)
		if realm.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")==bank:
			bank_x=x;break
	_check(is_finite(bank_x),"find actual permanent shoulder at natural bolt height")
	if is_finite(bank_x):
		_put(cut.to_global(Vector3(bank_x,0,side*4.6)))
		await _shoot(yaw)
		var behind:=cut.to_local(last_end)
		_check(aimed==1 and impacts==1 and absf(behind.x-bank_x)<.2 and absf(behind.z)<1.02,"real projectile stopped on shoulder")
		_check(is_equal_approx(float(cut.get("hp")),float(cut.get("max_hp"))),"a bank hit never damages the adjacent fragile mesh")

	var launch:=cut.to_global(Vector3(0,0,side*4.6))
	_put(launch)
	var intercept:=_target(cut.to_global(Vector3(0,0,side*1.65)),101)
	var old_hp:=float(intercept.get("hp"))
	await _shoot(yaw)
	_check(float(intercept.get("hp"))<old_hp and is_equal_approx(float(cut.get("hp")),float(cut.get("max_hp"))),"real intervening enemy takes the non-piercing shot alone")
	room.remove_child(intercept);intercept.queue_free();await _frames(2)
	_put(launch)
	await _shoot(yaw+PI*.5)
	_check(aimed==1 and is_equal_approx(float(cut.get("hp")),float(cut.get("max_hp"))),"a clean miss does not chip the ice")
	var pre:float=cut.get("hp")
	await _shoot(yaw)
	var one:float=32.0 if hero=="mortis" else 31.0
	_check(aimed==1 and impacts==1 and absf((pre-float(cut.get("hp")))-one*.64)<.18,"a real direct primary chips exactly once at its own damage")
	var swings:=1
	while not bool(cut.get("broken")) and swings<10:
		await _shoot(yaw);swings+=1
	_check(bool(cut.get("broken")) and realm.call("broken_prop_ids")==[15],"enough direct casts fracture only the new cover")
	var after:=_target(cut.to_global(Vector3(0,0,-side*2.0)),102)
	var first:float=after.get("hp")
	await _shoot(yaw)
	_check(float(after.get("hp"))<first,"the same projectile travels through the opened sill and hits a real enemy beyond")
	print("SOFT ICE ",caster," side=",side," primary casts=",swings," first chip=",one*.64)
	room.queue_free();await _frames(4)

func _target(at:Vector3,id:int)->Node3D:
	var foe:=ENEMY.new()
	foe.configure({"id":id,"kind":"swordsman","pos":at,"hp_scale":4.0})
	room.add_child(foe)
	return foe
func _put(at:Vector3)->void:
	var p:Dictionary=(world.get("players") as Dictionary)[0]
	p.body.global_position=at;p.body.velocity=Vector3.ZERO;p.horizontal=Vector3.ZERO;p.pos=at
func _shoot(yaw:float)->void:
	aimed=0;impacts=0;last_end=Vector3.INF
	sequence+=1
	world.call(&"handle_input",0,{"seq":sequence,"move":Vector2.ZERO,"yaw":yaw,"pitch":0.0,"held":0,"primary":sequence})
	await _frames(70)
func _read_event(event:Dictionary)->void:
	if int(event.get("seat",-1))!=0:return
	if event.get("kind")=="projectile":aimed+=1
	elif event.get("kind")=="projectile_end":
		impacts+=1;last_end=event.get("position",Vector3.INF)
