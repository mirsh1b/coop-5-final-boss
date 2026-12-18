extends Node3D
## Shared immutable triangle batches for the two authored outdoor courts.
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()

func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ink: Color) -> void:
	# Godot fronts are clockwise. Use the authored outward normal to decide
	# face winding for rectangles, radial inlay and each side of a rotated brick.
	_verts.append(a)
	if (b-a).cross(c-a).dot(n) > 0.0:
		_verts.append(c); _verts.append(b)
	else:
		_verts.append(b); _verts.append(c)
	_normals.append(n); _normals.append(n); _normals.append(n)
	var dye := ink.srgb_to_linear()
	_colors.append(dye); _colors.append(dye); _colors.append(dye)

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
	material.vertex_color_is_srgb = false
	material.cull_mode = BaseMaterial3D.CULL_BACK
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

func _rim(inner: float, outer: float, y: float, dye: Color, segments := 80) -> void:
	for i in segments:
		var a := TAU*float(i)/segments; var b := TAU*float(i+1)/segments
		var d := Vector3(sin(a),0,cos(a)); var e := Vector3(sin(b),0,cos(b)); var h := Vector3.UP*y
		_quad(d*inner+h,e*inner+h,e*outer+h,d*outer+h,Vector3.UP,dye)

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
