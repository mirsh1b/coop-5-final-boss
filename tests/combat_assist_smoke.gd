extends SceneTree
## Narrow gameplay regressions for ally movement and cross-element interaction.
const Combat = preload("res://scripts/combat/combat_world.gd")
class Target extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp: float = 500.0
	var max_hp: float = 500.0
	var status: String = ""
	func is_alive() -> bool:
		return hp > 0.0
	func receive_hit(power: float, _origin: Vector3, _force: float, seat: int, mark: String) -> bool:
		if hp <= 0.0:
			return false
		hp = maxf(0.0,hp-power)
		status = mark
		if hp<=0.0:
			killed.emit(self,seat)
		return true

var arena: Node3D
var battle: Node3D
var effects: Array[Dictionary] = []
var total: int = 0
var missing: int = 0

func _initialize() -> void:
	call_deferred("_inspect")

func _inspect() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	battle = Combat.new()
	arena.add_child(battle)
	battle.combat_event.connect(func(e: Dictionary) -> void: effects.append(e))
	_setup("gromm","glups")
	await _frames(3)
	battle.handle_input(0,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.2,"held":0,"e":1})
	await _frames(24)
	_check(Vector3(battle.boss_stats(1).pos).y<0.07, "the stone ally cannot move an unconsenting slime")
	_setup("gromm","glups")
	await _frames(3)
	battle.handle_input(1,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.2,"held":1})
	battle.handle_input(0,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.2,"held":0,"e":1})
	await _frames(22)
	var midair: Vector3 = battle.boss_stats(1).pos
	_check(midair.y>0.62 and midair.z>4.15,"the consenting slime actually flies forward")
	await _frames(84)
	_check(Vector3(battle.boss_stats(1).pos).y<0.07 and _seen("pulse"),"the assisted teammate lands with a physical splash")
	_setup("vulkan","zevron")
	var target: Target = _foe(Vector3(0,0,6))
	var nearby: Target = _foe(Vector3(2.0,0,6))
	battle._hit_enemy(target,0,Vector3(0,0,1),19.0,0.0,"burn","fire")
	battle._hit_enemy(target,1,Vector3(0,0,1),21.0,0.0,"shock","storm")
	await _frames(16)
	_check(nearby.hp<nearby.max_hp and _seen("pulse"),"two different players' fire and storm impacts actually ignite adjacent targets")
	nearby.queue_free()
	target.queue_free()
	_setup("vulkan","vulkan")
	var separate: Target = _foe(Vector3(0,0,6))
	var untouched: Target = _foe(Vector3(2.0,0,6))
	battle._hit_enemy(separate,0,Vector3(0,0,1),19.0,0.0,"burn","fire")
	battle._hit_enemy(separate,0,Vector3(0,0,1),21.0,0.0,"shock","storm")
	await _frames(16)
	_check(is_equal_approx(untouched.hp,untouched.max_hp) and not _seen("pulse"),"one seat cannot fake a cooperative elemental reaction")
	separate.queue_free()
	untouched.queue_free()
	_setup("glups","vulkan")
	var bath: Target = _foe(Vector3(0,0,7))
	var bath_mate: Target = _foe(Vector3(1.6,0,7))
	for point: Target in [bath,bath_mate]:
		battle._hit_enemy(point,0,Vector3.ZERO,22.0,0.0,"acid","acid")
		battle._hit_enemy(point,1,Vector3.ZERO,22.0,0.0,"burn","fire")
	await _frames(20)
	var first_pulse: float = bath.hp
	await _frames(74)
	var pools: int = effects.filter(func(e: Dictionary) -> bool:return e.kind=="field").size()
	_check(pools==1 and bath.hp<first_pulse and bath.status=="acid",
		"acid-fire creates one capped pool with lasting damage across pulses, not two each time both hit")
	bath.queue_free()
	bath_mate.queue_free()
	_setup("gromm","zevron")
	var quake: Target = _foe(Vector3(0,0,7))
	var edge: Target = _foe(Vector3(5.2,0,7))
	battle._hit_enemy(quake,0,Vector3.ZERO,20.0,0.0,"stun","stone")
	battle._hit_enemy(quake,1,Vector3.ZERO,20.0,0.0,"shock","storm")
	await _frames(12)
	_check(is_equal_approx(edge.hp,edge.max_hp),"first electrical ring does not hit the wider outer formation")
	await _frames(14)
	_check(edge.hp<edge.max_hp and edge.status=="shock", "second electrical ring reaches farther in the world")
	var before: float = battle.boss_stats(0).stats.damage
	_check(battle.record_periodic_damage(0, 4.75, Vector3.ONE, "fire", 22) and not battle.record_periodic_damage(0, -1.0, Vector3.ONE),
		"only accepted positive host damage can contribute to periodic scoreboard")
	var FX_event: Dictionary = effects.back()
	_check(is_equal_approx(float(battle.boss_stats(0).stats.damage) - before, 4.75) and FX_event.periodic and FX_event.target==22,
		"host damage ledger and a quiet attributed impact receive the exact same periodic delta")
	print("Combat assist: %d/%d (friendly action consent + actual elemental overlap)." % [total-missing,total])
	quit(1 if missing>0 else 0)

func _setup(first: String, second: String) -> void:
	battle.setup({0:{"boss":first},1:{"boss":second}},true,0)
	battle.set_active(true)
	effects.clear()
	var mate: Dictionary = battle.players[1]
	mate.body.global_position = Vector3(0.4,0,2)
	mate.pos = mate.body.global_position

func _foe(at: Vector3) -> Target:
	var mob := Target.new()
	arena.add_child(mob)
	mob.global_position = at
	mob.add_to_group("combat_enemy")
	return mob

func _seen(event: String) -> bool:
	return effects.any(func(e: Dictionary) -> bool:return e.kind == event)

func _frames(number: int) -> void:
	for _frame: int in range(number):
		await physics_frame

func _check(condition: bool, detail: String) -> void:
	total += 1
	if not condition:
		missing += 1
		push_error(detail)
