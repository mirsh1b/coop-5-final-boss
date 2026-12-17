extends Node3D

# A simple independent title backdrop; it never starts a game or opens a socket.
const BASALT := Color("#302b43")
const SLATE := Color("#50475a")
const BRASS := Color("#b2754d")
const LAVA := Color("#ee693f")

var _sun: DirectionalLight3D

func set_low_detail(enabled: bool) -> void:
	if is_instance_valid(_sun):
		_sun.shadow_enabled = not enabled

func _ready() -> void:
	var atmosphere := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1d1428")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9f8fd1")
	env.ambient_light_energy = 0.56
	env.fog_enabled = true
	env.fog_light_color = Color("#362544")
	env.fog_density = 0.018
	atmosphere.environment = env
	add_child(atmosphere)

	_sun = DirectionalLight3D.new()
	var sun := _sun
	sun.rotation_degrees = Vector3(-39.0, -31.0, 0.0)
	sun.light_color = Color("#ffc49a")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)

	_mesh(_disk(43.0, 1.8, 12), Vector3(0.0, -1.0, 0.0), BASALT)
	_mesh(_disk(23.0, 0.45, 12), Vector3(0.0, -0.13, 0.0), SLATE)
	_mesh(_disk(6.4, 0.34, 10), Vector3(4.5, 0.18, -2.5), BRASS)
	_mesh(_disk(5.9, 0.65, 10), Vector3(4.5, 0.56, -2.5), BASALT)
	for i in range(12):
		var angle := float(i) * TAU / 12.0
		var p := Vector3(cos(angle) * 20.0, 0.0, sin(angle) * 20.0)
		_mesh(_disk(2.1, 1.1, 6), p + Vector3.UP * 0.55, SLATE)
		_mesh(_disk(1.45, 7.0, 6), p + Vector3.UP * 3.4, BASALT)
		_mesh(_disk(1.65, 0.42, 6), p + Vector3.UP * 6.9, BRASS)
		_mesh(_disk(0.95, 0.44, 6), p + Vector3.UP * 7.25, LAVA, 0.85)
		if i % 3 == 0:
			var rune := OmniLight3D.new()
			rune.position = p + Vector3.UP * 7.3
			rune.light_color = LAVA
			rune.light_energy = 1.75
			rune.omni_range = 13.0
			add_child(rune)
	_make_throne(Vector3(4.5, 0.95, -2.5))
	var camera := Camera3D.new()
	camera.position = Vector3(14.0, 15.0, 26.0)
	camera.fov = 44.0
	add_child(camera)
	camera.look_at(Vector3(1.0, 2.0, -0.5))
	camera.current = true

func _make_throne(origin: Vector3) -> void:
	_mesh(_box(Vector3(4.9, 1.6, 3.8)), origin + Vector3(0, 0.76, 0), BASALT)
	_mesh(_box(Vector3(4.65, 5.0, 1.05)), origin + Vector3(0, 3.45, -1.48), SLATE)
	for sign_x: float in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.86, 2.1, 3.25)), origin + Vector3(sign_x * 2.25, 1.65, 0), BRASS)
		_mesh(_disk(0.72, 0.35, 5), origin + Vector3(sign_x * 2.24, 4.82, -1.43), LAVA, 1.8)
	_mesh(_disk(1.0, 1.1, 5), origin + Vector3(0, 6.35, -1.55), BRASS, 0.18)

func _disk(radius: float, height: float, sides: int) -> CylinderMesh:
	var value := CylinderMesh.new()
	value.top_radius = radius
	value.bottom_radius = radius
	value.height = height
	value.radial_segments = sides
	value.rings = 1
	return value

func _box(dimensions: Vector3) -> BoxMesh:
	var value := BoxMesh.new()
	value.size = dimensions
	return value

func _mesh(geometry: Mesh, point: Vector3, color: Color, glow := 0.0) -> void:
	var item := MeshInstance3D.new()
	item.mesh = geometry
	item.position = point
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	item.material_override = material
	add_child(item)
