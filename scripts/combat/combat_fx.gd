extends Node3D
## Gameplay effects are disposable and only consume host events on a guest.

const COLORS := {"fire": Color("#ff873c"), "bone": Color("#75ffd2"), "stone": Color("#ffc272"),
	"storm": Color("#6dbffd"), "acid": Color("#a4fd58"), "neutral": Color("#f0d6a8"), "pair": Color("#ffdc83")}
const FX_BUDGET: int = 74
var items: Array[Dictionary] = []
var shots: Dictionary = {}
var enabled: bool = true
var damage_numbers: bool = true
var reduced_motion: bool = false
var shake: float = 0.0
var shake_clock: float = 0.0

func clear() -> void:
	for item: Dictionary in items:
		var node: Node3D = item.node
		if is_instance_valid(node):
			node.queue_free()
	items.clear()
	shots.clear()
	shake = 0.0

func color(element: String) -> Color:
	return COLORS.get(element, COLORS["neutral"])

func play_event(event: Dictionary, slot: int, local_position: Vector3) -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		return
	var at: Vector3 = event.get("position", Vector3.ZERO)
	var source: int = int(event.get("seat", -1))
	var tone: Color = color(str(event.get("element", "neutral")))
	var radius: float = float(event.get("radius", 3.0))
	var heading: Vector3 = event.get("direction", Vector3(0.0, 0.0, 1.0))
	var kind: String = str(event.get("kind", ""))
	match kind:
		"projectile":
			var id: int = int(event.get("projectile", -1))
			var orb := _crystal(at, tone, 0.18 + radius * 0.32)
			orb.look_at(at + heading, Vector3.UP)
			var streamer := _crystal(Vector3(0.0, 0.0, 0.62), tone.lightened(0.32), maxf(0.09, radius * 0.15), orb)
			streamer.scale.z = 4.8
			var speed: float = float(event.get("speed", 28.0))
			var lifetime: float = clampf(float(event.get("range", 12.0)) / maxf(speed, 1.0), 0.14, 2.0)
			_track(orb, lifetime, "projectile", {"velocity": heading * speed, "projectile": id})
			shots[id] = orb
		"projectile_end":
			var orb: Variant = shots.get(int(event.get("projectile", -1)))
			if is_instance_valid(orb):
				orb.hide()
				orb.queue_free()
			shots.erase(int(event.get("projectile", -1)))
		"slash":
			_slash(at, heading, tone, radius, float(event.get("width", 1.85)), bool(event.get("reverse", false)))
			_sparks(at + heading * radius * 0.60 + Vector3.UP * 1.8, tone, 9, 3.4)
		"warning":
			_ring(at, tone, radius, float(event.get("duration", 0.36)), true)
		"pulse", "phase", "pair_combo", "revive", "dash":
			var big: bool = kind == "phase" or kind == "pair_combo"
			_ring(at, tone, radius, 0.62 if big else 0.36, false)
			if big or kind == "revive":
				_ring(at + Vector3.UP * 0.24, tone.lightened(0.41), radius * 0.73, 0.87, false)
				_glyph_beacon(at, tone, radius * 0.42, 0.75 if big else 0.61)
			_sparks(at + Vector3.UP * 0.48, tone, 19 if big else 8, radius * (0.82 if big else 1.13))
		"beam":
			_beam(at, event.get("end", at), tone, float(event.get("width", 0.33)))
		"hit", "player_hit":
			var critical: bool = bool(event.get("critical", false))
			if critical:
				tone = Color("#ffe492")
			_sparks(at + Vector3.UP * 1.0, tone, 8 if critical else 4, 2.8)
			if damage_numbers and (kind == "hit" or source == slot) and local_position.distance_to(at) < 32.0:
				_number(at, float(event.get("amount", 0.0)), tone if critical else Color("#fff7dc"), critical)
		"down":
			_ring(at, Color("#f2869f"), 3.6, 0.66, false)
			_glyph_beacon(at, Color("#ea7892"), 1.4, 0.76)
		"kill":
			_sparks(at + Vector3.UP * 0.35, tone, 5, 2.4)
		"cast":
			if str(event.get("slot", "")) != "primary":
				_ring(at, tone, minf(radius, 3.8), 0.30, true)
		"summon":
			_glyph_beacon(at, tone, 2.25, 0.65)
		_:
			pass
	if reduced_motion:
		return
	match kind:
		"phase", "pair_combo":
			if local_position.distance_to(at) < radius + 14.0:
				shake = maxf(shake, 0.48 if kind == "phase" else 0.69)
		"hit", "slash", "player_hit":
			if source == slot:
				shake = maxf(shake, 0.14 if kind != "player_hit" else 0.27)
		"pulse":
			if source == slot:
				shake = maxf(shake, minf(radius * 0.024, 0.42))

