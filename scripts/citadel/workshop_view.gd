extends Node3D
## Cosmetic architecture. Purchase gates and bridge HP stay on the host.
const ORIGINAL_IDS := ["portal", "forge", "altar", "barracks", "tower", "trap", "mine", "throne"]

var _models: Dictionary = {}
var _import_cache: Dictionary = {}

func apply_offers(offers: Array) -> void:
	var present: Dictionary = {}
	for card: Variant in offers:
		if not card is Dictionary or int(card.get("level", 0)) < 1:
			continue
		var id := String(card.get("id", ""))
		var tier := int(card.get("level", 0))
		var location: Variant = card.get("pos")
		if id.is_empty() or not location is Vector3:
			continue
		present[id] = true
		var saved: Dictionary = _models.get(id, {})
		if saved.is_empty() or int(saved["tier"]) != tier:
			if not saved.is_empty():
				(saved["node"] as Node3D).queue_free()
			var holder := _make(id, card, tier)
			holder.position = location
			var meter := _condition_meter(holder, tier)
			add_child(holder)
			saved = {"tier": tier, "node": holder, "meter": meter, "health_display": Vector2i(-1, -1)}
			_models[id] = saved
		else:
			# A guest may miss the packet between a destroyed and re-purchased building.
			# The same kind and tier can now occupy a different free pad.
			var existing: Node3D = saved["node"]
			if existing.position != location:
				existing.position = location
		_update_condition(saved, card)
	for id: Variant in _models.keys():
		if not present.has(id):
			(_models[id]["node"] as Node3D).queue_free()
			_models.erase(id)

func _condition_meter(holder: Node3D, tier: int) -> Label3D:
	var meter := Label3D.new()
	meter.name = "WorkshopCondition"
	meter.position = Vector3.UP * (2.65 + 0.21 * float(clampi(tier, 1, 5) - 1))
	meter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	meter.font_size = 34
	meter.outline_size = 11
	meter.outline_modulate = Color("#181624")
	meter.pixel_size = 0.008
	meter.visibility_range_end = 27.0
	meter.hide()
	holder.add_child(meter)
	return meter

func _update_condition(saved: Dictionary, card: Dictionary) -> void:
	var current := float(card.get("hp", 0.0))
	var maximum := float(card.get("max_hp", 0.0))
	var meter: Label3D = saved["meter"]
	var valid := is_finite(current) and is_finite(maximum) and maximum > 0.0
	var shown := valid and current < maximum - 0.01 and current > 0.0
	meter.visible = shown
	if not shown:
		return
	var bounded := clampi(roundi(maximum), 1, 999)
	var health := Vector2i(clampi(ceili(current), 1, bounded), bounded)
	if health == saved["health_display"]:
		return
	saved["health_display"] = health
	meter.text = "%d / %d" % [health.x, health.y]
	meter.modulate = Color("#ffb6ad") if current <= maximum * 0.35 else Color("#fff0cc")

