extends "res://arena/terrace_mesh_batch.gd"
## Inward-facing street frontages and two *exterior* suspended tram lines. Each
## quadrant instances its house meshes in one batch; no house is an actor or a
## collider. Accessible/low-quality mode parks the trams without hiding stations.
const ROW := preload("res://assets/models/arena/astral_borough/bindery_row.glb")
const EXCHANGE := preload("res://assets/models/arena/astral_borough/meridian_exchange.glb")
const ORRERY := preload("res://assets/models/arena/astral_borough/orrery.glb")
const TOWER := preload("res://assets/models/arena/astral_borough/clocktower.glb")
const CAR := preload("res://assets/models/arena/astral_borough/sky_tram.glb")
const TRACKS := [[Vector3(-25.8,14.4,35.8),Vector3(15.1,14.9,39.6),1.43],
	[Vector3(29.3,14.7,-29.3),Vector3(-10.2,15.2,-40.0),1.21]]
var _ambient := true
var _elapsed := 0.0
var _cars: Array[Node3D] = []
var _observatory: Node3D

func _ready() -> void:
	_outer_districts()
	for quadrant in 4:
		var houses: Array[Transform3D] = []
		var exchanges: Array[Transform3D] = []
		for i in 6:
			var n := quadrant*6+i
			# Set back at the lane mouths so there are real gaps between blocks.
			var a := (float(n)+.46)*TAU/24.0
			var radius := 38.4 + (2.20 if n%3 == 2 else 0.0) + .55*sin(3.0*a)
			var yaw := Basis(Vector3.UP,a+PI+.065*sin(a*7.0))
			var factors := Vector3(.92+.075*posmod(n,4), .79+.085*posmod(n*5,6), 1.0+.06*posmod(n,3))
			var at := Vector3(sin(a)*radius,-.039,cos(a)*radius)
			var point := Transform3D(yaw*Basis.from_scale(factors),at)
			if posmod(n + quadrant, 3) == 1:
				exchanges.append(point)
			else:
				houses.append(point)
		_batch_rows(ROW,"Housefronts",houses,quadrant)
		_batch_rows(EXCHANGE,"Arcades",exchanges,quadrant)
	# The continuous barrel roof and its off-centre instrument can be read from
	# across the square. Mount the wheel on the actual roof seat in model space.
	var hall := _place(EXCHANGE,"MeridianHall",Vector3(10.3,0,46.6),PI+.16,1.67)
	_observatory = ORRERY.instantiate() as Node3D
	_observatory.name = "AstronomersWheel"
	_observatory.position = Vector3(3.14,6.38,-.28)
	_observatory.scale = Vector3.ONE*1.12
	_no_scenery_shadows(_observatory)
	hall.add_child(_observatory)
	_place(TOWER,"ClockNorth",Vector3(-11.0,0,47.0),PI-.18,1.15)
	_place(TOWER,"ClockEast",Vector3(44.6,0,-15.0),-1.19,.81)
	_place(TOWER,"ClockSouthwest",Vector3(-29.5,0,-42.9),.61,.91)
	_build_lines()
	for i in TRACKS.size():
		var car := _place(CAR,"NightTram%d" % (i+1),Vector3.ZERO,0,1.0)
		_cars.append(car)
	_place_cars()
	set_process(_ambient)

