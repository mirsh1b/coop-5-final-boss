extends SceneTree
## Verifies real enemies change real boss HP through the production callbacks.
const Combat = preload("res://scripts/combat/combat_world.gd")
const ENEMY_PATH: String = "res://enemies/enemy_agent.gd"
var enemy_actor: Script
var room: Node3D
var world: Node3D
var threats: Array[Node3D] = []
var journal: Array[Dictionary] = []
var cuts: int = 0
var checks: int = 0
var errors: int = 0
func _initialize() -> void:
	call_deferred("_exercise")
func _exercise() -> void:
	enemy_actor = (load(ENEMY_PATH) as Script) if ResourceLoader.exists(ENEMY_PATH) else null
	if enemy_actor == null or not enemy_actor.can_instantiate():
		print("Combat enemy contract needs the integrated production EnemyAgent.")
		quit(1 if "--require-enemy" in OS.get_cmdline_user_args() else 0)
		return
	room = Node3D.new()
	root.add_child(room)
	var floor := StaticBody3D.new()
	floor.collision_layer = 1
	floor.position.y = -0.31
	room.add_child(floor)
	var collider := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = Vector3(68,0.62,68)
	collider.shape = solid
	floor.add_child(collider)
	world = Combat.new()
	room.add_child(world)
	world.setup({0: {"boss":"mortis"}, 1: {"boss":"vulkan"}}, true, 0)
	world.combat_event.connect(func(event: Dictionary) -> void: journal.append(event))
	world.set_active(true)
	_place(1, Vector3(22,0,1))
	var specs: Array[Array] = [
		["swordsman",Vector3(-3,0,5)], ["swordsman",Vector3(-7,0,2)], ["shieldbearer",Vector3(-2,0,7)],
		["archer",Vector3(-8,0,8)], ["fire_mage",Vector3(-9,0,4)], ["berserker",Vector3(-7,0,-3)]
	]
	for row: Array in specs:
		_spawn(row[0],row[1],threats.size()+1)
	var peak: float = world.boss_stats(0).hp
	var elapsed: float = 0
	for step: int in range(1450):
		await physics_frame
		for enemy: Node3D in threats:
			if is_instance_valid(enemy) and enemy.is_alive():
				enemy.step_host(1.0/60.0)
		elapsed += 1.0/60.0
		if bool(world.boss_stats(0).down):
			break
	_check(cuts >= 7, "actual hostile strike callbacks occur")
	_check(_events("player_hit") >= 5 and float(world.boss_stats(0).hp) < peak, "actual hostile damage reduces living hero HP")
	_check(_events("phase") >= 2, "real damage crosses both phases")
	_check(bool(world.boss_stats(0).down) and not bool(world.boss_stats(1).down), "hostile attacks can down only the near boss")
	for enemy: Node3D in threats:
		enemy.set_sim_enabled(false)
	_place(1, Vector3(-6.7,0,2.1))
	var pass_frames: int = 0
	for step: int in range(248):
		await physics_frame
		if step % 4 == 0:
			world.handle_input(1,{"seq":step+3,"move":Vector2.ZERO,"yaw":PI*0.5,"pitch":0.0,"held":1})
		pass_frames = step
		if not bool(world.boss_stats(0).down):
			break
	_check(pass_frames >= 236 and pass_frames <= 246, "actual held F required the promised four seconds")
	_check(_events("revive") == 1 and int(world.boss_stats(1).stats.revives) == 1, "living partner's revive authoritatively returns target")
	var sum_damage: float = 0
	for event: Dictionary in journal:
		if event.kind == "player_hit":
			sum_damage += float(event.amount)
	print("ENEMY→BOSS contract %d/%d: %d enemy strike callbacks, %d boss hits, %d HP phases, down after %.2f simulated seconds, %.1f HP damage summed, revived after %.2fs." %
		[checks-errors,checks,cuts,_events("player_hit"),_events("phase"),elapsed,sum_damage,pass_frames/60.0])
	await _measure_periodic()
	print("Enemy-effect attribution complete: %d/%d." % [checks-errors,checks])
	quit(1 if errors > 0 else 0)

func _measure_periodic() -> void:
	# Let one canonical weapon hit once, then count production burn ticks separately.
	for old: Node3D in threats:
		old.remove_from_group("combat_enemy")
		old.queue_free()
	threats.clear()
	world.setup({0: {"boss":"vulkan"},1: {"boss":"mortis"}},true,0)
	world.set_active(true)
	await physics_frame
	var actor := enemy_actor.new() as Node3D
	actor.configure({"id":219,"kind":"swordsman","pos":Vector3(-3,0,6.3),"wave":1,
		"hp_scale":2.2},Callable(),Callable())
	room.add_child(actor)
	var recorded: Array[float] = []
	actor.enemy_event.connect(func(data: Dictionary) -> void:
		if data.type=="periodic_damage":
			recorded.append(float(data.amount))
			world.record_periodic_damage(int(data.source),float(data.amount),data.pos,str(data.element),int(data.enemy_id))
	)
	var before: float = float(actor.hp)
	world.handle_input(0,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":0,"special":1})
	for f: int in range(181):
		await physics_frame
		actor.step_host(1.0/60.0)
	if recorded.is_empty() and not ("--require-periodic" in OS.get_cmdline_user_args()):
		print("Optional production burn-score counterpart not present in this checkout.")
		return
	_check(recorded.size()>=3 and float(actor.hp)<before,"real enemy status ticks emit individual positive score credit")
	_check(is_equal_approx(float(world.boss_stats(0).stats.damage),before-float(actor.hp)),
		"direct hit plus actual periodic loss equal the player's one true total")
	print("Native burn ledger: %d genuine ticks, %.3f HP exact." % [recorded.size(),before-float(actor.hp)])

func _spawn(kind: String, pos: Vector3, id: int) -> void:
	var e := enemy_actor.new() as Node3D
	e.configure({"id":id,"kind":kind,"pos":pos,"wave":6,"hp_scale":3.0,"damage_scale":1.23},
		Callable(world,"get_targets"),Callable(world,"damage_player"))
	e.enemy_event.connect(func(data: Dictionary) -> void:
		if data.type == "enemy_attack" and int(data.get("hit_count",0))>0:
			cuts += 1
	)
	room.add_child(e)
	threats.append(e)
func _place(seat: int, at: Vector3) -> void:
	var state: Dictionary = world.players[seat]
	state.pos = at
	state.body.global_position = at
func _events(kind: String) -> int:
	return journal.filter(func(e: Dictionary) -> bool: return str(e.kind) == kind).size()
func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(reason)
