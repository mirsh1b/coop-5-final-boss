extends SceneTree
## Structural engine import check. These props only dress the far perimeter.

const PATH := "res://assets/models/arena/frostkeep/"
const ASSETS := ["crystal_arch","ice_monolith","wind_bell"]

func _initialize() -> void:
	call_deferred("_probe")

func _descendants(candidate: Node) -> Array[Node]:
	var result: Array[Node]=[candidate]
	for child in candidate.get_children():
		result.append_array(_descendants(child))
	return result

func _probe() -> void:
	var passed:=true
	var args := OS.get_cmdline_user_args()
	var path := PATH
	var keys := PackedStringArray(ASSETS)
	if not args.is_empty() and args[0]=="workshop":
		path="res://assets/models/workshop/"
		keys=args.slice(1)
	if not args.is_empty() and args[0]=="citadel":
		path="res://assets/models/arena/citadel/"
		keys=args.slice(1)
	for key in keys:
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		if doc.append_from_file(path+key+".glb",state)!=OK:
			printerr("FROSTKEEP PROP IMPORT FAIL ",key)
			passed=false
			continue
		var obj:=doc.generate_scene(state)
		root.add_child(obj)
		var meshes:=0
		for node in _descendants(obj):
			if node is CollisionObject3D or node is CollisionShape3D or node is Light3D or node is Camera3D or node is AnimationPlayer:
				passed=false
			if node is MeshInstance3D:
				meshes+=1
				var mesh: Mesh=node.mesh
				if mesh==null or mesh.get_surface_count()<1 or mesh.get_surface_count()>2 or (key!="sky_galleon" and absf(mesh.get_aabb().position.y)>.035):
					passed=false
					continue
				for surf in mesh.get_surface_count():
					var mat:=mesh.surface_get_material(surf) as StandardMaterial3D
					var colors: PackedColorArray=mesh.surface_get_arrays(surf)[Mesh.ARRAY_COLOR]
					if mat==null or not mat.vertex_color_use_as_albedo or colors.size()<12 or mat.albedo_texture!=null:
						passed=false
				print("FROSTKEEP IMPORT ",key," meshes=",meshes," surfaces=",mesh.get_surface_count(),
					" bounds_m=",mesh.get_aabb().size)
		if meshes!=1:
			passed=false
		obj.free()
	print("FROSTKEEP MODELS "+("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)