# The front buildings used to terminate at open sky between the houses. Model
# the actual side streets and receding roof layers so this reads as a city, not
# another floating island. All far neighborhoods share one static mesh/surface.
func _outer_districts() -> void:
	_rim(32.4, 66.0, -.105, Color("777484"), 80)
	_rim(66.0, 115.0, -.11, Color("7e7e8d"), 80)
	for lane in 8:
		var a := TAU*lane/8.0
		var out := Vector3(sin(a),0,cos(a))
		var side := Vector3(out.z,0,-out.x)
		var near := out*32.5-Vector3.UP*.085
		var far := out*80.0-Vector3.UP*.085
		_quad(near-side*3.0,near+side*3.0,far+side*3.0,far-side*3.0,Vector3.UP,Color("696a7b"))
		for sign_value: int in [-1,1]:
			var p := side*3.16*sign_value
			_quad(near+p-side*.10, near+p+side*.10,far+p+side*.10,far+p-side*.10,Vector3.UP,Color("888293"))
	# Low-detail offset streets, not duplicated near houses. Recessed windows
	# are drawn on the inward facade only, with no point lights or alpha quads.
	for depth in 2:
		var count := 29 if depth == 0 else 35
		for i in count:
			if posmod(i*7+depth,11) in [2,8]: continue
			var a := TAU*(float(i)+(.36 if depth==0 else .78))/count
			var outward := Vector3(sin(a),0,cos(a))
			var inward := -outward
			var yaw := Basis(Vector3.UP,a+PI)
			var radius := (53.5 if depth == 0 else 70.0) + float(posmod(i*5,7))
			var foot := outward*radius-Vector3.UP*.11
			var width := 5.2+1.12*float(posmod(i*3+depth,5))
			var thick := 4.0+.54*float(posmod(i,4))
			var height := (5.2 if depth==0 else 9.0)+1.4*float(posmod(i*3+depth,5))
			var hue := Color("7e7988").lerp(Color("a6a0a9"), .17*float(posmod(i,4)))
			if depth==1: hue=hue.lerp(Color("9392a2"),.47)
			_brick(foot+Vector3.UP*(height*.5),yaw,Vector3(width,height,thick),hue,hue.lightened(.09))
			var h := foot+Vector3.UP*height
			var dx := yaw.x*(width*.52)
			var dz := yaw.z*(thick*.54)
			var rise := Vector3.UP*(1.9+.38*posmod(i*3,5))
			var drift := yaw.x*(.27 if i%2==0 else -.42)
			var roof := Color("687783").lerp(Color("898093"),float(posmod(i*3,4))*.20)
			_quad(h-dx+dz,h-dx-dz,h+rise+drift-dz,h+rise+drift+dz,(-yaw.x+Vector3.UP).normalized(),roof)
			_quad(h+dx-dz,h+dx+dz,h+rise+drift+dz,h+rise+drift-dz,(yaw.x+Vector3.UP).normalized(),roof.darkened(.07))
			_tri(h-dx+dz,h+dx+dz,h+rise+drift+dz,yaw.z,hue)
			_tri(h+dx-dz,h-dx-dz,h+rise+drift-dz,-yaw.z,hue.darkened(.05))
			if posmod(i,3)!=1:
				# Seat the flue below the sloping roof at the downhill edge of its footprint.
				# The old base used the ridge's height and left visible sky below the chimney.
				var x_flue := width*.24
				var eave := width*.52
				var foot_y := rise.y * (eave-x_flue-.29) / (eave-drift.dot(yaw.x)) - .08
				var top_y := rise.y*.83+1.35
				var cap := h+yaw.x*x_flue+Vector3.UP*((foot_y+top_y)*.5)
				_brick(cap,yaw,Vector3(.58,top_y-foot_y,.61),hue,hue.lightened(.14))
			if depth==0:
				for j in 3:
					var win := foot+inward*(thick*.5+.022)+yaw.x*(float(j)-1.0)*width*.24+Vector3.UP*(height*.63)
					var half := yaw.x*.29
					var up := Vector3.UP*.49
					_quad(win-half-up,win+half-up,win+half+up,win-half+up,inward,Color("b8a6a0") if (i+j)%3==0 else hue.darkened(.15))
	_commit("OuterStreetsAndRooflines",false)

func _nodes(instance: Node3D, parent_basis: Transform3D, found: Array) -> void:
	var local := parent_basis * instance.transform
	if instance is MeshInstance3D and (instance as MeshInstance3D).mesh != null:
		found.append([instance,local])
	for node in instance.get_children():
		if node is Node3D: _nodes(node as Node3D,local,found)

