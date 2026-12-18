extends "res://arena/breakable.gd"
## A pressure ridge, not a closed perimeter. Two immutable moraines frame a
## fragile blue-ice curtain. Its state is just one ordinary replicated cover id.
const CENTRE := Vector3(12,0,17)
const YAW := PI/6.0
const ID := 15
const HALF := 1.95
const HALF_DEPTH := .57
const CREST := 2.90
const SECTIONS := [-1.95,-1.28,-.73,-.24,.32,.94,1.44,1.95]
const FAR_FACE := [-.47,-.61,-.50,-.62,-.52,-.57,-.44,-.45]
const NEAR_FACE := [.44,.52,.56,.47,.58,.45,.54,.42]
const RIDGE := [2.19,2.51,2.83,2.61,2.90,2.59,2.36,2.19]
const PLUG := preload("res://assets/models/arena/frostkeep/icefall_plug.glb")
const OPENED := preload("res://assets/models/arena/frostkeep/broken_bluefall.glb")
const LEFT := preload("res://assets/models/arena/frostkeep/moraine_west.glb")
const RIGHT := preload("res://assets/models/arena/frostkeep/moraine_east.glb")
const SHEDDING := preload("res://arena/frost_fracture_motion.gd")
const TRACK := preload("res://arena/frost_sled_track.gd")
# The immutable collider's lower footprint and contracting top ring use the
# same vertices/heights as the matching hand-authored Blender bank.
const WEST := [Vector2(-4.52,-.72),Vector2(-3.55,-1.03),Vector2(-2.20,-.94),Vector2(-1.87,-.53),Vector2(-1.87,.52),Vector2(-2.55,.91),Vector2(-3.70,.96),Vector2(-4.63,.45)]
const EAST := [Vector2(1.87,-.53),Vector2(2.65,-.84),Vector2(3.82,-.53),Vector2(4.03,.22),Vector2(3.16,.94),Vector2(2.20,.85),Vector2(1.87,.52)]

var _extra_shapes:Array[CollisionShape3D]=[]
var _faces:=PackedVector3Array()
var _presentation_enabled:=true
var _received_baseline:=false
var _baseline_frame: int=-1000
var _shedding:Node3D

class Moraine extends StaticBody3D:
	var cut: StaticBody3D
	func arena_chase_detour(source: Vector3, goal: Vector3, radius: float, key: int) -> PackedVector3Array:
		return cut.call(&"_detour",source,goal,radius,key)
	func arena_detour_revision() -> int: return 1 if bool(cut.get(&"broken")) else 0

func setup(id: int, kind: String, at: Vector3, authority: bool = true) -> void:
	super.setup(id,kind,at,authority)
	max_hp=136.0
	hp=max_hp

func _build() -> void:
	var wall := PLUG.instantiate() as Node3D
	wall.name="PressureCurtain"
	_intact.name="StandingIce"
	_intact.add_child(wall)
	var shards := OPENED.instantiate() as Node3D
	shards.name="LowChips"
	shards.position.y=.044 # Rest on the visible ice skin, not under its surface.
	_rubble.name="BrokenIce"
	_rubble.add_child(shards)
	_build_welded_curtain()
	# These stay put and solid even after the central body disables itself.
	_bank("WestMoraine",WEST,LEFT,-1)
	_bank("EastMoraine",EAST,RIGHT,1)
	var track := TRACK.new()
	track.name="SledTrails"
	add_child(track)
	_shedding=SHEDDING.new()
	_shedding.name="FrostShedding"
	add_child(_shedding)

func _append_face(a:Vector3,b:Vector3,c:Vector3,d:Vector3) -> void:
	_faces.append_array(PackedVector3Array([a,b,c,a,c,d]))

