extends SceneTree
## Strict coverage of the actual authoritative actor, exported rig and replica.
## Safe to supply as an external --script with the untouched player PCK.
const Actor = preload("res://enemies/enemy_agent.gd")
const Rig = preload("res://enemies/enemy_visual.gd")
const Catalog = preload("res://enemies/enemy_catalog.gd")
const CLIPS: Array[StringName] = [&"cast",&"cast_crosswind",&"cast_downbeat"]
const TARGET := Vector3(0,0,4)
const CONTACT := 1.30
var ok_count := 0
var bad := 0
var received: Array[Dictionary] = []
var notices: Array[Dictionary] = []
var replica_events: Array[Dictionary] = []

func _initialize() -> void: call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	ok_count += 1
	if not condition:
		bad += 1
		push_error(message)

func _targets() -> Array:
	return [{"id":0,"position":TARGET,"alive":true}]

func _apply_hit(seat: int, damage: float, point: Vector3, flavor: String) -> void:
	received.append({"seat":seat,"damage":damage,"point":point,"flavor":flavor})

func _record(event: Dictionary) -> void: notices.append(event)
func _replica_event(event: Dictionary) -> void: replica_events.append(event)

func _count(kind: String) -> int:
	return notices.filter(func(e: Dictionary)->bool: return str(e.type)==kind).size()

func _rotations(sk: Skeleton3D) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for name: String in ["Vane.L","Vane.R"]:
		var joint := sk.find_bone(name)
		var rest := sk.get_bone_rest(joint).basis.orthonormalized().get_rotation_quaternion()
		out.append(rad_to_deg(rest.angle_to(sk.get_bone_pose_rotation(joint))))
	return out

func _joint(sk: Skeleton3D, key: String) -> Vector3:
	sk.force_update_all_bone_transforms()
	return sk.get_bone_global_pose(sk.find_bone(key)).origin

func _new_owner(stage: int) -> Actor:
	var actor := Actor.new()
	actor.configure({"id":210+stage,"kind":"dragon_slayer","wave":25,"pos":Vector3.ZERO},_targets,_apply_hit)
	root.add_child(actor)
	actor.boss_phase = stage
	actor._cast_number = stage-1
	actor.enemy_event.connect(_record)
	return actor