func camera_offset(delta: float) -> Vector3:
	shake_clock += delta
	shake = lerpf(shake, 0.0, 1.0 - exp(-9.0 * delta))
	if reduced_motion or shake < 0.001:
		return Vector3.ZERO
	return Vector3(sin(shake_clock * 74.0), sin(shake_clock * 61.0 + 1.9) * 0.67, sin(shake_clock * 48.0) * 0.36) * shake

func _process(delta: float) -> void:
	for index: int in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[index]
		var node: Node3D = item.node
		if not is_instance_valid(node):
			items.remove_at(index)
			continue
		item.age += delta
		var progress: float = float(item.age) / float(item.life)
		if progress >= 1.0:
			if item.has("projectile"):
				shots.erase(item.projectile)
			node.queue_free()
			items.remove_at(index)
			continue
		match str(item.kind):
			"ring":
				var wave: float = lerpf(0.19, 1.0, ease(progress, 0.62))
				node.scale = Vector3(wave, 1.0, wave)
				_fade(item.material, pow(1.0 - progress, 0.75))
			"warning":
				var pulse: float = 0.60 + 0.27 * sin(progress * TAU * 2.0)
				_fade(item.material, pulse)
			"spark":
				node.position += Vector3(item.velocity) * delta
				item.velocity += Vector3.DOWN * 11.0 * delta
				node.scale = Vector3.ONE * (1.0 - progress * 0.8) * float(item.size)
			"projectile":
				node.position += Vector3(item.velocity) * delta
			"number":
				node.position += Vector3(0.0, 1.46 * delta, 0.0)
				var label := node as Label3D
				var tint: Color = label.modulate
				tint.a = clampf((1.0 - progress) * 2.2, 0.0, 1.0)
				label.modulate = tint
			"slash":
				node.scale = Vector3.ONE * lerpf(0.82, 1.12, progress)
				_fade(item.material, (1.0 - progress) * 0.8)
			"beacon":
				node.position.y += 0.84 * delta
				node.rotation.y += delta * 2.4
				node.scale.y = 1.0 + progress * 0.8
				_fade(item.material, (1.0 - progress) * 0.7)
			"beam":
				_fade(item.material, (1.0 - progress) * 0.92)

