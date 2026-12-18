extends "res://arena/terrace_mesh_batch.gd"
## A closed raised island with two shallow streambeds and three *separate physical*
## bridge decks. The rendered surfaces and collision come from the same clipped polygons.
const R := 32.6
const GRASS := Color("829780")
const BASALT := Color("79888b")
const STREAM := Color("638d91")
const TIMBER := Color("a49171")
const DECKS := [[-8.2, -9.1, 3.9, 2.8], [7.6, -9.1, 3.9, 2.8], [0.0,9.5,5.6,2.8]]
var _disk := PackedVector2Array()
var _physical: Dictionary = {}

func _ready() -> void:
	for i in 64:
		var a := TAU*float(i)/64.0
		_disk.append(Vector2(cos(a),sin(a))*R)
	for band: Array in [[-34.0,-10.50],[-7.70,8.10],[10.90,34.0]]:
		_patch(-34,34,band[0],band[1],0,0,"Earth",GRASS)
	_waterway(-10.50,-7.70,[[-10.15,-6.25,0],[5.65,9.55,1]])
	_waterway(8.10,10.90,[[-2.8,2.8,2]])
	for key: String in _physical:
		var shape:=ConcavePolygonShape3D.new();shape.set_faces(_physical[key])
		var body:=StaticBody3D.new();body.name=key;body.collision_layer=1;body.collision_mask=0
		var hit:=CollisionShape3D.new();hit.shape=shape;body.add_child(hit);add_child(body)
	_ornament()
	_commit("GardensAndBridgeDecks",false)
	_edges()
	_commit("FloatingCliffAndParapet",true)

func _patch(x0:float,x1:float,z0:float,z1:float,h0:float,h1:float,key:String,dye:Color) -> void:
	var rect:=PackedVector2Array([Vector2(x0,z0),Vector2(x1,z0),Vector2(x1,z1),Vector2(x0,z1)])
	var pieces:=Geometry2D.intersect_polygons(_disk,rect)
	var n:=Vector3(0,1,-(h1-h0)/(z1-z0)).normalized()
	var hull:PackedVector3Array=_physical.get(key,PackedVector3Array())
	for poly:PackedVector2Array in pieces:
		var positions:=PackedVector3Array()
		for q:Vector2 in poly:
			positions.append(Vector3(q.x,lerpf(h0,h1,clampf((q.y-z0)/(z1-z0),0,1)),q.y))
		for i in range(1,positions.size()-1):
			var a:=positions[0];var b:=positions[i];var c:=positions[i+1]
			if (b-a).cross(c-a).length_squared()<.0000001:continue
			_tri(a,b,c,n,dye)
			hull.append(a)
			if (b-a).cross(c-a).dot(n)>0:
				hull.append(c);hull.append(b)
			else:
				hull.append(b);hull.append(c)
	_physical[key]=hull

func _waterway(z0:float,z1:float,bridges:Array) -> void:
	var from_x:float=-34.0
	for span:Array in bridges:
		_wet(from_x,float(span[0]),z0,z1)
		_patch(float(span[0]),float(span[1]),z0,z1,0,0,"Bridge%d"%int(span[2]),Color("756d61"))
		from_x=float(span[1])
	_wet(from_x,34,z0,z1)

func _wet(x0:float,x1:float,z0:float,z1:float) -> void:
	_patch(x0,x1,z0,z0+.32,0,-.055,"Earth",Color("74918c"))
	_patch(x0,x1,z0+.32,z1-.32,-.055,-.055,"Earth",STREAM)
	_patch(x0,x1,z1-.32,z1,-.055,0,"Earth",Color("74918c"))

func _ornament() -> void:
	for entry:Array in DECKS:
		var cx:float=entry[0];var cz:float=entry[1];var w:float=entry[2];var d:float=entry[3]
		for i in 9:
			var z:float=cz-d*.5+(float(i)+.5)*d/9
			_rect(cx,z,w-.025,d/9.0-.032,.008,TIMBER.lightened(.045*float((i*3)%4)))
			for side in [-1,1]:_rect(cx+side*(w*.5-.20),z,.095,.075,.014,Color("696d62"))
	# A winding flagstone walk and moss plots; no extra floor collision on tile seams.
	for iz in range(-10,11):
		for ix in range(-9,10):
			var z:=float(iz)*2.68;var x:=float(ix)*3.02+sin(float(iz)*.7)*.75
			if Vector2(absf(x)+1.4,absf(z)+1.1).length()>29.55:continue
			if absf(z+9.1)<2.64 or absf(z-9.5)<2.69:continue
			var path:=absf(x-sin(z*.115)*5.35)<4.0 or absf(absf(x)-16.5)<2.35
			if path or posmod(ix*37+iz*11,9)==0:
				var tint:=BASALT.lerp(Color("a7aa98"),.14*float(posmod(ix*5+iz,4))) if path else GRASS.darkened(.11)
				var at:=Vector3(x,.012,z);var points:=[Vector3(-1.37,0,-.75),Vector3(-.84,0,-1.03),
					Vector3(.91,0,-1.01),Vector3(1.38,0,-.63),Vector3(1.29,0,.76),Vector3(.66,0,.99),Vector3(-1.15,0,.94)]
				for j in points.size():_tri(at,at+points[j],at+points[(j+1)%points.size()],Vector3.UP,tint)
	_rim(30.5,30.77,.018,Color("84958a"))
	for p:Vector3 in get_parent().call("build_spots"):
		_rect(p.x,p.z,2.06,2.06,.023,Color("84958c"));_rect(p.x,p.z,1.81,1.81,.026,Color("a2a090"))

func _edges() -> void:
	var slopes:=[ [32.68,0.0], [32.92,-.42], [31.63,-1.42], [28.8,-3.8], [27.9,-4.45], [24.9,-7.9], [19.9,-11.75], [13.5,-15.0], [2.4,-18.48] ]
	var dyes:=[Color("7d926b"),Color("75866d"),Color("82918b"),Color("5e7180"),Color("7d8c8a"),Color("576c7b"),Color("657583"),Color("455b71")]
	for i in 64:
		var a:=TAU*float(i)/64;var b:=TAU*float(i+1)/64
		var da:=Vector3(cos(a),0,sin(a));var db:=Vector3(cos(b),0,sin(b))
		for j in range(slopes.size()-1):
			var p:Array=slopes[j];var q:Array=slopes[j+1]
			var noise:=minf(float(j)*.25,1.2)
			var aa:Vector3=da*(float(p[0])+noise*sin(a*7.0))+Vector3.UP*float(p[1]);var ab:Vector3=db*(float(p[0])+noise*sin(b*7.0))+Vector3.UP*float(p[1])
			var ns:=minf(float(j+1)*.25,1.2)
			var ba:Vector3=da*(float(q[0])+ns*sin(a*7.0))+Vector3.UP*float(q[1]);var bb:Vector3=db*(float(q[0])+ns*sin(b*7.0))+Vector3.UP*float(q[1])
			var outward:Vector3=(da+db).normalized()
			_quad(aa,ab,bb,ba,outward,(dyes[j] as Color).darkened(.035*posmod(i*7,4)))
	for i in 48:
		var a:float=TAU*(float(i)+.5)/48;var d:=Vector3(sin(a),0,cos(a));var yaw:=Basis(Vector3.UP,a)
		_brick(d*32.58+Vector3.UP*.38,yaw,Vector3(4.29,.76,.61),Color("758780"),Color("8c9d85"))
		if i%3!=1:_brick(d*32.61+Vector3.UP*.83,yaw,Vector3(.59,.44,.67),Color("808f8a"),Color("acb099"))
