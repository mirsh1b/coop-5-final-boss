extends Node3D
## Opaque folded films, not clouds of particles. A closed sluice trickles; its
## existing replicated breakable ID exposes the full fall and upper stream.
var _material: ShaderMaterial
var _streams: Array[MeshInstance3D] = []
var _ambient := true
var _mask := -1

func _ready() -> void:
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float breeze = 1.0;
void fragment() {
  float phase = TIME*breeze;
  float thread = smoothstep(.72,.99, sin(UV.x*38.0+UV.y*5.0+phase*1.1));
  float drops = smoothstep(.15,.83,cos(UV.y*26.0-phase*3.0+UV.x*4.4));
  ALBEDO = COLOR.rgb * (.86 + .15*thread) + vec3(.035,.07,.07)*thread*drops;
}"""
	_material=ShaderMaterial.new();_material.shader=shader
	var steady:=SurfaceTool.new();steady.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec:Array in [ [Vector3(-3.9,8.48,42.4),Vector3.FORWARD,2.3,18.3], [Vector3(31.3,11.02,-31.0),Vector3(-.72,0,.7),2.72,21.0],
		[Vector3(-37.1,5.75,-19.3),Vector3(.88,0,.4),1.57,15.2], [Vector3(-26.1,10.38,34.4),Vector3(.64,0,-.8),2.49,22.0] ]:
		_fall(steady,spec[0],spec[1],spec[2],spec[3])
	var exits:=[Vector3(-31.52,-.04,9.5),Vector3(31.47,-.04,-9.1),Vector3(31.47,-.04,9.5)]
	for i in exits.size():
		var p:Vector3=exits[i];var out:=Vector3(signf(p.x),0,0)
		_fall(steady,p,out,.42,13.3)
		var broad:=SurfaceTool.new();broad.begin(Mesh.PRIMITIVE_TRIANGLES)
		_fall(broad,p+out*.056+Vector3.UP*.028,out,2.21,17.4)
		# Midstream strip stops before any named bridge and stays flush with the waterbed.
		var x0:float=[-12.65,14.4,16.9][i];var x1:=p.x
		for k in range(13):
			var a:=k/13.0;var b:=(k+1)/13.0
			var x_a:=lerpf(x0,x1,a);var x_b:=lerpf(x0,x1,b)
			var half:=.415;var cz:=p.z;var y:=-.033
			var qa:=Vector3(x_a,y,cz-half);var qb:=Vector3(x_b,y,cz-half);var qc:=Vector3(x_b,y,cz+half);var qd:=Vector3(x_a,y,cz+half)
			_face(broad,[qa,qb,qc,qa,qc,qd],[Vector2(0,a),Vector2(0,b),Vector2(1,b),Vector2(0,a),Vector2(1,b),Vector2(1,a)],Color("74aaa2"),Vector3.UP)
		var stream:=_mount("OpenedSpring%d"%(i+1),broad);_streams.append(stream)
	_mount("PerennialFalls",steady)
	set_ambient_effects(_ambient); set_open_mask(0)

func _face(st:SurfaceTool,points:Array,uvs:Array,ink:Color,normal:Vector3) -> void:
	var shade:=ink.srgb_to_linear()
	for i in range(0,points.size(),3):
		var a:Vector3=points[i];var b:Vector3=points[i+1];var c:Vector3=points[i+2]
		var order:=[i,i+2,i+1] if (b-a).cross(c-a).dot(normal)>0 else [i,i+1,i+2]
		for index:int in order:
			st.set_uv(uvs[index]);st.set_normal(normal);st.set_color(shade);st.add_vertex(points[index])

func _fall(st:SurfaceTool,lip:Vector3,away:Vector3,width:float,length:float) -> void:
	var outward:=away.normalized();var tangent:=Vector3(-outward.z,0,outward.x)
	var folds:=6
	for y in 9:
		for x in folds:
			var verts:Array=[];var uvs:Array=[]
			for offset:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var u:float=(float(x)+offset.x)/folds;var v:float=(float(y)+offset.y)/9.0
				var drift:=1.52*sqrt(v)+.20*v*v;var fold:=sin(u*3.0*PI)*width*.054
				verts.append(lip+outward*(drift+fold)+tangent*((u-.5)*width*(1.0+v*.31)) + Vector3.DOWN*length*v)
				uvs.append(Vector2(u,v))
			var hue:=Color("67a59f").lerp(Color("abc9bd"),float(y)/10.0)
			if x%3==1:hue=hue.lightened(.12)
			_face(st,verts,uvs,hue,outward)

func _mount(title:String,st:SurfaceTool) -> MeshInstance3D:
	var part:=MeshInstance3D.new();part.name=title;part.mesh=st.commit();part.material_override=_material
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(part);return part

func set_open_mask(value:int) -> void:
	if _streams.size()!=3 or _mask==value:return
	_mask=value
	for i in _streams.size():_streams[i].visible=(_mask&(1<<i))!=0

func set_ambient_effects(enabled:bool) -> void:
	_ambient=enabled
	if _material!=null:_material.set_shader_parameter("breeze",1.0 if enabled else 0.0)
