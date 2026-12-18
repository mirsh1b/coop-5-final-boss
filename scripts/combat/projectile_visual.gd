extends RefCounted
## An opaque, flat-shaded silhouette at the original projectile anchor. The
## narrow end faces local -Z; the decorative wake only extends behind it.
const STYLES := [&"bolt", &"shock_bolt", &"acid_spit", &"boulder", &"fire_wave"]
const CACHE_LIMIT := 35 # Five silhouettes × seven combat pigments.
var _meshes: Dictionary = {}
var _paint: StandardMaterial3D

func make(style: StringName, tone: Color, radius: float) -> MeshInstance3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	# RGB and style identify immutable meshes; no per-frame material writes,
	# transparent sorting, particle emitters, new lights or extra surfaces.
	var key: int = (tone.to_rgba32() << 3) | STYLES.find(style)
	var shape: Mesh = _meshes.get(key)
	if shape == null:
		shape = _build(style, tone)
		if _meshes.size() < CACHE_LIMIT:
			_meshes[key] = shape
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if style == &"fire_wave":
		# Width follows the existing effect; height and depth do not swell
		# with upgrades. Its low, broad cross-section still hugs the ground.
		node.scale = Vector3(clampf(radius, 1.2, 5.9), 1.0, 1.0)
	else:
		node.scale = Vector3.ONE * (0.18 + radius * (0.45 if style == &"boulder" else 0.32))
	return node

# Each Vector4 is (center x, center y, lengthwise z, radius). Connecting
# small polygon rings gives the streak thickness from a side or overhead camera.
static func _strand(tool: SurfaceTool, rings: Array, sides: int, aspect: float, tone: Color, roll: float = 0.0) -> void:
	var previous := PackedVector3Array()
	for k in rings.size():
		var s: Vector4 = rings[k]
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * float(i) / float(sides) + roll
			ring.append(Vector3(s.x + cos(angle) * s.w, s.y + sin(angle) * s.w * aspect, s.z))
		if k > 0:
			for i in sides:
				var next := (i + 1) % sides
				# Asymmetric facets retain a pale spine and a dark side even
				# when the floor is bright or multiple elements overlap.
				var dye := tone.lightened(0.65) if i == 0 else (tone.darkened(0.46) if i >= sides / 2 else tone)
				if k == rings.size() - 1:
					dye = dye.darkened(0.16)
				tool.set_color(dye)
				if (rings[k-1] as Vector4).w > 0.0:
					tool.add_vertex(previous[i]); tool.add_vertex(previous[next]); tool.add_vertex(ring[i])
				if s.w > 0.0:
					tool.add_vertex(previous[next]); tool.add_vertex(ring[next]); tool.add_vertex(ring[i])
		previous = ring

