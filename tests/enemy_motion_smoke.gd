extends SceneTree
## Contact and readable travel without changing gameplay, including a stalled guest clock.
const Actor = preload("res://enemies/enemy_agent.gd")
const Rig = preload("res://enemies/enemy_visual.gd")
const Catalog = preload("res://enemies/enemy_catalog.gd")
const Attack = preload("res://enemies/attack_pattern.gd")
var checks := 0
var fails := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(why)

func _rig(kind: String) -> Node3D:
	var render := Rig.new()
	root.add_child(render)
	render.build(kind, Catalog.get_profile(kind), false, false)
	return render

func _run() -> void:
	var runner = _rig("berserker")
	var old_cycle: float = float(Catalog.get_profile("berserker").height) * 0.31
	var travel: float = 0.0
	var steps := 0
	var crossings := 0
	var previous := 0.0
	while travel < 8.0:
		runner.pose(1.0/60, 4.0/60, 0, 1, 0, false, false)
		travel += 4.0/60
		var leg: float = runner._legs[0].rotation.x
		if steps > 0 and leg > 0 and previous <= 0:
			crossings += 1
		previous = leg
		steps += 1
	_check(crossings >= 3 and crossings <= 4 and crossings < 0.50 * travel / old_cycle, "humanoid covers eight metres in roughly four strides instead of thirteen")
	var stopped: float = runner._motion
	for _i in 60:
		runner.pose(1.0/60, 0.0, 0, 1, 0, false, false)
	_check(is_equal_approx(runner._motion, stopped) and absf(runner._legs[0].rotation.x) < 0.002, "idle cannot generate foot travel")
	runner.free()

	var horse = _rig("rider")
	var tip: Node3D = horse.find_child("LanceTip", true, false)
	for _i in 30:
		horse.pose(1.0/60, 4.0/60, 0, 1, 0, false, false)
	_check(horse._legs.size() == 4 and absf(horse._legs[0].rotation.x - horse._legs[2].rotation.x) > 0.025, "lead hooves land apart instead of mirror-locking")
	var carried: Vector3 = tip.global_transform.basis.y
	horse.pose(0.06, 0.0, 0.95, 1, 0, false, false, true)
	_check(tip.global_transform.basis.y.z > 0.85 and carried.y - tip.global_transform.basis.y.y > 0.32, "charge visibly lowers the carried lance into its forward lane")
	horse.free()

	for kind: String in ["fire_mage", "frost_mage", "healer", "engineer", "banner"]:
		var person = _rig(kind)
		var held: Node3D = person._held_prop
		var before: Vector3 = held.global_position
		person.pose(0.10, 0.0, 0.88, 1, 0, false, false, true)
		var raised: Vector3 = held.global_position
		_check(raised.y > before.y + 0.16 and held.global_transform.basis.y.y > 0.83, kind + " raises its focus and keeps the silhouette upright")
		var arm_angle: Vector3 = person._arms[1].rotation
		person.pose(0.14, 0.0, 0.88, 1, 0, false, false, true)
		_check(arm_angle.is_equal_approx(person._arms[1].rotation), kind + " waiting on the same host windup holds the gesture")
		person.free()

	var siege = _rig("siege")
	var lever: Node3D = siege.find_child("ThrowArm",true,false)
	var cup: Node3D = siege.find_child("SlingCup",true,false)
	_check(cup != null and cup.get_parent() == lever, "sling cup is attached to the moving arm")
	siege.pose(0.08, 0.0, 0.92, 1, 0, false, false, true)
	var loaded_y: float = cup.global_position.y
	siege.pose(0.08, 0.0, 0.0, 1, 0, false, false, false, true)
	_check(cup.global_position.y > loaded_y + 0.50 and siege._body.position == Vector3.ZERO, "cup follows the release arc; wheels stay on the ground")
	for _i in 7:
		siege.pose(0.05, 0.0, 0.0, 1, 0, false, false)
	_check(absf(lever.rotation.x) < 0.001, "no second swing without a second release")
	siege.free()

	var guest := Actor.new()
	var intent := Attack.make("bolt", Vector3.ZERO, Vector3(0,0,4), 0,1,0,0.96,9.0,10.4)
	var pre := {"id":9, "kind":"turret", "pos":Vector3.ZERO, "hp":50.0, "max_hp":57.0, "mode":"windup", "telegraph":intent, "windup":0.03}
	guest.apply_snapshot(pre)
	root.add_child(guest)
	guest.set_process(false)
	guest._process(0.07)
	var carriage: Node3D = guest.find_child("BoltCarriage", true, false)
	var drawn: Vector3 = carriage.position
	_check(guest._marker.visible and guest._skin._recovery == 0.0, "guest does not fire early when a host windup is held")
	guest.apply_snapshot(pre)
	guest._process(0.07)
	_check(carriage.position.is_equal_approx(drawn), "a repeated held snapshot cannot fire twice")
	var post := pre.duplicate(true)
	post["telegraph"] = {}
	post["mode"] = "recover"
	post["windup"] = 0.0
	guest.apply_snapshot(post)
	guest._process(0.02)
	_check(not guest._marker.visible and carriage.position.z < drawn.z - 0.22, "the confirming snapshot clears the footprint and recoils the barrel")
	guest.apply_snapshot(post)
	guest._process(0.12)
	_check(guest._skin._recovery < 0.15, "duplicate resolved snapshots cannot restart recoil")
	guest.apply_snapshot(pre)
	guest._process(0.26)
	_check(not guest._marker.visible and is_zero_approx(guest._skin._recovery), "stale warning expires quietly without fabricating a shot")
	guest.apply_snapshot(pre)
	guest._process(0.01)
	post["boss_phase"] = 2
	guest.apply_snapshot(post)
	guest._process(0.02)
	_check(is_zero_approx(guest._skin._recovery), "phase-canceled cast does not release")
	_check(guest.collision_layer == 0 and not guest.receive_hit(900, Vector3.ZERO, 0, 0), "guest presentation stays nonauthoritative and noncolliding")
	guest.free()
	print("Enemy motion: %d/%d, mounted, foot, caster, engine and confirmed release." % [checks-fails,checks])
	quit(0 if fails == 0 else 1)
