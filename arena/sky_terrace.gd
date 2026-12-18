extends "res://arena/stronghold.gd"
## All playable terrain has a visible physical surface. Detached islands are
## beyond the actual low parapet; the river crossings are real continuous decks.
const FloorArt:=preload("res://arena/sky_terrace_floor.gd")
const Water:=preload("res://arena/sky_terrace_water.gd")
const Cover:=preload("res://arena/sky_terrace_cover.gd")
const ISLET:=preload("res://assets/models/arena/sky_terrace/hanging_islet.glb")
const TREE:=preload("res://assets/models/arena/sky_terrace/wind_tree.glb")
const GATE:=preload("res://assets/models/arena/sky_terrace/broken_waygate.glb")
const PLACES:Array[Vector3]=[Vector3(-7.5,0,-3.3),Vector3(7.5,0,-3.3),Vector3(0,0,-13.1),Vector3(0,0,14.0),Vector3(-10.2,0,3.8),Vector3(10.2,0,3.8)]
const COVER_LAYOUT:=[ ["sluice_stone",Vector3(-12.2,0,9.5),.05], ["sluice_stone",Vector3(14.1,0,-9.1),-.29], ["sluice_stone",Vector3(16.55,0,9.5),.16],
	["root_screen",Vector3(-15.9,0,3.6),.61], ["root_screen",Vector3(10.8,0,15.8),-.80], ["root_screen",Vector3(-8.9,0,-16.2),.53],
	["root_screen",Vector3(17.65,0,-4),-.49], ["spring_rock",Vector3(-19.1,0,-6.8)], ["spring_rock",Vector3(6.7,0,18.75)],
	["spring_rock",Vector3(-7.05,0,17.1)], ["spring_rock",Vector3(13.45,0,12.35)], ["spring_rock",Vector3(9.8,0,-14.9)] ]
var _ambient:=true
var _falls: Node3D

func _ready() -> void:
	super._ready();prop_broken.connect(_on_opening);_sync_streams()

func arena_id() -> String:return "sky_terrace"
func _prop_layout() -> Array:return COVER_LAYOUT
func _new_breakable() -> StaticBody3D:return Cover.new()
func build_spots() -> Array[Vector3]:return PLACES.duplicate()

func _make_floor() -> void:
	var floor3d:=FloorArt.new();floor3d.name="TerraceLand";add_child(floor3d)

func _make_wall() -> void:
	for i in 32:
		var a:float=(float(i)+.5)*TAU/32;var wall:=BoxShape3D.new();wall.size=Vector3(6.54,7,.52)
		_solid("Boundary%d"%i,Vector3(sin(a)*32.45,2.4,cos(a)*32.45),wall,a)

func _battle_theme(mark:int) -> Dictionary:
	var base:=super._battle_theme(mark).duplicate()
	base["sky"]=Color("9eb5bf").lerp(base.sky,.19)
	base["ambient"]=Color("c3d6c9").lerp(base.ambient,.24)
	base["sun"]=Color("ffe4ba").lerp(base.sun,.25);return base

func _tone(feature:StringName,base:Color) -> Color:
	return {&"lamp_warm":Color("f1d8ae"),&"lamp_cool":Color("a2cfc8")}.get(feature,base)

func _make_lighting() -> void:
	super._make_lighting();_sun.rotation_degrees=Vector3(-46,31,0)
	var sm:=ProceduralSkyMaterial.new();sm.sky_top_color=Color("688ba5");sm.sky_horizon_color=Color("d5d9c9")
	sm.ground_horizon_color=Color("c7d2ca");sm.ground_bottom_color=Color("92aab3");sm.sun_angle_max=4.0
	var sky:=Sky.new();sky.sky_material=sm;_sky.environment.sky=sky;_sky.environment.background_mode=Environment.BG_SKY