func _material(tint: Color, alpha: float = 0.9, glow: float = 1.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(tint, alpha)
	m.emission_enabled = true
	m.emission = tint
	m.emission_energy_multiplier = glow
	return m

func _fade(m: StandardMaterial3D, alpha: float) -> void:
	var c: Color = m.albedo_color
	c.a = alpha
	m.albedo_color = c

func _track(node: Node3D, lifetime: float, kind: String, data: Dictionary = {}) -> void:
	if items.size() >= FX_BUDGET:
		var retired: Dictionary = items.pop_front()
		var old: Node3D = retired.node
		if is_instance_valid(old):
			old.queue_free()
		if retired.has("projectile"):
			shots.erase(retired.projectile)
	data.merge({"node": node, "kind": kind, "life": maxf(lifetime, 0.04), "age": 0.0})
	items.append(data)

func _mesh(at: Vector3, geometry: Mesh, m: StandardMaterial3D, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geometry
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(node)
	node.position = at
	return node

func _ring(center: Vector3, tint: Color, radius: float, lifetime: float, warning: bool) -> void:
	var material := _material(tint, 0.76, 1.12)
	var ring := ImmediateMesh.new()
	var r: float = clampf(radius, 0.25, 36.0)
	var width: float = clampf(r * (0.065 if warning else 0.090), 0.10, 0.63)
	ring.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for n: int in range(49):
		var theta: float = float(n) / 48.0 * TAU
		var v := Vector3(cos(theta), 0.0, sin(theta))
		ring.surface_add_vertex(v * r)
		ring.surface_add_vertex(v * (r - width))
	ring.surface_end()
	var mesh := _mesh(Vector3(center.x, maxf(0.06, minf(center.y + 0.12, 0.28)), center.z), ring, material)
	_track(mesh, lifetime, "warning" if warning else "ring", {"material": material})

func _slash(center: Vector3, direction: Vector3, tint: Color, radius: float, width: float, reverse: bool) -> void:
	var m := _material(tint.lightened(0.28), 0.87, 2.0)
	var arc := ImmediateMesh.new()
	arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for n: int in range(21):
		var u: float = float(n) / 20.0
		var angle: float = lerpf(-width * 0.5, width * 0.5, u)
		var r: float = radius * (0.73 + 0.29 * sin(PI * u))
		var thickness: float = (0.13 + 0.55 * sin(PI * u)) * minf(radius / 4.0, 2.0)
		var rise: float = 0.33 * u * (1.0 if reverse else -1.0)
		var ray := Vector3(sin(angle), 0.0, cos(angle))
		arc.surface_add_vertex(ray * r + Vector3.UP * (0.23 + rise))
		arc.surface_add_vertex(ray * (r - thickness) + Vector3.UP * (-0.33 + rise))
	arc.surface_end()
	var node := _mesh(center + Vector3.UP * 2.0, arc, m)
	node.rotation.y = atan2(direction.x, direction.z)
	_track(node, 0.24, "slash", {"material": m})

func _crystal(at: Vector3, tint: Color, radius: float, parent: Node3D = null) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 7
	shape.rings = 3
	return _mesh(at, shape, _material(tint, 0.98, 1.8), parent)

func _sparks(at: Vector3, tint: Color, count: int, speed: float) -> void:
	if reduced_motion:
		count = int(ceil(count * 0.45))
	count = mini(count, 24)
	var fragment := BoxMesh.new()
	fragment.size = Vector3(0.10, 0.22, 0.11)
	var m := _material(tint, 0.93, 1.5)
	for i: int in range(count):
		var theta: float = (i * 2.39996 + at.x * 0.17)
		var v := Vector3(cos(theta) * speed, 1.7 + float(i % 4) * 0.70, sin(theta) * speed)
		var r: float = 0.62 + float(i % 5) * 0.17
		var node := _mesh(at, fragment, m)
		node.rotation = Vector3(float(i) * 0.71, theta, theta * 0.52)
		node.scale = Vector3.ONE * r
		_track(node, 0.25 + 0.08 * (i % 3), "spark", {"velocity": v * r, "size": r})

func _beam(from: Vector3, to: Vector3, tint: Color, width: float) -> void:
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	var shape := CylinderMesh.new()
	shape.height = length
	shape.top_radius = maxf(0.018, width * 0.12)
	shape.bottom_radius = maxf(0.044, width * 0.23)
	shape.radial_segments = 7
	var m := _material(tint, 0.93, 1.9)
	var line := _mesh((from + to) * 0.5, shape, m)
	line.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	_track(line, 0.21, "beam", {"material": m})

func _glyph_beacon(center: Vector3, tint: Color, radius: float, lifetime: float) -> void:
	var m := _material(tint, 0.64, 1.16)
	var shape := CylinderMesh.new()
	shape.height = 3.6
	shape.top_radius = 0.0
	shape.bottom_radius = radius
	shape.radial_segments = 7
	var node := _mesh(center + Vector3.UP * 1.8, shape, m)
	_track(node, lifetime, "beacon", {"material": m})

func _number(at: Vector3, value: float, tint: Color, critical: bool) -> void:
	if value <= 0.0:
		return
	var label := Label3D.new()
	label.text = str(roundi(value))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 82 if critical else 64
	label.outline_size = 12
	label.pixel_size = 0.009 if critical else 0.008
	label.modulate = tint
	label.outline_modulate = Color("#2a1b33")
	label.no_depth_test = false
	add_child(label)
	label.position = at + Vector3(0.32 * sin(at.z), 2.22, 0.28 * cos(at.x))
	_track(label, 0.72, "number")
