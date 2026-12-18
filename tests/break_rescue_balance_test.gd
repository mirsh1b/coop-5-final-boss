extends SceneTree
## Production health, held-input, wipe, form and snapshot paths. No save/network side-effects.
const Combat = preload("res://scripts/combat/combat_world.gd")
const ROSTER := {0:{"boss":"vulkan"}, 1:{"boss":"mortis"}}
const EXPECTED := {1:.46, 2:.46, 3:.31, 4:.25}
var host: Node3D
var guest: Node3D
var errors: Array[String] = []
var checks := 0
var events: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(66, .8, 66)
	collider.shape = box
	floor_body.add_child(collider)
	arena.add_child(floor_body)
	floor_body.position.y = -.4
	host = Combat.new()
	arena.add_child(host)
	var other := Node3D.new()
	root.add_child(other)
	guest = Combat.new()
	other.add_child(guest)
	host.combat_event.connect(func(e: Dictionary) -> void: events.append(str(e.kind)))
	for tier: int in [1,2,3,4]:
		for fallen: int in [0,1]:
			var helper := 1 - fallen
			await _setup()
			var max_hp: float = host.boss_stats(fallen).max_hp
			var helper_hp: float = host.boss_stats(helper).max_hp
			_check(host.damage_player(fallen, max_hp) and bool(host.boss_stats(fallen).down), "actual down")
			_check(host.damage_player(helper, helper_hp * .25), "standing boss wounded")
			events.clear()
			guest.apply_snapshot(bytes_to_var(var_to_bytes(host.snapshot())))
			guest.settle_break(tier)
			_check(bool(guest.boss_stats(fallen).down), "guest cannot author recovery")
			host.set_active(false)
			host.settle_break(tier)
			var recovered: Dictionary = host.boss_stats(fallen)
			var tag := "tier %d, seat %d" % [tier, fallen]
			_check(not bool(recovered.down) and is_equal_approx(recovered.hp / max_hp, float(EXPECTED[tier])), tag+": unattended fraction")
			_check(is_equal_approx(float(host.boss_stats(helper).hp) / helper_hp, .90), tag+": standing +15% unchanged")
			_check(int(recovered.phase) == 2 and not bool(recovered.invulnerable) and not events.has("phase"), tag+": current form, no free attack/immunity")
			_check(not events.has("revive") and int(host.boss_stats(helper).stats.revives)==0, tag+": no rescue credit")
			_check(events.count("heal") == (2 if tier <= 2 else 1), tag+": missed veteran rescue receives no heal")
			guest.apply_snapshot(bytes_to_var(var_to_bytes(host.snapshot())))
			_check(is_equal_approx(guest.boss_stats(fallen).hp / max_hp, float(EXPECTED[tier])), tag+": same guest health from host packet")
			await _setup()
			_check(host.damage_player(fallen, max_hp), tag+": active rescue control")
			for frame: int in range(244):
				if frame % 4 == 0:
					host.handle_input(helper, {"seq":frame+1,"move":Vector2.ZERO,"yaw":0.0,"pitch":0.0,"held":1})
				if frame == 228:
					_check(bool(host.boss_stats(fallen).down) and float(host.boss_stats(fallen).revive_progress) > .85, tag+": not revived early")
				await physics_frame
			_check(is_equal_approx(host.boss_stats(fallen).hp / max_hp, .38) and events.has("revive"), tag+": 4s F returns 38% during combat")
			_check(int(host.boss_stats(helper).stats.revives) == 1 and bool(host.boss_stats(fallen).invulnerable), tag+": helper credit and rescue safety window")
			host.set_active(false)
			host.settle_break(tier)
			_check(is_equal_approx(host.boss_stats(fallen).hp / max_hp, .53), tag+": saved boss earns the standing heal")
		await _setup()
		for seat: int in [0,1]: host.damage_player(seat, float(host.boss_stats(seat).max_hp))
		host.settle_break(tier)
		_check(bool(host.wipe) and host.boss_stats(0).down and host.boss_stats(1).down, "tier %d true double-down never auto-resolves" % tier)
	if not errors.is_empty():
		for reason: String in errors: push_error(reason)
	else:
		print("Rescue balance PASS: %d checks; both seats, four tiers: field F 38%% in 4s, next break 53%%; unattended 46/46/31/25%%; no guest earnings, free phase, or double-down recovery" % checks)
	quit(0 if errors.is_empty() else 1)

func _setup() -> void:
	host.setup(ROSTER, true, 0)
	guest.setup(ROSTER, false, 1)
	host.set_active(true)
	host.set_input_enabled(false)
	for seat: int in [0,1]:
		var p: Dictionary = host.players[seat]
		p.body.global_position = Vector3(-2 if seat==0 else 2, 0, 0)
		p.pos = p.body.global_position
	for _i: int in range(3): await physics_frame
	events.clear()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: errors.append(message)
