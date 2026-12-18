extends RefCounted
## Presentation only. Contact coordinates and gait speeds are from the baked Blender clips.
const TIMINGS := {
	"twins": [1.066667, 1.972, 4.879],
	"banner": [0.900, 1.818, 3.796],
	"engineer": [1.133333, 1.600, 3.678],
	"swordsman": [0.633, 1.685, 4.254],
	"shieldbearer": [0.767, 1.799, 3.498],
	"archer": [0.900, 1.628, 3.973],
	"captain": [1.100, 1.978, 4.161],
	"king": [1.433, 2.330, 4.118],
	"archmage": [1.233333, 1.897, 3.602],
	"paladin": [1.266667, 2.098, 4.070],
	"golem": [1.133333, 1.813, 2.881],
	"frost_mage": [1.100, 1.769, 3.474],
	"fire_mage": [1.133333, 1.769, 3.550],
	"healer": [1.066667, 1.712, 3.602],
}
var _player: AnimationPlayer
var _timing: Array
var _attack: StringName
var _active: StringName = &""
var _speed := 0.0
var _follow := 0.0
var _fall_time := 0.0
var _frozen := false


func configure(player: AnimationPlayer, kind: String) -> void:
	_player = player
	_timing = TIMINGS.get(kind, [0.91, 1.8, 3.9])
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.speed_scale = 1.0
	for clip: StringName in [&"idle", &"walk", &"run"]:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for clip: StringName in [&"death", &"hurt", &"cast", &"attack_1", &"kneel"]:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_NONE
	_attack = &"cast" if kind in ["archer", "archmage", "paladin", "king", "fire_mage", "frost_mage", "healer", "banner", "engineer", "twins"] else &"attack_1"
	if not _player.has_animation(_attack):
		_attack = &"attack_1" if _attack == &"cast" else &"cast"


func _play(clip: StringName, blend: float) -> bool:
	if not _player.has_animation(clip):
		return false
	if _active == clip:
		return true
	_player.play(clip, blend)
	_player.advance(0.0)
	_active = clip
	return true


func pose(delta: float, measured_speed: float, windup: float, winding: bool, hurt: float, kneeling: bool, dead: bool, released: bool = false) -> void:
	var dt: float = clampf(delta, 0, 0.15)
	_speed = lerpf(_speed, clampf(measured_speed, 0, 9.0), 1.0 - exp(-13.5 * dt))
	if dead or kneeling:
		# A twin can recover from a kneel, but a true defeat commits the
		# pair. Never leave a frozen kneel in place when its death arrives.
		var drop: StringName = &"kneel" if kneeling and not dead and _player.has_animation(&"kneel") else &"death"
		if _active != drop:
			_fall_time = 0.0
			_frozen = false
		if _play(drop, 0.10):
			_follow = 0
			if not _frozen:
				var animation := _player.get_animation(drop)
				var settle := 0.46 if drop == &"kneel" else 0.64
				_fall_time = minf(settle, _fall_time + dt)
				_player.advance(dt)
				_player.seek(minf(animation.length - 0.001, animation.length * _fall_time / settle), true)
				if _fall_time >= settle:
					_frozen = true
					_player.pause()
			return
	_fall_time = 0.0
	_frozen = false

	if winding and _play(_attack, 0.055):
		var animation := _player.get_animation(_attack)
		var contact: float = minf(float(_timing[0]), animation.length - 0.004)
		# Advance the cross-fade but sample the action at authoritative progress.
		# A stun keeps that progress fixed instead of letting the hand finish the hit.
		_player.advance(minf(dt, maxf(0.0, animation.length - _player.current_animation_position - 0.002)))
		_player.seek(clampf(windup, 0, 1) * contact, true)
		_follow = 0.0
		return
	if released and _play(_attack, 0.0):
		# A physics step may cross the end from (say) 88% rather than
		# sampling exactly 100%. Land on the authored contact either way.
		var clip := _player.get_animation(_attack)
		var contact := minf(float(_timing[0]), clip.length - 0.004)
		_player.seek(contact, true)
		_follow = minf(0.27, maxf(0.0, clip.length - contact - 0.004))
		return
	if _follow > 0 and _active == _attack and hurt < 0.16:
		_follow = maxf(0, _follow - dt)
		_player.advance(dt)
		return
	_follow = 0
	if hurt > 0.08 and _play(&"hurt", 0.065):
		_player.advance(dt * 1.54)
		return

	var walk: float = float(_timing[1])
	var run: float = float(_timing[2])
	var pace: float = lerpf(walk, run, 0.37 if _active == &"run" else 0.54)
	var gait: StringName = &"idle"
	if _speed > 0.29:
		gait = &"run" if _speed > pace and _player.has_animation(&"run") else &"walk"
		if not _player.has_animation(gait):
			gait = &"run" if _player.has_animation(&"run") else &"idle"
	var phase: float = 0.0
	var gait_changed: bool = _active != gait and _active in [&"walk", &"run"] and gait in [&"walk", &"run"]
	if gait_changed:
		phase = fmod(_player.current_animation_position / maxf(0.001, _player.current_animation_length), 1.0)
	if _play(gait, 0.10):
		if gait_changed:
			_player.seek(phase * _player.get_animation(gait).length, true)
		var nominal: float = run if gait == &"run" else walk
		_player.advance(dt * (1.0 if gait == &"idle" else clampf(_speed / nominal, 0.35, 1.75)))