func _build_welded_curtain() -> void:
	# One authoritative body with seven adjoining convex pieces. A single
	# rectangular proxy used to block clear air over the outer horns and let rays
	# pass through visible ice near the high middle crest.
	for i in range(SECTIONS.size()-1):
		var a:=Vector3(float(SECTIONS[i]),0.0,float(FAR_FACE[i]))
		var b:=Vector3(float(SECTIONS[i+1]),0.0,float(FAR_FACE[i+1]))
		var c:=Vector3(float(SECTIONS[i+1]),0.0,float(NEAR_FACE[i+1]))
		var d:=Vector3(float(SECTIONS[i]),0.0,float(NEAR_FACE[i]))
		var aa:=a+Vector3.UP*float(RIDGE[i])
		var bb:=b+Vector3.UP*float(RIDGE[i+1])
		var cc:=c+Vector3.UP*float(RIDGE[i+1])
		var dd:=d+Vector3.UP*float(RIDGE[i])
		var wedge:=ConvexPolygonShape3D.new()
		wedge.points=PackedVector3Array([a,b,c,d,aa,bb,cc,dd])
		var part:CollisionShape3D=_collider if i==0 else CollisionShape3D.new()
		part.name="CurtainSection%d"%i
		part.shape=wedge
		if i>0:
			_extra_shapes.append(part)
			add_child(part)
		_append_face(a,b,bb,aa);_append_face(c,d,dd,cc)
		_append_face(aa,bb,cc,dd);_append_face(a,d,c,b)
		if i==0:_append_face(d,a,aa,dd)
		if i==SECTIONS.size()-2:_append_face(b,c,cc,bb)

func _update() -> void:
	super._update()
	for shape:CollisionShape3D in _extra_shapes: shape.set_deferred("disabled",broken)

func _bank(label: String, ring: Array, art: PackedScene, side: int) -> void:
	var body := Moraine.new()
	body.name=label
	body.cut=self
	body.collision_layer=1
	body.collision_mask=0
	var center:=Vector2.ZERO
	var xmin:=INF
	var xmax:=-INF
	for p: Vector2 in ring:
		center+=p
		xmin=minf(xmin,p.x)
		xmax=maxf(xmax,p.x)
	center/=float(ring.size())
	var points:=PackedVector3Array()
	for i in ring.size():
		var p: Vector2=ring[i]
		var inner: float=(p.x-xmin)/(xmax-xmin) if side<0 else (xmax-p.x)/(xmax-xmin)
		var top: Vector2=center+(p-center)*.84
		points.append(Vector3(p.x,0.0,p.y))
		points.append(Vector3(top.x,1.20+.80*inner+.13*(i%3),top.y))
	points.append(Vector3(center.x,2.0,center.y))
	var hull:=ConvexPolygonShape3D.new()
	hull.points=points
	var collision:=CollisionShape3D.new()
	collision.shape=hull
	body.add_child(collision)
	body.add_child(art.instantiate())
	add_child(body)

func receive_fragile_ice_bolt(amount:float,impact:Vector3) -> bool:
	# The two normal soft caster bolts can chip this pressure ice, not either
	# adjacent moraine or a different old cover item. Never repaint a near miss.
	if not _host or broken or not extra_terrain_hit_region(impact,.045):return false
	return receive_terrain_hit(amount,impact)

func extra_terrain_hit_region(at: Vector3, reach: float) -> bool:
	if broken or not at.is_finite() or not is_finite(reach) or reach<=0.0: return false
	var p:=to_local(at)
	if absf(p.x)>HALF+reach or absf(p.z)>.65+reach or p.y < -reach or p.y>CREST+reach: return false
	for i in range(SECTIONS.size()-1):
		var lo:float=SECTIONS[i]
		var hi:float=SECTIONS[i+1]
		if p.x<lo or p.x>hi:continue
		var t:float=(p.x-lo)/(hi-lo)
		if p.y>=0.0 and p.y<=lerpf(RIDGE[i],RIDGE[i+1],t) and p.z>=lerpf(FAR_FACE[i],FAR_FACE[i+1],t) and p.z<=lerpf(NEAR_FACE[i],NEAR_FACE[i+1],t):return true
		break
	var r2:=reach*reach
	for i in range(0,_faces.size(),3):
		if _distance_to_face2(p,_faces[i],_faces[i+1],_faces[i+2])<=r2:return true
	return false

