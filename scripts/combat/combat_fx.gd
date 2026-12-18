extends Node3D
## Gameplay effects are disposable and only consume host events on a guest.

const ImpactBearing = preload("res://scripts/combat/impact_bearing.gd")
const Floor = preload("res://scripts/combat/floor_layers.gd")
const SparkBatches = preload("res://scripts/combat/spark_batches.gd")
const ProjectileVisual = preload("res://scripts/combat/projectile_visual.gd")
const COLORS := {"fire": Color("#ff873c"), "bone": Color("#75ffd2"), "stone": Color("#ffc272"),
	"storm": Color("#6dbffd"), "acid": Color("#a4fd58"), "neutral": Color("#f0d6a8"), "pair": Color("#ffdc83")}
const FX_BUDGET: int = 108
const TIMED := [&"projectile", &"warning", &"meteor", &"field", &"field_ornament"]
const OVERLAY_BUDGET: int = 17
const NUMBER_COMFORT_DEPTH: float = 6.0
const SPARK_PALETTE_LIMIT: int = 24
var _projectile_visuals := ProjectileVisual.new()
var _impact_bearing: ImpactBearing
var _spark_batches := SparkBatches.new()
var _spark_mesh: BoxMesh
var _spark_palette: Dictionary = {}
var items: Array[Dictionary] = []
var shots: Dictionary = {}
var enabled: bool = true
var damage_numbers: bool = true
var reduced_motion: bool = false
var camera_shake_enabled: bool = true
var shake: float = 0.0
var shake_clock: float = 0.0
var lifeline: MeshInstance3D
var legend_pause: float = 0.0
var _timed_held := false

func set_timeline(active: bool, same_wave: bool) -> void:
	_timed_held = not active and same_wave
	if active or same_wave:
		return
	# A genuine break cancels scheduled attacks. A stalled connection does
	# not. Discard only the state tied to those attacks, not heal/score/clear
	# receipts. Repeated break snapshots can still carry late visual events.
	for i in range(items.size()-1, -1, -1):
		var item := items[i]
		if not bool(item.get("world_timed", false)):
			continue
		if item.has("projectile"):
			shots.erase(item.projectile)
		if is_instance_valid(item.node):
			item.node.hide()
		items.remove_at(i)
		_discard_item(item)

func clear() -> void:
	_timed_held = false
	if is_instance_valid(_impact_bearing):
		_impact_bearing.reset_marks()
	for item: Dictionary in items:
		_discard_item(item)
	items.clear()
	shots.clear()
	shake = 0.0
	legend_pause = 0.0
	if is_instance_valid(lifeline):
		lifeline.hide()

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
			if StringName(style) in ProjectileVisual.STYLES:
				orb = _projectile_visuals.make(StringName(style), tone, radius)
				add_child(orb)
				orb.position = current
				orb.look_at(current + heading, Vector3.UP)
			else:
				orb = _crystal(current, tone, 0.18 + radius * (0.45 if style == "boulder" else 0.32))
				orb.look_at(current + heading, Vector3.UP)
				var streamer := _crystal(Vector3(0.0, 0.0, 0.62), tone.lightened(0.32), maxf(0.09, radius * 0.15), orb)
				streamer.scale.z = 4.8
			if _track(orb, lifetime - age, "projectile", {"velocity": heading * speed, "steering": (at - visible) * (1.0 - trajectory_age),
					"projectile": id, "style": style}):
				shots[id] = orb
		"projectile_end":
			_retire_projectile(int(event.get("projectile", -1)))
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
			if big or (kind == "pulse" and radius >= 8.0 and age < 0.28):
				_fractures(at, tone, radius, 1.58 if big else 0.83)
			if kind == "dash" and not reduced_motion:
				_beam(at + Vector3.UP * 0.68, at - heading * 2.85 + Vector3.UP * 0.92, tone, 0.64)
			_ring(at, tone, radius, 0.62 if big else 0.36, false)
			if big or kind == "revive":
				_ring(at + Vector3.UP * 0.24, tone.lightened(0.41), radius * 0.73, 0.87, false)
				_glyph_beacon(at, tone, radius * 0.42, 0.75 if big else 0.61)
			_sparks(at + Vector3.UP * 0.48, tone, 19 if big else 8, radius * (0.82 if big else 1.13))
		"legend_down":
			_ring(at, Color("#ffdc90"), radius, 0.84, false)
			_ring(at + Vector3.UP * 0.3, Color("#d4ac62"), radius * 0.78, 1.16, false)
			_fractures(at, Color("#ffc468"), radius, 1.22)
			_sparks(at + Vector3.UP * 1.3, Color("#ffd993"), 24, 5.5)
			if not reduced_motion and local_position.distance_to(at) < 29.0:
				legend_pause = 0.39
		"land":
			_sparks(at + Vector3.UP * 0.12, tone.darkened(0.12), 6, radius * 1.12)
		"beam":
			var wire_preview: bool = event.get("wire_preview",false) and event.get("relic","") == "storm_wire"
			var remaining: float = _wire_lifetime(float(event.get("duration",0.0)),age) if wire_preview else 0.21
			if remaining > 0.025:
				_beam(at, event.get("end", at), tone, float(event.get("width", 0.33)), remaining, wire_preview)
		"hit", "player_hit":
			if kind == "player_hit":
				_notice_player_impact(event, slot, age)
			var critical: bool = bool(event.get("critical", false))
			if critical:
				tone = Color("#ffe492")
			if not bool(event.get("periodic",false)):
				_sparks(at + Vector3.UP * 1.0, tone, 8 if critical else 4, 2.8)
			if damage_numbers and age < 0.72 and (kind == "hit" or source == slot) and local_position.distance_to(at) < 32.0:
				_number(at, float(event.get("amount", 0.0)), tone if critical else (Color("#ffb19a") if kind == "player_hit" else Color("#fff7dc")), critical,
					int(event.get("target", -1 if kind == "hit" else -9 - source)), false, kind == "player_hit")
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
	if reduced_motion or not camera_shake_enabled:
		return
	match kind:
		"phase", "pair_combo":
			if local_position.distance_to(at) < radius + 14.0:
				shake = maxf(shake, 0.41 if kind == "phase" else 0.57)
		"hit", "slash", "player_hit":
			if source == slot and not bool(event.get("periodic",false)) and (kind != "hit" or local_position.distance_to(at) < 11.5):
				shake = maxf(shake, (0.12 if kind != "player_hit" else 0.27))
		"pulse":
			if source == slot:
				shake = maxf(shake, minf(radius * 0.024, 0.42))

