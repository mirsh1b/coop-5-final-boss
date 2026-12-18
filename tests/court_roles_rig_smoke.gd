extends SceneTree
## Drives the four actual encounter slots and both actions of the standard.
## No manual combat flags, damage values, or new enemy events in the art.
const Actor = preload("res://enemies/enemy_agent.gd")
const Rig = preload("res://enemies/enemy_visual.gd")
const Kit = preload("res://enemies/court_kit.gd")
const TARGET := Vector3(0,0,4)
const CONTACT := 1.066667
var checks := 0
var bad := 0
var events: Array[Dictionary] = []
var hits: Array = []
var guests := 0

func _initialize() -> void: call_deferred("_run")

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		bad += 1
		push_error(label)

func _targets() -> Array: return [{"id":0,"position":TARGET,"alive":true}]
func _damage(seat: int, amount: float, _pos: Vector3, flavor: String) -> void: hits.append([seat,amount,flavor])
func _event(e: Dictionary) -> void: events.append(e)
func _guest_event(_e: Dictionary) -> void: guests+=1
func _number(t: String) -> int: return events.filter(func(e: Dictionary)->bool: return str(e.type)==t).size()

func _right(sk: Skeleton3D) -> Vector3:
	sk.force_update_all_bone_transforms()
	return sk.get_bone_global_pose(sk.find_bone("Hand.R")).origin

func _equipped(skin: Rig, slot: int) -> bool:
	if skin._court==null or skin._court._slot!=slot-1 or skin._court._bones.size()!=4: return false
	var sk := skin._court._skeleton
	for i in 4:
		var j := sk.find_bone(Kit.BONES[i])
		var target := Vector3.ONE if i==slot-1 else Kit.NESTED
		if j<0 or not sk.get_bone_pose_scale(j).is_equal_approx(target): return false
	return true