func _distance_to_face2(p:Vector3,a:Vector3,b:Vector3,c:Vector3) -> float:
	var n:Vector3=(b-a).cross(c-a)
	var length2:=n.length_squared()
	if length2<.0000001:return INF
	var projection:Vector3=p-n*((p-a).dot(n)/length2)
	if n.dot((b-a).cross(projection-a))>=-.000001 and n.dot((c-b).cross(projection-b))>=-.000001 and n.dot((a-c).cross(projection-c))>=-.000001:
		return p.distance_squared_to(projection)
	return minf(_edge_distance2(p,a,b),minf(_edge_distance2(p,b,c),_edge_distance2(p,c,a)))

func _edge_distance2(p:Vector3,a:Vector3,b:Vector3) -> float:
	var v:=b-a
	return p.distance_squared_to(a+v*clampf((p-a).dot(v)/maxf(v.length_squared(),.0000001),0.0,1.0))

func arena_chase_detour(source: Vector3, goal: Vector3, radius: float, key: int) -> PackedVector3Array:
	# A deferred engine contact with the vanished curtain cannot start a stale detour.
	if broken: return PackedVector3Array()
	return _detour(source,goal,radius,key)

func arena_detour_revision() -> int: return 1 if broken else 0

func _detour(source: Vector3, goal: Vector3, radius: float, key: int) -> PackedVector3Array:
	var result:=PackedVector3Array()
	var start:=to_local(source)
	var target:=to_local(goal)
	if not start.is_finite() or not target.is_finite(): return result
	var direction: float=1.0 if start.z>=0.0 else -1.0
	if direction*target.z>=-.46: return result
	# Different-length ends: the eastern cut is shorter; the wider western trail
	# remains useful for lateral approaches. Never change attack, speed or LOS.
	var spacing:=clampf(radius,.20,1.40)+.39
	var apron:=1.05+spacing
	var candidates:=PackedFloat32Array([-4.63-spacing,4.03+spacing])
	if key%2==1: candidates.reverse()
	if broken: candidates.append(0.0)
	var best_cost:=INF
	var best_x:=candidates[0]
	for x in candidates:
		var cost:=Vector2(start.x,start.z).distance_to(Vector2(x,direction*apron))+Vector2(target.x,target.z).distance_to(Vector2(x,-direction*apron))
		if cost<best_cost-.0001:
			best_cost=cost
			best_x=x
	if absf(start.z)<apron-.13: result.append(to_global(Vector3(start.x,0.0,direction*apron)))
	result.append(to_global(Vector3(best_x,0.0,direction*apron)))
	result.append(to_global(Vector3(best_x,0.0,-direction*apron)))
	return result

func set_presentation_enabled(value: bool) -> void:
	_presentation_enabled=value
	if not value and is_instance_valid(_shedding): _shedding.call(&"stop")

func set_host_mode(value: bool) -> void:
	if _host != value:
		_received_baseline=false
		if is_instance_valid(_shedding): _shedding.call(&"stop")
	super.set_host_mode(value)

func apply_broken(value: bool) -> void:
	var previous:=broken
	# Initial state restoration must never replay a break another player saw in
	# the past. Ignore a tiny attachment/handshake window, then present only real
	# local intact-to-broken transitions; the usual replicated ID stays untouched.
	var now:=Engine.get_physics_frames()
	var show_change:bool=_host or (_received_baseline and now-_baseline_frame>=8)
	if not _received_baseline:
		_received_baseline=true
		_baseline_frame=now
	super.apply_broken(value)
	if not is_instance_valid(_shedding):return
	if not value:
		if previous: _shedding.call(&"stop")
	elif not previous and show_change and _presentation_enabled: _shedding.call(&"play")