func _notice_player_impact(event: Dictionary, slot: int, age: float) -> void:
	if str(event.get("kind", "")) != "player_hit" or int(event.get("seat", -1)) != slot:
		return
	var damage := float(event.get("amount", 0.0))
	if not is_finite(age) or age >= ImpactBearing.LIFETIME or not is_finite(damage) or damage <= 0.0:
		return
	var at: Variant = event.get("position")
	var origin: Variant = event.get("end")
	if not at is Vector3 or not origin is Vector3 or not at.is_finite() or not origin.is_finite():
		return
	if not is_instance_valid(_impact_bearing):
		_impact_bearing = ImpactBearing.new()
		_impact_bearing.name = "LocalImpactBearing"
		add_child(_impact_bearing)
	_impact_bearing.still = reduced_motion
	_impact_bearing.notice(at, origin, age)

func camera_cadence() -> float:
	# Purely presentation: input, timers, hit windows and ENet clocks continue normally.
	return 0.62 + (1.0 - minf(1.0, legend_pause * 2.56)) * 0.38 if legend_pause > 0.0 and not reduced_motion else 1.0

func camera_offset(delta: float) -> Vector3:
	shake_clock += delta
	shake = lerpf(shake, 0.0, 1.0 - exp(-9.0 * delta))
	if reduced_motion or not camera_shake_enabled or shake < 0.001:
		return Vector3.ZERO
	return Vector3(sin(shake_clock * 74.0), sin(shake_clock * 61.0 + 1.9) * 0.67, sin(shake_clock * 48.0) * 0.36) * shake

