extends Node3D
## Render-only telegraphs, sourced from host wave events.

func display(event: Dictionary) -> void:
	var kind := String(event.get("type", event.get("kind", "")))
	if kind == "spawn_warning":
		for point: Variant in event.get("positions", []):
			if point is Vector3:
				_ring(point, 1.45, clampf(float(event.get("duration", 0.75)), 0.18, 3.0), Color("#fabc62"))
	elif kind in ["structure_help","structure_zap","structure_burn"]:
		var at: Variant = event.get("pos")
		var ink := Color("#7bd6cb") if kind == "structure_help" else (Color("#abbdff") if kind == "structure_zap" else Color("#ff884f"))
		if at is Vector3:
			_ring(at, float(event.get("radius", 1.8)), float(event.get("duration", 0.48)), ink)
	elif kind in ["telegraph", "hazard", "attack_warning", "boss_warning"]:
		var at: Variant = event.get("pos", event.get("position", Vector3.ZERO))
		if at is Vector3:
			_ring(at, clampf(float(event.get("radius", 2.7)), 0.6, 12.0),
				clampf(float(event.get("duration", event.get("time", 0.6))), 0.16, 4.0), Color("#ff4a67"))

func _ring(point: Vector3, radius: float, duration: float, ink: Color) -> void:
	var highlight := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 7
	highlight.mesh = torus
	highlight.scale = Vector3(radius, 0.37, radius)
	highlight.position = Vector3(point.x, maxf(0.10, point.y + 0.09), point.z)
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(ink, 0.95)
	highlight.material_override = material
	add_child(highlight)
	var tw := create_tween()
	tw.tween_property(material, "albedo_color", Color(ink, 0.0), duration).set_ease(Tween.EASE_IN)
	tw.tween_callback(highlight.queue_free)
