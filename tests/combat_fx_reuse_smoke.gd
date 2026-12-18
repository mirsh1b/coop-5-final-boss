extends SceneTree
## Production batching, with an independent reference to the original spark kinematics.
const FX = preload("res://scripts/combat/combat_fx.gd")
var checks := 0
var failures := 0
var graphical := DisplayServer.get_name() != "headless"

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _ref(at: Vector3, i: int, speed: float) -> Dictionary:
	var theta := i*2.39996 + at.x*0.17
	var s := 0.62+float(i%5)*0.17
	var velocity := Vector3(cos(theta)*speed, 1.7+float(i%4)*0.70, sin(theta)*speed)*s
	return {"origin":at,"axes":Basis.from_euler(Vector3(i*0.71,theta,theta*0.52)),
		"velocity":velocity,"size":s,"life":0.25+0.08*(i%3),"age":0.0}

func _exact(item: Dictionary, expected: Dictionary, fx: FX) -> void:
	var shape := Vector3.ONE*(1.0-float(expected.age)/float(expected.life)*0.8)*float(expected.size)
	var goal := Transform3D((expected.axes as Basis).scaled(shape), expected.origin)
	var bucket = fx._spark_batches.groups[item.tint]
	var matches: bool = (item.glyph as Transform3D).is_equal_approx(goal) and Vector3(item.velocity).is_equal_approx(expected.velocity)
	_check(matches and is_equal_approx(item.life,expected.life) and bucket.members[item.slot] == item,
		"each live spark matches old pose, velocity, lifetime and dense slot")
	_check(bucket.view.custom_aabb.has_point(goal.origin), "actual ballistic center inside advertised render bounds")
	if graphical:
		_check(bucket.mesh.get_instance_transform(item.slot).is_equal_approx(goal), "actual renderer slot matches trajectory")

func _pressure_protection() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.set_process(false)
	var ice := Color("#6dbffd")
	# Production gameplay permits 48 moving shots plus up to 144 scheduled
	# actions; saturate the visual cap with shots and real floor fields.
	for i in 48:
		var orb := MeshInstance3D.new()
		fx.add_child(orb)
		fx._track(orb,1.1,"projectile",{"projectile":i,"velocity":Vector3.RIGHT})
		fx.shots[i] = orb
	for i in 30:
		fx._zone(Vector3(i*.15,0,-1),ice,3.8,.93,"normal")
	var before := fx.items.duplicate()
	_check(before.size()==FX.FX_BUDGET,"fixture fills the production cap without any disposable dust")
	fx._sparks(Vector3.ZERO,Color.RED,23,2.0)
	_check(fx.items==before and fx.shots.size()==48 and fx._spark_batches.groups.is_empty(),
		"cheap puffs no longer knock the oldest live shot out of an already crowded fight")
	fx._number(Vector3.ZERO,4.0,ice,false,103)
	_check(fx.items==before,"outgoing chip receipt cannot dispose of a travelling projectile or scheduled field")
	fx._ring(Vector3.FORWARD,Color.RED,2.5,.75,true)
	_check(fx.items.size()==FX.FX_BUDGET and fx.shots.size()==48 and fx.items[-1].kind=="warning"
		and fx.items.filter(func(f:Dictionary)->bool: return f.kind=="field").size()==30
		and fx.items.filter(func(f:Dictionary)->bool: return f.kind=="field_ornament").size()==29,
		"a new scheduled warning displaces field trim, not a live attack or its filled geometry")
	fx.clear()
	for i in FX.OVERLAY_BUDGET:
		fx._number(Vector3.ZERO,i+1.0,Color.WHITE,false,i)
	fx._number(Vector3.ZERO,7.0,Color.ORANGE,false,-9,false,true)
	fx._number(Vector3.ZERO,5.0,Color.LIGHT_GREEN,false,-11,true)
	for i in 50:
		fx._number(Vector3.ZERO,float(i+1),Color.GOLD,true,100+i)
	var signed_rows := fx.items.filter(func(n:Dictionary)->bool: return bool(n.get("personal",false)))
	_check(fx.items.size()==FX.OVERLAY_BUDGET and signed_rows.size()==2
		and signed_rows[0].node.text=="−7" and signed_rows[1].node.text=="+5"
		and signed_rows[0].node.is_visible_in_tree() and signed_rows[1].node.is_visible_in_tree(),
		"own damage and healing remain legible through fifty outgoing critical numbers, still at the 17-label cap")
	fx.free()