func _process(delta: float) -> void:
	legend_pause = maxf(0.0, legend_pause - delta)
	var view: Camera3D = get_viewport().get_camera_3d()
	for index: int in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[index]
		var is_spark := str(item.kind) == "spark"
		if not is_spark and not is_instance_valid(item.node):
			if item.has("projectile"):
				shots.erase(item.projectile)
			items.remove_at(index)
			continue
		if _timed_held and bool(item.get("world_timed", false)):
			continue
		var tick: float = delta * (camera_cadence() if str(item.kind) in ["ring", "beacon", "fracture", "spark"] else 1.0)
		item.age += tick
		var progress: float = float(item.age) / float(item.life)
		if progress >= 1.0:
			if item.has("projectile"):
				shots.erase(item.projectile)
			_discard_item(item)
			items.remove_at(index)
			continue
		if is_spark:
			_spark_batches.move_spark(item, tick, progress)
			continue
		var node: Node3D = item.node
		match str(item.kind):
			"ring":
				var wave: float = lerpf(0.19, 1.0, ease(progress, 0.62))
				node.scale = Vector3(wave, 1.0, wave)
				_fade(item.material, pow(1.0 - progress, 0.75))
			"warning":
				var pulse: float = 0.60 + 0.27 * sin(progress * TAU * 2.0)
				_fade(item.material, pulse)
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
			"footprint", "fracture":
				_fade(item.material, pow(1.0 - progress, 0.83) * float(item.get("intensity", 0.51)))
			"field_ornament":
				var fade: float = clampf((1.0 - progress) * 3.0, 0.0, 1.0) * (0.37 + 0.25 * sin(progress * TAU * 4.0))
				_fade(item.material, fade)
				node.rotation.y -= delta * 0.34
			"number":
				node.position += Vector3(0.0, 1.46 * delta, 0.0)
				var label := node as Label3D
				var safe_size: float = _number_size(label.global_position, bool(item.critical), view)
				# A wall can pull the camera suddenly closer. Only shrink on a significant
				# change, and never grow a live number back as the camera retreats.
				if safe_size < label.pixel_size * 0.78:
					label.pixel_size = safe_size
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

func _track(node: Node3D, lifetime: float, kind: String, data: Dictionary = {}) -> bool:
	var timed := bool(data.get("world_timed", StringName(kind) in TIMED))
	# Cache the tier on entry, not by inspecting materials in each busy frame.
	# Filled areas and live travel matter more than their trim; a dust puff
	# never erases a warning merely because no older dust happens to exist.
	var priority := 1
	if kind in ["projectile", "warning", "meteor", "field"]:
		priority = 3
	elif timed or bool(data.get("personal",false)) or bool(data.get("critical",false)):
		priority = 2
	elif kind in ["spark", "footprint"]:
		priority = 0
	if items.size() >= FX_BUDGET:
		var remove := 0
		var lowest := int(items[0].priority)
		for index in items.size():
			var rank := int(items[index].priority)
			if rank < lowest:
				remove = index
				lowest = rank
			if lowest == 0:
				break
		if lowest > priority:
			if is_instance_valid(node):
				node.hide()
				node.queue_free()
			return false
		var retired := items[remove]
		items.remove_at(remove)
		if is_instance_valid(retired.node):
			retired.node.hide()
		_discard_item(retired)
		if retired.has("projectile"):
			shots.erase(retired.projectile)
	data.merge({"world_timed": timed, "priority": priority, "node": node, "kind": kind, "life": maxf(lifetime, 0.04), "age": 0.0})
	items.append(data)
	return true

func _retire_projectile(id: int) -> void:
	if not shots.has(id):
		return
	shots.erase(id)
	# Remove the lifetime record in the same event, before deferred frees.
	# A duplicate ending cannot retire another shot or poison the next tick.
	for i in range(items.size()-1, -1, -1):
		var item := items[i]
		if item.get("projectile") == id:
			items.remove_at(i)
			if is_instance_valid(item.node):
				item.node.hide()
			_discard_item(item)
			return

func _discard_item(item: Dictionary) -> void:
	if item.kind == "spark":
		_spark_batches.retire(item)
		return
	if is_instance_valid(item.node):
		item.node.queue_free()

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
	material.render_priority = Floor.SPELL_RIM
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
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.10, 0.22, 0.11)
	var m: StandardMaterial3D = _spark_palette.get(tint)
	if m == null:
		# Sparks only shrink; this shared material is never faded like rings or warnings.
		m = _material(tint, 0.93, 1.5)
		# Foreground dust should not repaint the rims of overlapping warnings.
		m.render_priority = Floor.PERSISTENT_RIM
		if _spark_palette.size() < SPARK_PALETTE_LIMIT:
			_spark_palette[tint] = m
	for i: int in range(count):
		var theta: float = (i * 2.39996 + at.x * 0.17)
		var v := Vector3(cos(theta) * speed, 1.7 + float(i % 4) * 0.70, sin(theta) * speed)
		var r: float = 0.62 + float(i % 5) * 0.17
		var axes := Basis.from_euler(Vector3(float(i)*0.71, theta, theta*0.52))
		var glyph := Transform3D(axes.scaled(Vector3.ONE*r), at)
		var part := {"velocity":v*r,"size":r,"axes":axes,"glyph":glyph}
		if not _track(null, 0.25 + 0.08*(i%3), "spark", part):
			return # The rest of this uniform burst would lose to the same live effects.
		_spark_batches.add_spark(self, _spark_mesh, m, part, tint, _spark_palette.has(tint), FX_BUDGET)

