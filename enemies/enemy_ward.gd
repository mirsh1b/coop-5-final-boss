extends Node3D
## A persistent protective field is gold and bounded; hostile strikes remain red floor warnings.
const Floor = preload("res://scripts/combat/floor_layers.gd")
static var _shell_geometry: SphereMesh
static var _rim_geometry: TorusMesh
var _shell := StandardMaterial3D.new()
var _rim := StandardMaterial3D.new()


func _ready() -> void:
	top_level = true
	global_position = Vector3.ZERO
	global_rotation = Vector3.ZERO
	if _shell_geometry == null:
		_shell_geometry = SphereMesh.new()
		_shell_geometry.is_hemisphere = true
		_shell_geometry.radius = 1.0
		_shell_geometry.height = 2.0
		_shell_geometry.radial_segments = 26
		_shell_geometry.rings = 6
		_rim_geometry = TorusMesh.new()
		_rim_geometry.inner_radius = 0.965
		_rim_geometry.outer_radius = 1.035
		_rim_geometry.rings = 28
		_rim_geometry.ring_segments = 5
	_make_layer(_shell_geometry, _shell)
	_make_layer(_rim_geometry, _rim, true)
	hide()


func _make_layer(geometry: Mesh, surface: StandardMaterial3D, flat: bool = false) -> void:
	surface.render_priority = Floor.PERSISTENT_RIM if flat else Floor.ZONE_FILL
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var layer := MeshInstance3D.new()
	layer.mesh = geometry
	layer.material_override = surface
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if flat:
		layer.scale.y = 0.075
		layer.position.y = 0.022
	add_child(layer)


func update_ward(at: Vector3, radius: float, left: float) -> void:
	if not is_node_ready():
		return
	if left <= 0.0 or radius <= 0.0:
		hide()
		return
	global_position = at + Vector3.UP * 0.045
	scale = Vector3(radius, minf(2.90, radius * 0.57), radius)
	var fade: float = clampf(left / 0.35, 0, 1)
	_shell.albedo_color = Color(1.0, 0.72, 0.24, 0.115 * fade)
	_rim.albedo_color = Color(1.0, 0.86, 0.50, 0.74 * fade)
	show()