func _make_regional_scenery() -> void:
	var vista:=Node3D.new();vista.name="IslandHorizon";add_child(vista)
	for lane in 8:
		var a:=TAU*lane/8;var ray:=Vector3(sin(a),0,cos(a))
		_mount(GATE,vista,"Waygate%d"%lane,ray*34.47,a+PI,Vector3.ONE*.99)
	# The four nearer shelves are deliberately asymmetrical. Their waterfalls
	# begin at the tangible lip rather than a random point in the sky.
	var islands:=[ [Vector3(-3.9,2.9,45.55),1.22,0.0], [Vector3(34.15,5.04,-33.95),1.30,-.45],
		[Vector3(-40.24,.68,-20.71),1.13,.77], [Vector3(-29.3,4.52,37.4),1.28,-.48],
		[Vector3(40.9,-1.7,18.9),.91,.37], [Vector3(-19.1,-.60,-43.1),1.02,.08],
		[Vector3(14.4,12.5,63.8),1.52,.62], [Vector3(-47.5,15.3,-43),1.67,-.23],
		[Vector3(62.1,11.2,-4.5),1.51,.94], [Vector3(-54.1,6.8,32.4),1.44,.14] ]
	for i in islands.size():
		var row:Array=islands[i];var origin:Vector3=row[0];var k:float=row[1];var angle:float=row[2]
		_mount(ISLET,vista,"Island%d"%i,origin,angle,Vector3.ONE*k)
		for j in (2 if i%3!=1 else 1):
			var tree_at:=origin+Vector3((j-.5)*2.1*k,4.55*k,(.39 if j==0 else -.33)*k)
			_mount(TREE,vista,"Grove%d_%d"%[i,j],tree_at,angle+.66*j+.2*i,Vector3.ONE*k*(.78 if j==0 else .60))
	_cloud_bank(vista)
	_falls=Water.new();_falls.name="SpringFalls";_falls.call("set_ambient_effects",_ambient);add_child(_falls)

func _mount(scene:PackedScene,parent:Node3D,title:String,at:Vector3,yaw:float,factor:Vector3) -> void:
	var item:=scene.instantiate() as Node3D;item.name=title;item.position=at;item.rotation.y=yaw;item.scale=factor;parent.add_child(item)
	if item is MeshInstance3D:(item as MeshInstance3D).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh:Node in item.find_children("*","MeshInstance3D",true,false):(mesh as MeshInstance3D).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _cloud_bank(vista:Node3D) -> void:
	var cloud:=SphereMesh.new();cloud.radius=1.0;cloud.height=2.0;cloud.radial_segments=9;cloud.rings=4
	var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=false;mat.roughness=1.0;cloud.material=mat
	var field:=MultiMesh.new();field.transform_format=MultiMesh.TRANSFORM_3D;field.use_colors=true;field.mesh=cloud;field.instance_count=48
	for i in field.instance_count:
		var a:float=float(i)*TAU/48.0;var r:=49.0+7.5*sin(a*5.0)+float(i%3)*2.4
		var origin:=Vector3(sin(a)*r,-14.8+1.55*sin(a*8),cos(a)*r)
		field.set_instance_transform(i,Transform3D(Basis(Vector3.UP,a).scaled(Vector3(7.1+i%3,.88+.34*(i%4),3.7+(i%2))),origin))
		field.set_instance_color(i,Color("c0d0ce").lerp(Color("a7bbbe"),.17*(i%4)).srgb_to_linear())
	var layer:=MultiMeshInstance3D.new();layer.name="CloudSea";layer.multimesh=field;layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;vista.add_child(layer)

func set_ambient_effects(enabled:bool) -> void:
	_ambient=enabled
	if is_instance_valid(_falls):_falls.call("set_ambient_effects",enabled)

func _on_opening(_id:int,_point:Vector3,_kind:String) -> void:_sync_streams()

func _sync_streams() -> void:
	if not is_instance_valid(_falls):return
	var mask:=0
	for id in [1,2,3]:
		if _props.has(id) and _props[id].broken:mask|=1<<(id-1)
	_falls.call("set_open_mask",mask)

func apply_broken_props(ids: Array) -> void:
	super.apply_broken_props(ids)
	_sync_streams()

func reset_props() -> void:
	super.reset_props();_sync_streams()

func apply_snapshot(state:Dictionary) -> void:
	if _authority or state.get("arena_id",arena_id())!=arena_id():return
	super.apply_snapshot(state);_sync_streams()
