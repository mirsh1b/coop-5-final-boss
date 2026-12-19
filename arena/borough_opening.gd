extends "res://arena/terrace_mesh_batch.gd"
## Permanent scenery only: dry stone kerbs, paired enamel plate signs mounted
## on existing counters, and two raised civic landmarks behind the actual rail.
const MOON_SIGN := preload("res://assets/models/arena/astral_borough/moon_bindery_sign.glb")
const MERIDIAN_SIGN := preload("res://assets/models/arena/astral_borough/meridian_exchange_sign.glb")
const AVENUE: Array[Vector2] = [Vector2(.05,-29.4),Vector2(.05,-9.6),Vector2(-.18,7.3),Vector2(.16,23.4),Vector2(.10,29.4)]
const BINDERY: Array[Vector2] = [Vector2(-2.2,5.55),Vector2(-7.85,5.77),Vector2(-14.18,4.35),Vector2(-17.72,3.98),Vector2(-19.288,5.344)]
const EXCHANGE: Array[Vector2] = [Vector2(2.15,7.31),Vector2(4.35,10.98),Vector2(10.49,14.21),Vector2(12.93,17.33),Vector2(11.38,20.625)]
const WAYS: Array = [AVENUE,BINDERY,EXCHANGE]
const BORDERS := [3.03,1.14,1.13]
const STATIONS := [Vector3(-19.8,-.091,29.3),Vector3(17.8,-.091,28.6)]
const INKS := [Color("80949b"),Color("a59882"),Color("799a98")]
const DEEP_INKS := [Color("607779"),Color("7d6e65"),Color("5d7878")]
var crossings: Array = []

static func pavement_key(point: Vector2) -> int:
	# Quiet linear stones, not an always-on set of danger chevrons. This is
	# purely visual and does not create access, pathfinding or damage regions.
	for key in WAYS.size():
		var trail: Array = WAYS[key]
		var threshold := pow(float(BORDERS[key])-(.26 if key==0 else .14),2.0)
		for i in range(trail.size()-1):
			var a:Vector2=trail[i]
			var edge:Vector2=trail[i+1]-a
			var offset:=point-a
			var closest:=offset-edge*clampf(offset.dot(edge)/edge.length_squared(),0.0,1.0)
			if closest.length_squared()<threshold:return key
	return -1

func _ready() -> void:
	for key in WAYS.size(): _curb(WAYS[key],key)
	for index in crossings.size(): _ward_plates(crossings[index],index)
	_commit("StoneAndPairedEnamel",false)
	_station(MOON_SIGN,"BinderySign",STATIONS[0])
	_station(MERIDIAN_SIGN,"ExchangeSign",STATIONS[1])

func _curb(trail: Array, key: int) -> void:
	# Interrupted stone lengths use the same height as the old flat paving.
	# Nothing exceeds the existing brass-cable deck or intrudes on stacking FX.
	var ink: Color = INKS[key]
	var joint: Color = DEEP_INKS[key]
	for i in range(trail.size()-1):
		var a:Vector2=trail[i]
		var b:Vector2=trail[i+1]
		var march:=b-a
		var span:=march.length()
		var along:=march/span
		var across:=Vector2(along.y,-along.x)
		var count:=maxi(1,roundi(span/(2.50 if key==0 else 1.80)))
		for n in count:
			var start:Vector2 = a.lerp(b,(float(n)+.14)/float(count))
			var finish:Vector2 = a.lerp(b,(float(n)+.84)/float(count))
			for sign_value: int in [-1,1]:
				var side:=across*(float(BORDERS[key])*sign_value)
				var width:float=.155 if key==0 else .145
				_cut_strip(start+side,finish+side,across,width,.020,ink if (n+i)%3!=0 else ink.lerp(joint,.21))
				if (n+2*i+sign_value)%3==0:
					_cut_strip(start+side-across*.11*sign_value, start+side-across*.11*sign_value+along*.36,across,.077,.022,joint)

func _cut_strip(a:Vector2,b:Vector2,normal:Vector2,width:float,y:float,ink:Color)->void:
	var r:=normal*width*.5
	var p:=a-r;var q:=b-r;var z:=b+r;var w:=a+r
	_quad(Vector3(p.x,y,p.y),Vector3(q.x,y,q.y),Vector3(z.x,y,z.y),Vector3(w.x,y,w.y),Vector3.UP,ink)

func _ward_plates(spec:Array,index:int)->void:
	var ward:Vector3=spec[0]
	var basis:=Basis(Vector3.UP,float(spec[1]))
	var steel:=Color("46535b")
	var accent:=Color("c4aa7e") if index==0 else Color("94b6ae")
	var background:=Color("7f6d63") if index==0 else Color("526f70")
	for x:float in [-2.67,2.67]:
		for face: int in [-1,1]:
			var plate:=ward+basis*Vector3(x,.75,float(face)*.845)
			_brick(plate,basis,Vector3(.88,.39,.042),steel,accent)
			_brick(plate+basis.z*float(face)*.027,basis,Vector3(.77,.288,.020),background,background)
			var pos:=plate+basis.z*float(face)*.043
			var glyph: Array = [Vector2(-.245,.085),Vector2(-.119,.081),Vector2(0,-.074),Vector2(.119,.081),Vector2(.245,.085)]
			if index==1:
				glyph = [Vector2(-.225,0),Vector2(0,.110),Vector2(.225,0),Vector2(0,-.110),Vector2(-.225,0)]
			for i in range(glyph.size()-1):
				_engrave(pos,basis,float(face),glyph[i],glyph[i+1],.040,accent)
			if index==0:
				_engrave(pos,basis,float(face),Vector2(0,-.064),Vector2(0,.121),.039,accent)
			else:
				_engrave(pos,basis,float(face),Vector2(-.09,0),Vector2(.09,0),.033,accent)

func _engrave(origin:Vector3,basis:Basis,face:float,a:Vector2,b:Vector2,width:float,ink:Color) -> void:
	var direction:Vector2=(b-a).normalized()
	var r:=Vector2(direction.y,-direction.x)*width*.5
	var p:=a-r;var q:=b-r;var z:=b+r;var w:=a+r
	_quad(origin+basis*Vector3(p.x,p.y,0),origin+basis*Vector3(q.x,q.y,0),
		origin+basis*Vector3(z.x,z.y,0),origin+basis*Vector3(w.x,w.y,0),basis.z*face,ink)

func _station(scene:PackedScene,label:String,at:Vector3)->void:
	var sign_model:=scene.instantiate() as Node3D
	sign_model.name=label
	sign_model.position=at
	sign_model.rotation.y=atan2(-at.x,-at.z)
	for mesh:Node in sign_model.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sign_model)
