extends RefCounted
## Original low-poly allied silhouettes, batched once by rigid joint and shading.
## This has no HP, collision, movement or network responsibilities.

const KINDS: Array[String] = ["skeleton", "raised", "elite_skeleton", "flame_skeleton", "titan",
	"portal_guard", "barrack_goblin", "storm_wisp", "slime"]
const COLORS := {
	"skeleton": ["#d5c49b", "#465758", "#78f5b4", "#aa9c78"],
	"raised": ["#d2c7b8", "#504964", "#add8d0", "#ad9bbb"],
	"elite_skeleton": ["#f0deba", "#4b4468", "#c5fff0", "#b99152"],
	"flame_skeleton": ["#b67a5c", "#392936", "#ffad5b", "#d47337"],
	"titan": ["#e5cf9c", "#4d526a", "#92ffe1", "#b39967"],
	"portal_guard": ["#a5b8d5", "#4b5282", "#cf9fff", "#816dc1"],
	"barrack_goblin": ["#a1c15a", "#53423b", "#faebaf", "#c88d53"],
	"storm_wisp": ["#7dbcde", "#555c9d", "#d7ecff", "#a3a9f1"],
	"slime": ["#76b84e", "#497954", "#defcad", "#a1dd70"]
}

static var _cache: Dictionary = {}
static var _basis_mesh: Dictionary = {}
static var _vertex_swatches: Dictionary = {}
static var _lit: StandardMaterial3D
static var _unshaded: StandardMaterial3D

static func make(requested: String) -> Node3D:
	var kind: String = requested if KINDS.has(requested) else "skeleton"
	var kit: Dictionary = _kit(kind)
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "MinionBody"
	root.add_child(body)
	body.scale = kit.scale
	body.set_meta("rest_size", Vector3(kit.scale))
	var mesh := MeshInstance3D.new()
	mesh.mesh = kit.body
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh)
	var movers: Array[Node3D] = []
	for row: Dictionary in kit.joints:
		var joint := Node3D.new()
		joint.name = str(row.name)
		body.add_child(joint)
		joint.position = row.at
		var part := MeshInstance3D.new()
		part.mesh = row.mesh
		joint.add_child(part)
		movers.append(joint)
	root.set_meta("limbs", movers)
	root.set_meta("motion_style", str(kit.motion))
	return root

