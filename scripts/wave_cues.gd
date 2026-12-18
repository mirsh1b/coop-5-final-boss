extends Node3D
## Render-only telegraphs, sourced from host wave events.

const Floor = preload("res://scripts/combat/floor_layers.gd")

# Door and hostile warning clocks follow the pending wave schedule. Workshop
# aid and spent-hit receipts may finish even while the world is stopped.
var _rings: Array[Dictionary] = []
var _world_held := false
var _unit_ring: TorusMesh

func _ready() -> void:
	_update_ticking()

func _update_ticking() -> void:
	if not _world_held:
		set_process(not _rings.is_empty())
		return
	for cue in _rings:
		if not cue.scheduled:
			set_process(true)
			return
	set_process(false)

func set_timeline(active: bool, same_wave: bool) -> void:
	var held := not active and same_wave
	if (active or same_wave) and _world_held == held:
		return
	_world_held = held
	if not active and not same_wave:
		for i in range(_rings.size()-1, -1, -1):
			if _rings[i].scheduled:
				_retire(i)
	_update_ticking()

func _retire(i: int) -> void:
	var node: Variant = _rings[i].node
	if is_instance_valid(node):
		node.hide()
		node.queue_free()
	_rings.remove_at(i)

func _process(delta: float) -> void:
	var advancing := false
	for i in range(_rings.size()-1, -1, -1):
		var cue := _rings[i]
		if not is_instance_valid(cue.node):
			_rings.remove_at(i)
			continue
		if _world_held and cue.scheduled:
			continue
		cue.left = maxf(0.0, float(cue.left)-delta)
		if cue.left <= 0.0:
			_retire(i)
		else:
			advancing = true
			var mat: StandardMaterial3D = cue.material
			var pigment := mat.albedo_color
			pigment.a = 0.95 * float(cue.left) / float(cue.duration)
			mat.albedo_color = pigment
	if not advancing:
		set_process(false)

func display(event: Dictionary) -> void:
	var kind := String(event.get("type", event.get("kind", "")))
	if kind == "spawn_warning":
		for point: Variant in event.get("positions", []):
			if point is Vector3:
				_ring(point, 1.45, clampf(float(event.get("duration", 0.75)), 0.18, 3.0), Color("#fabc62"), Floor.ENTRANCE_RIM, true)
	elif kind in ["structure_help","structure_zap","structure_burn"]:
		var at: Variant = event.get("pos")
		var ink := Color("#7bd6cb") if kind == "structure_help" else (Color("#abbdff") if kind == "structure_zap" else Color("#ff884f"))
		if at is Vector3:
			_ring(at, float(event.get("radius", 1.8)), float(event.get("duration", 0.48)), ink)
	elif kind in ["telegraph", "hazard", "attack_warning", "boss_warning"]:
		var at: Variant = event.get("pos", event.get("position", Vector3.ZERO))
		if at is Vector3:
			_ring(at, clampf(float(event.get("radius", 2.7)), 0.6, 12.0),
				clampf(float(event.get("duration", event.get("time", 0.6))), 0.16, 4.0), Color("#ff4a67"), Floor.DANGER_RIM, true)

func _ring(point: Vector3, radius: float, duration: float, ink: Color, priority: int = Floor.SPELL_RIM, scheduled: bool = false) -> void:
	var highlight := MeshInstance3D.new()
	if _unit_ring == null:
		_unit_ring = TorusMesh.new()
		_unit_ring.inner_radius = 0.92
		_unit_ring.outer_radius = 1.0
		_unit_ring.rings = 24
		_unit_ring.ring_segments = 7
	highlight.mesh = _unit_ring
	highlight.scale = Vector3(radius, 0.37, radius)
	highlight.position = Vector3(point.x, maxf(0.10, point.y + 0.09), point.z)
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.render_priority = priority
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(ink, 0.95)
	highlight.material_override = material
	add_child(highlight)
	var life := maxf(0.04, duration)
	_rings.append({"node": highlight, "material": material, "duration": life, "left": life, "scheduled": scheduled})
	if not scheduled or not _world_held:
		set_process(true)
