extends MeshInstance3D
## World-space floor marker with separate high-contrast border and filled shape.
const Draw = preload("res://enemies/warning_geometry.gd")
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
		intent.get("angle"), intent.get("width"), intent.get("forward"), supportive, intent.get("flavor")])
	if signature != _signature:
		_signature = signature
		_reset_mesh(intent)
	show()


func _reset_mesh(intent: Dictionary) -> void:
	var batches: Dictionary = Draw.build(intent)
	var figure := ImmediateMesh.new()
	for key in ["fill", "rim"]:
		var vertices: PackedVector3Array = batches[key]
		if key == "rim":
			vertices.append_array(batches["guides"])
		if vertices.is_empty():
			continue
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _fill if key == "fill" else _edge)
		for vertex in vertices:
			figure.surface_add_vertex(vertex)
		figure.surface_end()
	mesh = figure
