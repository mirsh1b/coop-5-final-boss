extends "res://arena/stronghold.gd"
## A flat, continuous courtyard. The broad procession lane, staggered side screens,
## two angled workshop wings and destructible flanks are not the other maps' layout.
const Cover := preload("res://arena/palace_cover.gd")
const Masonry := preload("res://arena/palace_masonry.gd")
const HALL := preload("res://assets/models/arena/sun_palace/audience_hall.glb")
const ARCADE := preload("res://assets/models/arena/sun_palace/shade_arcade.glb")
const TOWER := preload("res://assets/models/arena/sun_palace/windcatcher.glb")
const PALM := preload("res://assets/models/arena/sun_palace/date_palm.glb")
const PLACES: Array[Vector3] = [Vector3(-6.3,0,-8.9), Vector3(6.3,0,8.9), Vector3(8.6,0,-5.5),
	Vector3(-8.6,0,5.5), Vector3(-10.2,0,-0.8), Vector3(10.2,0,0.8)]
const GALLERY := [
	["sun_obelisk", Vector3(-11.6,0,9.0), 0.12], ["sun_obelisk", Vector3(12.0,0,-10.0), -.12],
	["sun_obelisk", Vector3(-10.4,0,-13.6), .25], ["sun_obelisk", Vector3(11.9,0,14.1), -.25],
	["sun_obelisk", Vector3(-18.2,0,3.8), -.23], ["sun_obelisk", Vector3(18.0,0,-3.6), .23],
	["tile_screen", Vector3(-14.35,0,4.7), -.71], ["tile_screen", Vector3(13.55,0,-5.8), -.61],
	["tile_screen", Vector3(-14.55,0,-6.45), .52], ["tile_screen", Vector3(15.15,0,4.5), .79],
	["cistern_jar", Vector3(-17.75,0,-8.8)], ["cistern_jar", Vector3(18.18,0,8.7)],
	["cistern_jar", Vector3(5.95,0,18.55)], ["cistern_jar", Vector3(-5.95,0,-18.55)],
]
var _ambient_enabled := true
var _banner_material: ShaderMaterial

func _ready() -> void:
	super._ready()
	# Set the stage crests on the flanking piers, not across the palace portal.
	_livery.rotation.y = TAU / 16.0

func arena_id() -> String:
	return "sun_palace"

func _prop_layout() -> Array:
	return GALLERY

func _new_breakable() -> StaticBody3D:
	return Cover.new()

func build_spots() -> Array[Vector3]:
	return PLACES.duplicate()

func _tone(feature: StringName, default_color: Color) -> Color:
	return {&"lamp_warm": Color("ffd18d"), &"lamp_cool": Color("b4d7cf")}.get(feature, default_color)

func _battle_theme(milestone: int) -> Dictionary:
	var tone := super._battle_theme(milestone).duplicate()
	tone["sky"] = Color("c9a68e").lerp(tone.sky,.16)
	tone["ambient"] = Color("d3c4b1").lerp(tone.ambient,.24)
	tone["sun"] = Color("ffe2b0").lerp(tone.sun,.30)
	return tone

func _make_lighting() -> void:
	super._make_lighting()
	_sun.rotation_degrees = Vector3(-48,-34,0)
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color("637d91")
	material.sky_horizon_color = Color("d5b9a2")
	material.ground_horizon_color = Color("ccac92")
	material.ground_bottom_color = Color("967b67")
	material.sun_angle_max = 4.2
	material.sun_curve = 0.14
	var sky := Sky.new()
	sky.sky_material = material
	_sky.environment.sky = sky
	_sky.environment.background_mode = Environment.BG_SKY

func _make_floor() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS+.6; shape.height = .32
	_solid("CourtyardFloor", Vector3.DOWN*.16, shape)
	_column(RADIUS+.43,.33,Color("99765f"),Vector3.DOWN*.165,self,RADIUS+.43,64)

