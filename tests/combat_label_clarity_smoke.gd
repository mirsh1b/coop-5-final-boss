extends SceneTree
## Uses the actual Label3D anchors/camera projection, not a screenshot-dependent heuristic.
const FX = preload("res://scripts/combat/combat_fx.gd")
const Warning = preload("res://enemies/enemy_warning.gd")
const GOLD := Color("#ffe492")
const INK := Color("#fff7dc")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _numbers(fx: Node3D) -> Array[Dictionary]:
	return fx.items.filter(func(e: Dictionary) -> bool: return e.kind == "number")

func _glyph_height(view: Camera3D, label: Label3D) -> float:
	var center: Vector3 = label.global_position
	var half: Vector3 = Vector3.UP * float(label.font_size) * label.pixel_size * 0.5
	return absf(view.unproject_position(center + half).y - view.unproject_position(center - half).y)

func _run() -> void:
	for height: int in [680,720]:
		var surface := SubViewport.new()
		surface.own_world_3d = true
		surface.size = Vector2i(roundi(float(height)*16.0/9.0), height)
		surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(surface)
		var view := Camera3D.new()
		view.fov = 65.0
		view.near = 0.2
		surface.add_child(view)
		view.position.y = 2.22
		view.current = true
		var fx := FX.new()
		surface.add_child(fx)
		fx.set_process(false)

		var close := Vector3(0,0,-2)
		var ordinary := Vector3(0,0,-13)
		fx._number(close,33.0,GOLD,true,31)
		fx._number(ordinary,17.0,GOLD,true,32)
		fx._number(ordinary,9.0,INK,false,32)
		fx._number(ordinary,11.0,INK,false,32)
		var near: Label3D = _numbers(fx)[0].node
		var far: Label3D = _numbers(fx)[1].node
		var grade: float = _glyph_height(view,near)
		_check(grade <= 71.0 and grade >= 60.0 and not near.no_depth_test,
			"near critical label remains legible without drawing through figures (%d height)" % height)
		_check(near.font_size==82 and near.modulate.is_equal_approx(GOLD) and is_equal_approx(far.pixel_size,0.009),
			"gold and distant label styling remain exact")
		_check(_numbers(fx).size()==3 and str(_numbers(fx)[2].node.text)=="20" and str(far.text)=="17",
			"same-target ordinary values merge but critical and ordinary stay separate")
		view.position.z = -11.3
		fx._process(1.0/60.0)
		var fitted: float = far.pixel_size
		_check(_glyph_height(view,far)<71.0 and fitted<0.004, "active distant number shrinks when camera is forced close")
		view.position.z = 0.0
		fx._process(1.0/60.0)
		_check(is_equal_approx(far.pixel_size,fitted), "live label does not grow or pump with a retreating view")
		fx.clear()

		var warning := Warning.new()
		surface.add_child(warning)
		warning.update_marker({"shape":"circle","pos":Vector3(1,0,-4),"radius":2.7,"flavor":"ice","support":false},0.68)
		fx._ring(Vector3(0,0,-3),GOLD,4.3,0.68,false)
		fx._fractures(Vector3(0,0,-3),GOLD,4.3,0.71)
		fx._glyph_beacon(Vector3(0,0,-3),GOLD,2.3,0.74)
		var rescue_marker := MeshInstance3D.new()
		rescue_marker.mesh = BoxMesh.new()
		fx.add_child(rescue_marker)
		fx.lifeline = rescue_marker
		var cues: Array[Node3D] = []
		for item: Dictionary in fx.items:
			cues.append(item.node as Node3D)

		for target: int in range(FX.OVERLAY_BUDGET):
			fx._number(Vector3(float(target%4)*0.4,0,-6),21.0,INK,false,target)
		var oldest_normal: Label3D = _numbers(fx)[0].node
		fx._number(Vector3(0,0,-5),12.0,INK,false,55)
		_check(_numbers(fx).size()==FX.OVERLAY_BUDGET and oldest_normal.is_visible_in_tree(),
			"ordinary overflow preserves the current visible labels")
		fx._number(Vector3(0,0,-2),82.0,GOLD,true,100)
		_check(not oldest_normal.is_visible_in_tree() and _numbers(fx)[-1].target==100,
			"new critical replaces the oldest ordinary label immediately")
		for idx: int in range(1,42):
			fx._number(Vector3(0,0,-2),82.0,GOLD,true,100+idx)
		var active: Array[Dictionary] = _numbers(fx)
		_check(active.size()==FX.OVERLAY_BUDGET and active[0].target==125 and active[-1].target==141
			and active.all(func(n: Dictionary) -> bool: return bool(n.critical) and n.node.is_visible_in_tree()),
			"42 critical targets retain exactly newest 17 readable critical labels")
		_check(warning.is_visible_in_tree() and warning.mesh!=null and rescue_marker.is_visible_in_tree()
			and cues.size()==3 and cues.all(func(node: Node3D) -> bool: return node.is_visible_in_tree() and not node.is_queued_for_deletion()),
			"separate floor warning, rescue object, pair pulse, phase fracture and beacon remain present")
		print("LABEL projection %dp: %.1f nominal glyph px at 1.72m, 42 critical targets -> %d active labels" % [height,grade,active.size()])
		surface.queue_free()
		await process_frame
	print("Local damage label clarity %d/%d." % [checks-failures,checks])
	quit(0 if failures == 0 else 1)

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)
