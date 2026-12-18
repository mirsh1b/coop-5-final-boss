extends "res://arena/terrace_mesh_batch.gd"
## Inward-facing street frontages and two *exterior* suspended tram lines. Each
## quadrant instances its house meshes in one batch; no house is an actor or a
## collider. Accessible/low-quality mode parks the trams without hiding stations.
const ROW := preload("res://assets/models/arena/astral_borough/bindery_row.glb")
const TOWER := preload("res://assets/models/arena/astral_borough/clocktower.glb")
const CAR := preload("res://assets/models/arena/astral_borough/sky_tram.glb")
const TRACKS := [[Vector3(-25.8,14.4,35.8),Vector3(15.1,14.9,39.6),1.43],
	[Vector3(29.3,14.7,-29.3),Vector3(-10.2,15.2,-40.0),1.21]]
var _ambient := true
var _elapsed := 0.0
var _cars: Array[Node3D] = []

func _ready() -> void:
	for quadrant in 4:
		var locations: Array[Transform3D] = []
		for i in 6:
			var n := quadrant*6+i
			# Set back at the lane mouths so there are real gaps between blocks.
			var a := (float(n)+.46)*TAU/24.0
			var radius := 38.4 + (2.20 if n%3 == 2 else 0.0) + .55*sin(3.0*a)
			var yaw := Basis(Vector3.UP,a+PI+.065*sin(a*7.0))
			var factors := Vector3(.92+.075*posmod(n,4), .79+.085*posmod(n*5,5+1), 1.0+.06*posmod(n,3))
			var at := Vector3(sin(a)*radius,-.039,cos(a)*radius)
			locations.append(Transform3D(yaw*Basis.from_scale(factors),at))
		_batch_rows(locations, quadrant)
	_place(TOWER,"ClockNorth",Vector3(-11.0,0,47.0),PI-.18,1.15)
	_place(TOWER,"ClockEast",Vector3(44.6,0,-15.0),-1.19,.81)
	_place(TOWER,"ClockSouthwest",Vector3(-29.5,0,-42.9),.61,.91)
	_build_lines()
	for i in TRACKS.size():
		var car := _place(CAR,"NightTram%d" % (i+1),Vector3.ZERO,0,1.0)
		_cars.append(car)
	_place_cars()
	set_process(_ambient)

func _nodes(instance: Node3D, parent_basis: Transform3D, found: Array) -> void:
	var local := parent_basis * instance.transform
	if instance is MeshInstance3D and (instance as MeshInstance3D).mesh != null:
		found.append([instance,local])
	for node in instance.get_children():
		if node is Node3D: _nodes(node as Node3D,local,found)

func _batch_rows(placements: Array[Transform3D], sector: int) -> void:
	var base := ROW.instantiate() as Node3D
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
		part.name = "Housefronts%d_%d" % [sector,i]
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
	if item is MeshInstance3D: (item as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh: Node in item.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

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
	_elapsed = fmod(_elapsed+minf(delta,.25), 10000.0)
	_place_cars()
