extends Node3D
## Three immutable draw batches: floor/mosaics, low perimeter masonry, and dunes.
## Insets stay flat and muted; skill telegraphs remain on top. None creates physics.
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
const LIMESTONE := [Color("a37e65"), Color("a98469"), Color("a78169"), Color("ad896b"), Color("a27e67")]
const ROAD := [Color("c3a076"), Color("b99a76"), Color("c4a47d"), Color("b69a78")]
const LAPIS := Color("526c74")
const BRASS := Color("be9d70")
const GLASS := Color("548782")
const CREAM := Color("d0b181")

func _ready() -> void:
	_pavement()
	_commit("GlazedPaving", false)
	_parapets()
	_commit("GatesAndBalustrades", true)
	_desert()
	_commit("PaintedDunes", false)

func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ink: Color) -> void:
	_verts.append(a); _verts.append(b); _verts.append(c)
	_normals.append(n); _normals.append(n); _normals.append(n)
	_colors.append(ink); _colors.append(ink); _colors.append(ink)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ink: Color) -> void:
	_tri(a, b, c, n, ink)
	_tri(a, c, d, n, ink)

func _commit(title: String, shadows: bool) -> void:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _verts
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _colors
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.93
	baked.surface_set_material(0, material)
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = baked
	if not shadows:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	_verts = PackedVector3Array(); _normals = PackedVector3Array(); _colors = PackedColorArray()

func _rect(cx: float, cz: float, width: float, depth: float, y: float, paint: Color) -> void:
	var x := width * 0.5; var z := depth * 0.5
	_quad(Vector3(cx-x,y,cz-z), Vector3(cx+x,y,cz-z), Vector3(cx+x,y,cz+z), Vector3(cx-x,y,cz+z), Vector3.UP, paint)

func _pavement() -> void:
	# Split the threshold into a straight procession and two quieter working courts.
	# Deterministic masonry, no per-frame rebuilding or invisible interior walls.
	for iz in range(-13, 14):
		for ix in range(-11, 12):
			var x := float(ix) * 2.65 + (1.325 if posmod(iz, 2) else 0.0)
			var z := float(iz) * 2.12
			if Vector2(absf(x) + 1.32, absf(z) + 1.06).length() < 30.95:
				var dye := LIMESTONE[posmod(ix * 11 + iz * 7 + ix * iz, LIMESTONE.size())] as Color
				_rect(x, z, 2.57, 2.04, 0.014, dye)
	for z in range(-14, 15):
		var center_z := z * 2.02
		for side: int in [-1, 1]:
			_rect(side * 1.64, center_z, 3.19, 1.99, 0.026, ROAD[posmod(z + side, ROAD.size())])
			_rect(side * 3.43, center_z, .15, 2.02, 0.030, CREAM)
			_rect(side * 3.61, center_z, .12, 2.02, 0.030, LAPIS)
	# Flush tiled watercourses have real crossing stones and no collision or fall volumes.
	for side: int in [-1, 1]:
		var x := side * 11.6
		_rect(x, 0, 1.24, 35, .026, BRASS)
		_rect(x, 0, .90, 34.78, .030, GLASS)
		for n in range(-4, 5):
			var z := n * 3.9 + side * .45
			_rect(x, z, 1.46, .52, .035, CREAM)
			_rect(x, z, 1.29, .30, .038, Color("ab8c73"))
		for end: int in [-1, 1]:
			var z := end * 17.12
			_rect(x-side*2.35,z,4.90,1.10,.026,BRASS)
			_rect(x-side*2.33,z,4.42,.77,.033,GLASS)
	# Fixed, non-emissive star inlay: not a hazard marker or a timed mechanic.
	var center := Vector3(0, .042, 0)
	for i in 16:
		var a := TAU * float(i) / 16.0
		var b := TAU * float(i+1) / 16.0
		var pa := Vector3(sin(a),0,cos(a)) * (3.05 if i % 2 == 0 else 1.66)
		var pb := Vector3(sin(b),0,cos(b)) * (1.66 if i % 2 == 0 else 3.05)
		_tri(center, center+pa, center+pb, Vector3.UP, Color("a78b6a") if i%2 else BRASS)

