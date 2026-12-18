extends SceneTree
## The world and match decide which clock is running; damage, recovery and FX
## are not allowed to share mutable state. Test both sides of that boundary.
const Match = preload("res://scripts/network_match.gd")
const World = preload("res://scripts/combat/combat_world.gd")
const FX = preload("res://scripts/combat/combat_fx.gd")
const Host = preload("res://scripts/run_host.gd")
const Enemy = preload("res://enemies/enemy_agent.gd")
const Cues = preload("res://scripts/wave_cues.gd")
const Pattern = preload("res://enemies/attack_pattern.gd")
const Shape = preload("res://scripts/combat/projectile_visual.gd")

class TestLink extends Node:
	func submit_action(_key: String, _payload: Dictionary) -> void: pass

var checked := 0
var failed := 0
var shape := Shape.new()

func _initialize() -> void: call_deferred("_run")

func _check(ok: bool, why: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		push_error(why)

func _chart(seq: int, wave: int, phase: String, remaining: float = 0.0) -> Dictionary:
	return {"seq":seq,"wave":{"wave":wave,"phase":phase},"connected":{0:true,1:true},
		"world_pair_ready":true,"rejoin_seconds":remaining}

func _shot(fx: FX, key: int) -> Node3D:
	var orb := shape.make(&"shock_bolt", Color.SKY_BLUE, 1.0)
	fx.add_child(orb)
	fx._track(orb,1.1,"projectile",{"projectile":key,"velocity":Vector3.RIGHT*10.0})
	fx.shots[key] = orb
	return orb

func _exercise(host: bool) -> void:
	var bridge := Match.new()
	root.add_child(bridge)
	bridge.authority = host
	bridge.seat_local = 0 if host else 1
	bridge.seat_online = {0:true,1:true}
	bridge.lan = TestLink.new()
	bridge.add_child(bridge.lan)
	var world := World.new()
	world.authoritative = host
	bridge.add_child(world)
	bridge.combat = world
	var fx := FX.new()
	world.add_child(fx)
	world.effects = fx
	fx.set_process(false)
	if host:
		bridge.run = Host.new()
		bridge.run.director.phase = "wave"
		bridge._set_combat_active(true)
	else:
		bridge._receive_snapshot(_chart(1,4,"wave"))
	var orb := _shot(fx,12)
	var redundant := _shot(fx,99)
	fx._zone(Vector3.ZERO,Color.SKY_BLUE,2.1,1.2,"tornado")
	fx._ring(Vector3.FORWARD,Color.RED,2.0,.73,true)
	fx._meteor(Vector3.RIGHT,Color.ORANGE,1.2,.62,0.0)
	fx._number(Vector3.ZERO,5.0,Color.WHITE,false,-1)
	fx._sparks(Vector3.ZERO,Color.SKY_BLUE,6,2.4)
	bridge._input_modal_changed(true)
	bridge.set_local_window_focus(false)
	fx._process(.05)
	_check(world.enabled and not world.input_enabled and orb.position.is_equal_approx(Vector3.RIGHT*.5),
		"local menus/focus do not stop the world visuals")
	bridge.set_local_window_focus(true)
	bridge._input_modal_changed(false)
	_check(world.input_enabled,"restoring focus only restores input")
	if host:
		bridge._set_combat_active(false)
	else:
		bridge._receive_snapshot(_chart(2,4,"wave",3.0))
	_check(not world.enabled and fx._timed_held,"mid-wave disconnect/count-in holds just the simulation-owned visuals")
	var before := {}
	for item in fx.items:
		if bool(item.get("world_timed",false)):
			var node: Node3D = item.node
			var mat: StandardMaterial3D = item.get("material")
			before[node] = {"age":item.age, "pose":node.transform, "a":mat.albedo_color.a if mat else -1.0}
	_check(before.size()==7,"both shots, meteor, telegraph and all three floor layers captured")
	fx._retire_projectile(99)
	fx._retire_projectile(99)
	_check(not fx.shots.has(99) and redundant.is_queued_for_deletion() and not redundant.visible,
		"authoritative contact still retires a projectile while held")
	for i in 41:
		fx._process(.08)
	_check(fx.items.size()==6 and fx.shots.size()==1,"only the six still-active objects survive a 3.28-second reconnect")
	for item in fx.items:
		var node: Node3D = item.node
		var mat: StandardMaterial3D = item.get("material")
		var sample: Dictionary = before[node]
		_check(node.visible and node.transform.is_equal_approx(sample.pose) and is_equal_approx(item.age,sample.age)
			and (not mat or is_equal_approx(mat.albedo_color.a,sample.a)), "held "+str(item.kind)+" keeps pose, opacity and age")
	if host:
		bridge._set_combat_active(true)
	else:
		bridge._receive_snapshot(_chart(3,4,"wave"))
	fx._process(.1)
	_check(world.enabled and not fx._timed_held and orb.position.is_equal_approx(Vector3.RIGHT*1.5),
		"resumed shot moves one live delta only rather than skipping to its endpoint")
	fx._number(Vector3.ZERO,7.0,Color.GREEN,false,-1,true)
	if host:
		world.settle_break()
	else:
		bridge._receive_snapshot(_chart(4,4,"break"))
	_check(fx.items.size()==1 and fx.items[0].kind=="number" and fx.shots.is_empty()
		and not orb.visible and orb.is_queued_for_deletion(), "genuine intermission clears the timed actors but preserves heal feedback")
	if host:
		bridge.run.director.phase = "break"
		bridge._set_combat_active(false)
	_shot(fx,18)
	if host:
		bridge._set_combat_active(false)
	else:
		bridge._receive_snapshot(_chart(5,4,"break"))
	_check(fx.shots.is_empty() and not fx._timed_held,"late timed effects cannot persist on a break")
	if not host:
		bridge._receive_snapshot(_chart(6,5,"wave"))
		_shot(fx,19)
		bridge._receive_snapshot(_chart(7,5,"wave",1.0))
		bridge._receive_snapshot(_chart(8,6,"wave"))
		_check(world.enabled and fx.shots.is_empty(),"lost intermission packet: a new wave never inherits a frozen projectile")
		_shot(fx,20)
		bridge._result_received({})
		_check(fx.shots.is_empty() and not fx._timed_held,"a terminal receipt overrides the last live chart")
	fx.clear()
	bridge.free()

func _enemy_sample(at: Vector3, left: float, key: int = 5) -> Dictionary:
	return {"id":key,"kind":"banner","pos":at,"yaw":0.2,"hp":70.0,"max_hp":70.0,"windup":left,
		"telegraph":Pattern.make("rally",Vector3.ZERO,Vector3.BACK*5,0,1,0,.8,4,7),
		"ward":{"pos":Vector3.ZERO,"radius":3.0,"left":1.0}}

func _exercise_incoming() -> void:
	var bridge := Match.new()
	root.add_child(bridge)
	bridge.lan = TestLink.new()
	bridge.add_child(bridge.lan)
	bridge.seat_local = 1
	bridge.combat = World.new()
	bridge.add_child(bridge.combat)
	bridge.enemy_space = Node3D.new()
	bridge.add_child(bridge.enemy_space)
	var gates := Cues.new()
	bridge.add_child(gates)
	bridge.cues = gates
	var frame := _chart(1,6,"wave")
	frame.enemies = [_enemy_sample(Vector3.ZERO, .54)]
	frame.cues = [
		{"id":1,"event":{"type":"spawn_warning","positions":[Vector3.LEFT],"duration":.92}},
		{"id":2,"event":{"type":"boss_warning","pos":Vector3.RIGHT,"duration":.75}},
		{"id":3,"event":{"type":"structure_help","pos":Vector3.ZERO,"duration":.36}}]
	bridge._receive_snapshot(frame)
	var actor: Enemy = bridge.ghosts[5]
	actor._process(.06)
	gates._process(.06)
	var door: Dictionary = gates._rings[0]
	var danger: Dictionary = gates._rings[1]
	var receipt: Dictionary = gates._rings[2]
	_check(door.node.mesh == danger.node.mesh and door.node.mesh == receipt.node.mesh
		and door.material != danger.material and door.node.transform != danger.node.transform,
		"announcements share one immutable ring geometry, with private style and pose")
	var previous_alpha: float = door.material.albedo_color.a
	var pause := _chart(2,6,"wave",3.0)
	pause.enemies = [_enemy_sample(Vector3.RIGHT, .35)]
	bridge._receive_snapshot(pause)
	var player: AnimationPlayer = actor._skin._outsourced
	var pose_time := player.current_animation_position if player != null else -1.0
	_check(actor._replica_held and actor._marker.visible and actor.global_position.is_equal_approx(Vector3.RIGHT),
		"freeze ghost at confirmed position and raise the actual live incoming warning")
	var joining := _chart(3,6,"wave",2.0)
	joining.enemies = [pause.enemies[0],_enemy_sample(Vector3.LEFT,.66,6)]
	bridge._receive_snapshot(joining)
	var second: Enemy = bridge.ghosts[6]
	_check(second._replica_held and second._marker.visible,"a first-seen enemy inside the count-in paints its frozen warning")
	for i in 41:
		actor._process(.08)
		second._process(.08)
		gates._process(.08)
	_check(is_equal_approx(actor._intent_time,.35) and is_equal_approx(second._intent_time,.66)
		and is_equal_approx(actor._ward_left,1.0) and actor._ward_visual.visible and actor._marker.visible,
		"predicted windup, shield and ground intent no longer expire during 3.28 seconds of frozen simulation")
	if player != null:
		_check(pose_time>=0.0 and is_equal_approx(pose_time,player.current_animation_position),
			"skinned enemy's windup hand holds its authored frame")
	_check(gates._rings.size()==2 and not receipt.node.visible and door.node.visible and danger.node.visible
		and is_equal_approx(door.material.albedo_color.a,previous_alpha) and not gates.is_processing(),
		"spent receipts finish; both scheduled rims hold opacity and stop polling")
	# The host can correct the final frozen state; never ignore that correction.
	var correction := _chart(4,6,"wave",.5)
	correction.enemies = [_enemy_sample(Vector3.RIGHT*1.3, .29)]
	bridge._receive_snapshot(correction)
	_check(actor.global_position.is_equal_approx(Vector3.RIGHT*1.3) and is_equal_approx(actor._intent_time,.29),
		"new confirmed state paints even while local prediction stays stopped")
	var live := _chart(5,6,"wave")
	live.enemies = [_enemy_sample(Vector3.RIGHT*1.3,.24)]
	bridge._receive_snapshot(live)
	actor._process(.04)
	gates._process(.10)
	_check(not actor._replica_held and is_equal_approx(actor._intent_time,.2) and is_equal_approx(actor._ward_left,.96)
		and door.material.albedo_color.a < previous_alpha and gates.is_processing(),
		"first live frame restarts the ring clock and advances from the last confirmed sample")
	gates.display({"type":"structure_help","pos":Vector3.ZERO,"duration":.4})
	bridge._receive_snapshot(_chart(6,7,"wave"))
	_check(gates._rings.size()==1 and not door.node.visible and not danger.node.visible and not gates._rings[0].scheduled,
		"skipped break clears stale gate / danger circles but not a spent workshop confirmation")
	bridge.free()

func _run() -> void:
	_exercise(true)
	_exercise(false)
	_exercise_incoming()
	print("Effect timeline: %d/%d; host/replica freeze, resume, real break and skipped break." % [checked-failed,checked])
	quit(0 if failed==0 else 1)
