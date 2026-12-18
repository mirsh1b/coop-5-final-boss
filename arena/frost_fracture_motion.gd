extends Node3D
## Cosmetic and strictly local. Small flakes shed *outward* from the curtain and
## come to rest below the knee. The real collider opens before this even starts.
const LIFE := .44
const FLAKES := [Vector3(-1.51,1.31,-.34),Vector3(-1.20,.85,.39),Vector3(-.84,1.57,-.35),Vector3(-.50,.65,.38),Vector3(-.20,1.21,-.37),Vector3(.34,.88,.40),Vector3(.88,1.58,-.38),Vector3(1.19,.67,.40),Vector3(1.55,1.08,-.32)]
var serial:=0
var _elapsed:=0.0
var _batch:MultiMeshInstance3D

func _ready() -> void:
	visible=false
	set_process(false)

func play() -> void:
	if not is_instance_valid(_batch): _make_flakes()
	serial+=1
	_elapsed=0.0
	_draw_flakes(0.0)
	visible=true
	set_process(true)

func stop() -> void:
	visible=false
	set_process(false)

func _make_flakes() -> void:
	var a:=Vector3(-.65,-.10,.10)
	var b:=Vector3(.56,-.04,-.24)
	var c:=Vector3(.18,.13,.34)
	var d:=Vector3(-.18,.54,-.05)
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	for face: Array in [[a,b,c,Color("698fa4")],[a,d,b,Color("a3c6ce")],[b,d,c,Color("aacabf")],[c,d,a,Color("779eaf")]]:
		var p:Vector3=face[0]
		var q:Vector3=face[1]
		var v:Vector3=face[2]
		var n:Vector3=(v-p).cross(q-p).normalized()
		var tint:Color=face[3]
		for vert:Vector3 in [p,q,v]:
			vertices.append(vert);normals.append(n);colors.append(tint.srgb_to_linear())
	var buffers:Array=[]
	buffers.resize(Mesh.ARRAY_MAX)
	buffers[Mesh.ARRAY_VERTEX]=vertices
	buffers[Mesh.ARRAY_NORMAL]=normals
	buffers[Mesh.ARRAY_COLOR]=colors
	var shard:=ArrayMesh.new()
	shard.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffers)
	var coat:=StandardMaterial3D.new()
	coat.vertex_color_use_as_albedo=true
	coat.vertex_color_is_srgb=false
	coat.cull_mode=BaseMaterial3D.CULL_DISABLED
	coat.roughness=.81
	shard.surface_set_material(0,coat)
	var moves:=MultiMesh.new()
	moves.transform_format=MultiMesh.TRANSFORM_3D
	moves.mesh=shard
	moves.instance_count=FLAKES.size()
	_batch=MultiMeshInstance3D.new()
	_batch.name="NineSmallIceFlakes"
	_batch.multimesh=moves
	_batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_batch)

func _draw_flakes(t: float) -> void:
	for i in FLAKES.size():
		var source:Vector3=FLAKES[i]
		var drift:=Vector3((-.33 if i%2==0 else .30)*t,.05*t,signf(source.z)*(.53+.053*float(i%3))*t)
		var at:=source+drift
		at.y=maxf(.071,source.y*(1.0-t*t)+.18*sin(PI*t))
		var yaw:=.71*i+t*(1.14 if i%2==0 else -1.35)
		var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,t*(1.08+.19*float(i%4)))
		var size:=Vector3(.21+.025*float(i%4),.15+.018*float(i%3),.20+.016*float(i%5))
		# Shrink only the final fraction, against the permanent floor fragments.
		var sink:=1.0-smoothstep(.78,1.0,t)*.86
		_batch.multimesh.set_instance_transform(i,Transform3D(basis*Basis.from_scale(size*sink),at))

func _process(delta: float) -> void:
	_elapsed+=clampf(delta,0.0,.10)
	if _elapsed>=LIFE:stop();return
	_draw_flakes(clampf(_elapsed/LIFE,0.0,1.0))
