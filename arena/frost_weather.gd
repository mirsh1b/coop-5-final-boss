extends CPUParticles3D
## A little wind above the arena. No physics bodies, ground haze, or game-clock logic.
var weather_stage := 0
var _enabled := true


func _ready() -> void:
	amount = 58
	lifetime = 6.4
	fixed_fps = 20
	preprocess = 2.8
	local_coords = true
	position.y = 6.75
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(26.0, 1.0, 26.0)
	gravity = Vector3(0, -0.058, 0)
	spread = 17.0
	scale_amount_min = 0.62
	scale_amount_max = 1.27
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-30, -4.2, -30), Vector3(60, 6.1, 60))
	var snow := QuadMesh.new()
	snow.size = Vector2(0.088, 0.088)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.albedo_color = Color(0.81, 0.92, 0.99, 0.49)
	snow.material = paint
	mesh = snow
	apply_gust(weather_stage)
	set_effects_enabled(_enabled)


func set_effects_enabled(enabled: bool) -> void:
	_enabled = enabled
	var draw: bool = _enabled and DisplayServer.get_name() != "headless"
	# Visibility also kills already-emitted flakes when players change this setting.
	visible = draw
	emitting = draw


func apply_gust(stage: int) -> void:
	# Immutable ambient brightness and snow count even in the heavier boss wind.
	weather_stage = stage
	if stage == 25:
		direction = Vector3(0.92, -0.09, 0.29).normalized()
		initial_velocity_min = 0.62
		initial_velocity_max = 1.06
	elif stage == 30:
		direction = Vector3(-0.34, -0.15, 0.79).normalized()
		initial_velocity_min = 0.22
		initial_velocity_max = 0.49
	else:
		direction = Vector3(0.63, -0.12, -0.56).normalized()
		initial_velocity_min = 0.34
		initial_velocity_max = 0.72
