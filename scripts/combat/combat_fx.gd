extends Node3D
## Gameplay effects are disposable and only consume host events on a guest.

const COLORS := {"fire": Color("#ff873c"), "bone": Color("#75ffd2"), "stone": Color("#ffc272"),
	"storm": Color("#6dbffd"), "acid": Color("#a4fd58"), "neutral": Color("#f0d6a8"), "pair": Color("#ffdc83")}
const FX_BUDGET: int = 108
const OVERLAY_BUDGET: int = 17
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

func play_event(event: Dictionary, slot: int, local_position: Vector3, age: float = 0.0) -> void:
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
			var speed: float = float(event.get("speed", 28.0))
			var lifetime: float = clampf(float(event.get("range", 12.0)) / maxf(speed, 1.0), 0.14, 2.0)
			if age >= lifetime:
				return
			var style: String = str(event.get("style", ""))
			var visible: Vector3 = event.get("visual", at)
			var trajectory_age: float = minf(1.0, age * 7.0)
			var current: Vector3 = visible.lerp(at, trajectory_age) + heading * speed * age
			var orb: Node3D
			if style == "fire_wave":
				orb = _wave_shard(current, heading, tone, radius)
			else:
				orb = _crystal(current, tone, 0.18 + radius * (0.45 if style == "boulder" else 0.32))
				orb.look_at(current + heading, Vector3.UP)
				var streamer := _crystal(Vector3(0.0, 0.0, 0.62), tone.lightened(0.32), maxf(0.09, radius * 0.15), orb)
				streamer.scale.z = 4.8
			_track(orb, lifetime - age, "projectile", {"velocity": heading * speed, "steering": (at - visible) * (1.0 - trajectory_age),
				"projectile": id, "style": style})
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
			var remaining: float = float(event.get("duration", 0.36)) - age
			if remaining > 0.05:
				_ring(at, tone, radius, remaining, true)
		"field":
			var remaining: float = float(event.get("duration", 0.5)) - age
			if remaining > 0.04:
				_zone(at, tone, radius, remaining, str(event.get("style", "")))
		"meteor_visual":
			var falling_for: float = float(event.get("duration", 0.25))
			if age < falling_for:
				_meteor(at, tone, radius, falling_for, age)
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
				_number(at, float(event.get("amount", 0.0)), tone if critical else Color("#fff7dc"), critical,
					int(event.get("target", -1 if kind == "hit" else -9 - source)))
		"down":
			_ring(at, Color("#f2869f"), 3.6, 0.66, false)
			_glyph_beacon(at, Color("#ea7892"), 1.4, 0.76)
		"kill":
			_sparks(at + Vector3.UP * 0.35, tone, 5, 2.4)
		"heal":
			if source == slot and float(event.get("amount", 0.0)) >= 2.0:
				_number(at + Vector3.UP * 0.2, float(event.amount), Color("#9beccd"), false, -11 - source, true)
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
				shake = maxf(shake, 0.41 if kind == "phase" else 0.57)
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
				var bend: Vector3 = Vector3(item.get("steering", Vector3.ZERO))
				var correction: Vector3 = bend * minf(1.0, delta * 9.5)
				node.position += Vector3(item.velocity) * delta + correction
				item.steering = bend - correction
			"meteor":
				node.position += Vector3(item.velocity) * delta
			"field":
				var fade: float = clampf((1.0 - progress) * 3.0, 0.0, 1.0) * (0.18 + 0.09 * sin(progress * TAU * 6.0))
				_fade(item.material, fade)
				node.rotation.y += delta * 0.20
			"field_ornament":
				var fade: float = clampf((1.0 - progress) * 3.0, 0.0, 1.0) * (0.37 + 0.25 * sin(progress * TAU * 4.0))
				_fade(item.material, fade)
				node.rotation.y -= delta * 0.34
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
		var remove: int = 0
		for index: int in range(items.size()):
			if str(items[index].kind) in ["spark", "number"]:
				remove = index
				break
		var retired: Dictionary = items[remove]
		items.remove_at(remove)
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