func _batch_rows(scene: PackedScene, title: String, placements: Array[Transform3D], sector: int) -> void:
	var base := scene.instantiate() as Node3D
	var pieces: Array = []
	_nodes(base,Transform3D.IDENTITY,pieces)
	for i in pieces.size():
		var info: Array = pieces[i]
		var source: MeshInstance3D = info[0]
		var offset: Transform3D = info[1]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = source.mesh
		batch.instance_count = placements.size()
		for index in placements.size(): batch.set_instance_transform(index,placements[index]*offset)
		var part := MultiMeshInstance3D.new()
		part.name = "%s%d_%d" % [title,sector,i]
		part.multimesh = batch
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	base.free()

func _place(scene: PackedScene, title: String, at: Vector3, yaw: float, k: float) -> Node3D:
	var item := scene.instantiate() as Node3D
	item.name = title
	item.position = at
	item.rotation.y = yaw
	item.scale = Vector3.ONE*k
	_no_scenery_shadows(item)
	add_child(item)
	return item

func _no_scenery_shadows(item: Node3D) -> void:
	if item is MeshInstance3D: (item as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh: Node in item.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _cable_at(spec: Array, t: float) -> Vector3:
	var a: Vector3 = spec[0]
	var b: Vector3 = spec[1]
	return a.lerp(b,t) - Vector3.UP * (float(spec[2])*4.0*t*(1.0-t))

func _beam(a: Vector3, b: Vector3, height: float, depth: float, ink: Color) -> void:
	var x := (b-a).normalized()
	var ref := Vector3.UP if absf(x.y) < .96 else Vector3.BACK
	var z := x.cross(ref).normalized()
	var basis := Basis(x,z.cross(x).normalized(),z)
	_brick((a+b)*.5,basis,Vector3(a.distance_to(b),height,depth),ink,ink.lightened(.065))

func _build_lines() -> void:
	var metal := Color("83827f")
	for spec: Array in TRACKS:
		var a: Vector3=spec[0]
		var b: Vector3=spec[1]
		var direction := Vector3(b.x-a.x,0,b.z-a.z).normalized()
		var side := Vector3(direction.z,0,-direction.x)
		for p: Vector3 in [a,b]:
			var h := Vector3(p.x,0,p.z)
			for sign_value: int in [-1,1]:
				var leg := h + side*sign_value*1.10
				_brick(leg+Vector3.UP*.67,Basis.IDENTITY,Vector3(.91,1.34,.88),Color("696675"),Color("ad9a81"))
				_beam(leg+Vector3.UP*1.24,p+side*sign_value*.62,.25,.25,Color("757575"))
				_beam(leg+Vector3.UP*9.7,p-side*sign_value*.58,.13,.14,Color("7d777a"))
			_beam(p-side*1.15,p+side*1.15,.28,.32,Color("ac946d"))
		var prev: Vector3 = _cable_at(spec,0)
		for j in range(1,17):
			var next := _cable_at(spec,float(j)/16.0)
			_beam(prev,next,.105,.106,metal)
			prev=next
	_commit("CablewaysAndPylons",false)

func _place_cars() -> void:
	for i in _cars.size():
		var phase := _elapsed * (.179 if i == 0 else .197) + (.39 if i == 0 else 2.84)
		var t := clampf((.5-.5*cos(phase)-.04)/.92,0,1)
		var spec: Array = TRACKS[i]
		var a: Vector3 = spec[0]
		var b: Vector3 = spec[1]
		var car: Node3D = _cars[i]
		car.position = _cable_at(spec,t) - Vector3.UP*2.43
		car.rotation.y = atan2(b.x-a.x,b.z-a.z)

func set_ambient_effects(enabled: bool) -> void:
	_ambient = enabled
	set_process(enabled)

func _process(delta: float) -> void:
	if not _ambient: return
	_elapsed += minf(delta,.25)
	if is_instance_valid(_observatory): _observatory.rotation.y = fmod(_elapsed*.105,TAU)
	_place_cars()
