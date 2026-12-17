extends Node3D
## Two short-lived cooperative signals. Positions and help state come from the
## host's boss models, never from an address, chat message or client position.
const LIFETIME := 5.0
const GATHER := Color("#73e4d7")
const RESCUE := Color("#ffd086")
const SEATS := [0, 1]

var _active: Dictionary = {}
var _views: Dictionary = {}
var _serial := 0
var _chevrons: ImmediateMesh
var _inks: Dictionary = {}


func request(seat: int, actors: Array, now: float) -> bool:
	if seat not in SEATS:
		return false
	for actor: Dictionary in actors:
		if int(actor.get("id", -1)) != seat or not bool(actor.get("connected", false)):
			continue
		var point: Variant = actor.get("position")
		if not point is Vector3 or not point.is_finite():
			return false
		var help := bool(actor.get("down", false))
		var current: Dictionary = _active.get(seat, {})
		# One call per seat at a time. A real fall may replace an ordinary
		# rally immediately; key repeats cannot keep either marker alive.
		if float(current.get("end", -1.0)) > now and (not help or bool(current.get("help", false))):
			return false
		_serial += 1
		_active[seat] = {"id": _serial, "pos": Vector3(point.x, 0.06, point.z),
			"help": help, "answered": false, "end": now + LIFETIME}
		return true
	return false


func answer(seat: int, id: int, actors: Array, now: float) -> bool:
	if seat not in SEATS:
		return false
	var marker: Dictionary = _active.get(1 - seat, {})
	if marker.is_empty() or marker.id != id or bool(marker.answered) or float(marker.end) <= now:
		return false
	var responder_alive := false
	var owner_available := false
	for actor: Dictionary in actors:
		if int(actor.get("id", -1)) == seat:
			responder_alive = bool(actor.get("alive", false)) and bool(actor.get("connected", false))
		elif int(actor.get("id", -1)) == 1 - seat:
			owner_available = bool(actor.get("connected", false)) and (not bool(marker.help) or bool(actor.get("down", false)))
	if not responder_alive or not owner_available:
		return false
	marker.answered = true
	return true


func seen_unanswered(seat: int) -> int:
	var marker: Node3D = _views.get(seat)
	return int(marker.get_meta("call_id", -1)) if is_instance_valid(marker) and marker.visible and not bool(marker.get_meta("answered", false)) else -1


func public_calls(now: float, actors: Dictionary) -> Dictionary:
	var result := {}
	for seat: int in _active.keys():
		var marker: Dictionary = _active[seat]
		var boss: Dictionary = actors.get(seat, {})
		if now >= float(marker.end) or not bool(boss.get("connected", false)) or (bool(marker.help) and not bool(boss.get("down", false))):
			_active.erase(seat)
		else:
			result[seat] = {"id": marker.id, "pos": marker.pos, "help": marker.help, "answered": marker.answered}
	return result


func clear_calls() -> void:
	_active.clear()
	for root: Node3D in _views.values():
		root.hide()


func present(calls: Dictionary) -> void:
	if calls.is_empty() and _views.is_empty():
		return
	for seat: int in SEATS:
		var record: Dictionary = calls.get(seat, {})
		var node: Node3D = _views.get(seat)
		if record.is_empty() or not record.get("pos") is Vector3:
			if is_instance_valid(node) and node.visible:
				node.hide()
			continue
		if not is_instance_valid(node):
			node = _make_marker(seat)
			_views[seat] = node
		var answered := bool(record.get("answered", false))
		if not node.visible or int(node.get_meta("call_id", -1)) != int(record.get("id", -1)) or bool(node.get_meta("answered", false)) != answered:
			node.position = record.pos
			var help := bool(record.get("help", false))
			var label := node.get_node("Flag") as Label3D
			label.text = ("ПОМОЩЬ В ПУТИ" if answered else "ПОМОГИ") if help else ("СБОР ПОДТВЕРЖДЁН" if answered else "СБОР")
			label.modulate = RESCUE if help else GATHER
			node.set_meta("answered", answered)
			(node.get_node("Arrows") as MeshInstance3D).material_override = _ink(help)
			node.set_meta("call_id", int(record.get("id", -1)))
			node.show()


func _make_marker(seat: int) -> Node3D:
	var spot := Node3D.new()
	spot.name = "Seat%dCall" % seat
	add_child(spot)
	var ground := MeshInstance3D.new()
	ground.name = "Arrows"
	ground.mesh = _ground_mesh()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.add_child(ground)
	var label := Label3D.new()
	label.name = "Flag"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 3.65
	label.pixel_size = 0.012
	label.font_size = 42
	label.outline_size = 9
	label.outline_modulate = Color("#14262c")
	label.shaded = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.add_child(label)
	return spot


func _ink(help: bool) -> StandardMaterial3D:
	if not _inks.has(help):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = RESCUE if help else GATHER
		_inks[help] = material
	return _inks[help]


func _ground_mesh() -> ImmediateMesh:
	if _chevrons:
		return _chevrons
	_chevrons = ImmediateMesh.new()
	_chevrons.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for quarter in 4:
		var angle := PI * 0.25 + float(quarter) * PI * 0.5
		var outward := Vector3(sin(angle), 0.0, cos(angle))
		var crosswise := Vector3(outward.z, 0, -outward.x)
		# Static inward chevrons, deliberately unlike enemy danger rings.
		var left := outward * 2.45 - crosswise * 0.59
		var right := outward * 2.45 + crosswise * 0.59
		var inner := outward * 1.65
		var middle := outward * 2.03
		for point: Vector3 in [left, inner, middle, middle, inner, right]:
			_chevrons.surface_add_vertex(point)
	_chevrons.surface_end()
	return _chevrons
