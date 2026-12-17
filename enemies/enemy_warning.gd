extends MeshInstance3D
## World-space floor marker with separate high-contrast border and filled shape.
var _fill := StandardMaterial3D.new()
var _edge := StandardMaterial3D.new()
var _signature := ""


func _ready() -> void:
	top_level = true
	global_position = Vector3.ZERO
	global_rotation = Vector3.ZERO
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mat in [_fill, _edge]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hide()


func update_marker(intent: Dictionary, progress: float) -> void:
	if not is_inside_tree():
		return
	if intent.is_empty():
		hide()
		_signature = ""
		return
	var supportive: bool = bool(intent.get("support", false))
	var color := Color("80e4c5") if supportive else Color("f96569")
	if str(intent.get("flavor", "")) in ["ice", "moon"] and not supportive:
		color = Color("ef8dcc")
	_fill.albedo_color = Color(color.r, color.g, color.b, lerpf(0.16, 0.36, clampf(progress, 0.0, 1.0)))
	_edge.albedo_color = Color(color.r, color.g, color.b, 0.91)
	var signature: String = str([intent.get("shape"), intent.get("pos"), intent.get("end"), intent.get("radius"),
		intent.get("angle"), intent.get("width"), supportive, intent.get("flavor")])
	if signature != _signature:
		_signature = signature
		_reset_mesh(intent)
	show()


func _point(p: Vector3, height: float) -> Vector3:
	return Vector3(p.x, height, p.z)


func _triangle(out: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, height: float) -> void:
	out.surface_add_vertex(_point(a, height))
	out.surface_add_vertex(_point(b, height))
	out.surface_add_vertex(_point(c, height))


func _quad(out: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, height: float) -> void:
	_triangle(out, a, b, c, height)
	_triangle(out, a, c, d, height)


func _reset_mesh(intent: Dictionary) -> void:
	var figure := ImmediateMesh.new()
	var center: Vector3 = intent["pos"]
	var shape := str(intent["shape"])
	if shape == "line":
		var end: Vector3 = intent["end"]
		var toward: Vector3 = (end - center).normalized()
		if toward.length_squared() < 0.01:
			toward = Vector3.BACK
			end = center + toward * 0.25
		var side := Vector3(toward.z, 0, -toward.x) * float(intent["width"])
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _fill)
		_quad(figure, center - side, center + side, end + side, end - side, 0.045)
		figure.surface_end()
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _edge)
		var near := side * 0.79
		_quad(figure, center - side, center - near, end - near, end - side, 0.050)
		_quad(figure, center + near, center + side, end + side, end + near, 0.050)
		for i in range(3):
			var middle: Vector3 = center.lerp(end, 0.25 + float(i) * 0.23)
			_triangle(figure, middle + toward * 0.32, middle - side * 0.41 - toward * 0.17, middle + side * 0.41 - toward * 0.17, 0.054)
		figure.surface_end()
	else:
		var radius := float(intent["radius"])
		var supportive: bool = bool(intent.get("support", false))
		var front: Vector3 = intent.get("forward", Vector3.BACK)
		var aim: float = atan2(front.x, front.z)
		var half: float = float(intent["angle"]) if shape == "arc" else PI
		var samples: int = 18 if shape == "arc" else 28
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _fill)
		for i in samples:
			var a: float = aim + lerpf(-half, half, float(i) / float(samples))
			var b: float = aim + lerpf(-half, half, float(i + 1) / float(samples))
			_triangle(figure, center, center + Vector3(sin(a), 0, cos(a)) * radius, center + Vector3(sin(b), 0, cos(b)) * radius, 0.045)
		figure.surface_end()
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _edge)
		for i in samples:
			if supportive and posmod(i, 4) == 3:
				continue
			var a: float = aim + lerpf(-half, half, float(i) / float(samples))
			var b: float = aim + lerpf(-half, half, float(i + 1) / float(samples))
			var u := Vector3(sin(a), 0, cos(a))
			var v := Vector3(sin(b), 0, cos(b))
			var inner := maxf(0.01, radius - 0.15)
			_quad(figure, center + u * inner, center + u * radius, center + v * radius, center + v * inner, 0.05)
		if supportive:
			var glyph := minf(0.72, radius * 0.61)
			if str(intent.get("flavor", "")) == "gear_build":
				_diamond(figure, center, glyph)
			else:
				_plus(figure, center, glyph)
		if shape == "arc":
			for a: float in [aim - half, aim + half]:
				var ray := Vector3(sin(a), 0, cos(a)) * radius
				var side := Vector3(cos(a), 0, -sin(a)) * 0.06
				_quad(figure, center - side, center + side, center + ray + side, center + ray - side, 0.05)
		figure.surface_end()
	mesh = figure


func _diamond(figure: ImmediateMesh, center: Vector3, radius: float) -> void:
	var corners := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for i in corners.size():
		var a: Vector3 = corners[i] * radius
		var b: Vector3 = corners[(i + 1) % corners.size()] * radius
		_quad(figure, center + a, center + b, center + b * 0.73, center + a * 0.73, 0.055)


func _plus(figure: ImmediateMesh, center: Vector3, radius: float) -> void:
	var thin: float = radius * 0.20
	for i in 2:
		var long := Vector3.RIGHT if i == 0 else Vector3.BACK
		var short := Vector3.BACK if i == 0 else Vector3.RIGHT
		_quad(figure, center - long * radius - short * thin, center + long * radius - short * thin,
			center + long * radius + short * thin, center - long * radius + short * thin, 0.055)