static func _kit(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	_materials()
	var board: Array = COLORS.get(kind,COLORS["skeleton"])
	var bone := Color(board[0])
	var shade := Color(board[1])
	var light := Color(board[2])
	var trim := Color(board[3])
	var body: Array = []
	var joints: Array[Dictionary] = []
	var form: Vector3 = Vector3.ONE
	var motion: String = "stride"
	if kind == "storm_wisp":
		motion = "hover"
		body.append_array([
			_part("gem",Vector3(0,1.24,0),Vector3(1.03,1.38,1.03),shade),
			_part("gem",Vector3(0,1.38,0.14),Vector3(0.67,0.84,0.72),bone),
			_part("gem",Vector3(0,1.46,0.46),Vector3(0.33,0.59,0.26),light,true),
			_part("plate",Vector3(0,1.45,-0.42),Vector3(0.39,0.88,0.16),trim,false,Vector3(0.18,0,0.10))
		])
		for side: float in [-1,1]:
			var sparks: Array = [_part("gem",Vector3(side*0.24,0.10,0.07),Vector3(0.25,0.66,0.28),trim),
				_part("gem",Vector3(side*0.24,0.57,0.13),Vector3(0.13,0.32,0.15),light,true),
				_part("gem",Vector3(side*0.38,-0.26,0.10),Vector3(0.10,0.21,0.10),light,true)]
			joints.append(_joint("StormWing",Vector3(side*0.48,1.25,0),sparks))
	elif kind == "slime":
		motion = "squish"
		body.append_array([
			_part("ball",Vector3(0,0.43,0),Vector3(1.46,1.08,1.24),bone),
			_part("ball",Vector3(0,0.28,0.21),Vector3(1.28,0.57,1.09),shade),
			_part("ball",Vector3(0,0.64,0.13),Vector3(0.86,0.62,0.92),trim),
			_part("ball",Vector3(-0.43,0.22,0.50),Vector3(0.56,0.48,0.51),trim),
			_part("ball",Vector3(0.47,0.24,0.49),Vector3(0.63,0.53,0.51),bone),
			_part("plate",Vector3(0,0.38,0.59),Vector3(0.23,0.083,0.12),shade),
			_part("ball",Vector3(-0.24,0.60,0.59),Vector3(0.16,0.17,0.093),light,true),
			_part("ball",Vector3(0.23,0.59,0.61),Vector3(0.16,0.17,0.093),light,true)
		])
	else:
		var goblin: bool = kind == "barrack_goblin"
		var plate: bool = kind in ["titan", "portal_guard","elite_skeleton"]
		var royal: bool = kind in ["titan","elite_skeleton","portal_guard"]
		if kind == "titan":
			form = Vector3(2.52,2.60,2.43)
		elif plate:
			form = Vector3(1.21,1.25,1.22)
		elif goblin:
			form = Vector3(1.12,0.88,1.08)
		body.append_array([
			_part("plate",Vector3(0,1.16,-0.06),Vector3(0.29,0.68,0.26),shade),
			_part("plate",Vector3(0,0.93,0.02),Vector3(0.55,0.25,0.34),trim),
			_part("ball",Vector3(0,1.91,0.045),Vector3(0.61,0.57,0.56),bone),
			_part("plate",Vector3(0,1.71,0.12),Vector3(0.40,0.19,0.36),trim),
			_part("plate",Vector3(0,1.78,0.293),Vector3(0.27,0.061,0.116),shade),
			_part("plate",Vector3(0,1.56,-0.02),Vector3(0.65,0.16,0.29),bone)
		])
		if goblin:
			body.append_array([
				_part("plate",Vector3(0,1.27,0.05),Vector3(0.63,0.58,0.39),shade),
				_part("prism",Vector3(0,2.21,-0.025),Vector3(0.57,0.35,0.49),shade),
				_part("plate",Vector3(0,2.09,0.224),Vector3(0.62,0.12,0.15),trim),
				_part("ball",Vector3(0,1.91,0.32),Vector3(0.21,0.19,0.15),bone)
			])
		else:
			for rib: int in range(3):
				for side: float in [-1,1]:
					body.append(_part("plate",Vector3(side*0.167,1.19+float(rib)*0.136,0.137),
						Vector3(0.295+float(rib)*0.048,0.072,0.18),bone,false,Vector3(0,side*0.15,side*0.14)))
			body.append(_part("gem",Vector3(0,1.32,0.254),Vector3(0.11,0.21,0.09),light,true))
			if plate:
				body.append(_part("plate",Vector3(0,1.26,-0.18),Vector3(0.58,0.59,0.24),shade))
				body.append(_part("gem",Vector3(0,1.40,0.26),Vector3(0.29,0.41,0.15),light,true))
		for side: float in [-1,1]:
			body.append(_part("plate",Vector3(side*0.152,1.95,0.298),Vector3(0.16,0.083,0.057),shade,false,Vector3(0,0,side*0.17)))
			body.append(_part("gem",Vector3(side*0.146,1.947,0.334),Vector3(0.103,0.064,0.065),light,true))
			if goblin:
				body.append(_part("prism",Vector3(side*0.43,2.00,-0.006),Vector3(0.21,0.43,0.21),bone,false,Vector3(0,0,-side*1.10)))
			elif royal:
				body.append(_part("prism",Vector3(side*0.26,2.255,0.014),Vector3(0.19,0.49,0.17),trim,false,Vector3(0,0,-side*0.24)))
		if royal:
			body.append(_part("gem",Vector3(0,2.22,0.28),Vector3(0.24,0.35,0.15),light,true))
		if kind == "flame_skeleton":
			for slot: int in range(3):
				body.append(_part("prism",Vector3((slot-1)*0.22,2.22+float(slot%2)*0.09,0),
					Vector3(0.12,0.34,0.12),light,true,Vector3(-0.16,0,0.13)))
		for side: float in [-1.0,1.0]:
			var shoulder: float = (0.43 if plate else 0.36)*side
			var arm: Array = [
				_part("ball",Vector3(0,-0.08,0),Vector3(0.23,0.25,0.24),trim),
				_part("plate",Vector3(0,-0.32,0.028),Vector3(0.15,0.47,0.17),bone),
				_part("gem",Vector3(0,-0.62,0.072),Vector3(0.18,0.21,0.20),shade)
			]
			if plate or goblin:
				arm.append(_part("gem",Vector3(side*0.06,-0.04,-0.02),Vector3(0.47,0.31,0.41),shade))
				arm.append(_part("plate",Vector3(side*0.067,-0.18,0.10),Vector3(0.27,0.07,0.13),trim))
			if side > 0.0:
				arm.append(_part("plate",Vector3(0,-0.59,0.29),Vector3(0.14,0.64,0.15),trim))
				arm.append(_part("gem",Vector3(0,-0.46,0.31),Vector3(0.19,0.46,0.145),light,true))
			elif kind in ["portal_guard","barrack_goblin"]:
				arm.append(_part("gem",Vector3(-0.045,-0.39,0.25),Vector3(0.49,0.64,0.19),trim))
				arm.append(_part("gem",Vector3(-0.039,-0.41,0.355),Vector3(0.23,0.32,0.053),shade))
			joints.append(_joint("Fore",Vector3(shoulder,1.56,0.006),arm))
		for side: float in [-1.0,1.0]:
			var leg: Array = [
				_part("plate",Vector3(0,-0.38,0.005),Vector3(0.19,0.71,0.19),bone),
				_part("ball",Vector3(0,-0.25,0.037),Vector3(0.23,0.24,0.22),trim),
				_part("plate",Vector3(0,-0.79,0.11),Vector3(0.25,0.19,0.39),shade)
			]
			joints.append(_joint("Hind",Vector3(side*0.165,0.91,0),leg))
	var kit: Dictionary = {"body":_bake(body),"joints":joints,"scale":form,"motion":motion}
	_cache[kind] = kit
	return kit

static func _part(shape: String, at: Vector3, size: Vector3, tint: Color, glowing: bool = false, euler: Vector3 = Vector3.ZERO) -> Dictionary:
	return {"shape":shape,"at":at,"size":size,"tint":tint,"glowing":glowing,"euler":euler}

static func _joint(name: String, at: Vector3, detail: Array) -> Dictionary:
	return {"name":name,"at":at,"mesh":_bake(detail)}

static func _materials() -> void:
	if _lit != null:
		return
	_lit = StandardMaterial3D.new()
	_lit.vertex_color_use_as_albedo = true
	_lit.albedo_color = Color.WHITE
	_lit.roughness = 0.69
	_lit.metallic = 0.10
	_unshaded = StandardMaterial3D.new()
	_unshaded.vertex_color_use_as_albedo = true
	_unshaded.albedo_color = Color.WHITE
	_unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

static func _tinted(shape: String, color: Color) -> ArrayMesh:
	var key: String = shape+":"+color.to_html()
	if _vertex_swatches.has(key):
		return _vertex_swatches[key]
	if not _basis_mesh.has(shape):
		match shape:
			"ball":
				var primitive := SphereMesh.new()
				primitive.radius = 0.5
				primitive.height = 1.0
				primitive.radial_segments = 8
				primitive.rings = 5
				_basis_mesh[shape] = primitive
			"gem":
				var primitive := SphereMesh.new()
				primitive.radius = 0.5
				primitive.height = 1.0
				primitive.radial_segments = 6
				primitive.rings = 3
				_basis_mesh[shape] = primitive
			"prism":
				var primitive := CylinderMesh.new()
				primitive.top_radius = 0.08
				primitive.bottom_radius = 0.5
				primitive.height = 1.0
				primitive.radial_segments = 6
				_basis_mesh[shape] = primitive
			_:
				_basis_mesh[shape] = BoxMesh.new()
	var shape_mesh: PrimitiveMesh = _basis_mesh[shape]
	var arrays: Array = shape_mesh.surface_get_arrays(0)
	var dots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(dots.size())
	colors.fill(color)
	arrays[Mesh.ARRAY_COLOR] = colors
	var tinted := ArrayMesh.new()
	tinted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_vertex_swatches[key] = tinted
	return tinted

static func _bake(parts: Array) -> ArrayMesh:
	var merged := ArrayMesh.new()
	for lamp: bool in [false,true]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var parts_in_use: int = 0
		for segment: Dictionary in parts:
			if bool(segment.glowing)!=lamp:
				continue
			var source: ArrayMesh = _tinted(segment.shape,segment.tint)
			var where := Transform3D(Basis.from_euler(Vector3(segment.euler)).scaled(Vector3(segment.size)),Vector3(segment.at))
			tool.append_from(source,0,where)
			parts_in_use += 1
		if parts_in_use > 0:
			tool.set_material(_unshaded if lamp else _lit)
			tool.commit(merged)
	return merged
