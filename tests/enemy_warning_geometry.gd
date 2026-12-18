extends SceneTree
const Attack = preload("res://enemies/attack_pattern.gd")
const Draw = preload("res://enemies/warning_geometry.gd")
const Ward = preload("res://enemies/enemy_ward.gd")
const FX = preload("res://scripts/combat/combat_fx.gd")
const WaveCue = preload("res://scripts/wave_cues.gd")
const Marker = preload("res://enemies/enemy_warning.gd")
const Catalog = preload("res://enemies/enemy_catalog.gd")
var _checks := 0
var _fails := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error(reason)


func _run() -> void:
	var circle := Attack.make("fire", Vector3.ZERO, Vector3.ZERO, 0, 1, 0, 1.2, 12, 14)
	var cone := Attack.make("sweep", Vector3(1, 0, 2), Vector3(-5, 0, 1), 0, 1, 0, 0.84, 10, 3.1)
	var line := Attack.make("bolt", Vector3(-2, 0, -1), Vector3(4, 0, 9), 0, 1, 0, 0.72, 11, 9.1)
	var charge := Attack.make("charge", Vector3(16, 0, -15), Vector3(21, 0, -21), 0, 2, 0, 0.8, 12, 9.0)
	var wide := Attack.make("king", Vector3(8, 0, -14), Vector3(-9, 0, 7), 2, 3, 0, 1.4, 50, 14)
	var aid := Attack.make("heal", Vector3.ZERO, Vector3(-4, 0, 2), 0, 1, 0, 1.0, 0, 6, true)
	var blueprint := Attack.construction(Vector3(3, 0, 3), Vector3(5, 0, 5))
	var degenerate := line.duplicate(true)
	degenerate["end"] = degenerate["pos"]
	for intent: Dictionary in [circle, cone, line, charge, wide, aid, blueprint, degenerate]:
		_check_footprint(intent)

	var blast := Draw.build(circle)
	var sweep := Draw.build(cone)
	var straight := Draw.build(line)
	var grace := Draw.build(aid)
	var gear := Draw.build(blueprint)
	_check((blast["guides"] as PackedVector3Array).size() == 12, "circle has four inward direction-free ticks")
	_check((sweep["guides"] as PackedVector3Array).size() == 9, "cone shows three fan-direction arrows")
	_check((straight["guides"] as PackedVector3Array).size() == 21, "line has in-axis arrows and two stopped ends")
	_check((grace["rim"] as PackedVector3Array).size() < (blast["rim"] as PackedVector3Array).size(), "support perimeter is visibly dashed")
	_check((grace["guides"] as PackedVector3Array).size() == 12 and (gear["guides"] as PackedVector3Array).size() == 24,
		"support center plus and harmless engineering diamond remain distinct")
	_check_caps(line, straight["fill"])
	_check_projection(circle, blast["rim"])
	_check_cache(cone)
	_check_overlap_layers(cone, aid)
	_check_lingering_layers(circle, aid)
	_check_full_catalog()
	print("Telegraph geometry: %d checks, %d failures" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _check_footprint(intent: Dictionary) -> void:
	var snapshot := intent.duplicate(true)
	var draw := Draw.build(intent)
	var key := str(intent["flavor"]) + " " + str(intent["shape"])
	_check(intent == snapshot, key + " read-only: no change to combat footprint or damage")
	var count: int = 0
	for part in ["fill", "rim", "guides"]:
		var data: PackedVector3Array = draw[part]
		_check(data.size() > 0 and data.size() % 3 == 0, key + " closed triangle batches in layer " + part)
		var outside := 0
		for p in data:
			if not p.is_finite() or p.y < 0.044 or p.y > 0.064 or not Attack.contains(intent, p, 0.002):
				outside += 1
		_check(outside == 0, "%s: %d triangles vertices outside the actual nominal warning (%s)" % [key, outside, part])
		count += data.size()
	_check(count <= 350, key + " uses the same two surfaces with bounded vertex count")


func _check_caps(line: Dictionary, fill: PackedVector3Array) -> void:
	var from: Vector3 = line["pos"]
	var to: Vector3 = line["end"]
	var unit: Vector3 = (to - from).normalized()
	var extent: float = float(line["width"])
	var first := INF
	var last := -INF
	for vi in fill:
		var distance: float = (vi - from).dot(unit)
		first = minf(first, distance)
		last = maxf(last, distance)
	_check(is_equal_approx(first, -extent) and is_equal_approx(last, from.distance_to(to) + extent),
		"line renders the exact centerline and both existing round hit-area caps")


func _check_projection(circle: Dictionary, rim: PackedVector3Array) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(680, 440)
	root.add_child(viewport)
	var cam := Camera3D.new()
	cam.fov = 65.0
	viewport.add_child(cam)
	cam.position = Vector3(0, 24, 35)
	cam.look_at(Vector3.ZERO)
	var r: float = float(circle["radius"])
	var inner := r
	for vi in rim:
		inner = minf(inner, Vector2(vi.x, vi.z).length())
	var outside: Vector2 = cam.unproject_position(Vector3(r, 0.056, 0))
	var previous_px: float = outside.distance_to(cam.unproject_position(Vector3(r - 0.15, 0.056, 0)))
	var now_px: float = outside.distance_to(cam.unproject_position(Vector3(inner, 0.056, 0)))
	_check(now_px > previous_px * 1.71 and now_px > 1.6, "wider inner circle projects more pixels at a tall 680x440 camera")
	print("Sample tall projected circle edge: previous %.2f px, current %.2f px" % [previous_px, now_px])
	viewport.queue_free()


func _check_cache(cone: Dictionary) -> void:
	var warning := Marker.new()
	root.add_child(warning)
	warning.update_marker(cone, 0.1)
	var first: Mesh = warning.mesh
	warning.update_marker(cone, 0.85)
	_check(first != null and warning.mesh == first and first.get_surface_count() == 2, "changing time/opacity does not rebuild or add draw surfaces")
	var turned := cone.duplicate(true)
	turned["forward"] = -Vector3(cone["forward"])
	warning.update_marker(turned, 0.93)
	_check(warning.mesh != first, "same center and angle but new direction invalidates the drawing cache")
	var second := warning.mesh
	turned["damage"] = 801.0
	warning.update_marker(turned, 0.99)
	_check(warning.mesh == second, "nonvisual payload change does not rebuild geometry")
	turned["angle"] = 0.5 * float(turned["angle"])
	warning.update_marker(turned, 0.99)
	_check(warning.mesh != second, "in-place footprint edits invalidate the cached geometry")
	warning.queue_free()



func _check_overlap_layers(harm: Dictionary, aid: Dictionary) -> void:
	var danger := Marker.new()
	var support := Marker.new()
	root.add_child(danger)
	root.add_child(support)
	danger.update_marker(harm, 0.94)
	support.update_marker(aid, 0.94)
	_check(danger.mesh.get_surface_count() == 2 and support.mesh.get_surface_count() == 2, "dense warnings still cost just a fill and a rim")
	_check(danger._fill.render_priority == support._fill.render_priority and support._fill.render_priority < support._edge.render_priority and support._edge.render_priority < danger._edge.render_priority, "all fills render behind the helpful mark; danger borders cannot be painted over by helpful fills/rims")
	_check(not danger._edge.no_depth_test and not support._edge.no_depth_test and danger._edge.render_priority == 0, "opaque actors and walls still occlude floor cues; the original default danger layer remains")
	var colors: PackedColorArray = danger.mesh.surface_get_arrays(1)[Mesh.ARRAY_COLOR]
	_check(colors.size() > 0 and colors[-1].get_luminance() - colors[0].get_luminance() > 0.16, "guides use a separate light value on the original rim surface")
	danger.free()
	support.free()


func _check_lingering_layers(strike: Dictionary, order: Dictionary) -> void:
	var danger := Marker.new()
	var aid := Marker.new()
	root.add_child(danger)
	root.add_child(aid)
	danger.update_marker(strike,.98)
	aid.update_marker(order,.97)
	var ward := Ward.new()
	root.add_child(ward)
	ward.update_ward(Vector3.ZERO,5.4,2.0)
	var fx:=FX.new()
	root.add_child(fx)
	fx.set_process(false)
	fx._zone(Vector3.ZERO,Color("#9beccd"),4.5,1.2,"tornado")
	fx._fractures(Vector3.ZERO,Color("#fc984e"),5.9,1.0)
	fx._ring(Vector3.ZERO,Color("#ffe28d"),5.3,1.1,false)
	var safe_priority: int = aid._edge.render_priority
	var effect_layers_ok := fx.items.size()==5
	for part: Dictionary in fx.items:
		var surf: StandardMaterial3D = part.material
		effect_layers_ok = effect_layers_ok and surf.render_priority < danger._fill.render_priority and not surf.no_depth_test
	_check(effect_layers_ok, "actual persistent player rings, field ornaments, cone and cracks are drawn before hostile intent fills")
	_check(ward.visible and ward._shell.render_priority < danger._fill.render_priority and ward._rim.render_priority > danger._fill.render_priority
		and ward._rim.render_priority < safe_priority and not ward._rim.no_depth_test and not ward._shell.no_depth_test,
		"a real persistent golden ward cannot cover either an active hostile rim or support order")
	var doors:=WaveCue.new()
	root.add_child(doors)
	doors.display({"type":"spawn_warning","positions":[Vector3.ZERO],"duration":1.0})
	var rim := doors.get_child(0) as MeshInstance3D
	var surface := rim.material_override as StandardMaterial3D
	_check(surface.render_priority>safe_priority and surface.render_priority<danger._edge.render_priority and not surface.no_depth_test,
		"a gate marker remains visible below immediate danger and above persistent floor marks")
	doors.free()
	fx.free()
	ward.free()
	aid.free()
	danger.free()


func _check_full_catalog() -> void:
	var checked: int = 0
	var wrong: Array[String] = []
	for kind: String in Catalog.TYPES:
		var profile: Dictionary = Catalog.get_profile(kind)
		var slots: Array[int] = [0]
		if kind == "twins":
			slots = [0, 1]
		elif kind == "general":
			slots = [1, 2, 3, 4]
		for slot: int in slots:
			for phase in range(1, 4):
				for step in 4:
					for support: bool in [false, true]:
						for style in 2:
							var origin := Vector3.ZERO if style == 0 else Vector3(0, 0, 30.1)
							var target := Vector3(7, 0, 3) if style == 0 else Vector3(0, 0, 35.3)
							var intent := Attack.make(str(profile["skill"]), origin, target, step, phase,
								slot, float(profile["windup"]), float(profile["damage"]), float(profile["reach"]), support)
							var triangles: Dictionary = Draw.build(intent)
							var acceptable := true
							for key in ["fill", "rim", "guides"]:
								var vertices: PackedVector3Array = triangles[key]
								if vertices.is_empty():
									acceptable = false
								for point in vertices:
									if not point.is_finite() or not Attack.contains(intent, point, 0.002):
										acceptable = false
										break
							if not acceptable:
								wrong.append("%s p%d slot%d step%d at edge %s" % [kind, phase, slot, step, bool(style)])
							checked += 1
	_check(wrong.is_empty() and checked >= 1150, "all authored skill/phase/support draws remain inside nominal damage (including clamped world-edge attacks)")
	if not wrong.is_empty():
		print("first invalid footprint samples: ", wrong.slice(0, 8))
	print("Tested ", checked, " catalog geometries")
