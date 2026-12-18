extends SceneTree
## The wire is an opt-in world-timed cue. Test real mesh list/timeline without
## asking a renderer to run or relying on a color comparison.
const Fx = preload("res://scripts/combat/combat_fx.gd")
var errors: Array[String]=[]
var checked:=0
func check(ok: bool,why: String) -> void:
	checked+=1
	if not ok: errors.append(why)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var fx:=Fx.new(); root.add_child(fx)
	check(is_equal_approx(Fx._wire_lifetime(.96,.72),.24) and Fx._wire_lifetime(.96,1.0)==0.0,"late/stale snapshot cannot replay a full line")
	check(Fx._wire_lifetime(INF,0)==0 and Fx._wire_lifetime(.8,NAN)==0 and Fx._wire_lifetime(9,0)==1.0,"malformed or exaggerated cue duration bounded")
	fx._beam(Vector3.ZERO,Vector3.RIGHT*6,Color.WHITE,.2)
	check(fx.items.size()==1 and is_equal_approx(float(fx.items[0].life),.21) and not fx.items[0].world_timed,"default combat beams retain old budget/clock")
	fx._beam(Vector3.ZERO,Vector3.RIGHT*6,Color.CYAN,.24,.8,true)
	var first: Node3D=fx.items.back().node
	fx._beam(Vector3.ZERO,Vector3.RIGHT*6,Color.CYAN,.24,.95,true)
	check(fx.items.size()==2 and not first.visible and first.is_queued_for_deletion(),"a replayed/newer line replaces only the preceding tether")
	var line: Dictionary=fx.items.back();check(line.world_timed and line.wire_preview,"only the real armed preview is world timed")
	fx.set_timeline(false,true); var before:=float(line.age); fx._process(.15)
	check(is_equal_approx(float(line.age),before),"held connection freezes the line's true remaining time")
	fx.set_timeline(true,true); fx._process(.10)
	check(is_equal_approx(float(line.age),before+.10),"normal timeline resumes without a reset")
	fx.set_timeline(false,false)
	check(fx.items.filter(func(x: Dictionary)->bool:return x.get("wire_preview",false)).is_empty(),"true wave transition/cancel leaves no old wire")
	fx.clear(); fx.queue_free()
	if errors.is_empty():print("DUET RELIC FEEDBACK PASS: %d native checks, one live visual line, ordinary 0.21s beam unchanged, snapshot age, hold/resume and true transition."%checked)
	else:
		for msg: String in errors:push_error(msg)
	quit(0 if errors.is_empty() else 1)