func _stage(stage: int) -> Dictionary:
	received.clear(); notices.clear(); replica_events.clear()
	var host := _new_owner(stage)
	var skin: Rig = host._skin as Rig
	var player: AnimationPlayer = skin._outsourced
	var sk := skin.find_child("Skeleton3D",true,false) as Skeleton3D
	if sk == null:
		var list := skin.find_children("*","Skeleton3D",true,false)
		sk = list[0] as Skeleton3D if list.size()==1 else null
	_check(player!=null and sk!=null and skin._rig_scene!=null and skin._rig_scene.resource_path.ends_with("/dragon_slayer.glb"),
		"strict: ship and instantiate the original stage rig, not a generic generated body")
	if player==null or sk==null:
		host.free()
		return {}
	_check(sk.get_bone_count()==25 and sk.find_bone("Vane.L")>=0 and sk.find_bone("Vane.R")>=0,
		"both visible panel hinges belong to the one real deform skeleton")
	var pieces:=skin.find_children("*","MeshInstance3D",true,false)
	var mesh: Mesh = (pieces[0] as MeshInstance3D).mesh if pieces.size()==1 else null
	_check(mesh!=null and mesh.get_surface_count()==2 and skin._vanes!=null,
		"the armor, dial and feather panels stay one posed mesh with two surfaces")
	var unique_models := host.find_children("*","Skeleton3D",true,false).size()
	for i in 12: host._present(.04,0.0)
	var vane := _rotations(sk)
	_check((stage==1 and maxf(vane[0],vane[1])<.2) or (stage==2 and vane[0]>47 and vane[0]<51 and vane[1]<6.0)
		or (stage==3 and minf(vane[0],vane[1])>63 and maxf(vane[0],vane[1])<67),
		"each phase has a different persistent shoulder silhouette before an attack")
	host._begin_cast(TARGET)
	var length := float(host._intent.duration)
	var rate := float(host._profile.windup)
	_check(is_equal_approx(length,rate) and is_equal_approx(rate,1.29) and _count("attack_warning")==1,
		"original host windup and one warning event, without a new VFX path")
	var marker_mesh: Mesh
	while host._intent_time > length*.245:
		host.step_host(minf(.1,host._intent_time-length*.24))
	var fraction := 1.0 - host._intent_time/length
	var warm := _joint(sk,"Hand.R")
	marker_mesh = host._marker.mesh
	_check(host._marker.visible and marker_mesh!=null and player.assigned_animation==CLIPS[stage-1]
		and absf(player.current_animation_position-fraction*CONTACT)<.012 and received.is_empty(),
		"pre-contact hand follows this phase's sampled windup, with live floor geometry and no damage")
	var guest := Actor.new()
	guest.apply_snapshot(host.snapshot())
	root.add_child(guest)
	guest.set_process(false)
	guest.enemy_event.connect(_replica_event)
	guest.apply_snapshot(host.snapshot())
	guest.set_replica_hold(true)
	var gp: AnimationPlayer = guest._skin._outsourced
	var gr := guest._skin as Rig
	var gs := gr._vanes._skeleton
	_check(gp!=null and gp.assigned_animation==CLIPS[stage-1] and gp.current_animation_position>0.0 and guest._marker.visible,
		"newly mounted replica can paint the authentic frozen incoming pose")
	var pause_time := gp.current_animation_position
	var pause_right := _joint(gs,"Hand.R")
	for i in 5: guest._process(.14)
	_check(is_equal_approx(pause_time,gp.current_animation_position) and pause_right.is_equal_approx(_joint(gs,"Hand.R")),
		"held ghost neither spends the windup nor advances the hands")
	guest.set_replica_hold(false)
	var waiting := host._intent_time
	while host._intent_time > minf(.075,waiting*.48):
		host.step_host(minf(.09,host._intent_time-.055))
	_check(received.is_empty() and _count("enemy_attack")==0 and host._marker.mesh==marker_mesh,
		"approaching contact neither deals the hit early nor recreates the floor marker")
	var damage_expected := float(host._intent.damage)
	host.step_host(.12)
	var result := host.snapshot()
	var hit := _joint(sk,"Hand.R")
	_check(host._intent.is_empty() and not host._marker.visible and _count("enemy_attack")==1
		and _count("terrain_impact")==1 and received.size()==1 and int(received[0].seat)==0
		and is_equal_approx(float(received[0].damage),damage_expected),
		"exactly one original host hit, terrain contact and release across the impact")
	_check(player.assigned_animation==CLIPS[stage-1] and absf(player.current_animation_position-CONTACT)<.012
		and hit.distance_to(warm)>.21,"a coarse host step still lands on this phase's authored contact")
	guest.apply_snapshot(result)
	guest._process(0.0)
	_check(not guest._marker.visible and absf(gp.current_animation_position-CONTACT)<.012,
		"replica only lands the authored contact after the host confirms it")
	guest.apply_snapshot(result)
	guest._process(.06)
	host.step_host(.06)
	_check(player.assigned_animation==CLIPS[stage-1] and gp.assigned_animation==CLIPS[stage-1]
		and player.current_animation_position>CONTACT+.04 and gp.current_animation_position>CONTACT+.04
		and received.size()==1 and replica_events.is_empty(),"duplicate terminal snapshot continues recovery without a second impact or warning")
	host._present(.14,0.0)
	_check(_joint(sk,"Hand.R").distance_to(hit)>.15 and player.current_animation_position>CONTACT+.18,
		"the named active pose has a distinct recoil inside the existing 0.27s visual recovery")
	for i in 8: host._present(.06,0.0)
	_check(player.assigned_animation!=CLIPS[stage-1] and host.find_children("*","Skeleton3D",true,false).size()==unique_models
		and _count("attack_warning")==1 and _count("enemy_attack")==1,"recover once into the ordinary stance; no cloned costume, collider, particles or events")
	guest.free();host.free()
	return {"warm":warm,"hit":hit,"vanes":vane}