func _role(slot: int, ally_action: bool, expected: StringName) -> Dictionary:
	events.clear();hits.clear();guests=0
	var host:=Actor.new()
	host.configure({"id":610+slot,"kind":"general","wave":30,"boss_slot":slot,"pos":Vector3.ZERO},_targets,_damage)
	root.add_child(host)
	host.enemy_event.connect(_event)
	var skin:=host._skin as Rig
	_check(skin._court!=null and skin._outsourced!=null and skin._rig_scene!=null
		and skin._rig_scene.resource_path.ends_with("/general.glb"),"actual encounter slot selects its imported rig, not a captain placeholder")
	if skin._court==null or skin._outsourced==null:
		host.free()
		return {}
	var sk:=skin._court._skeleton
	var player:=skin._outsourced
	var parts:=skin.find_children("*","MeshInstance3D",true,false)
	_check(parts.size()==1 and (parts[0] as MeshInstance3D).mesh.get_surface_count()==2 and sk.get_bone_count()==27,
		"one deformable two-surface mesh, plus four actual weighted equipment pivots")
	for i in 12: host._present(.06,0.0)
	var wait_sample:=_right(sk)
	_check(player.assigned_animation==Kit.READIES[slot-1]
		and player.get_animation(player.assigned_animation).loop_mode==Animation.LOOP_LINEAR
		and _equipped(skin,slot),"each slot holds its own looping ready pose without playing an attack or a floor warning")
	var capsule:=host._shape.shape as CapsuleShape3D
	_check(capsule!=null and absf(capsule.height-2.44*.91)<.001 and _equipped(skin,slot),"no oversized visual collider and exactly one occupied kit slot")
	var ally: Actor
	if ally_action:
		ally=Actor.new()
		ally.configure({"id":698,"kind":"swordsman","pos":Vector3(1,0,0)})
		root.add_child(ally)
		host._support=ally
	host._begin_cast(TARGET)
	var intent:=host._intent.duplicate(true)
	var duration:=float(intent.duration)
	_check(is_equal_approx(duration,1.08) and bool(intent.support)==ally_action and _number("attack_warning")==1,
		"the unchanged host starts exactly one expected warning")
	while host._intent_time>duration*.235:
		host.step_host(minf(.1,host._intent_time-duration*.23))
	var warm:=_right(sk)
	var ring:=host._marker.mesh
	_check(player.assigned_animation==expected and absf(player.current_animation_position-.77*CONTACT)<.012
		and hits.is_empty() and ring!=null and host._marker.visible and _equipped(skin,slot),
		"the role's genuine windup is visible before damage and does not reset its equipment")
	var proxy:=Actor.new()
	proxy.apply_snapshot(host.snapshot())
	root.add_child(proxy)
	proxy.set_process(false)
	proxy.enemy_event.connect(_guest_event)
	proxy.apply_snapshot(host.snapshot())
	proxy.set_replica_hold(true)
	var peer:=proxy._skin as Rig
	var remote:=peer._outsourced
	_check(remote!=null and remote.assigned_animation==expected and peer._rig_scene==skin._rig_scene
		and peer._court._skeleton!=sk and _equipped(peer,slot),"late guest reuses mesh but gets the correct private equipment, role and action")
	var held:=remote.current_animation_position
	for i in 4: proxy._process(.15)
	_check(is_equal_approx(held,remote.current_animation_position),"paused guest does not advance this performance")
	proxy.set_replica_hold(false)
	while host._intent_time>.075:
		host.step_host(minf(.1,host._intent_time-.055))
	_check(_number("enemy_attack")==0 and hits.is_empty() and host._marker.mesh==ring,"one stable floor marker during anticipation")
	host.step_host(.12)
	var impact:=_right(sk)
	_check(not host._marker.visible and host._intent.is_empty() and _number("enemy_attack")==1
		and _number("attack_warning")==1 and _number("terrain_impact")==0
		and absf(player.current_animation_position-CONTACT)<.012 and warm.distance_to(impact)>.19,
		"coarse step lands once at authored contact; no extra floor/terrain VFX")
	if ally_action:
		_check(hits.is_empty() and host._ward_left>4 and host._ward_visual!=null and ally._rally_left>4,
			"raised support standard creates the one original allied ward, not player damage")
	else:
		_check(hits.size()==1 and int(hits[0][0])==0 and is_equal_approx(float(hits[0][1]),float(intent.damage))
			and (slot!=3 or str(hits[0][2])=="ice") and host._ward_visual==null,
			"ordinary hit and status are intact; hostile standard cannot manufacture a support field")
	var after:=host.snapshot()
	proxy.apply_snapshot(after);proxy._process(0.0)
	_check(absf(remote.current_animation_position-CONTACT)<.012 and not proxy._marker.visible,"guest lands when the host really releases")
	proxy.apply_snapshot(after);proxy._process(.08)
	host._present(.10,0.0);host._present(.10,0.0)
	_check(player.assigned_animation==expected and remote.assigned_animation==expected and guests==0
		and _number("enemy_attack")==1 and _right(sk).distance_to(impact)>.16
		and _equipped(skin,slot) and _equipped(peer,slot),"the same role recoils and an identical snapshot creates no second hit or kit")
	for i in 8: host._present(.06,0.0)
	_check(player.assigned_animation==Kit.READIES[slot-1] and _equipped(skin,slot),"settling back into idle does not reveal the other three implements")
	host.free();proxy.free()
	if is_instance_valid(ally): ally.free()
	return {"warm":warm,"hit":impact,"ready":wait_sample}

func _run() -> void:
	var poses: Array[Dictionary]=[]
	for i in 4:
		poses.append(_role(i+1,i==3,Kit.CLIPS[i]))
	poses.append(_role(4,false,&"cast_command"))
	if poses.all(func(v:Dictionary)->bool: return v.has("hit")):
		_check(Vector3(poses[0].ready).y>Vector3(poses[1].ready).y+.20
			and Vector3(poses[0].ready).distance_to(Vector3(poses[3].ready))>.19,
			"stationary shield still covers the body, while censer and standard occupy their own neutral silhouettes")
		_check(Vector3(poses[1].warm).y>Vector3(poses[2].warm).y+.45,
			"sunken cold gather and overhead hot gather are geometrically distinct")
		_check(Vector3(poses[3].hit).y>Vector3(poses[4].hit).y+.4,
			"raised allied signal and lowered hostile command do not share an ambiguous silhouette")
		_check(Vector3(poses[0].hit).distance_to(Vector3(poses[2].hit))>.25,
			"the tower shoves in front, whereas the prism opens laterally")
	print("Court role rig: %d/%d; four actual slot kits, five casts, snapped authority/recovery, support and hostile marker." % [checks-bad,checks])
	quit(1 if bad else 0)