func _make(id: String, card: Dictionary, tier: int) -> Node3D:
	var holder := Node3D.new()
	var ink := Color(String(card.get("color", "#eab97c")))
	var basalt := Color("#3d374f")
	var slate := Color("#77718a")
	var height := 0.88 + 0.155 * float(tier - 1)
	if not _mount_original(holder, id, tier):
		_pedestal(holder, 0.14, 1.44, 0.27, basalt)
		_pedestal(holder, 0.29, 1.25, 0.15, ink.darkened(0.41))
		match id:
			"barracks":
				_box(holder, Vector3(0,0.85,0), Vector3(1.56,1.15,1.19), slate)
				var roof := _pedestal(holder, 1.42, 1.24, 0.47, ink, 4)
				roof.rotation.y = PI * 0.25
				_box(holder, Vector3(-0.61,1.87,-0.28), Vector3(0.06,0.86,0.08), ink)
				_box(holder, Vector3(-0.32,2.20,-0.28), Vector3(0.53,0.26,0.054), ink)
			"tower":
				_pedestal(holder, 0.51 + height * 0.44, 0.67, height * 1.42, basalt)
				_pedestal(holder, 0.58 + height * 1.18, 0.83, 0.22, slate)
				_shard(holder, Vector3(0.0,1.01 + height * 1.17,0.0), 0.34, 0.6, ink)
			"forge":
				_box(holder, Vector3(0,0.58,0), Vector3(1.50,0.48,1.08), slate)
				_box(holder, Vector3(0,0.99,0), Vector3(0.57,0.50,0.56), basalt)
				_box(holder, Vector3(0,1.22,0), Vector3(1.28,0.24,0.49), ink)
				_shard(holder, Vector3(0.49,0.84,0.45), 0.15, 0.28, ink.lightened(0.2))
			"altar":
				_pedestal(holder,0.65,0.92,0.53,slate)
				_shard(holder,Vector3(0,1.22,0),0.43,0.82 * height,ink)
				for side: float in [-1.0,1.0]:
					_shard(holder,Vector3(side * 0.72,0.73,0.24),0.17,0.31,ink)
			"portal":
				var ring := TorusMesh.new()
				ring.inner_radius = 0.68
				ring.outer_radius = 0.88
				ring.rings = 18
				ring.ring_segments = 8
				var piece := _mesh(holder,ring,Vector3(0,1.32 * height,0),ink,1.5)
				piece.rotation.x = PI * 0.5
				piece.scale = Vector3.ONE * height
				_shard(holder,Vector3(0,1.4 * height,0),0.18,0.96,ink.lightened(0.15))
			"trap":
				_pedestal(holder,0.42,0.97,0.19,basalt)
				for part: int in 6:
					var angle := float(part) * TAU / 6.0
					_shard(holder,Vector3(cos(angle)*0.65,0.68,sin(angle)*0.65),0.16,0.39,ink)
			"mine":
				_pedestal(holder,0.56,0.9,0.41,slate,5)
				for part: int in 3:
					var angle := float(part) * TAU / 3.0
					_shard(holder,Vector3(cos(angle)*0.50,0.83 + 0.12*float(part),sin(angle)*0.48),0.29,0.47,ink)
			"throne":
				_box(holder,Vector3(0,0.72,0.0),Vector3(1.38,0.73,1.05),basalt)
				_box(holder,Vector3(0,1.37,-0.41),Vector3(1.10,1.1*height,0.31),ink)
				for side: float in [-1.0,1.0]:
					_shard(holder,Vector3(side*0.47,1.98*height,-0.39),0.16,0.41,ink)
	for index: int in range(tier):
		var angle := float(index) * TAU / 5.0
		_shard(holder, Vector3(cos(angle) * 1.18, 0.39, sin(angle) * 1.18), 0.08, 0.14, ink)
	return holder

func _mount_original(holder: Node3D, id: String, tier: int) -> bool:
	if not ORIGINAL_IDS.has(id):
		return false
	if not _import_cache.has(id):
		var path := "res://assets/models/workshop/%s.glb" % id
		_import_cache[id] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	var resource: PackedScene = _import_cache[id]
	if resource == null:
		return false
	var art := resource.instantiate() as Node3D
	if art == null:
		return false
	art.scale.y = 0.96 + 0.085 * float(clampi(tier, 1, 5) - 1)
	holder.add_child(art)
	return true

func _pedestal(root: Node3D, height: float, radius: float, thickness: float, ink: Color, sides: int = 8) -> MeshInstance3D:
	var disk := CylinderMesh.new()
	disk.top_radius = radius
	disk.bottom_radius = radius * 1.08
	disk.height = thickness
	disk.radial_segments = sides
	disk.rings = 1
	return _mesh(root,disk,Vector3.UP * height,ink)

func _box(root: Node3D, at: Vector3, size: Vector3, ink: Color) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	_mesh(root,shape,at,ink)

func _shard(root: Node3D, at: Vector3, radius: float, height: float, ink: Color) -> void:
	var gem := SphereMesh.new()
	gem.radius = radius
	gem.height = maxf(2.0 * radius, height)
	gem.radial_segments = 5
	gem.rings = 2
	_mesh(root,gem,at,ink,0.9)

func _mesh(root: Node3D, geometry: Mesh, at: Vector3, ink: Color, glow := 0.0) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = geometry
	piece.position = at
	var paint := StandardMaterial3D.new()
	paint.albedo_color = ink
	paint.roughness = 0.82
	if glow > 0:
		paint.emission_enabled = true
		paint.emission = ink
		paint.emission_energy_multiplier = glow
	piece.material_override = paint
	root.add_child(piece)
	return piece