func _run() -> void:
	_pressure_protection()
	var fx := FX.new()
	root.add_child(fx)
	fx.set_process(false)
	var flame := Color("#ff873c")
	var ice := Color("#6dbffd")
	var at := Vector3(-2,1.7,5.1)
	fx._sparks(at,flame,24,3.4)
	var group = fx._spark_batches.groups[flame]
	_check(group.view.is_visible_in_tree() and group.mesh.visible_instance_count==24 and group.members.size()==24
		and fx.get_child_count()==1 and group.mesh.mesh.size.is_equal_approx(Vector3(.10,.22,.11)), "24 original-size live particles share one render instance")
	var first_material: StandardMaterial3D = group.view.material_override
	_check(first_material.albedo_color.is_equal_approx(Color(flame,.93)) and first_material.render_priority<0, "original pigment and opacity, drawn beneath danger rims")
	var refs: Array[Dictionary] = []
	for i in 24:
		var record := _ref(at,i,3.4)
		refs.append(record)
		_exact(fx.items[i],record,fx)
	for dt: float in [0.062,0.038,0.031,0.023]:
		fx._process(dt)
		for i in 24:
			var r := refs[i]
			r.origin += Vector3(r.velocity)*dt
			r.velocity += Vector3.DOWN*11.0*dt
			r.age += dt
			_exact(fx.items[i],r,fx)
	fx._process(.27)
	_check(fx.items.is_empty() and group.members.is_empty() and not group.view.visible and group.mesh.visible_instance_count==0, "empty batch has zero active render instances")

	var other := Vector3(4.2,0.8,-2.6)
	fx._sparks(other,ice,6,2.1)
	var cold = fx._spark_batches.groups[ice]
	_check(cold.view!=group.view and cold.mesh.mesh==group.mesh.mesh and cold.view.material_override!=first_material, "both palettes share one box but never one mutable fade material")
	fx.reduced_motion = true
	fx._sparks(other,flame,13,2.1)
	_check(fx.items.size()==12 and group.members.size()==6 and group.view.visible and group.view.material_override==first_material,
		"low-motion burst count and reused render instance/material are correct")
	fx.clear()
	_check(fx.items.is_empty() and cold.mesh.visible_instance_count==0 and group.mesh.visible_instance_count==0, "clear retires each occupied slot")
	fx.reduced_motion = false

	fx._ring(Vector3(2,0,3),Color("#ef8dcc"),4.4,.78,true)
	fx._ring(Vector3.ZERO,Color("#ffdc83"),5,.63,false)
	fx._fractures(Vector3.ZERO,Color("#ffdc83"),5.2,.74)
	fx._glyph_beacon(Vector3.ZERO,Color("#75ffd2"),2.1,.95)
	var protected: Array[Node3D] = []
	for item in fx.items:
		protected.append(item.node)
	for n in 14:
		fx._sparks(Vector3(n*.6,1.8,3.1),flame if n%2==0 else ice,20,2.8)
	fx._process(.035)
	_check(fx.items.size()==FX.FX_BUDGET and group.members.size()+cold.members.size()==104, "same 108 individual FX budget, exactly 104 spark slots")
	_check(protected.all(func(n: Node3D)->bool: return n.is_visible_in_tree() and not n.is_queued_for_deletion()), "important warning, ring, fracture and beacon survived saturation")
	var valid := true
	for bucket in [group,cold]:
		for i in bucket.members.size():
			var live: Dictionary = bucket.members[i]
			valid = valid and live.slot==i and fx.items.has(live) and bucket.mesh.visible_instance_count==bucket.members.size()
			if graphical:
				valid = valid and bucket.mesh.get_instance_transform(i).is_equal_approx(live.glyph)
	_check(valid, "eviction swap-removes holes and keeps every surviving transform in the correct tint")
	_check(group.view.visible and cold.view.visible and fx._spark_batches.groups.size()==2, "104 overlapping sparks now submit two visible pigment batches instead of 104 render objects")
	fx.clear()
	await process_frame
	await process_frame
	_check(fx.get_child_count()==2 and not group.view.visible and not cold.view.visible, "only inactive pigment renderers survive cleanup")
	for i in 60:
		fx._sparks(Vector3.ZERO,Color.from_hsv(i/60.0,.8,.9),1,3.4)
		fx.clear()
	await process_frame
	await process_frame
	_check(fx._spark_palette.size()==FX.SPARK_PALETTE_LIMIT and fx._spark_batches.groups.size()==FX.SPARK_PALETTE_LIMIT and fx.get_child_count()==FX.SPARK_PALETTE_LIMIT,
		"uncached test pigments release their MultiMesh; permanent color, node and material counts are bounded")
	print("FX batching: %d/%d; 104 mixed live sparks, 2 visible render objects, old trajectories and budgets. GPU-slot checks: %s." % [checks-failures,checks,graphical])
	fx.free()
	quit(1 if failures else 0)
