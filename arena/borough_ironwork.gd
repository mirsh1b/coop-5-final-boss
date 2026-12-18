extends "res://arena/terrace_mesh_batch.gd"
## Each half is a solid, opaque enamel shutter. Paired braces make the same key
## motif that is inlaid in the stone at its relay; empty space is never solid.
func _ready() -> void:
	var iron := Color("52616a")
	var green := Color("617f7b")
	var brass := Color("aa916d")
	var edge := Color("c4a674")
	for side: int in [-1, 1]:
		var cx := .97 * side
		_brick(Vector3(cx, .72, 0), Basis.IDENTITY, Vector3(1.90, 1.40, .32), iron, green)
		_brick(Vector3(cx, 1.40, 0), Basis.IDENTITY, Vector3(1.91, .095, .38), brass, edge)
		_brick(Vector3(cx, .14, 0), Basis.IDENTITY, Vector3(1.91, .19, .37), iron, brass)
		for face: int in [-1, 1]:
			for j in 3:
				var x := cx + (float(j) - 1.0) * .52
				_brick(Vector3(x, .78, face * .172), Basis.IDENTITY, Vector3(.43, .84, .047), green, green)
			for slant: int in [-1, 1]:
				var basis := Basis(Vector3.BACK, float(slant) * .58)
				_brick(Vector3(cx, .78, face * .205), basis, Vector3(.085, .79, .048), brass, brass)
			_brick(Vector3(cx, .78, face * .24), Basis(Vector3.BACK, PI * .25), Vector3(.19, .19, .05), edge, edge)
	_commit("EnamelAndBrass", false)
