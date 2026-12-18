extends SceneTree
## Real paid-order drafts, original CombatWorld bodies, input edges, collision,
## two different outcomes on matched targets. No player profile is touched here.
const Combat = preload("res://scripts/combat/combat_world.gd")
const Duo = preload("res://scripts/combat/duo_stances.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const WARD := "ember_ledger.wing_ward"
const GIFT := "bone_registry.slime_gift"
const Profiles = {WARD:["drakar","q","draft.ember_ledger"],GIFT:["glups","special","draft.bone_registry"]}

class Dummy extends Node3D:
	signal killed(enemy: Node3D, killer_id: int)
	var hp := 600.0
	var max_hp := 600.0
	var blows := 0
	func is_alive() -> bool: return hp > 0.0
	func receive_hit(amount: float, _from: Vector3, _knock: float, seat: int, _effect: String) -> bool:
		if hp <= 0.0: return false
		hp = maxf(0.0,hp-amount)
		blows += 1
		if hp <= 0.0: killed.emit(self,seat)
		return true

var checks := 0
var failures: Array[String] = []
var arena: Node3D
var world: Variant
var events: Array[Dictionary] = []
var builds := {}
var seq := [0,0]

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: failures.append(why)

func _initialize() -> void: _run.call_deferred()

func _box(size: Vector3, where: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	arena.add_child(body)
	body.position = where
	return body

func _dummy(pos: Vector3, hp := 600.0) -> Dummy:
	var d := Dummy.new()
	arena.add_child(d)
	d.position = pos
	d.hp = hp
	d.add_to_group("combat_enemy")
	return d

func _steps(count: int) -> void:
	for _i: int in range(count): await physics_frame

func _warp(seat: int, pos: Vector3) -> void:
	world.players[seat].body.global_position = pos
	world.players[seat].pos = pos

func _setup(hero: String, separation: float) -> void:
	world.setup({0:{"boss":hero},1:{"boss":"mortis"}}, true,0)
	world.configure_seed(173)
	world.set_active(true)
	_warp(0,Vector3.ZERO)
	_warp(1,Vector3(separation,0,0))
	seq = [1,1]
	for seat: int in [0,1]:
		world.handle_input(seat,{"seq":1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":0})
	events.clear()
	await _steps(4)

func _action(slot: String) -> void:
	seq[0] += 1
	var packet := {"seq":seq[0],"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":0}
	packet[slot] = seq[0]
	world.handle_input(0,packet)

func _event(kind: String) -> bool:
	return events.any(func(e: Dictionary) -> bool: return e.get("kind") == kind)

func _equipped(id: String) -> Build:
	var row: Array = Profiles[id]
	var selected := Build.new(str(row[0]))
	for run_seed: int in range(220):
		var dealer := Draft.new()
		var locked := Draft.new()
		dealer.configure(run_seed,"duo-%d" % run_seed)
		locked.configure(run_seed,"locked-%d" % run_seed)
		var without := locked.open_offer(0, 2, selected)
		check(not without.cards.any(func(c: Dictionary) -> bool: return c.id == id), "locked pack never enters the pool")
		var with_pack := dealer.open_offer(0, 2, selected, [str(row[2])])
		var cards: Array = with_pack.cards.filter(func(c: Dictionary) -> bool: return c.id == id)
		if cards.is_empty(): continue
		check(with_pack.cards.size() == 3 and selected.snapshot().picks == 0 and selected.snapshot().variants.is_empty(), "the deck offers a choice, not a free power")
		var offer: Dictionary = cards[0]
		check(offer.ability_change.slot == row[1] and str(offer.ability_change.base_cooldown.display).contains("→"), "correct traded action and cooldown shown")
		check(dealer.choose(0,str(with_pack.offer_id),id,selected).ok and not dealer.choose(0,str(with_pack.offer_id),id,selected).ok, "one accepted choice")
		check(selected.snapshot().picks == 1 and selected.snapshot().variants.size() == 1, "paid exactly one private pick")
		return selected
	check(false,"no legal dealer seed for " + id)
	return selected

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	_box(Vector3(74,.8,74),Vector3(0,-.4,0))
	world = Combat.new()
	arena.add_child(world)
	world.combat_event.connect(func(e: Dictionary) -> void: events.append(e))
	for id: String in Profiles: builds[id] = _equipped(id)
	check(is_equal_approx(Duo.transfer_amount(400,400,200,600),80.0), "per-cast donor cap is 20 percent")
	check(is_equal_approx(Duo.transfer_amount(400,400,10,200),36.0), "per-cast receiver cap is 18 percent")
	check(is_equal_approx(Duo.transfer_amount(166,400,1,400),6.0), "exact donor floor")
	check(is_equal_approx(Duo.transfer_amount(400,400,397.5,400),2.5), "missing HP is never overfilled")
	check(Duo.transfer_amount(150,400,300,400) == 0.0 and Duo.transfer_amount(NAN,400,300,400) == 0.0 and Duo.transfer_amount(400,400,0,400) == 0.0, "invalid/fallen/reserve states transfer nothing")

	await _setup("drakar",12)
	var near_me := _dummy(Vector3(0,0,2.7))
	var near_ally := _dummy(Vector3(12,0,1.9))
	_action("q")
	await _steps(50)
	check(near_me.blows > 0 and near_ally.blows == 0, "original tail protects the caster but not the separated partner")
	near_me.queue_free(); near_ally.queue_free()
	await _steps(2)
	await _setup("drakar",12)
	world.set_player_build(0,builds[WARD].snapshot())
	near_me = _dummy(Vector3(0,0,2.7))
	near_ally = _dummy(Vector3(12,0,1.9))
	check(world.damage_player(1,5000) and world.players[1].down, "physical damage downs the teammate")
	_action("q")
	await _steps(84)
	check(near_ally.blows >= 2 and near_me.blows == 0 and _event("field"), "alternate covers downed partner's patch twice and forfeits personal sweep")
	check(world.players[1].down and is_zero_approx(float(world.players[1].revive_progress)) and not _event("revive"), "ward does not perform F or create rescue credit")
	near_me.queue_free(); near_ally.queue_free()
	await _steps(2)

	await _setup("glups",6)
	var prey := _dummy(Vector3(0,0,3.8),32)
	world.damage_player(0,60)
	var before_eat := float(world.players[0].hp)
	_action("special")
	await _steps(38)
	check(not prey.is_alive() and float(world.players[0].hp) > before_eat and float(world.players[0].growth) > 0.0, "original bite really finishes close prey and grows its owner")
	prey.queue_free()
	await _steps(2)
	await _setup("glups",6)
	world.set_player_build(0,builds[GIFT].snapshot())
	prey = _dummy(Vector3(0,0,3.8),32)
	_action("special")
	await _steps(5)
	check(not _event("cast") and float(world.players[0].cooldowns.get("special",0)) == 0.0 and world.snapshot().players[0].get("stance_hint",{}).get("reason") == "full", "full teammate yields a displayed reason without spending cooldown")
	world.damage_player(1,100)
	var donor := float(world.players[0].hp)
	var target := float(world.players[1].hp)
	var amount := Duo.transfer_amount(donor,float(world.players[0].max_hp),target,float(world.players[1].max_hp))
	_action("special")
	await _steps(38)
	check(amount > 25.0 and is_equal_approx(donor-float(world.players[0].hp),amount) and is_equal_approx(float(world.players[1].hp)-target,amount), "actual right click redistributes a material exact amount; no new team HP")
	check(prey.is_alive() and prey.blows == 0 and float(world.players[0].growth) == 0.0 and _event("beam"), "alternate gives up execute, self-heal and growth")
	check(not _event("heal") and not _event("revive") and float(world.players[0].stats.healing) == 0.0 and float(world.players[1].stats.healing) == 0.0, "health trade cannot farm healing or revives")
	prey.queue_free()
	await _steps(2)
	await _setup("glups",6)
	world.set_player_build(0,builds[GIFT].snapshot())
	world.damage_player(1,100)
	var wall := _box(Vector3(.8,5,7),Vector3(3,2.5,0))
	await _steps(4)
	check(not world._cast(0,"special") and world.snapshot().players[0].stance_hint.reason == "cover", "physical solid blocks support across cover")
	wall.queue_free()
	await _steps(3)
	var hp_before := float(world.players[0].hp)
	var ally_before := float(world.players[1].hp)
	check(world._cast(0,"special"), "valid target begins a real windup")
	_warp(1,Vector3(16,0,0))
	await _steps(25)
	check(is_equal_approx(float(world.players[0].hp),hp_before) and is_equal_approx(float(world.players[1].hp),ally_before) and is_zero_approx(float(world.players[0].cooldowns.special)) and world.snapshot().players[0].stance_hint.reason == "range", "range lost during windup: no payment, no long cooldown")
	# A windup losing its target refunds CD, but cannot be cancelled into another
	# cast during the original 0.68s animation. Start the next input after that
	# ordinary action lock, just as a real separate button press would arrive.
	await _steps(30)
	_warp(1,Vector3(6,0,0))
	check(world.damage_player(1,5000) and world.players[1].down, "a real hit downs the receiver before the new press")
	check(not world._cast(0,"special") and world.snapshot().players[0].stance_hint.reason == "down" and world.players[1].down and is_zero_approx(float(world.players[1].revive_progress)) and not _event("revive"), "this is not a free revive")
	if failures.is_empty():
		print("DUO STANCES PASS: %d checks; paid-choice Q protects the partner not self; paid-choice RMB conserves HP, loses execute/growth, cannot buy a revive or heal credit; cover/range/windup validated." % checks)
	else:
		for why: String in failures: push_error(why)
	quit(0 if failures.is_empty() else 1)