func _make_wall() -> void:
	for i in 32:
		var a := (float(i) + .5) * TAU / 32.0
		var edge := BoxShape3D.new(); edge.size=Vector3(6.54,7,.52)
		_solid("Boundary%d" % i, Vector3(sin(a)*32.45,2.4,cos(a)*32.45),edge,a)

func _make_regional_scenery() -> void:
	var stonework := Masonry.new(); stonework.name = "CourtStonework"; add_child(stonework)
	var horizon := Node3D.new(); horizon.name = "PalaceHorizon"; add_child(horizon)
	for lane in 8:
		var a := lane * TAU / 8.0
		var dir := Vector3(sin(a),0,cos(a)); var side := Vector3(dir.z,0,-dir.x)
		if lane in [0,4]:
			_place(HALL, horizon, "AudienceHall%d"%lane, dir*(39.2 if lane == 0 else 42.0), a+PI, 1.0 if lane==0 else .78)
		else:
			_place(ARCADE,horizon,"ShadeArcade%d"%lane,dir*36.82,a+PI,.96)
		if lane in [1,3,5,7]:
			_place(TOWER,horizon,"Windcatcher%d"%lane,dir*41.7+side*7.7,a+PI+.16,.93 if lane%4==1 else 1.08)
		for n in 2:
			var offset: float = (-7.2 if n==0 else 7.3) + .72*sin(float(lane))
			_place(PALM,horizon,"DatePalm%d_%d"%[lane,n],dir*(35.3+float(n)*1.6)+side*offset,a+.49*lane,.91+.08*float((n+lane)%4))
	_make_banners(horizon)

func _place(scene: PackedScene, group: Node3D, title: String, at: Vector3, yaw: float, factor: float) -> void:
	var sculpture := scene.instantiate() as Node3D
	sculpture.name=title; sculpture.position=at; sculpture.rotation.y=yaw; sculpture.scale=Vector3.ONE*factor
	group.add_child(sculpture)
	if sculpture is MeshInstance3D:
		(sculpture as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh: Node in sculpture.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _make_banners(horizon: Node3D) -> void:
	var geom := SurfaceTool.new(); geom.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lane in 8:
		var a := (float(lane)+.5)*TAU/8.0
		var outward:=Vector3(sin(a),0,cos(a)); var side:=Vector3(outward.z,0,-outward.x)
		for direction in [-1,1]:
			var peak: Vector3 = outward*32.34 + side*direction*2.30 + Vector3.UP*4.62
			for y in 4:
				for uv: Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
					var h := (float(y)+uv.y)/4.0
					var breadth := 0.50*(1.0-0.60*maxf(0,(h-.66)/.34))
					geom.set_uv(Vector2(uv.x,h)); geom.set_normal(-outward)
					geom.set_color(Color("c69e68") if y==2 else (Color("4e8190") if lane%2==0 else Color("967384")))
					geom.add_vertex(peak+side*(uv.x-.5)*breadth+Vector3.DOWN*h*1.76)
	var cloth := MeshInstance3D.new(); cloth.name="GateBanners"; cloth.mesh=geom.commit()
	var shader := Shader.new()
	shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform float breeze = 1.0;
void vertex(){ float h=UV.y*UV.y; VERTEX.x += breeze*h*(sin(TIME*1.70+VERTEX.z*.15+h)*.16); VERTEX.z += breeze*h*(cos(TIME*1.21+VERTEX.x*.16)*.11); }
void fragment(){ ALBEDO=COLOR.rgb; ROUGHNESS=.95; }
"""
	_banner_material=ShaderMaterial.new(); _banner_material.shader=shader
	cloth.material_override=_banner_material; cloth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.add_child(cloth); set_ambient_effects(_ambient_enabled)

func set_ambient_effects(enabled: bool) -> void:
	_ambient_enabled=enabled
	if _banner_material!=null:
		_banner_material.set_shader_parameter("breeze",1.0 if enabled else 0.0)
