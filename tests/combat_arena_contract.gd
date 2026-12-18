extends SceneTree
## Same boss controllers, physical cover, camera and terrain-changing ability on each arena.
const Combat = preload("res://scripts/combat/combat_world.gd")
class Practice extends Node3D:
	var hp: float = 300.0
	var max_hp: float = 300.0
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(amount: float, _pos: Vector3, _power: float, _seat: int, _status: String) -> bool:
		hp = maxf(0,hp-amount)
		return true

var world: Node3D
var seq: Array[int] = [0,0]
var pressed: Array[Dictionary] = [{},{}]
var total: int = 0
var missed: int = 0
var seen: Array[String] = []

func _initialize() -> void:
	call_deferred("_exercise")

func _exercise() -> void:
	for path: String in ["res://arena/stronghold.tscn","res://arena/frostkeep.tscn","res://arena/sun_palace.tscn","res://arena/sky_terrace.tscn","res://arena/astral_borough.tscn"]:
		if not ResourceLoader.exists(path,"PackedScene"):
			_check(not ("--require-maps" in OS.get_cmdline_user_args()),"required arena missing: "+path)
			continue
		var package := load(path) as PackedScene
		var room := Node3D.new()
		root.add_child(room)
		var court := package.instantiate() as Node3D
		room.add_child(court)
		world = Combat.new()
		room.add_child(world)
		world.setup({0:{"boss":"gromm"},1:{"boss":"mortis"}},true,0)
		world.set_active(true)
		seq = [0,0]
		pressed = [{},{}]
		var map_id: String = court.arena_id()
		seen.append(map_id)
		_check(Vector3(world.boss_stats(0).pos).is_equal_approx(court.player_spawn(0)) and
			Vector3(world.boss_stats(1).pos).is_equal_approx(court.player_spawn(1)),map_id+": exact safe native spawn positions")
		var cover: Node3D = court.get_node("Breakables/Prop1")
		var spot: Vector3 = cover.global_position
		var launch: Vector3 = spot + Vector3(0,0,-4.4)
		var distant: Practice = Practice.new()
		room.add_child(distant)
		distant.add_to_group("combat_enemy")
		distant.global_position = spot + Vector3(0,0,3.2)
		_move_to(0,launch)
		_move_to(1,launch + Vector3(0,0,-0.4))
		await _frames(4)
		_send(1,"primary")
		await _frames(52)
		_check(is_equal_approx(distant.hp,distant.max_hp),map_id+": traveling spirit does not cross real intact cover")
		for n: int in range(21):
			_send(0,"",Vector2(0,1))
			await _frames(3)
		_send(0)
		await _frames(25)
		var blocked: Vector3 = world.boss_stats(0).pos
		_check(blocked.z > launch.z+1.0 and blocked.z < spot.z-0.92,map_id+": moving real capsule stops at the prop")
		world.camera_yaw = PI
		world.camera_pitch = 0.0
		await _frames(15)
		var close: float = absf(world.camera.global_position.z - blocked.z)
		_check(close<3.5,map_id+": independent camera pulls in before the solid column")
		var initial_prop_hp: float = float(cover.get("hp"))
		_send(0,"ultimate")
		await _frames(48)
		_check(float(cover.get("hp")) < initial_prop_hp and not bool(cover.get("broken")),
			map_id+": actual cast damages a real shatterable prop without fake deletion")
		_send(0,"q")
		await _frames(43)
		_check(bool(cover.get("broken")) and court.is_clear_ground(spot) and court.broken_prop_ids().has(1),
			map_id+": second real attack clears collision and records the changed arena state")
		_send(1,"primary")
		await _frames(54)
		_check(distant.hp < distant.max_hp,map_id+": the same ranged attack now passes through the open route")
		_move_to(0,launch)
		for n: int in range(22):
			_send(0,"",Vector2(0,1))
			await _frames(3)
		_check(float(world.boss_stats(0).pos.z) > spot.z+0.8,map_id+": movement actually uses the new opening")
		world.set_active(false)
		room.queue_free()
		await _frames(3)
	print("Combat × arenas: %d/%d with real arenas %s." % [total-missed,total,seen])
	quit(1 if missed>0 else 0)

func _move_to(seat: int, at: Vector3) -> void:
	var p: Dictionary = world.players[seat]
	p.body.global_position = at
	p.body.velocity = Vector3.ZERO
	p.horizontal = Vector3.ZERO
	p.pos = at

func _send(seat: int, action: String = "", move: Vector2 = Vector2.ZERO) -> void:
	seq[seat] += 1
	if not action.is_empty():
		pressed[seat][action] = int(pressed[seat].get(action,0))+1
	var sample: Dictionary = {"seq":seq[seat],"move":move,"yaw":0.0,"pitch":0.0,"held":0}
	sample.merge(pressed[seat])
	world.handle_input(seat,sample)

func _frames(n: int) -> void:
	for i: int in range(n):
		await physics_frame

func _check(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		missed += 1
		push_error(label)