func _number(at: Vector3, value: float, tint: Color, critical: bool, key: int, healing: bool = false) -> void:
	if value <= 0.0:
		return
	var count: int = 0
	for index: int in range(items.size() - 1, -1, -1):
		var entry: Dictionary = items[index]
		if str(entry.kind) != "number" or not is_instance_valid(entry.node):
			continue
		count += 1
		if key != -1 and int(entry.get("target", -1)) == key and float(entry.age) < 0.23 and bool(entry.get("critical", false)) == critical:
			entry.value = float(entry.value) + value
			var previous: Label3D = entry.node
			previous.text = ("+" if healing else "") + str(roundi(float(entry.value)))
			return
	if count >= OVERLAY_BUDGET and not critical:
		return
	var label := Label3D.new()
	label.text = ("+" if healing else "") + str(roundi(value))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 82 if critical else 64
	label.outline_size = 12
	label.pixel_size = 0.009 if critical else 0.008
	label.modulate = tint
	label.outline_modulate = Color("#2a1b33")
	label.no_depth_test = false
	add_child(label)
	label.position = at + Vector3(0.32 * sin(at.z), 2.22, 0.28 * cos(at.x))
	_track(label, 0.72, "number", {"target": key, "value": value, "critical": critical})

func _wave_shard(at: Vector3, direction: Vector3, tint: Color, radius: float) -> Node3D:
	var form := Node3D.new()
	add_child(form)
	form.position = at
	form.rotation.y = atan2(direction.x, direction.z)
	var width: float = clampf(radius, 1.2, 5.9)
	var m := _material(tint, 0.82, 2.1)
	for strand: int in range(2):
		var surf := ImmediateMesh.new()
		surf.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i: int in range(19):
			var n: float = float(i) / 18.0
			var x: float = sin((n - 0.5) * PI) * width
			var shape: float = sin(n * PI)
			var z: float = shape * (0.93 if strand == 0 else 0.47) - 0.28 * strand
			surf.surface_add_vertex(Vector3(x, -0.66 + shape * 0.20, z))
			surf.surface_add_vertex(Vector3(x, -0.46 + (0.61 if strand == 0 else 0.91) * shape, z - 0.54))
		surf.surface_end()
		_mesh(Vector3.ZERO, surf, m if strand == 0 else _material(tint.lightened(0.52), 0.71, 2.2), form)
	return form

func _zone(at: Vector3, tint: Color, radius: float, lifetime: float, style: String) -> void:
	var r: float = clampf(radius, 0.24, 39.0)
	var outer := ImmediateMesh.new()
	outer.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index: int in range(57):
		var angle: float = TAU * index / 56.0
		var spoke := Vector3(sin(angle), 0.0, cos(angle))
		outer.surface_add_vertex(spoke * r)
		outer.surface_add_vertex(spoke * r * (0.73 + 0.037 * sin(angle * 12.0)))
	outer.surface_end()
	var deep := _material(tint, 0.37, 0.83)
	var center := Vector3(at.x, 0.074, at.z)
	_track(_mesh(center, outer, deep), lifetime, "field", {"material": deep})
	var shapes := ImmediateMesh.new()
	shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var marks: int = 17
	for sign: int in range(marks):
		var angle: float = TAU * sign / float(marks)
		var spoke := Vector3(sin(angle), 0.0, cos(angle))
		var side := spoke.rotated(Vector3.UP, PI * 0.5)
		shapes.surface_add_vertex(spoke * r * 0.97 + side * r * 0.022)
		shapes.surface_add_vertex(spoke * r * (0.84 if sign % 2 == 0 else 0.89) - side * r * 0.010)
		shapes.surface_add_vertex(spoke * r * 0.98 - side * r * 0.017)
	shapes.surface_end()
	var hot := _material(tint.lightened(0.41), 0.55, 1.58)
	_track(_mesh(center + Vector3.UP * 0.018, shapes, hot), lifetime, "field_ornament", {"material": hot})
	if style == "tornado":
		_glyph_beacon(center, tint, r * 0.74, minf(1.3, lifetime))

func _meteor(at: Vector3, tint: Color, radius: float, duration: float, age: float) -> void:
	var incoming := Vector3(-2.3, 12.1 + minf(1.9, radius * 0.4), 1.6)
	var velocity: Vector3 = -incoming / maxf(0.08, duration)
	var progress: float = clampf(age / maxf(duration, 0.08), 0.0, 1.0)
	var where: Vector3 = at + incoming * (1.0 - progress)
	var size: float = clampf(radius * 0.17, 0.57, 1.37)
	var orb := _crystal(where, tint, size)
	orb.look_at(where + velocity, Vector3.UP)
	var trail := _crystal(Vector3(0.0, 0.0, size * 1.55), tint.lightened(0.36), size * 0.49, orb)
	trail.scale = Vector3(1.0, 1.0, 5.1)
	_track(orb, maxf(0.04, duration - age), "meteor", {"velocity": velocity})