func _form_changes() -> void:
	notices.clear(); received.clear(); replica_events.clear()
	var host := _new_owner(1)
	host._present(.05,0.0)
	var main: AnimationPlayer = host._skin._outsourced
	if main==null:
		host.free()
		return
	var before := host.hp
	host.receive_hit(before*.40,Vector3.BACK,0,0,"")
	host._present(.04,0.0)
	_check(host.boss_phase==2 and main.assigned_animation==&"open_single"
		and _count("enemy_phase")==1 and received.is_empty() and not host._marker.visible,
		"first real health threshold unfolds the single panel; the gesture is not another hit or floor warning")
	var sample := main.current_animation_position
	host._present(0.0,0.0)
	_check(is_equal_approx(sample,main.current_animation_position),"a held transition retains its frame")
	host._present(.05,0.0)
	_check(main.current_animation_position>sample+.03 and _count("enemy_phase")==1,"successive presentations continue rather than replay the shift")
	# Joining an already-unfolded stage never plays its introduction from scratch.
	var guest:=Actor.new()
	guest.apply_snapshot(host.snapshot())
	root.add_child(guest)
	guest.set_process(false)
	guest._process(.05)
	var gp: AnimationPlayer = guest._skin._outsourced
	_check(gp!=null and gp.assigned_animation!=&"open_single" and guest._skin._vanes._phase==2,
		"first replica snapshot receives the current open silhouette without an obsolete flourish")
	guest.set_replica_hold(true)
	for i in 10: host.step_host(.1)
	_check(main.assigned_animation!=&"open_single" and is_zero_approx(host._phase_guard),
		"temporal gesture finishes before the existing stage guard")
	host.receive_hit(host.max_hp*.50,Vector3.BACK,0,0,"")
	host._present(.04,0.0)
	_check(host.boss_phase==3 and main.assigned_animation==&"open_double" and _count("enemy_phase")==2,
		"the final real threshold opens both panels using its own performance")
	guest.apply_snapshot(host.snapshot())
	_check(gp.assigned_animation!=&"open_double" and guest._skin._vanes._phase==3,
		"an authoritative phase correction while frozen updates armor without spending an unobserved intro")
	host._begin_cast(TARGET)
	host.step_host(.1)
	_check(main.assigned_animation==CLIPS[2] and host._skin._animator._stage_left==0.0
		and host._marker.visible and _count("attack_warning")==1 and _count("enemy_attack")==0,
		"an actual attack preempts the non-authoritative stage gesture immediately")
	host.free();guest.free()

func _run() -> void:
	_form_changes()
	var poses: Array[Dictionary] = []
	for stage in range(1,4): poses.append(_stage(stage))
	if poses.all(func(p: Dictionary)->bool: return p.has("warm")):
		_check(Vector3(poses[2].warm).y>Vector3(poses[1].warm).y+.45
			and Vector3(poses[2].hit).y<Vector3(poses[2].warm).y-.45,
			"phase-three high gather and downward beat cannot be confused with the low crosswind")
		_check(Vector3(poses[0].hit).distance_to(Vector3(poses[1].hit))>.28
			and Vector3(poses[0].hit).distance_to(Vector3(poses[2].hit))>.24,
			"all three hands finish at genuinely different contacts, not merely three clip names")
	print("Sky vanguard: %d/%d; three authoritative warnings, hits, phase silhouettes, held replica, authored contact and recovery." % [ok_count-bad,ok_count])
	quit(0 if bad==0 else 1)