static func _wire_lifetime(requested: float, age: float) -> float:
	if not is_finite(requested) or not is_finite(age): return 0.0
	return maxf(0.0,clampf(requested,0.0,1.0)-maxf(0.0,age))

func _beam(from: Vector3, to: Vector3, tint: Color, width: float, lifetime: float=0.21, wire_preview: bool=false) -> void:
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	if wire_preview:
		# Adjacent snapshots may contain both the tail of the old line and the
		# refresh. One physical tether should never draw twice or eat extra slots.
		for i: int in range(items.size()-1,-1,-1):
			var old: Dictionary=items[i]
			if not old.get("wire_preview",false): continue
			if is_instance_valid(old.node): old.node.hide()
			items.remove_at(i); _discard_item(old)
	var shape := CylinderMesh.new()
	shape.height = length
	shape.top_radius = maxf(0.018, width * 0.12)
	shape.bottom_radius = maxf(0.044, width * 0.23)
	shape.radial_segments = 7
	var m := _material(tint, 0.93, 1.9)
	var line := _mesh((from + to) * 0.5, shape, m)
	line.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	_track(line, lifetime, "beam", {"material": m, "world_timed":wire_preview,"wire_preview":wire_preview})

func _glyph_beacon(center: Vector3, tint: Color, radius: float, lifetime: float, world_timed: bool = false) -> void:
	var m := _material(tint, 0.64, 1.16)
	m.render_priority = Floor.SPELL_RIM
	var shape := CylinderMesh.new()
	shape.height = 3.6
	shape.top_radius = 0.0
	shape.bottom_radius = radius
	shape.radial_segments = 7
	var node := _mesh(center + Vector3.UP * 1.8, shape, m)
	_track(node, lifetime, "beacon", {"material": m, "world_timed": world_timed})

func _number_size(world_position: Vector3, critical: bool, view: Camera3D) -> float:
	var normal_size: float = 0.009 if critical else 0.008
	if not is_instance_valid(view) or view.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return normal_size
	var depth: float = -view.to_local(world_position).z
	if depth <= 0.0:
		return normal_size
	return normal_size * minf(1.0, maxf(view.near, depth) / NUMBER_COMFORT_DEPTH)

func _number(at: Vector3, value: float, tint: Color, critical: bool, key: int, healing: bool = false, incoming: bool = false) -> void:
	if value <= 0.0:
		return
	var count: int = 0
	var personal := healing or incoming
	var replace := -1
	var lowest := 3
	for index: int in range(items.size() - 1, -1, -1):
		var entry: Dictionary = items[index]
		if str(entry.kind) != "number" or not is_instance_valid(entry.node):
			continue
		count += 1
		var rank := 2 if bool(entry.get("personal",false)) else (1 if bool(entry.critical) else 0)
		if rank <= lowest:
			lowest = rank
			replace = index
		if key != -1 and int(entry.get("target", -1)) == key and float(entry.age) < 0.23 and bool(entry.get("critical", false)) == critical:
			entry.value = float(entry.value) + value
			var previous: Label3D = entry.node
			previous.text = ("+" if healing else ("−" if incoming else "")) + str(roundi(float(entry.value)))
			return
	if count >= OVERLAY_BUDGET:
		# You must still see your own HP loss and recovery during a flurry of
		# outgoing numbers. The budget and the actual damage remain unchanged.
		if not personal and (not critical or lowest > 1):
			return
		var retired: Dictionary = items[replace]
		items.remove_at(replace)
		retired.node.hide()
		_discard_item(retired)
	var label := Label3D.new()
	label.text = ("+" if healing else ("−" if incoming else "")) + str(roundi(value))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 82 if critical else 64
	label.outline_size = 12
	label.modulate = tint
	label.outline_modulate = Color("#2a1b33")
	label.no_depth_test = false
	add_child(label)
	label.position = at + Vector3(0.32 * sin(at.z), 2.22, 0.28 * cos(at.x))
	label.pixel_size = _number_size(label.global_position, critical, get_viewport().get_camera_3d())
	_track(label, 0.72, "number", {"target": key, "value": value, "critical": critical, "personal": personal})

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
	deep.render_priority = Floor.ZONE_FILL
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
	hot.render_priority = Floor.SPELL_RIM
	_track(_mesh(center + Vector3.UP * 0.018, shapes, hot), lifetime, "field_ornament", {"material": hot})
	if style == "tornado":
		_glyph_beacon(center, tint, r * 0.74, minf(1.3, lifetime), true)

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

