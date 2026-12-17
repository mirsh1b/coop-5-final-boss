extends SceneTree
## Asset-only assertions. Model generation never writes to combat state.
const Art = preload("res://scripts/combat/summon_visual.gd")
var count: int = 0
var failed: int = 0

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var silhouette: Dictionary = {}
	var max_surfaces: int = 0
	var build_at: int = Time.get_ticks_usec()
	var prototypes: Dictionary = {}
	for kind: String in Art.KINDS:
		var figure := Art.make(kind)
		root.add_child(figure)
		var meshes: Array[Node] = figure.find_children("*","MeshInstance3D",true,false)
		var effects: int = 0
		var vertices: int = 0
		for piece: Node in meshes:
			var geometry: ArrayMesh = (piece as MeshInstance3D).mesh
			for surface: int in range(geometry.get_surface_count()):
				effects += 1
				var dots: PackedVector3Array = geometry.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				var ink: PackedColorArray = geometry.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
				_assert(not dots.is_empty() and dots.size()==ink.size(),kind+": real colored triangles")
				vertices += dots.size()
		_assert(effects<=7 and effects>=2,kind+": at most seven visible mesh surfaces")
		_assert(vertices>=24,kind+": geometries are actual models, not empty effects")
		_assert(figure.find_children("*","CollisionObject3D",true,false).is_empty(),kind+": no new simulation shapes")
		max_surfaces = maxi(max_surfaces,effects)
		var main: MeshInstance3D = (figure.get_child(0) as Node3D).get_child(0) as MeshInstance3D
		prototypes[kind] = main.mesh
		var aabb: AABB = main.mesh.get_aabb()
		silhouette[kind] = aabb.size * Vector3((figure.get_child(0) as Node3D).scale)
		figure.queue_free()
	_assert(Vector3(silhouette.titan).y > Vector3(silhouette.skeleton).y*2.0,"real big Titan silhouette")
	_assert(Vector3(silhouette.slime).x > Vector3(silhouette.slime).y,"short broad slime silhouette")
	_assert(Vector3(silhouette.barrack_goblin).y < Vector3(silhouette.titan).y*0.52,"guard and recruited helper have distinct scale")
	var building_ms: float = (Time.get_ticks_usec()-build_at)*0.001
	var crowd_at: int = Time.get_ticks_usec()
	for i: int in range(28):
		var kind: String = Art.KINDS[i%Art.KINDS.size()]
		var one := Art.make(kind)
		root.add_child(one)
		one.position = Vector3(i%7,0,i/7)
		var mesh: MeshInstance3D = one.get_child(0).get_child(0) as MeshInstance3D
		_assert(mesh.mesh==prototypes[kind],kind+": member of full minion cap shares cached geometry")
	var crowd_ms: float = (Time.get_ticks_usec()-crowd_at)*0.001
	print("Allied visual art: %d/%d, %d families, %d surfaces max/member; %.2f ms one-time CPU geometry, %.2f ms for 28 cached figures." %
		[count-failed,count,Art.KINDS.size(),max_surfaces,building_ms,crowd_ms])
	quit(1 if failed>0 else 0)

func _assert(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		failed += 1
		push_error(why)