static func _face(tool: SurfaceTool, tone: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_color(tone)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _crest_column(x: float) -> PackedVector3Array:
	var fullness := sqrt(maxf(0.0, 1.0 - x*x))
	var lead := -0.93 * fullness
	# A solid wedge remains visible edge-on; the tapered ends may meet at
	# a single point, so only non-zero faces are emitted for those columns.
	return PackedVector3Array([
		Vector3(x, -0.57, lead),
		Vector3(x, -0.57 + 0.38 * fullness, lead + 0.18 * fullness),
		Vector3(x, -0.57 + 0.12 * fullness, lead + 0.68 * fullness),
		Vector3(x, -0.57 - 0.09 * fullness, lead + 0.29 * fullness)
	])

static func _fire_crest(tool: SurfaceTool, tone: Color) -> void:
	var paint := [tone.lightened(0.64), tone.lightened(0.08), tone.darkened(0.48), tone.darkened(0.19)]
	var previous := _crest_column(-1.0)
	for n in range(1,13):
		var next := _crest_column(-1.0 + float(n)/6.0)
		for j in 4:
			var k := (j+1)%4
			if n > 1:
				_face(tool, paint[j], previous[j], previous[k], next[k])
			if n < 12:
				_face(tool, paint[j], previous[j], next[k], next[j])
		previous = next
	# Five asymmetric tongues. Their tails lean back from the leading edge,
	# with open gaps rather than a solid opaque curtain hiding enemies.
	for j in 5:
		var x: float = [-0.73,-0.39,-0.03,0.31,0.65][j]
		var fullness := sqrt(1.0-x*x)
		var base_z := -0.61 * fullness
		var width := 0.06 + 0.046 * fullness
		var left := Vector3(x-width,-0.49,base_z)
		var right := Vector3(x+width,-0.49,base_z)
		var wing := -1.0 if j%2==0 else 1.0
		var rise := 0.25 + 0.28 * fullness
		var ridge := Vector3(x+0.026*wing,rise,base_z+0.48)
		var heel := Vector3(x+0.015*wing,-0.37,base_z+0.60)
		var end := Vector3(x + wing*(0.07 + 0.018*j), rise*0.49, base_z + (1.39 if j%2==0 else 1.00))
		_face(tool, tone.lightened(0.76), left, right, ridge)
		_face(tool, tone, left, ridge, heel)
		_face(tool, tone.darkened(0.32), right, heel, ridge)
		_face(tool, tone.lightened(0.27), ridge, end, heel)
		_face(tool, tone.darkened(0.22), left, heel, right)

static func _build(style: StringName, tone: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match style:
		&"fire_wave":
			_fire_crest(tool, tone)
		&"shock_bolt":
			# Split electric kink, solid from the top and from the side.
			_strand(tool, [Vector4(0,0,-0.98,0), Vector4(0,0,-0.16,0.62), Vector4(-0.49,0.30,0.40,0.33),
				Vector4(0.26,-0.33,0.93,0.37), Vector4(-0.36,0.27,2.38,0)], 4,0.94,tone,PI*0.25)
			_strand(tool,[Vector4(0,0,0.65,0),Vector4(0.35,0.28,0.95,0.21),Vector4(0.59,0.54,1.58,0)],4,0.72,tone.lightened(0.20))
		&"acid_spit":
			# Heavy liquid front, stretching neck and two separated droplets.
			_strand(tool,[Vector4(0,0,-0.84,0),Vector4(0,0,-0.42,0.77),Vector4(0.05,0,0.17,0.92),
				Vector4(0.12,0.09,0.77,0.34),Vector4(0.23,0.21,1.17,0)],7,0.87,tone)
			_strand(tool,[Vector4(-0.15,0.12,1.18,0),Vector4(-0.18,0.15,1.51,0.28),Vector4(-0.22,0.18,1.88,0)],5,0.85,tone.lightened(0.13))
			_strand(tool,[Vector4(0.20,-0.03,1.84,0),Vector4(0.22,-0.04,2.05,0.16),Vector4(0.24,-0.08,2.27,0)],4,0.80,tone)
		&"boulder":
			# Loose chips follow a lopsided stone rather than a glowing ball.
			_strand(tool,[Vector4(-0.18,0.06,-0.94,0),Vector4(0.11,0,-0.51,0.79),Vector4(-0.04,0.10,0.14,0.95),
				Vector4(0.13,-0.10,0.68,0.69),Vector4(0.04,0.04,0.93,0)],6,0.89,tone.lerp(Color("68596a"), 0.48),0.29)
			_strand(tool,[Vector4(0.29,0.25,1.03,0),Vector4(0.33,0.23,1.23,0.26),Vector4(0.35,0.20,1.51,0)],5,0.70,tone)
			_strand(tool,[Vector4(-0.35,-0.13,1.35,0),Vector4(-0.38,-0.16,1.53,0.15),Vector4(-0.43,-0.16,1.74,0)],4,1.0,tone.lightened(0.21))
		_: # Mortis: a spirit seed in twin curled streams.
			_strand(tool,[Vector4(0,0,-0.90,0),Vector4(0,0,-0.21,0.65),Vector4(0,0,0.32,0.37),Vector4(0,0,0.72,0)],6,0.90,tone.lightened(0.26))
			for side: float in [-1.0,1.0]:
				_strand(tool,[Vector4(0,0,-0.38,0),Vector4(0.46*side,0.08*side,0.09,0.21),
					Vector4(0.64*side,0.34*side,0.66,0.24),Vector4(0.41*side,0.16*side,1.37,0.14),
					Vector4(0.04*side,-0.13*side,2.19,0)],5,0.82,tone,PI*0.18)
	return tool.commit()
