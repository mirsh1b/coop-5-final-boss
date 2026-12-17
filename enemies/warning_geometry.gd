extends RefCounted
## Presentation only: nominal world-space footprint, with no body-size padding.
## Return triangles so CPU tests can compare the drawing to the combat predicate.
const FILL_Y := 0.045
const RIM_Y := 0.056
const GUIDE_Y := 0.061


static func build(intent: Dictionary) -> Dictionary:
	var fill := PackedVector3Array()
	var rim := PackedVector3Array()
	var guides := PackedVector3Array()
	var center: Vector3 = intent.get("pos", Vector3.ZERO)
	var shape := str(intent.get("shape", ""))
	var support := bool(intent.get("support", false))
	if shape == "line":
		var half_width := float(intent.get("width", 0))
		var end: Vector3 = intent.get("end", center)
		if half_width > 0.0:
			if center.distance_squared_to(end) >= 0.001:
				_line(center, end, half_width, support, fill, rim, guides)
			else:
				# The narrowest possible segment is conservatively shown as a dot.
				_radial(center, half_width, 0, PI, false, support, str(intent.get("flavor", "")), fill, rim, guides)
	elif shape in ["circle", "arc"]:
		var radius := float(intent.get("radius", 0))
		var forward: Vector3 = intent.get("forward", Vector3.BACK)
		var aim := atan2(forward.x, forward.z)
		var half: float = float(intent.get("angle", 1)) if shape == "arc" else PI
		if radius > 0.0 and half > 0.0:
			var drawn_half: float = half - minf(0.001, half * 0.01) if shape == "arc" else half
			# Ignore subpixel round-off beyond the exact measured cone rays.
			_radial(center, radius, aim, drawn_half, shape == "arc", support, str(intent.get("flavor", "")), fill, rim, guides)
	return {"fill": fill, "rim": rim, "guides": guides}


static func _point(p: Vector3, height: float) -> Vector3:
	return Vector3(p.x, height, p.z)


static func _tri(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, height: float) -> void:
	out.append(_point(a, height))
	out.append(_point(b, height))
	out.append(_point(c, height))


static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, height: float) -> void:
	_tri(out, a, b, c, height)
	_tri(out, a, c, d, height)


static func _dir(angle: float) -> Vector3:
	return Vector3(sin(angle), 0, cos(angle))


static func _line(center: Vector3, end: Vector3, size: float, support: bool,
		fill: PackedVector3Array, rim: PackedVector3Array, guides: PackedVector3Array) -> void:
	var toward: Vector3 = (end - center).normalized()
	var tangent := Vector3(toward.z, 0, -toward.x)
	var side := tangent * size
	var inner_side := side * 0.69
	_quad(fill, center - side, center + side, end + side, end - side, FILL_Y)
	# Same round endcaps as point-to-segment distance. They don't add range.
	for sign_value: int in [-1, 1]:
		var tip: Vector3 = center if sign_value < 0 else end
		for segment in 8:
			var a: float = lerpf(-PI * 0.5, PI * 0.5, float(segment) / 8.0)
			var b: float = lerpf(-PI * 0.5, PI * 0.5, float(segment + 1) / 8.0)
			var u: Vector3 = (toward * cos(a) * sign_value + tangent * sin(a)) * size
			var v: Vector3 = (toward * cos(b) * sign_value + tangent * sin(b)) * size
			_tri(fill, tip, tip + u, tip + v, FILL_Y)
			_quad(rim, tip + u, tip + v, tip + v * 0.69, tip + u * 0.69, RIM_Y)
	var sections: int = 5 if support else 1
	for segment in sections:
		var from: Vector3 = center.lerp(end, float(segment) / float(sections))
		var to: Vector3 = center.lerp(end, (float(segment) + (0.67 if support else 1.0)) / float(sections))
		_quad(rim, from - side, from - inner_side, to - inner_side, to - side, RIM_Y)
		_quad(rim, from + inner_side, from + side, to + side, to + inner_side, RIM_Y)
	if support:
		_plus(guides, center.lerp(end, 0.5), size * 0.73)
	else:
		var length: float = center.distance_to(end)
		var head: float = minf(0.60, length * 0.081)
		for ratio: float in [0.20, 0.45, 0.70]:
			var middle: Vector3 = center.lerp(end, ratio)
			_tri(guides, middle + toward * head, middle - side * 0.65 - toward * head * 0.47,
				middle + side * 0.65 - toward * head * 0.47, GUIDE_Y)
		# Inset rails stop with a little end bar, not a directional arrow beyond the danger.
		for ratio: float in [0.06, 0.92]:
			var low: Vector3 = center.lerp(end, ratio)
			var high: Vector3 = center.lerp(end, minf(1.0, ratio + 0.045))
			_quad(guides, low - inner_side, low + inner_side, high + inner_side, high - inner_side, GUIDE_Y)


