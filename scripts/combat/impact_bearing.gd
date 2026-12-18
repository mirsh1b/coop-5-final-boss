extends Control
## A short, seat-local receipt for actual damage. This shows the impact side,
## not an enemy tracker: an area cast at your feet has no invented bearing.
const LIFETIME := 0.62
const LIMIT := 3
const MATCH_COS := 0.9396926 # merge within 20 degrees, at most three independent sides
const INK := Color("#321c31")
const FACE := Color("#fc997d")
const LIGHT := Color("#ffe4c2")
var marks: Array[Dictionary] = []
var still := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reset_marks()

func reset_marks() -> void:
	marks.clear()
	hide()
	set_process(false)

func notice(at: Vector3, origin: Vector3, age: float) -> void:
	if not at.is_finite() or not origin.is_finite() or not is_finite(age) or age >= LIFETIME:
		return
	var diff := Vector2(origin.x - at.x, origin.z - at.z)
	var bearing := diff.normalized() if diff.length_squared() >= 0.36 else Vector2.ZERO
	var remaining := LIFETIME - maxf(0.0, age)
	var weakest := 0
	for i in marks.size():
		var entry := marks[i]
		var prior: Vector2 = entry.bearing
		if (bearing == Vector2.ZERO and prior == Vector2.ZERO) or bearing.dot(prior) >= MATCH_COS:
			if remaining >= float(entry.left):
				entry.bearing = bearing
				entry.left = remaining
			return
		if float(entry.left) < float(marks[weakest].left):
			weakest = i
	if marks.size() >= LIMIT:
		# Equal-time crossfire retains the newest side when all are fresh;
		# a late older packet may never displace a newer observation.
		if remaining < float(marks[weakest].left) - 0.001:
			return
		marks.remove_at(weakest)
	marks.append({"bearing":bearing,"left":remaining})
	show()
	set_process(true)
	queue_redraw()

func advance_marks(dt: float) -> void:
	for i in range(marks.size()-1, -1, -1):
		marks[i].left -= maxf(0.0, dt)
		if float(marks[i].left) <= 0.0:
			marks.remove_at(i)
	if marks.is_empty():
		reset_marks()
	else:
		queue_redraw()

func _process(delta: float) -> void:
	advance_marks(delta)

static func screen_direction(bearing: Vector2, camera_right: Vector3) -> Vector2:
	# Use the actual camera, not the hero's facing. Projecting the right axis
	# onto the ground also works when a wall moves the camera high or low.
	var right := Vector2(camera_right.x, camera_right.z).normalized()
	if right == Vector2.ZERO or bearing == Vector2.ZERO:
		return Vector2.ZERO
	var forward := Vector2(right.y, -right.x)
	return Vector2(bearing.dot(right), -bearing.dot(forward)).normalized()

static func marker_radius(viewport: Vector2) -> float:
	return clampf(minf(viewport.x, viewport.y)*0.125, 44.0, 100.0)

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or marks.is_empty():
		return
	var center := size * 0.5
	var radius := marker_radius(size)
	var scale_px := clampf(radius / 86.0, 0.74, 1.18)
	for mark in marks:
		var left := clampf(float(mark.left) / LIFETIME, 0.0, 1.0)
		var opacity := smoothstep(0.0, 0.38, left)
		var side := screen_direction(mark.bearing, camera.global_transform.basis.x)
		if side == Vector2.ZERO:
			# Small static dots show a centered area impact, never four attackers.
			for i in 4:
				var pos := center + Vector2.UP.rotated((0.25 + float(i) * 0.5) * PI) * (radius * 0.61)
				draw_circle(pos, 3.3 * scale_px, Color(INK, 0.92 * opacity))
				draw_circle(pos, 1.8 * scale_px, Color(LIGHT, 0.95 * opacity))
		else:
			var radius_now := radius + (0.0 if still else 4.0 * scale_px * (1.0 - left))
			var tip := center + side * radius_now
			var tangent := side.orthogonal()
			# Dark contour + pale notch remain legible on lava, snow and gold.
			var rear := tip - side * 6.5 * scale_px
			var wing := tangent * 12.0 * scale_px
			var edge := PackedVector2Array([rear-wing, tip, rear+wing])
			draw_polyline(edge, Color(INK, 0.94 * opacity), 6.4 * scale_px, true)
			draw_polyline(edge, Color(FACE, opacity), 3.5 * scale_px, true)
			draw_line(tip - side * 1.2 * scale_px, tip - side * 4.1 * scale_px, Color(LIGHT, opacity), 2.4 * scale_px, true)