func footfall(at: Vector3, yaw: float, scale_value: float, hero: String, phase: int) -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		return
	var pigment: String = {"vulkan":"fire","mortis":"bone","gromm":"stone","zevron":"storm","drakar":"fire","glups":"acid"}.get(hero,"neutral")
	var color_value: Color = color(pigment).darkened(0.41)
	var life: float = clampf(1.9 + (scale_value - 1.0) * 0.44, 1.8, 3.2)
	var footprint := ImmediateMesh.new()
	var width: float = 0.35 * minf(2.68, scale_value)
	var length: float = 0.62 * minf(2.68, scale_value)
	footprint.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var design := PackedVector2Array([Vector2(-0.56,-0.62),Vector2(0.55,-0.62),Vector2(0.75,0.23),Vector2(0.52,0.82),Vector2(0.0,0.99),Vector2(-0.52,0.82),Vector2(-0.75,0.23)])
	for i: int in range(design.size()):
		var a: Vector2 = design[i]
		var b: Vector2 = design[(i+1)%design.size()]
		footprint.surface_add_vertex(Vector3.ZERO)
		footprint.surface_add_vertex(Vector3(a.x*width,0.0,a.y*length))
		footprint.surface_add_vertex(Vector3(b.x*width,0.0,b.y*length))
	footprint.surface_end()
	var tint := _material(color_value, 0.43, 0.28)
	tint.render_priority = Floor.TRACES
	var trail := _mesh(Vector3(at.x, maxf(0.057, at.y + 0.038), at.z), footprint, tint)
	trail.rotation.y = yaw
	_track(trail, life, "footprint", {"material": tint, "intensity": 0.54 if phase >= 3 else 0.38})

func _fractures(at: Vector3, tint: Color, radius: float, life: float) -> void:
	var surf := ImmediateMesh.new()
	surf.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = clampf(radius, 2.2, 11.5)
	for spoke: int in range(9):
		var angle: float = TAU * spoke / 9.0 + sin(at.x * 0.31 + spoke) * 0.21
		var ray := Vector3(sin(angle),0.0,cos(angle))
		var side := Vector3(ray.z,0.0,-ray.x)
		var frontier := ray * (r * 0.13)
		for segment: int in range(4):
			var fraction: float = float(segment + 2) / 5.6
			var jitter: float = sin((spoke + segment + 1) * 3.7) * r * 0.094
			var tip: Vector3 = ray * r * fraction + side * jitter
			var a: Vector3 = frontier + side * r * 0.024 * (1.0 - float(segment) * 0.14)
			var b: Vector3 = frontier - side * r * 0.024 * (1.0 - float(segment) * 0.14)
			surf.surface_add_vertex(a)
			surf.surface_add_vertex(b)
			surf.surface_add_vertex(tip)
			if segment == 1:
				surf.surface_add_vertex(frontier)
				surf.surface_add_vertex(frontier + side * r * 0.038)
				surf.surface_add_vertex(frontier + (ray * 0.17 + side * 0.13) * r)
			frontier = tip
	surf.surface_end()
	var hot := _material(tint.lightened(0.11), 0.56, 1.56)
	hot.render_priority = Floor.TRACES
	_track(_mesh(Vector3(at.x,0.083,at.z),surf,hot),life,"fracture",{"material":hot,"intensity":0.51})

func rescue_link(start: Vector3, finish: Vector3, fraction: float) -> void:
	if not enabled or DisplayServer.get_name() == "headless" or start.distance_squared_to(finish) <= 0.02:
		if is_instance_valid(lifeline):
			lifeline.hide()
		return
	if not is_instance_valid(lifeline):
		var shape := CylinderMesh.new()
		shape.height = 1.0
		shape.top_radius = 0.052
		shape.bottom_radius = 0.044
		shape.radial_segments = 7
		lifeline = _mesh(Vector3.ZERO, shape, _material(Color("#aaffd0"),0.8,1.40))
	var bridge: Vector3 = finish - start
	lifeline.show()
	lifeline.position = start.lerp(finish, 0.5)
	lifeline.quaternion = Quaternion(Vector3.UP,bridge.normalized())
	lifeline.scale = Vector3(1.0 + fraction * 0.51,bridge.length(),1.0 + fraction * 0.51)