static func _radial(center: Vector3, radius: float, aim: float, half: float, cone: bool, support: bool,
		flavor: String, fill: PackedVector3Array, rim: PackedVector3Array, guides: PackedVector3Array) -> void:
	var samples: int = 20 if cone else 32
	var stroke: float = minf(radius * 0.28, clampf(radius * 0.115, 0.21, 0.32))
	var inner: float = radius - stroke
	for segment in samples:
		var u: Vector3 = _dir(aim + lerpf(-half, half, float(segment) / float(samples)))
		var v: Vector3 = _dir(aim + lerpf(-half, half, float(segment + 1) / float(samples)))
		_tri(fill, center, center + u * radius, center + v * radius, FILL_Y)
		if not support or posmod(segment, 4) != 3:
			_quad(rim, center + u * inner, center + u * radius, center + v * radius, center + v * inner, RIM_Y)
	if support:
		var glyph := minf(0.78, radius * 0.63)
		if flavor == "gear_build":
			_diamond(guides, center, glyph)
		else:
			_plus(guides, center, glyph)
	elif cone:
		var ray_width: float = minf(0.15, half * 0.20)
		for sign_value: int in [-1, 1]:
			var outside: float = aim + sign_value * half
			var inside: float = aim + sign_value * (half - ray_width)
			_tri(rim, center, center + _dir(outside) * radius, center + _dir(inside) * radius, RIM_Y)
		var fin: float = minf(radius * 0.080, radius * 0.59 * tan(minf(0.35, half * 0.24)))
		for fraction: float in [-0.43, 0.0, 0.43]:
			var arrow: Vector3 = _dir(aim + half * fraction)
			var tangent := Vector3(arrow.z, 0, -arrow.x)
			_tri(guides, center + arrow * (radius * 0.79),
				center + arrow * (radius * 0.59) + tangent * fin,
				center + arrow * (radius * 0.59) - tangent * fin, GUIDE_Y)
	else:
		# Circle-only inward ticks remain readable even when a tall view hides
		# part of its perimeter behind a player or a column.
		for i in 4:
			var radial := _dir(PI * 0.25 + PI * 0.5 * float(i))
			var tangent := Vector3(radial.z, 0, -radial.x)
			var base: Vector3 = center + radial * (radius * 0.88)
			var fin: Vector3 = tangent * minf(0.25, radius * 0.09)
			_tri(guides, center + radial * (radius * 0.72), base - fin, base + fin, GUIDE_Y)


static func _diamond(guides: PackedVector3Array, center: Vector3, radius: float) -> void:
	var corners := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for i in corners.size():
		var a: Vector3 = corners[i] * radius
		var b: Vector3 = corners[(i + 1) % corners.size()] * radius
		_quad(guides, center + a, center + b, center + b * 0.68, center + a * 0.68, GUIDE_Y)


static func _plus(guides: PackedVector3Array, center: Vector3, radius: float) -> void:
	var width: float = radius * 0.25
	for i in 2:
		var axis := Vector3.RIGHT if i == 0 else Vector3.BACK
		var side := Vector3.BACK if i == 0 else Vector3.RIGHT
		_quad(guides, center - axis * radius - side * width, center + axis * radius - side * width,
			center + axis * radius + side * width, center - axis * radius + side * width, GUIDE_Y)
