extends MeshInstance3D
## World-space floor marker with separate high-contrast border and filled shape.
const Floor = preload("res://scripts/combat/floor_layers.gd")
const Draw = preload("res://enemies/warning_geometry.gd")
const FOOTPRINT_FIELDS := [&"shape", &"pos", &"end", &"radius", &"angle", &"width", &"forward", &"support", &"flavor"]
# Draw every translucent fill before any border. Danger rims keep their
# original default layer (other world-space UI is not demoted or bypassed).
const FILL_LAYER := Floor.INTENT_FILL
const AID_RIM_LAYER := Floor.SUPPORT_RIM
const DANGER_RIM_LAYER := Floor.DANGER_RIM
var _fill := StandardMaterial3D.new()
var _edge := StandardMaterial3D.new()
var _last_intent: Dictionary = {}
var _tint := Color.WHITE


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
	_fill.render_priority = FILL_LAYER
	_edge.vertex_color_use_as_albedo = true
	_edge.vertex_color_is_srgb = true
	_edge.albedo_color = Color(1, 1, 1, 0.96)
	hide()


func update_marker(intent: Dictionary, progress: float) -> void:
	if not is_inside_tree():
		return
	if intent.is_empty():
		if visible:
			hide()
			_last_intent = {}
		return
	# The host usually presents precisely the same intent for many ticks;
	# the guest receives equivalent dictionaries in fresh snapshots. Native
	# value comparison avoids rebuilding a formatted string of 3D vectors
	# at render/physics rate. Keep a copy to catch in-place geometry edits.
	if intent != _last_intent:
		var changed := not visible
		if not changed:
			for key: StringName in FOOTPRINT_FIELDS:
				if intent.get(key) != _last_intent.get(key):
					changed = true
					break
		_last_intent = intent.duplicate()
		if changed:
			var supportive := bool(intent.get("support", false))
			_tint = Color("80e4c5") if supportive else Color("f96569")
			if not supportive and str(intent.get("flavor", "")) in ["ice", "moon"]:
				_tint = Color("ef8dcc")
			_edge.render_priority = AID_RIM_LAYER if supportive else DANGER_RIM_LAYER
			_reset_mesh(intent)
			show()
	_fill.albedo_color = Color(_tint, lerpf(0.16, 0.36, clampf(progress, 0.0, 1.0)))


func _reset_mesh(intent: Dictionary) -> void:
	var batches: Dictionary = Draw.build(intent)
	var figure := ImmediateMesh.new()
	var fill: PackedVector3Array = batches["fill"]
	if not fill.is_empty():
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _fill)
		for vertex in fill:
			figure.surface_add_vertex(vertex)
		figure.surface_end()
	var rim: PackedVector3Array = batches["rim"]
	var guides: PackedVector3Array = batches["guides"]
	if not rim.is_empty() or not guides.is_empty():
		figure.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _edge)
		figure.surface_set_color(_tint)
		for vertex in rim:
			figure.surface_add_vertex(vertex)
		# Retain geometry and hue, but separate arrows/pluses from their own
		# footprint with luminance as well. No pulse or additional draw pass.
		figure.surface_set_color(_tint.lightened(0.60))
		for vertex in guides:
			figure.surface_add_vertex(vertex)
		figure.surface_end()
	mesh = figure
