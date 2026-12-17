extends SceneTree
## Directly exercises the actual cosmetic geometry and lifetime paths in native headless Godot.
const FX = preload("res://scripts/combat/combat_fx.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.set_process(false)
	var flame := Color("#ff873c")
	var ice := Color("#6dbffd")
	var initial := Vector3(-2, 1.7, 5.1)
	fx._sparks(initial, flame, 6, 3.4)
	var original: Array[MeshInstance3D] = []
	var spark_mesh: Mesh
	var spark_color: StandardMaterial3D
	for i: int in range(fx.items.size()):
		var piece: Dictionary = fx.items[i]
		var node: MeshInstance3D = piece.node
		original.append(node)
		var theta: float = i * 2.39996 + initial.x * 0.17
		var size: float = 0.62 + float(i % 5) * 0.17
		var velocity := Vector3(cos(theta) * 3.4, 1.7 + float(i % 4) * 0.70, sin(theta) * 3.4)
		_check(node.is_visible_in_tree() and node.position.is_equal_approx(initial)
			and node.rotation.is_equal_approx(Vector3(i * 0.71, theta, theta * 0.52))
			and node.scale.is_equal_approx(Vector3.ONE * size), "initial pose of spark %d" % i)
		_check(Vector3(piece.velocity).is_equal_approx(velocity * size) and is_equal_approx(float(piece.life), 0.25 + 0.08 * (i % 3)),
			"original travel/lifetime of spark %d" % i)
		if i == 0:
			spark_mesh = node.mesh
			spark_color = node.material_override as StandardMaterial3D
		_check(spark_mesh == node.mesh and spark_color == node.material_override, "spark %d shares immutable geometry/material" % i)
	_check(original.size() == 6 and (spark_mesh as BoxMesh).size.is_equal_approx(Vector3(0.10, 0.22, 0.11)),
		"original visual element shape and visible count")
	var before: Vector3 = fx.items[0].velocity
	fx._process(0.085)
	_check(original[0].position.is_equal_approx(initial + before * 0.085), "same world-space movement of live spark")
	fx._process(0.46)
	_check(fx.items.is_empty() and fx._idle_sparks.size() == 6, "all expired particles are parked")
	_check(original.all(func(node: MeshInstance3D) -> bool: return not node.is_visible_in_tree()), "parked particles never render")

	var other := Vector3(4.2, .8, -2.6)
	fx._sparks(other, ice, 6, 2.1)
	_check(fx.items.size() == 6 and fx._idle_sparks.is_empty(), "next burst reuses the expired nodes")
	for i: int in range(fx.items.size()):
		var piece: Dictionary = fx.items[i]
		var node: MeshInstance3D = piece.node
		var optical: StandardMaterial3D = node.material_override as StandardMaterial3D
		_check(original.has(node) and node.position.is_equal_approx(other) and float(piece.age) == 0.0 and node.is_visible_in_tree(),
			"reused spark %d resets position, age and visibility" % i)
		_check(node.mesh == spark_mesh and optical != spark_color and optical.albedo_color.is_equal_approx(Color(ice, 0.93)),
			"reused spark %d gets the new tint" % i)
	fx.reduced_motion = true
	fx._sparks(other, flame, 13, 2.1)
	_check(fx.items.size() == 12, "reduced-motion effect still uses the original count rule")
	var resumed: MeshInstance3D = fx.items.back().node
	_check(resumed.material_override == spark_color, "old palette color is safely reusable")
	fx.clear()
	_check(fx.items.is_empty() and fx._idle_sparks.size() == 12, "clearing hides transient spark state")
	fx.reduced_motion = false

	# Existing prioritized floor warning, pulse, phase/pair fracture and beacon
	# keep their own materials and survive a total-budget burst.
	fx._ring(Vector3(2, 0, 3), Color("#ef8dcc"), 4.4, 0.78, true)
	fx._ring(Vector3.ZERO, Color("#ffdc83"), 5.0, 0.63, false)
	fx._fractures(Vector3.ZERO, Color("#ffdc83"), 5.2, 0.74)
	fx._glyph_beacon(Vector3.ZERO, Color("#75ffd2"), 2.1, 0.95)
	var protected: Array[Node3D] = []
	for item: Dictionary in fx.items:
		protected.append(item.node as Node3D)
	for batch: int in range(14):
		fx._sparks(Vector3(float(batch)*0.6, 1.8, 3.1), flame, 20, 2.8)
	fx._process(0.035)
	_check(fx.items.size() == FX.FX_BUDGET, "same active FX budget under heavy hit overlap")
	_check(protected.size() == 4 and protected.all(func(node: Node3D) -> bool:
		return is_instance_valid(node) and node.is_visible_in_tree() and not node.is_queued_for_deletion()),
		"real warning, pair/phase pulse, fracture and beacon stay live")
	_check(is_equal_approx(spark_color.albedo_color.a, 0.93), "warning animation never fades the spark palette")
	fx.clear()
	await process_frame
	await process_frame
	_check(fx.items.is_empty() and fx.get_child_count() <= FX.SPARK_POOL_LIMIT,
		"many retired nodes never make the idle pool grow past its cap")
	_check(fx.get_children().all(func(child: Node) -> bool: return child is MeshInstance3D and not child.visible),
		"clear hides every surviving idle render node")
	for i: int in range(60):
		fx._sparks(Vector3.ZERO, Color.from_hsv(i / 60.0, 0.8, 0.9), 1, 3.4)
		fx.clear()
	_check(fx._spark_palette.size() == FX.SPARK_PALETTE_LIMIT, "color cache stays bounded even with many tints")
	print("FX reuse: %d/%d, original motion and budgets, only expired/evicted spark nodes are recycled." % [checks-failures, checks])
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
