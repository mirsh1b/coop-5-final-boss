extends "res://arena/stronghold.gd"
## A clockmakers' district. Two distinct side streets trade fixed cover for
## a clear, grown-boss-wide crossing when either end of a brass line breaks.
const Street := preload("res://arena/borough_stonework.gd")
const Opening := preload("res://arena/borough_opening.gd")
const Scenery := preload("res://arena/borough_skyline.gd")
const Cover := preload("res://arena/borough_cover.gd")
const Gate := preload("res://arena/borough_ward_gate.gd")
const WORK_SITES: Array[Vector3] = [Vector3(-6.3,0,-4.6), Vector3(6.6,0,4.7), Vector3(8.7,0,-4.1),
	Vector3(-7.3,0,10.8), Vector3(-3.9,0,-10.9), Vector3(11.9,0,.4)]
const STALLS := [["ward_lamp",Vector3(-12.2,0,8.35),.06], ["ward_lamp",Vector3(7.2,0,15.8),-.20],
	["ward_lamp",Vector3(-6.3,0,-17.0),.24], ["ward_lamp",Vector3(16.0,0,5.25),.39],
	["book_counter",Vector3(-17.2,0,-8.6),.5], ["book_counter",Vector3(-8.1,0,18.0),.42],
	["book_counter",Vector3(13.9,0,-7.2),-.78], ["book_counter",Vector3(-11.0,0,-6.8),.64],
	["book_counter",Vector3(7.2,0,-18.3),-.31], ["book_counter",Vector3(19.2,0,-9.6),-.70]]
const CROSSINGS := [[Vector3(-20.0,0,8.0), -.262], [Vector3(9.0,0,22.0), -1.047]]
var _ambient_enabled := true
var _district: Node3D
var _wards: Array[Node3D] = []
var _open_mask := -1

func _ready() -> void:
	super._ready()
	prop_broken.connect(_on_opened)
	_sync_wards()

func arena_id() -> String: return "astral_borough"
func _prop_layout() -> Array: return STALLS
func _new_breakable() -> StaticBody3D: return Cover.new()
func build_spots() -> Array[Vector3]: return WORK_SITES.duplicate()

func _battle_theme(mark: int) -> Dictionary:
	var theme := super._battle_theme(mark).duplicate()
	theme["sky"] = Color("8c9cae").lerp(theme.sky, .17)
	theme["ambient"] = Color("d5dce1").lerp(theme.ambient, .46)
	theme["sun"] = Color("f6e4cc").lerp(theme.sun, .28)
	return theme

func _tone(feature: StringName, fallback: Color) -> Color:
	return {&"lamp_warm": Color("ffd79e"), &"lamp_cool": Color("a8d4cd")}.get(feature, fallback)

func _make_lighting() -> void:
	super._make_lighting()
	# Light the market fronts from the opening view without flattening the
	# combat lights or eliminating shadows; the old azimuth backlit both starts.
	_sun.rotation_degrees = Vector3(-58, -148, 0)
	_sun.light_energy = 1.09
	_sky.environment.ambient_light_energy = .83
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color("3b5272")
	material.sky_horizon_color = Color("bfb6a3")
	material.ground_horizon_color = Color("9c9993")
	material.ground_bottom_color = Color("657280")
	material.sun_angle_max = 2.1
	var sky := Sky.new()
	sky.sky_material = material
	_sky.environment.sky = sky
	_sky.environment.background_mode = Environment.BG_SKY

func _make_floor() -> void:
	var slab := CylinderShape3D.new()
	slab.radius = RADIUS + .6
	slab.height = .32
	_solid("PlazaFloor", Vector3.DOWN * .16, slab)
	_column(RADIUS + .54, .38, Color("585969"), Vector3.DOWN * .19, self, RADIUS + .54, 64)

func _make_wall() -> void:
	for i in 32:
		var a := (float(i) + .5) * TAU / 32.0
		var wall := BoxShape3D.new()
		wall.size = Vector3(6.54, 7.0, .52)
		_solid("Boundary%d" % i, Vector3(sin(a)*32.45,2.4,cos(a)*32.45), wall, a)

func _make_regional_scenery() -> void:
	var street := Street.new()
	street.name = "StreetPlan"
	street.sites = build_spots()
	for i in CROSSINGS.size():
		street.cables.append([STALLS[i][1], CROSSINGS[i][0]])
	add_child(street)
	var opening := Opening.new()
	opening.name = "MarketWayfinding"
	opening.crossings = CROSSINGS
	add_child(opening)
	var row := Node3D.new()
	row.name = "CoveredMarket"
	add_child(row)
	for i in CROSSINGS.size():
		var ward := Gate.new()
		ward.name = "Ward%d" % (i + 1)
		ward.position = CROSSINGS[i][0]
		ward.rotation.y = CROSSINGS[i][1]
		row.add_child(ward)
		_wards.append(ward)
		_props[i+1].linked_shutter = ward
	_district = Scenery.new()
	_district.name = "DistrictSkyline"
	_district.call("set_ambient_effects", _ambient_enabled)
	add_child(_district)

func set_ambient_effects(enabled: bool) -> void:
	_ambient_enabled = enabled
	if is_instance_valid(_district): _district.call("set_ambient_effects", enabled)

func _on_opened(_id: int, _at: Vector3, _kind: String) -> void: _sync_wards()

func _sync_wards() -> void:
	var mask := 0
	for i in _wards.size():
		if _props.has(i + 1) and _props[i+1].broken: mask |= 1 << i
	if _open_mask == mask: return
	_open_mask = mask
	for i in _wards.size(): _wards[i].call("set_open", (mask & (1 << i)) != 0)

func apply_broken_props(ids: Array) -> void:
	super.apply_broken_props(ids)
	_sync_wards()

func reset_props() -> void:
	super.reset_props()
	_sync_wards()

func apply_snapshot(state: Dictionary) -> void:
	if _authority or str(state.get("arena_id", arena_id())) != arena_id(): return
	super.apply_snapshot(state)
	_sync_wards()

func damage_at(point: Vector3, radius: float, amount: float) -> Array[int]:
	var opened := super.damage_at(point, radius, amount)
	if not _authority or not point.is_finite() or not is_finite(radius) or not is_finite(amount) or radius <= 0.0 or amount <= 0.0:
		return opened
	var effective := minf(16.0, radius) + .36
	var flat := Vector3(point.x, 0, point.z)
	for i in _wards.size():
		var relay: Variant = _props[i+1]
		# An explosion touching both ends already applied its ONE hit above.
		if relay.broken or flat.distance_squared_to(relay.position) <= effective * effective: continue
		if _wards[i].call("touches", flat, effective) and relay.receive_terrain_hit(amount, point):
			opened.append(i + 1)
	return opened
