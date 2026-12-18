extends "res://arena/stronghold.gd"
## Frozen stronghold: twin north/south lanes and shatterable glacier formations.
## Play inputs, read-only anchors and object replication match the volcanic arena.

const FROST_LAYOUT := [
	["ice_pillar", Vector3(-4.5, 0, -12.6)], ["ice_pillar", Vector3(4.5, 0, -12.6)],
	["ice_pillar", Vector3(-4.5, 0, 12.6)], ["ice_pillar", Vector3(4.5, 0, 12.6)],
	["ice_pillar", Vector3(-16.0, 0, 5.3)], ["ice_pillar", Vector3(16.0, 0, -5.3)],
	["ice_cluster", Vector3(-16.0, 0, -8.0)], ["ice_cluster", Vector3(16.0, 0, 8.0)],
	["ice_cluster", Vector3(-12.0, 0, 15.0)], ["ice_cluster", Vector3(12.0, 0, -15.0)],
	["ice_cluster", Vector3(-18.8, 0, -9.8)], ["ice_cluster", Vector3(18.8, 0, 9.8)],
	["frost_lamp", Vector3(-2.1, 0, 19.2)], ["frost_lamp", Vector3(2.1, 0, -19.2)],
]
const DYES := {
	&"lamp_warm": Color("a5e2dc"), &"lamp_cool": Color("b2b8fa"),
	&"bedrock": Color("4b6273"), &"floor_rail": Color("829bab"), &"inner_rail": Color("92b2be"),
	&"middle_line": Color("7598a8"), &"meeting_line": Color("8facb7"), &"moat": Color("4f879f"),
	&"moat_ledge": Color("3e6785"), &"border_rail": Color("829ba9"),
	&"rampart": Color("4a627f"), &"battlement": Color("8cacc4"), &"gate_post": Color("546f88"),
	&"gate_cap": Color("a0bacd"), &"gate_lamp": Color("9ce0dd"), &"gate_lintel": Color("617d94"),
	&"gate_jewel": Color("bce4eb"),
}
const LANDMARK_DIRECTORY := "res://assets/models/arena/frostkeep/"
const PressurePass = preload("res://arena/frost_pressure_pass.gd")
const SnowWind = preload("res://arena/frost_weather.gd")
var _snow: CPUParticles3D
var _ambient_enabled := true


func arena_id() -> String:
	return "frostkeep"


func _prop_layout() -> Array:
	return FROST_LAYOUT


# Keep the fourteen original objects and every workshop/start at their historical
# coordinates; the optional shortcut occupies a previously empty side district.
func _make_props() -> void:
	super._make_props()
	var cut := PressurePass.new()
	cut.setup(PressurePass.ID,"bluefall_curtain",PressurePass.CENTRE,_authority)
	cut.name="Prop%d"%PressurePass.ID
	cut.rotation.y=PressurePass.YAW
	cut.set_presentation_enabled(_ambient_enabled)
	cut.broke.connect(func(id: int, point: Vector3, kind: String) -> void: prop_broken.emit(id,point,kind))
	get_node("Breakables").add_child(cut)
	_props[PressurePass.ID]=cut

func damage_at(point: Vector3, radius: float, amount: float) -> Array[int]:
	var changed: Array[int]=[]
	if not _authority or not point.is_finite() or not is_finite(radius) or not is_finite(amount) or radius<=0.0 or amount<=0.0: return changed
	var ground:=Vector3(point.x,0.0,point.z)
	var reach:=minf(radius,16.0)
	for id in _props:
		var piece: Variant=_props[id]
		if piece.broken: continue
		var touches: bool=piece.extra_terrain_hit_region(point,reach) if int(id)==PressurePass.ID else (piece.position as Vector3).distance_squared_to(ground)<=pow(reach+.36,2)
		if touches and piece.receive_terrain_hit(amount,point): changed.append(int(id))
	return changed


func _tone(feature: StringName, fallback: Color) -> Color:
	return DYES.get(feature, fallback)


func _tiled_floor_shade(i: int) -> Color:
	return Color.from_hsv(0.56 + float(i % 5) * 0.009, 0.19 + float(i % 6) * 0.028, 0.34 + float(i % 7) * 0.013)


