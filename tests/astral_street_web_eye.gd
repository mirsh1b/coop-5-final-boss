extends Node3D
## Release-only alternate start scene; unchanged source and actual Godot
## camera/compatibility materials. Godot normally ships the regular main.
const ARENA := preload("res://arena/astral_borough.tscn")
const WORLD := preload("res://scripts/combat/combat_world.gd")
const WARNING := preload("res://enemies/enemy_warning.gd")
var court: Node3D
var combat: Node3D
var camera: Camera3D
var danger: Node3D
var aid: Node3D
var phase:=1
var mark:=0
var serial:=0

func _ready()->void:
	court=ARENA.instantiate() as Node3D
	court.call(&"set_ambient_effects",false)
	add_child(court)
	combat=WORLD.new();add_child(combat)
	combat.call(&"setup",{0:{"boss":"vulkan"},1:{"boss":"mortis"}},true,0)
	combat.call(&"set_active",false)
	combat.set_physics_process(false)
	combat.call(&"set_camera_settings",.00275,true,false,false)
	camera=combat.get("camera") as Camera3D
	camera.make_current()
	danger=WARNING.new();add_child(danger)
	aid=WARNING.new();add_child(aid)
	await _sample()
	for i in 4: await get_tree().process_frame
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.bossR4SkyReady=true;window.bossAstralReady=true;window.bossCityEyeReady=true;")
	print("ASTRAL WEB EYE READY; actual starting two-seat orbit, fixed native danger + support and sealed/open cut")

func _unhandled_key_input(input:InputEvent)->void:
	var press:=input as InputEventKey
	if press==null or not press.pressed or press.echo:return
	match press.keycode:
		KEY_1:phase=1
		KEY_2:phase=2
		KEY_3:phase=3
		KEY_W:mark=0
		KEY_I:mark=1
		KEY_R:mark=2
		_:return
	_sample()

func _sample()->void:
	serial+=1
	var ticket:=serial
	var seat:=1 if phase==2 else 0
	var label: String="spawn_guest" if phase==2 else ("spawn_host" if phase==1 else "opening_readability")
	var yaw:=0.0
	court.call("reset_props")
	_place(0,court.call("player_spawn",0));_place(1,court.call("player_spawn",1))
	danger.call("update_marker",{},0.0);aid.call("update_marker",{},0.0)
	if phase==3 and mark>0:
		label="arcade_sealed" if mark==1 else "arcade_open"
		var ward:=court.get_node("CoveredMarket/Ward1") as Node3D
		var forward:=ward.global_basis.z
		yaw=atan2(forward.x,forward.z)
		_place(0,ward.to_global(Vector3(0,0,-6.8)));_place(1,ward.to_global(Vector3(3.9,0,-7.2)))
		if mark==2: court.call("damage_at",ward.global_position,.5,200.0)
	elif phase==3:
		danger.call("update_marker",{"shape":"line","pos":Vector3(-6,0,9),"end":Vector3(3,0,15),"radius":1.1,"width":2.2},.44)
		aid.call("update_marker",{"shape":"circle","pos":Vector3(.1,0,9.3),"radius":4.05,"support":true},.43)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if ticket!=serial:return
	combat.set("my_seat",seat);combat.set("camera_yaw",yaw);combat.set("camera_pitch",.27)
	combat.set("camera_zoom",12.8);combat.set("camera_initialized",false)
	combat.call("_update_camera",.016)
	var anchors := {}
	for p:Vector3 in [Vector3(-8,0,5.8),Vector3(-15,0,4.2),Vector3(0,0,12),Vector3(4.4,0,11),Vector3(11.9,0,17),Vector3(-19.8,3.55,29.3),Vector3(17.8,3.55,28.6)]:
		var screen:=camera.unproject_position(p)
		anchors[str(p)]=[snappedf(screen.x,.01),snappedf(screen.y,.01),camera.is_position_in_frustum(p)]
	var frame:=JSON.stringify({"label":label,"eye":str(camera.global_position),"forward":str(-camera.global_basis.z),"anchors":anchors})
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.bossR4SkySample='%d:%d';window.bossAstralSample=%s;"%[phase,mark,frame])
	print("ASTRAL WEB EYE ",frame)

func _place(seat:int,at:Vector3)->void:
	var p:Dictionary=(combat.get("players") as Dictionary)[seat]
	p.body.global_position=at;p.pos=at;p.visual_pos=at;p.body.velocity=Vector3.ZERO
	combat.call("_render_bosses",0.0)
