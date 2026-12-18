extends SceneTree
## Exercises the actual cosmetic event receiver and viewport/screen basis.
const FX = preload("res://scripts/combat/combat_fx.gd")
const Mark = preload("res://scripts/combat/impact_bearing.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failures += 1

func _run() -> void:
	var fx := FX.new()
	root.add_child(fx)
	var at := Vector3(3.0, 0.2, 5.0)
	var hit := {"kind":"player_hit","seat":0,"position":at,"end":at+Vector3.RIGHT*5.0,"amount":12.5}
	fx._notice_player_impact(hit, 1, 0.0)
	fx._notice_player_impact(hit, 0, Mark.LIFETIME)
	var wrong := hit.duplicate()
	wrong.kind = "hit"
	fx._notice_player_impact(wrong, 0, 0.0)
	wrong.kind = "player_hit"
	wrong.end = Vector3.INF
	fx._notice_player_impact(wrong, 0, 0.0)
	_check(fx._impact_bearing == null, "team hits, stale hits, outgoing hits and missing origins allocate no overlay")
	fx.reduced_motion = true
	fx.damage_numbers = false
	fx._notice_player_impact(hit, 0, 0.10)
	var cue: Mark = fx._impact_bearing
	_check(cue != null and cue.visible and cue.is_processing() and cue.still, "actual eligible hit remains visible with numbers off and reduced motion")
	_check(cue.mouse_filter == Control.MOUSE_FILTER_IGNORE and cue.focus_mode == Control.FOCUS_NONE,
		"receipt never blocks aim, pointer, keyboard focus or menus")
	_check(cue.marks.size()==1 and is_equal_approx(cue.marks[0].left, Mark.LIFETIME-0.10),
		"receipt consumes existing packet age rather than restarting a full lifetime")
	for i in 16:
		var theta := TAU*float(i)/16.0
		# The horizontal camera axes can rotate while the hit remains on screen.
		var camera_right := Vector3(cos(theta),0,sin(theta))
		var right := Vector2(camera_right.x, camera_right.z)
		var ahead := Vector2(right.y,-right.x)
		_check(Mark.screen_direction(ahead,camera_right).is_equal_approx(Vector2.UP)
			and Mark.screen_direction(-ahead,camera_right).is_equal_approx(Vector2.DOWN)
			and Mark.screen_direction(right,camera_right).is_equal_approx(Vector2.RIGHT)
			and Mark.screen_direction(-right,camera_right).is_equal_approx(Vector2.LEFT),
			"four cardinal impact sides at camera yaw %d" % i)
	_check(Mark.marker_radius(Vector2(680,440))>=54 and Mark.marker_radius(Vector2(3840,2160))<=100,
		"marks stay outside the reticle without filling the screen at 440p or 4K")
	for _i in 80:
		cue.notice(at, at+Vector3(10,0,.2), 0.03)
	_check(cue.marks.size()==1 and cue.marks[0].bearing.x>0.99, "same-direction hits coalesce")
	cue.notice(at,at+Vector3.UP*8.0,0.0)
	_check(cue.marks.size()==2 and cue.marks[1].bearing==Vector2.ZERO, "centered area impact does not invent an attacker")
	cue.notice(at,at+Vector3.FORWARD*7.0,0.01)
	cue.notice(at,at+Vector3.LEFT*7.0,0.45)
	_check(cue.marks.size()==Mark.LIMIT and Vector2(cue.marks[0].bearing).x>0.99,
		"late weak mark cannot erase a newer side")
	for i in 48:
		cue.notice(at,at + Vector3.RIGHT.rotated(Vector3.UP, float(i)*1.21) * 8.0,0.0)
	_check(cue.marks.size()==Mark.LIMIT, "multi-directional crossfire stays bounded")
	cue.advance_marks(0.7)
	_check(not cue.visible and not cue.is_processing() and cue.marks.is_empty(), "receipts self-retire and stop processing")
	fx._notice_player_impact(hit,0,0)
	_check(fx._impact_bearing == cue and cue.visible, "next eligible event reuses the control")
	fx._number(at, 12.0, Color("#ffb19a"), false, -9, false, true)
	fx._number(at, 3.0, Color("#ffb19a"), false, -9, false, true)
	fx._number(at, 9.0, Color("#fff7dc"), false, 12)
	fx._number(at, 4.0, Color("#9beccd"), false, -11, true)
	_check(fx.items[0].node.text=="−15" and fx.items[1].node.text=="9" and fx.items[2].node.text=="+4",
		"received, dealt and healing numbers remain unambiguous including merges")
	fx.clear()
	_check(not cue.visible and cue.marks.is_empty() and not cue.is_processing(), "rematch clear cannot carry old damage bearings")
	fx.free()
	print("Local hit bearing: %d/%d; recipient-only, bounded mark, camera orientation, packet age, signed costs." % [checks-failures,checks])
	quit(1 if failures else 0)
