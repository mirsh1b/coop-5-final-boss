extends Node3D
## A stage emblem on the far gate lintels, never a floor danger marker or collider.
const THEMES := {
	0: {"sky": Color("25213b"), "ambient": Color("b8a9d6"), "sun": Color("ffdcbf"),
		"emblem": ["00100", "01110", "11111", "01110", "00100"], "colors": [Color("d4a388"), Color("b8a5d4")]},
	5: {"sky": Color("30243f"), "ambient": Color("cab7d8"), "sun": Color("ffe1bb"),
		"emblem": ["01110", "01010", "01010", "00100", "01110"], "colors": [Color("f0be8c"), Color("c7a185")]},
	10: {"sky": Color("30284f"), "ambient": Color("c4b8e5"), "sun": Color("f0ddff"),
		"emblem": ["10001", "00100", "01110", "00100", "10001"], "colors": [Color("c9a9f8"), Color("a7dbee")]},
	15: {"sky": Color("282843"), "ambient": Color("c2b9df"), "sun": Color("fce1cf"),
		"emblem": ["11011", "10001", "11011", "11011", "10001"], "colors": [Color("facb8b"), Color("a9cef5")]},
	20: {"sky": Color("392d3c"), "ambient": Color("d2bfdf"), "sun": Color("ffebc8"),
		"emblem": ["10101", "01110", "11111", "01110", "10101"], "colors": [Color("f1dba3"), Color("d7eff3")]},
	25: {"sky": Color("243448"), "ambient": Color("b6c9e5"), "sun": Color("e0e7ff"),
		"emblem": ["00100", "00110", "00111", "11111", "01110"], "colors": [Color("97d4dc"), Color("c9dfed")]},
	30: {"sky": Color("372437"), "ambient": Color("cab1d3"), "sun": Color("ffd4c4"),
		"emblem": ["10101", "11111", "11111", "10001", "11111"], "colors": [Color("f4c494"), Color("ddacc4")]},
}

var stage := -1
var _wall_runes: MultiMeshInstance3D
var _chipped_tile: BoxMesh


static func for_stage(value: int) -> Dictionary:
	return THEMES.get(value, THEMES[0])


static func tile_at(lane: int, tile: Vector2) -> Transform3D:
	var angle: float = float(posmod(lane, 8)) * TAU / 8.0
	var outward := Vector3(sin(angle), 0, cos(angle))
	var tangent := Vector3(outward.z, 0, -outward.x)
	var anchor := outward * 32.04 + Vector3.UP * 5.64
	return Transform3D(Basis(Vector3.UP, angle), anchor + 0.305 * (tangent * tile.x + Vector3.UP * tile.y))


func _ready() -> void:
	_wall_runes = MultiMeshInstance3D.new()
	_wall_runes.name = "DistantGateEmblems"
	_wall_runes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chipped_tile = BoxMesh.new()
	_chipped_tile.size = Vector3(0.255, 0.255, 0.15)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	_wall_runes.material_override = mat
	add_child(_wall_runes)
	set_stage(0)


func set_stage(value: int) -> void:
	var mark: int = value if THEMES.has(value) else 0
	if _wall_runes == null or mark == stage:
		return
	stage = mark
	var palette: Dictionary = for_stage(stage)
	var shape: Array = palette["emblem"]
	var accents: Array = palette["colors"]
	var marks: Array[Vector2] = []
	for y in shape.size():
		var row: String = shape[y]
		for x in row.length():
			if row.substr(x, 1) == "1":
				marks.append(Vector2(x - 2.0, 2.0 - y))
	var model := MultiMesh.new()
	model.mesh = _chipped_tile
	model.transform_format = MultiMesh.TRANSFORM_3D
	model.use_colors = true
	model.instance_count = marks.size() * 8
	for lane in 8:
		for i in marks.size():
			var tile: Vector2 = marks[i]
			var shade: Color = accents[0 if tile.x <= -0.1 else 1]
			model.set_instance_transform(lane * marks.size() + i, tile_at(lane, tile))
			model.set_instance_color(lane * marks.size() + i, shade)
	_wall_runes.multimesh = model
