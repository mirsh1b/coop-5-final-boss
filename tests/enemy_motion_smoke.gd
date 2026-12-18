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

func _check_shared_primitives() -> void:
	var first = _rig("fallback_for_test")
	var other = _rig("fallback_for_test")
	var a := first.find_children("*", "MeshInstance3D", true, false) as Array
	var b := other.find_children("*", "MeshInstance3D", true, false) as Array
	var same_geometry: bool = a.size() == b.size() and a.size() >= 10
	for i in mini(a.size(), b.size()):
		same_geometry = same_geometry and a[i] != b[i] and a[i].mesh == b[i].mesh
	_check(same_geometry, "fallback actors own their transforms but share immutable boxes and frustums")
	var ordinary: MeshInstance3D = first._point(Vector3.ZERO, .123, .456, Color.WHITE, first, false, 5)
	var spoke: MeshInstance3D = first._point(Vector3.ZERO, .123, .456, Color.WHITE, first, false, 5, true)
	_check(ordinary.mesh != spoke.mesh and ordinary.mesh.top_radius > 0 and spoke.mesh.top_radius == 0,
		"a spear point cannot deform a cylinder of the same dimensions")
	var held: WeakRef = weakref(a[0].mesh)
	first.free()
	_check(held.get_ref() != null, "last living sibling retains primitive geometry")
	other.free()
	_check(held.get_ref() == null, "empty waves release shared primitive geometry")

func _run() -> void:
	_check_shared_primitives()
	# Siege crews are eligible for both elite and gold wave variants.
	var engine = Rig.new()
	root.add_child(engine)
	for status: String in ["elite", "gold", "ordinary"]:
		engine.build("siege", Catalog.get_profile("siege"), status == "elite", status == "gold")
		var elite_visible: bool = engine.find_child("EliteBadge", true, false) != null
		var gold_visible: bool = engine.find_child("GoldBadge", true, false) != null
		_check(elite_visible == (status == "elite") and gold_visible == (status == "gold"), "siege rank remains visible: " + status)
	engine.free()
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
	if ResourceLoader.exists(Rig.CAVALRY_ART) or "--require-imported" in OS.get_cmdline_user_args():
		var shell := horse.find_child("HorseShell", true, false) as MeshInstance3D
		_check(shell != null and shell.mesh.get_surface_count() == 1, "authored warhorse uses a single painted body surface")
		_check(horse._legs.all(func(leg: Node3D) -> bool: return leg is MeshInstance3D and (leg as MeshInstance3D).mesh.get_surface_count() == 1), "authored hoof pivots use four separate single surfaces")
		if shell != null:
			var dyes: PackedColorArray = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			_check(dyes.size() > 0 and shell.get_aabb().size.z > 1.9 and shell.get_aabb().size.y > 1.2, "mane, muzzle, tack and seated boots import with vertex paint and a long silhouette")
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
		if person._outsourced != null:
			person.pose(0.10, 0.0, 0.80, 1, 0.0, false, false, true)
			_check(person._outsourced.current_animation == &"cast", kind + " uses its authored casting performance when art ships")
			person.free()
			continue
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
	# On the second identical host cast clock, lock the visual sampling
	# instead of endlessly anticipating a few frames then rewinding.
	var held := pre.duplicate(true)
	held["windup"] = 0.53
	guest.apply_snapshot(held)
	guest._process(0.06)
	guest.apply_snapshot(held)
	guest._process(0.06)
	var locked: float = guest._intent_time
	var held_carriage := carriage.transform
	guest._process(0.07)
	_check(is_equal_approx(locked, 0.53) and is_equal_approx(guest._intent_time, locked) and held_carriage.is_equal_approx(carriage.transform), "the same authoritative windup across packets freezes the pose between them")
	held["windup"] = 0.43
	guest.apply_snapshot(held)
	guest._process(0.04)
	_check(guest._intent_time < 0.41 and guest._skin._recovery == 0.0, "fresh advancing host clock resumes animation without a premature release")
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