func _battle_theme(milestone: int) -> Dictionary:
	var carnival: Dictionary = super._battle_theme(milestone).duplicate()
	carnival["sky"] = Color("27384b").lerp(carnival["sky"], 0.30)
	carnival["ambient"] = Color("bddce8").lerp(carnival["ambient"], 0.26)
	carnival["sun"] = Color("dfeefa").lerp(carnival["sun"], 0.35)
	return carnival


func set_ambient_effects(enabled: bool) -> void:
	# Preferences may be applied before the arena is attached to the match.
	_ambient_enabled = enabled
	var cut: Variant=_props.get(PressurePass.ID)
	if is_instance_valid(cut): cut.set_presentation_enabled(enabled)
	if is_instance_valid(_snow):
		_snow.call("set_effects_enabled", enabled)


func set_encounter(milestone: int) -> void:
	var previous: int = _milestone
	super.set_encounter(milestone)
	if is_instance_valid(_snow) and previous != _milestone:
		_snow.call("apply_gust", _milestone)


func _make_regional_scenery() -> void:
	_snow = SnowWind.new()
	_snow.name = "FrostWind"
	_snow.call("set_effects_enabled", _ambient_enabled)
	add_child(_snow)
	var gallery := Node3D.new()
	gallery.name = "FrostLandmarks"
	add_child(gallery)
	# No part of this gallery participates in collision. The only cover
	# changes are the announced, replicable ice formations inside the arena.
	for lane in 8:
		var angle: float = float(lane) * TAU / 8.0
		var radial := Vector3(sin(angle), 0, cos(angle))
		var shelf := _column(2.25 + float(lane % 3) * 0.64, 0.23, Color("82a9bc"),
			radial * 36.12 - Vector3.UP * 0.76, gallery, 2.45, 7)
		shelf.rotation.y = angle + 0.20
		var anchor := Node3D.new()
		anchor.position = radial * (34.24 if lane % 2 == 0 else 35.08)
		anchor.rotation.y = angle + PI
		gallery.add_child(anchor)
		var key := "crystal_arch" if lane % 2 == 0 else "ice_monolith"
		_place_prop(key, anchor)
		if lane in [1, 5]:
			var bell := Node3D.new()
			bell.position = Vector3(2.55, 0, -0.12)
			anchor.add_child(bell)
			_place_prop("wind_bell", bell)


func _place_prop(key: String, anchor: Node3D) -> void:
	var asset_path := LANDMARK_DIRECTORY + key + ".glb"
	if ResourceLoader.exists(asset_path, "PackedScene"):
		var packed := ResourceLoader.load(asset_path, "PackedScene") as PackedScene
		if packed != null:
			var object: Node = packed.instantiate()
			if object is Node3D:
				anchor.add_child(object)
				return
			object.free()
	# Compound primitives are useful for clean exports before optional art is imported.
	match key:
		"crystal_arch":
			for side in [-1, 1]:
				var flank := _column(0.62, 4.16, Color("7399b4"), Vector3(side * 2.02, 2.08, 0), anchor, 0.47, 5)
				flank.rotation.z = side * 0.06
				_column(0.53, 0.97, Color("cde5ea"), Vector3(side * 1.97, 4.29, 0), anchor, 0.06, 5)
			_box(Vector3(4.44, 0.62, 0.84), Color("587b96"), Vector3(0, 3.66, 0), anchor)
			_box(Vector3(0.34, 0.34, 0.13), Color("bceef1"), Vector3(0, 3.67, 0.47), anchor, true).rotation.z = PI * 0.25
		"ice_monolith":
			_column(0.87, 2.63, Color("6c9ab7"), Vector3(0, 1.32, 0), anchor, 0.52, 5).rotation.z = 0.14
			_column(0.54, 1.14, Color("aedaeb"), Vector3(-0.18, 2.85, 0), anchor, 0.018, 5).rotation.z = 0.14
		"wind_bell":
			_column(0.12, 1.74, Color("7899b4"), Vector3(0, 0.87, 0), anchor, 0.11, 6)
			_column(0.21, 0.42, Color("bce4ec"), Vector3(0, 1.62, 0.24), anchor, 0.105, 6)