func _brick(center: Vector3, basis: Basis, size: Vector3, front: Color, top: Color) -> void:
	var corners: Array[Vector3] = []
	for y in [-.5,.5]:
		for z in [-.5,.5]:
			for x in [-.5,.5]:
				corners.append(center + basis * (Vector3(x,y,z) * size))
	for entry: Array in [[0,1,3,2,Vector3.DOWN], [4,6,7,5,Vector3.UP],
			[0,4,5,1,Vector3.FORWARD],[2,3,7,6,Vector3.BACK],
			[0,2,6,4,Vector3.LEFT],[1,5,7,3,Vector3.RIGHT]]:
		var normal: Vector3 = basis * entry[4]
		_quad(corners[entry[0]],corners[entry[1]],corners[entry[2]],corners[entry[3]],normal,
			top if normal.y > .9 else front)

func _parapets() -> void:
	for i in 64:
		var a := TAU * (float(i)+.5) / 64.0
		var radial := Vector3(sin(a),0,cos(a))
		var orientation := Basis(Vector3.UP,a)
		var base := radial*32.79
		_brick(base + Vector3.UP*.49,orientation,Vector3(3.28,.98,1.10),Color("a2795f"),Color("bc946e"))
		_brick(base + Vector3.UP*1.03,orientation,Vector3(3.29,.17,1.17),Color("b3936f"),Color("ddbd8a"))
		if i % 2 == 0:
			_brick(base+Vector3.UP*1.28,orientation,Vector3(.51,.44,.73),Color("aa8369"),CREAM)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var radial := Vector3(sin(a),0,cos(a)); var tangent:=Vector3(radial.z,0,-radial.x)
		var facing := Basis(Vector3.UP,a)
		for side in [-1,1]:
			var p: Vector3 = radial*32.86 + side*tangent*2.32
			_brick(p+Vector3.UP*2.70,facing,Vector3(.66,5.40,.74),Color("b99170"),CREAM)
			_brick(p+Vector3.UP*4.68,facing,Vector3(.82,.21,.87),BRASS,CREAM)
		_brick(radial*32.64+Vector3.UP*5.53,facing,Vector3(5.42,1.87,.63),Color("706368"),Color("b89270"))
		_brick(radial*32.64+Vector3.UP*6.50,facing,Vector3(5.63,.19,.82),BRASS,CREAM)

func _desert() -> void:
	# Directional layers, not a featureless flat horizon. The camera never stands here.
	for ring in 3:
		var segments := 32
		for i in segments:
			var a := TAU * float(i) / segments; var b := TAU * float(i+1) / segments
			var r := 50.0 + ring * 22.0
			var r0 := Vector3(sin(a),0,cos(a)); var r1 := Vector3(sin(b),0,cos(b))
			var h0 := 1.4 + ring*1.42 + 2.8*sin(a*3+ring*.7) + 1.39*cos(a*7-ring)
			var h1 := 1.4 + ring*1.42 + 2.8*sin(b*3+ring*.7) + 1.39*cos(b*7-ring)
			var near0 := r0*(r-5.0) + Vector3.DOWN*2.1; var near1 := r1*(r-5.0) + Vector3.DOWN*2.1
			var ridge0 := r0*(r+3.1*sin(4*a+ring)) + Vector3.UP*h0
			var ridge1 := r1*(r+3.1*sin(4*b+ring)) + Vector3.UP*h1
			var n := (ridge0-near0).cross(near1-near0).normalized()
			if n.y < 0: n = -n
			var dye: Color = [Color("be8b6a"),Color("b79077"),Color("b49a86")][ring]
			_quad(near0,near1,ridge1,ridge0,n,dye)
