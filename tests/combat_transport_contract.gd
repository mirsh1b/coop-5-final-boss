extends SceneTree
## Exercises a lossy value-packet stream without changing ENet or the physics clock.
const Combat = preload("res://scripts/combat/combat_world.gd")
var host: Node3D
var guest: Node3D
var live: Array[String] = []
var peer: Array[String] = []
var bad: int = 0
var total: int = 0

func _initialize() -> void:
	call_deferred("_main")

func _main() -> void:
	var host_room := Node3D.new()
	var peer_room := Node3D.new()
	root.add_child(host_room)
	root.add_child(peer_room)
	host = Combat.new()
	guest = Combat.new()
	host_room.add_child(host)
	peer_room.add_child(guest)
	var slots: Dictionary = {0:{"boss":"vulkan"},1:{"boss":"mortis"}}
	host.setup(slots,true,0)
	guest.setup(slots,false,1)
	host.combat_event.connect(func(e: Dictionary) -> void: live.append(e.kind))
	guest.combat_event.connect(func(e: Dictionary) -> void: peer.append(e.kind))
	host.set_active(true)
	guest.set_active(true)
	var resting: Dictionary = host.snapshot()
	_receive(resting)
	await _tick(6)

	# A press starts at sample 2, but only the next cumulative value arrives.
	host.handle_input(0,_packet(1))
	host.handle_input(0,_packet(3,2))
	await _tick(40)
	_check(live.count("cast") == 1, "lost edge and counter jump consume one cast, not multiple")
	host.handle_input(0,_packet(4,2))
	host.handle_input(0,_packet(2,3))
	host.handle_input(0,_packet(4,9))
	await _tick(37)
	_check(live.count("cast") == 1, "repeated values and out-of-order snapshots do not repeat the action")

	var initial: Vector3 = host.boss_stats(0).pos
	host.handle_input(0,_packet(5,2,Vector2(NAN,0.0)))
	host.handle_input(0,_packet(2_000_000_001,3,Vector2.ONE))
	var h := _packet(6,2,Vector2(0,1))
	h.yaw = INF
	host.handle_input(0,h)
	await _tick(31)
	_check(host.boss_stats(0).pos == initial and live.count("cast") == 1, "invalid value inputs leave authoritative position and edges unchanged")
	for i: int in range(10):
		host.handle_input(0,_packet(7+i,2,Vector2(0,1)))
		await _tick(3)
	var moving: Dictionary = host.snapshot()
	_receive(moving)
	_receive(resting)
	_receive(moving)
	_check(Vector3(guest.boss_stats(0).pos).z > initial.z + 1.7 and int(guest.boss_stats(0).input_seq) == 16, "stale and duplicate world frames cannot roll a guest back")

	host.damage_player(0,float(host.boss_stats(0).max_hp)*2.0)
	host.players[1].body.global_position = Vector3(-1.0,0,5.4)
	host.players[1].pos = Vector3(-1.0,0,5.4)
	host.handle_input(1,_packet(1,0,Vector2.ZERO,1))
	await _tick(13)
	var progress: float = float(host.boss_stats(0).revive_progress)
	_check(progress > 0.01, "held F is not a press edge and starts a valid revive")
	await _tick(30)
	_check(is_zero_approx(float(host.boss_stats(0).revive_progress)), "if no packets refresh held F, the authority stops the channel")
	host.handle_input(1,_packet(2,0,Vector2.ZERO,1))
	await _tick(10)
	_check(float(host.boss_stats(0).revive_progress) > 0.01, "a fresh packet can restart interrupted hold")
	host.set_connected(1,false)
	host.set_active(false)
	var freeze: float = host.clock
	await _tick(23)
	_check(is_equal_approx(float(host.clock),freeze) and is_zero_approx(float(host.boss_stats(0).revive_progress)), "disconnect pauses time and ends the interrupted continuous hold")

	host.set_connected(1,true)
	host.set_active(true)
	var casts: int = live.count("cast")
	host.handle_input(1,_packet(1,811))
	await _tick(8)
	_check(live.count("cast") == casts, "returning seat restores new counter baseline without phantom casts")
	host.handle_input(1,_packet(2,812))
	await _tick(32)
	_check(live.count("cast") == casts+1, "fresh edge after admission still works")

	# Lose the ordinary FX history in one render burst; the important notice survives.
	var guest_before: int = peer.count("phase")
	host._emit("phase",1,Vector3.ZERO,{"radius":9.0,"phase":3,"element":"bone"})
	for i: int in range(91):
		host._emit("hit",1,Vector3(i%6,0,i%7),{"amount":13.0,"target":i,"element":"bone","critical":false})
	var frame: Dictionary = host.snapshot()
	var encoded: PackedByteArray = var_to_bytes(frame)
	_receive(frame)
	_receive(frame)
	_check(encoded.size()<40000 and frame.events.size()<=68,"saturated visual snapshot stays small and bounded")
	_check(peer.count("phase")==guest_before+1,"a phase cue survives impact bursts and never repeats on the guest")
	_check(peer.count("hit")<91,"disposable ambient impact backlog is intentionally bounded")
	await _resume_motion(slots)
	print("Combat transport values: %d/%d assertions, constrained drops/reorder/held/reconnect/FX saturation." % [total-bad,total])
	quit(1 if bad>0 else 0)

func _resume_motion(slots: Dictionary) -> void:
	host.setup(slots, true, 0)
	host.set_active(true)
	for n: int in 10:
		host.handle_input(0, {"seq": n + 1, "move": Vector2(0, 1), "yaw": 0.0, "held": 0})
		await _tick(2)
	_check(str(host.players[0].pose) == "run" and Vector3(host.players[0].horizontal).length() > 5.0, "ordinary grounded sprint before lost connection")
	host.set_active(false)
	var stopped: Vector3 = host.players[0].pos
	await _tick(18)
	host.set_active(true)
	await _tick(18)
	_check(stopped.distance_to(host.players[0].pos) < 0.025, "without a fresh key there is no stale step after countdown")
	# Unlike ordinary held movement, an accepted dash is a timed commitment.
	host.handle_input(0, {"seq": 20, "move": Vector2.ZERO, "yaw": 0.0, "held": 0, "dash": 1})
	await _tick(2)
	_check(float(host.players[0].dash_until) > host.clock, "accepted dash before hold")
	host.set_active(false)
	var mid_dash: Vector3 = host.players[0].pos
	var dash_clock: float = host.clock
	await _tick(12)
	_check(absf(float(host.clock) - dash_clock) < .001 and mid_dash.distance_to(host.players[0].pos) < .001, "committed dash waits in place")
	host.set_active(true)
	await _tick(5)
	_check(mid_dash.distance_to(host.players[0].pos) > 0.6, "committed dash, unlike a released key, completes its own movement")

func _receive(frame: Dictionary) -> void:
	guest.apply_snapshot(bytes_to_var(var_to_bytes(frame)))

func _packet(seq: int, primary: int = 0, move: Vector2 = Vector2.ZERO, held: int = 0) -> Dictionary:
	return {"seq":seq,"primary":primary,"move":move,"yaw":0.0,"pitch":0.0,"held":held}

func _tick(count: int) -> void:
	for i: int in range(count):
		await physics_frame

func _check(value: bool,label: String) -> void:
	total+=1
	if not value:
		bad+=1
		push_error(label)
