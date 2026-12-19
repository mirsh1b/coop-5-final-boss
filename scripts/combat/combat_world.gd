extends Node3D
## Deterministic, host-owned two-seat combat. Guests send intent and render snapshots.

signal input_sample(input: Dictionary)
signal partner_view_changed(watching: bool)
signal combat_event(event: Dictionary)
signal all_players_down
signal enemy_defeated(enemy: Node3D, killer_id: int)

const Avatar = preload("res://scripts/combat/boss_avatar.gd")
const FX = preload("res://scripts/combat/combat_fx.gd")
const Recovery = preload("res://scripts/combat/recovery_rules.gd")
const CameraClearance = preload("res://scripts/combat/camera_clearance.gd")
const DuoStances = preload("res://scripts/combat/duo_stances.gd")
const Devour = preload("res://scripts/combat/devour_rules.gd")
const Kits = preload("res://scripts/combat/combat_kits.gd")
const Synergy = preload("res://scripts/combat/combat_synergy.gd")
const SummonArt = preload("res://scripts/combat/summon_visual.gd")
const CATALOG_PATH: String = "res://scripts/progression/boss_catalog.gd"
const RELIC_PATH: String = "res://scripts/progression/battle_relics.gd"
const ACTIONS: Array[String] = ["primary", "special", "q", "e", "ultimate", "dash", "jump", "pair"]
const ARENA_RADIUS: float = 31.3
const INPUT_TIMEOUT: float = 0.38
const INVULNERABILITY: float = 2.0
const REVIVE_SECONDS: float = 4.0
const PAIR_SECONDS: float = 3.0
const EVENT_HISTORY: int = 46
const MAX_HERO_MINIONS: int = 22
const MAX_STRUCTURE_MINIONS: int = 6
const MAX_MINIONS: int = MAX_HERO_MINIONS + MAX_STRUCTURE_MINIONS
const MAJOR_EVENTS: Array[String] = ["phase", "pair_arm", "pair_combo", "down", "revive", "summon", "field", "meteor_visual", "legend_down"]
const SKILL_BUFFER: float = 0.17
const GUEST_LEAD_CAP: float = 0.67
const DEFAULT_SPAWNS := [Vector3(-3, 0, 2), Vector3(3, 0, 2)]
var players: Dictionary = {}
var authoritative: bool = true
var _solo_practice := false
var enabled: bool = false
var input_enabled: bool = true
var my_seat: int = 0
var clock: float = 0.0
var wave: int = 1
var difficulty_tier: int = 2
var destruction: float = 0.0
var pair_armed: int = -1
var pair_deadline: float = 0.0
var last_killer: int = -1
var last_kill_at: float = -100.0
var wipe: bool = false
var camera: Camera3D
var effects: Node3D
var camera_yaw: float = 0.0
var camera_pitch: float = 0.27
var camera_zoom: float = 12.8
var camera_sensitivity: float = 0.00275
var camera_initialized: bool = false
var _camera_anchor := Vector3.ZERO # final collision-safe eye, with shake removed
var _camera_guard := CameraClearance.new()
# Separate orbit: looking around a living partner never turns the fallen boss's
# action aim, changes their zoom or sends camera ownership to the other seat.
var _partner_view := false
var _partner_orbit := Vector3.ZERO # yaw, pitch, distance
var _aid_gate: int = Recovery.Aid.NONE
var sample_time: float = 0.0
var sample_seq: int = 0
var sample_counters: Dictionary = {}
var rune: RandomNumberGenerator = RandomNumberGenerator.new()
var schedule: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var minions: Array[Dictionary] = []
var minion_views: Dictionary = {}
var corpses: Array[Vector3] = []
var event_history: Array[Dictionary] = []
var major_events: Array[Dictionary] = []
var event_serial: int = 0
var guest_event_serial: int = -1
var snapshot_serial: int = 0
var received_snapshot: int = -1
var shot_serial: int = 0
var summon_serial: int = 0
var known_enemies: Dictionary = {}
var corpse_ids: Dictionary = {}
var reaction_ready: Dictionary = {}
var enemy_step_cache: Array[Node3D] = []
var enemy_cache_frame: bool = false
var enemy_cache_filled: bool = false
var catalog: Script
var battle_relics: RefCounted
var in_tree: bool = false

func set_local_regalia(style: String) -> void:
	var private_rig: Variant = (players.get(my_seat, {}) as Dictionary).get("rig")
	if is_instance_valid(private_rig):
		private_rig.call("set_local_regalia", style)

func _ready() -> void:
	in_tree = true
	_register_controls()
	if ResourceLoader.exists(CATALOG_PATH):
		catalog = load(CATALOG_PATH) as Script
	if ResourceLoader.exists(RELIC_PATH):
		var recipe_script := load(RELIC_PATH) as Script
		if recipe_script != null:
			battle_relics = recipe_script.new() as RefCounted

func setup(roster: Dictionary, authority: bool, local_seat: int, selected_difficulty: int = 2, solo := false) -> void:
	_reset()
	difficulty_tier = clampi(selected_difficulty, 1, 4)
	authoritative = authority
	_solo_practice = solo
	my_seat = 0 if solo else clampi(local_seat, 0, 1)
	if catalog == null and ResourceLoader.exists(CATALOG_PATH):
		catalog = load(CATALOG_PATH) as Script
	effects = FX.new()
	effects.name = "CombatEffects"
	add_child(effects)
	for seat: int in range(1 if solo else 2):
		var spec: Dictionary = roster.get(seat, roster.get(str(seat), {}))
		var id: String = str(spec.get("boss", spec.get("hero", "vulkan" if seat == 0 else "mortis"))).to_lower()
		if not Kits.HEROES.has(id):
			id = "vulkan" if seat == 0 else "mortis"
		var actor := _character(id)
		var body := CharacterBody3D.new()
		body.name = "Seat%d" % seat
		body.collision_layer = 2 if authoritative else 0
		body.collision_mask = 1 if authoritative else 0
		body.floor_snap_length = 0.43
		body.floor_max_angle = deg_to_rad(47.0)
		var shape := CapsuleShape3D.new()
		shape.radius = float(actor.get("physical_radius", 0.9))
		shape.height = maxf(2.7, float(actor.get("height", 4.7)) * 0.68)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		collision.position.y = shape.height * 0.5 + 0.025
		add_child(body)
		body.global_position = DEFAULT_SPAWNS[seat]
		var rig := Avatar.new()
		body.add_child(rig)
		rig.configure(id, actor)
		var hp: float = float(actor.get("max_hp", 300.0))
		var counters: Dictionary = {}
		for action: String in ACTIONS:
			counters[action] = 0
		players[seat] = {"body": body, "rig": rig, "avatar_shape": shape, "collision": collision,
			"base": actor, "boss": id, "nickname": str(spec.get("nickname", spec.get("nick", "Босс %d" % (seat + 1)))),
			"hp": hp, "max_hp": hp, "phase": 1, "phase_bits": 0, "scale": 1.0, "evolution": 0, "awakened": false,
			"connected": bool(spec.get("connected", true)), "pos": body.global_position, "yaw": 0.0, "pitch": 0.0,
			"down": false, "pose": "idle", "pose_until": 0.0, "pose_token": 0, "pose_clock": 0.0, "pose_duration": 0.0, "pose_impact": -1.0,
			"hurt_until": 0.0, "inv_until": 0.0,
			"revive_progress": 0.0, "reviving": false, "revive_charges_used": 0, "build": {},
			"cooldowns": {}, "lengths": {}, "stats": {"damage": 0.0, "kills": 0, "healing": 0.0, "revives": 0, "downs": 0},
			"counters": counters, "input_seq": -1, "input_at": -100.0, "move": Vector2.ZERO, "held": 0,
			"buffer": {}, "combo_index": 0, "combo_until": 0.0, "horizontal": Vector3.ZERO, "speed": 0.0,
			"dash": Vector3.ZERO, "dash_until": 0.0, "was_dashing": false, "flight_until": 0.0, "landing": {},
			"armor_charge": 0.0, "slow_until": 0.0, "giant_until": 0.0, "growth": 0.0, "growth_hp": 0.0, "relic_hp": 0.0, "blows": 0,
			"visual_pos": body.global_position, "visual_yaw": 0.0, "motion_serial": 0, "seen_motion": -1, "steps": {}, "last_step": -128.0}
	camera = Camera3D.new()
	camera.name = "LocalBossCamera"
	camera.near = 0.20
	camera.far = 260.0
	camera.fov = 65.0
	add_child(camera)
	camera.current = true
	camera_initialized = false
	_update_camera(0.0)

func _reset() -> void:
	enabled = false
	_end_partner_view()
	_aid_gate = Recovery.Aid.NONE
	if battle_relics != null:
		battle_relics.reset()
	for p: Dictionary in players.values():
		var body: CharacterBody3D = p.body
		if is_instance_valid(body):
			remove_child(body)
			body.queue_free()
	players.clear()
	if is_instance_valid(camera):
		remove_child(camera)
		camera.queue_free()
	if is_instance_valid(effects):
		remove_child(effects)
		effects.queue_free()
	for n: Node3D in minion_views.values():
		if is_instance_valid(n):
			n.queue_free()
	minion_views.clear()
	clock = 0.0
	wave = 1
	destruction = 0.0
	pair_armed = -1
	pair_deadline = 0.0
	last_killer = -1
	last_kill_at = -100.0
	wipe = false
	schedule.clear()
	projectiles.clear()
	minions.clear()
	corpses.clear()
	known_enemies.clear()
	corpse_ids.clear()
	reaction_ready.clear()
	enemy_step_cache.clear()
	enemy_cache_frame = false
	enemy_cache_filled = false
	event_history.clear()
	major_events.clear()
	event_serial = 0
	guest_event_serial = -1
	snapshot_serial = 0
	received_snapshot = -1
	shot_serial = 0
	summon_serial = 0
	sample_time = 0.0
	sample_seq = 0
	camera_yaw = 0.0
	camera_pitch = 0.27
	for action: String in ACTIONS:
		sample_counters[action] = 0

func configure_seed(seed_value: int) -> void:
	rune.seed = seed_value + 467

func discard_timed_visuals() -> void:
	if is_instance_valid(effects):
		effects.set_timeline(false, false)

func set_active(active: bool, same_wave: bool = true) -> void:
	if is_instance_valid(effects) and (not active or not enabled):
		effects.set_timeline(active, same_wave)
	if enabled == active:
		return
	enabled = active
	if not enabled:
		if battle_relics != null: battle_relics.interrupt_duets()
		_end_partner_view()
		_clear_intentions()
		_set_mouse(false)
		# A reconnect freezes world timers rather than spending one player's casts.
		# Actual intermissions explicitly clear outstanding attacks in settle_break().
		for p: Dictionary in players.values():
			p.speed = 0.0
			if p.pose in ["run", "walk"]:
				# No stale walk may carry a player into danger after a long hold.
				# An already-committed airborne move or dash still has its clock.
				var body: CharacterBody3D = p.body
				if float(p.dash_until) <= clock and float(p.flight_until) <= clock and (body.is_on_floor() or body.global_position.y <= 0.08):
					p.horizontal = Vector3.ZERO
					body.velocity.x = 0.0
					body.velocity.z = 0.0
				p.pose = "idle"
	else:
		_set_mouse(input_enabled)

func set_input_enabled(active: bool) -> void:
	if input_enabled == active:
		return
	input_enabled = active
	if not active:
		_clear_intentions(true)
	_set_mouse(active and enabled)

func set_connected(seat: int, connected: bool) -> void:
	if not players.has(seat):
		return
	var p: Dictionary = players[seat]
	if bool(p.connected) == connected:
		return
	p.connected = connected
	p.move = Vector2.ZERO
	p.held = 0
	p.input_seq = -1
	p.input_at = -100.0
	p.baseline = true
	p.buffer = {}
	for key: String in ACTIONS:
		p.counters[key] = 0
	if not connected:
		_end_partner_view()
		_aid_gate = Recovery.Aid.NONE
		pair_armed = -1
		for player: Dictionary in players.values():
			player.reviving = false
			player.revive_progress = 0.0

func set_player_build(seat: int, build: Dictionary) -> void:
	if not authoritative or not players.has(seat):
		return
	var p: Dictionary = players[seat]
	var ratio: float = float(p.hp) / maxf(1.0, float(p.max_hp))
	var earlier_cooldown: float = _mod(p, "cooldown")
	p.build = build.duplicate(true)
	_rescale_cooldowns(p, _mod(p, "cooldown") / earlier_cooldown)
	p.evolution = clampi(int(build.get("evolution", 0)), 0, 2)
	p.awakened = bool(build.get("awakened", false))
	p.max_hp = _p_max_health(p)
	p.hp = float(p.max_hp) * ratio
	_update_scale(p)
	if battle_relics != null:
		battle_relics.set_build(seat, build)

func set_wave(index: int) -> void:
	if not authoritative:
		return
	if index != wave:
		wave = maxi(1, index)
		for p: Dictionary in players.values():
			p.phase_bits = 0

func begin_wave(index: int) -> void:
	set_wave(index)

func get_targets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for seat: int in range(2):
		if not players.has(seat):
			continue
		var p: Dictionary = players[seat]
		var facing: float = float(p.yaw)
		result.append({"id": seat, "position": p.pos, "yaw": facing,
			"forward": Vector3(sin(facing), 0.0, cos(facing)), "alive": not bool(p.down) and bool(p.connected),
			"hp": p.hp, "max_hp": p.max_hp, "phase": p.phase, "revive_progress": p.revive_progress,
			"connected": p.connected, "down": p.down})
	return result

func boss_stats(seat: int) -> Dictionary:
	if not players.has(seat):
		return {}
	return _export_player(players[seat])

func handle_input(seat: int, data: Dictionary) -> void:
	if not authoritative or not players.has(seat):
		return
	var p: Dictionary = players[seat]
	if not bool(p.connected):
		return
	var seq: Variant = data.get("seq", -1)
	if typeof(seq) != TYPE_INT or int(seq) < 0 or int(seq) > 2_000_000_000 or int(seq) <= int(p.input_seq):
		return
	var move: Variant = data.get("move", Vector2.ZERO)
	var yaw: Variant = data.get("yaw", p.yaw)
	var pitch: Variant = data.get("pitch", 0.0)
	var held: Variant = data.get("held", 0)
	if typeof(move) != TYPE_VECTOR2 or not Vector2(move).is_finite() or Vector2(move).length() > 1.04:
		return
	if not _finite_number(yaw) or not _finite_number(pitch) or typeof(held) != TYPE_INT:
		return
	p.input_seq = int(seq)
	p.input_at = clock
	p.move = Vector2(move).limit_length(1.0) if enabled else Vector2.ZERO
	p.aim_yaw = wrapf(float(yaw), -PI, PI)
	p.pitch = clampf(float(pitch), -1.13, 1.13)
	p.held = int(held) & 7 if enabled else 0
	var counters: Dictionary = p.counters
	for action: String in ACTIONS:
		var next: Variant = data.get(action, counters[action])
		if typeof(next) != TYPE_INT or int(next) <= int(counters[action]) or int(next) > 2_000_000_000:
			continue
		# Reliable intent over an unreliable packet stream: consuming one edge
		# does not allow accumulated packets or a forged counter to burst cast.
		counters[action] = int(next)
		if enabled and not bool(p.down) and not bool(p.get("baseline", false)):
			p.buffer[action] = clock + (0.30 if action == "ultimate" else (0.23 if action in ["e","q","special"] else SKILL_BUFFER))
	p.baseline = false

func damage_player(seat: int, amount: float, origin: Vector3 = Vector3.ZERO, kind: String = "hit") -> bool:
	if not authoritative or not enabled or not players.has(seat) or not is_finite(amount) or amount <= 0.0:
		return false
	var p: Dictionary = players[seat]
	if bool(p.down) or not bool(p.connected) or float(p.inv_until) > clock:
		return false
	var absorption: float = clampf(float(p.build.get("armor", 0.0)) + float(p.armor_charge), 0.0, 0.72)
	var applied: float = minf(float(p.hp), maxf(0.4, amount * (1.0 - absorption)))
	p.hp = maxf(0.0, float(p.hp) - applied)
	p.hurt_until = clock + 0.28
	if p.pose in ["idle", "walk", "run", "jump", "hurt"]:
		_force_pose(p, "hurt", 0.25)
	if str(p.boss) == "gromm":
		p.armor_charge = minf(0.36, float(p.armor_charge) + 0.022)
	if kind in ["slow", "ice", "frost", "root", "lance"]:
		p.slow_until = maxf(float(p.slow_until), clock + 1.6)
	_emit("player_hit", seat, p.pos, {"amount": applied, "element": "neutral", "end": origin})
	if float(p.hp) <= 0.0:
		if int(p.build.get("revive_charges", 0)) > int(p.revive_charges_used):
			p.revive_charges_used += 1
			p.hp = float(p.max_hp) * 0.32
			p.inv_until = clock + INVULNERABILITY
			_force_pose(p, "revive", 0.70)
			_emit("revive", seat, p.pos, {"radius": 5.0, "element": p.base.get("element", "neutral"), "auto": true})
			_refresh_phase(seat, false)
			return true
		p.down = true
		p.stats.downs += 1
		p.reviving = false
		p.revive_progress = 0.0
		p.move = Vector2.ZERO
		p.held = 0
		p.buffer = {}
		p.dash_until = 0.0
		p.flight_until = 0.0
		p.landing = {}
		p.horizontal = Vector3.ZERO
		pair_armed = -1
		_force_pose(p, "death", 9999999.0)
		_emit("down", seat, p.pos)
		if not wipe and ((_solo_practice and seat == 0) or (players.size() == 2 and bool(players[0].down) and bool(players[1].down))):
			wipe = true
			all_players_down.emit()
		return true
	_refresh_phase(seat, true)
	return true

func heal_player(seat: int, amount: float) -> float:
	if not authoritative or not players.has(seat) or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var p: Dictionary = players[seat]
	if bool(p.down):
		return 0.0
	var before: float = p.hp
	p.hp = minf(float(p.max_hp), before + amount)
	var recovered: float = float(p.hp) - before
	p.stats.healing += recovered
	if recovered > 0.05:
		_emit("heal", seat, p.pos, {"amount": recovered, "element": p.base.get("element", "neutral")})
	_refresh_phase(seat, false)
	return recovered

func on_enemy_killed(enemy: Node3D, killer_id: int) -> void:
	if not authoritative or not is_instance_valid(enemy):
		return
	var unique: int = enemy.get_instance_id()
	if corpse_ids.has(unique):
		return
	corpse_ids[unique] = clock
	if corpse_ids.size() > 175:
		corpse_ids.erase(corpse_ids.keys()[0])
	var location: Vector3 = enemy.global_position
	var burning: bool = false
	var burn_owner: int = -1
	var reason: String = ""
	if known_enemies.has(unique):
		var last: Dictionary = known_enemies[unique]
		burning = float(last.get("burn_until", -1.0)) >= clock
		burn_owner = int(last.get("burn_owner", -1))
		var direct: Variant = last.get("active_context", null)
		reason = str(direct) if direct is String else str(last.get("burn_context", ""))
		known_enemies.erase(unique)
	corpses.append(location)
	if corpses.size() > 28:
		corpses.pop_front()
	if players.has(killer_id):
		var p: Dictionary = players[killer_id]
		p.stats.kills += 1
		var joint: bool = last_killer >= 0 and killer_id != last_killer and clock - last_kill_at < 3.0
		destruction = minf(1.0, destruction + (0.105 if joint else 0.063))
		last_killer = killer_id
		last_kill_at = clock
		_emit("kill", killer_id, location, {"element": p.base.get("element", "neutral"), "joint": joint})
		if str(p.boss) == "mortis" and int(p.stats.kills) % 10 == 0:
			_spawn_minion(killer_id, location, "skeleton", 24.0, 17.0, 1.0)
		if str(p.boss) == "drakar" and float(p.growth) < 26.0:
			p.growth += 1.0
			p.growth_hp += 4.0
			p.max_hp = _p_max_health(p)
			p.hp = minf(float(p.max_hp), float(p.hp) + 4.0)
			_update_scale(p)
		if reason.is_empty() and bool(p.build.get("death_burst", false)):
			_relic_burst(0.09, killer_id, location, 4.0, 20.0 * _mod(p, "damage"), "burn", "fire", 5.3, "innate")
		if battle_relics != null:
			battle_relics.on_kill(self, killer_id, location, reason)
	if burning and reason.is_empty() and players.has(burn_owner) and String(players[burn_owner].boss) == "vulkan":
		_relic_burst(0.09, burn_owner, location, 4.0, 20.0 * _mod(players[burn_owner], "damage"), "burn", "fire", 5.3, "innate")
	var notable: Variant = enemy.get("legend")
	if typeof(notable) == TYPE_BOOL and bool(notable):
		_emit("legend_down", killer_id, location, {"radius": 8.9, "element": "pair"})
	enemy_defeated.emit(enemy, killer_id)

func _physics_process(delta: float) -> void:
	if players.is_empty():
		return
	if enabled:
		_sample_intent(delta)
	if authoritative and enabled:
		_step(delta)
	_render_bosses(delta)
	_render_rescue()
	_update_camera(delta)
	_paint_minions(delta)

func _step(delta: float) -> void:
	enemy_cache_frame = true
	enemy_cache_filled = false
	clock += delta
	for seat: int in range(2):
		if players.has(seat):
			_step_player(seat, delta)
	_update_revives(delta)
	if pair_armed >= 0 and clock >= pair_deadline:
		pair_armed = -1
	if battle_relics != null:
		battle_relics.step(self, delta)
	_process_schedule()
	_process_projectiles(delta)
	_process_minions(delta)
	enemy_cache_frame = false
	enemy_cache_filled = false
	enemy_step_cache.clear()

func _step_player(seat: int, delta: float) -> void:
	var p: Dictionary = players[seat]
	for slot: String in Kits.SLOTS:
		p.cooldowns[slot] = maxf(0.0, float(p.cooldowns.get(slot, 0.0)) - delta)
	_update_scale(p)
	var stale: bool = clock - float(p.input_at) > INPUT_TIMEOUT or not bool(p.connected)
	if stale:
		p.held = 0
		p.move = Vector2.ZERO
	var body: CharacterBody3D = p.body
	var on_ground: bool = body.is_on_floor() or body.global_position.y <= 0.07
	var movement: Vector2 = p.move
	if not bool(p.down) and bool(p.connected):
		if clock >= float(p.dash_until):
			var target_yaw: float = float(p.get("aim_yaw", p.yaw))
			var busy: bool = clock < float(p.pose_until) and str(p.pose) in ["attack_1", "attack_2", "attack_3", "special", "cast", "ultimate", "transform"]
			if bool(p.reviving) and players.has(1 - seat):
				var mate: Vector3 = players[1 - seat].pos
				var to_partner: Vector3 = mate - Vector3(p.pos)
				target_yaw = atan2(to_partner.x, to_partner.z)
			elif busy:
				target_yaw = float(p.yaw)
			elif movement.length_squared() > 0.032:
				target_yaw = atan2(movement.x, movement.y)
			p.yaw = lerp_angle(float(p.yaw), target_yaw, 1.0 - exp(-19.0 * delta))
		var actions: Dictionary = p.buffer
		if float(actions.get("pair", -1.0)) >= clock:
			_request_pair(seat)
			actions.erase("pair")
		if float(actions.get("jump", -1.0)) >= clock and on_ground and not bool(p.reviving):
			body.velocity.y = 8.7
			_force_pose(p, "jump", 0.45)
			actions.erase("jump")
		if not bool(p.reviving):
			for slot: String in ["dash", "ultimate", "q", "e", "special", "primary"]:
				var queued: bool = float(actions.get(slot, -1.0)) >= clock
				if (queued or (slot == "primary" and (int(p.held) & 2) != 0)) and _cast(seat, slot):
					actions.erase(slot)
					break
		for key: Variant in actions.keys():
			if float(actions[key]) < clock:
				actions.erase(key)
	else:
		movement = Vector2.ZERO
	var fly: bool = float(p.flight_until) > clock
	var dash: bool = float(p.dash_until) > clock
	var pace: float = float(p.base.get("move_speed", 8.0)) * _mod(p, "move")
	var run_floor: float = pace * 0.68
	p.pace = pace
	if (int(p.held) & 4) != 0:
		pace *= 0.48
	if float(p.slow_until) > clock:
		pace *= 0.61
	if bool(p.reviving):
		pace *= 0.12
	elif p.pose in ["attack_1", "attack_2", "attack_3", "special", "cast", "ultimate", "transform"] and float(p.pose_until) > clock:
		pace *= 0.58 if p.pose != "transform" else 0.36
	var wanted := Vector3(movement.x, 0.0, movement.y) * pace
	var horizontal: Vector3 = p.horizontal
	if not dash and bool(p.was_dashing):
		# A burst of acceleration is not a new permanent running speed.
		horizontal = wanted + (horizontal - wanted).limit_length(1.65)
	p.was_dashing = dash
	horizontal = horizontal.move_toward(wanted, delta * (46.0 if movement.length_squared() > 0.01 else 58.0))
	if dash:
		horizontal = p.dash
	if bool(p.down):
		horizontal = Vector3.ZERO
	p.horizontal = horizontal
	body.velocity.x = horizontal.x
	body.velocity.z = horizontal.z
	if fly and not bool(p.down):
		body.velocity.y = lerpf(body.velocity.y, clampf(3.2 - body.global_position.y, -2.5, 4.6), minf(1.0, 6.0 * delta))
	elif not on_ground or body.velocity.y > 0.0:
		body.velocity.y -= 23.5 * delta
	else:
		body.velocity.y = -0.5
	var before: Vector3 = body.global_position
	body.move_and_slide()
	var pos: Vector3 = body.global_position
	var xz := Vector2(pos.x, pos.z)
	if xz.length() > ARENA_RADIUS:
		xz = xz.limit_length(ARENA_RADIUS)
		pos.x = xz.x
		pos.z = xz.y
	if pos.y < 0.0:
		pos.y = 0.0
		body.velocity.y = 0.0
	body.global_position = pos
	p.pos = pos
	p.speed = _flat(pos - before).length() / maxf(0.001, delta)
	if not on_ground and (body.is_on_floor() or pos.y <= 0.07) and body.velocity.y <= 0.08:
		var landing: Dictionary = p.landing
		if not landing.is_empty():
			var power: Dictionary = landing
			p.landing = {}
			_burst(seat, pos, float(power.radius), float(power.damage), str(power.status), float(power.knockback), str(power.element))
		if not bool(p.down):
			_force_pose(p, "land", 0.27)
			if landing.is_empty():
				_emit("land", seat, pos, {"radius": 1.30 * float(p.scale), "element": p.base.get("element", "neutral")})
	if bool(p.down):
		p.pose = "death"
	elif bool(p.reviving):
		p.pose = "revive"
	elif clock >= float(p.pose_until):
		if float(p.hurt_until) > clock:
			p.pose = "hurt"
		elif not (body.is_on_floor() or pos.y <= 0.08):
			p.pose = "jump"
		elif float(p.speed) > run_floor:
			p.pose = "run"
		elif float(p.speed) > 0.35:
			p.pose = "walk"
		else:
			p.pose = "idle"

func _request_pair(seat: int) -> void:
	if not _can_pair():
		return
	if pair_armed == seat and pair_deadline > clock:
		return
	if pair_armed >= 0 and pair_deadline > clock:
		destruction = 0.0
		pair_armed = -1
		_pair_ultimate(seat)
	else:
		pair_armed = seat
		pair_deadline = clock + PAIR_SECONDS
		_emit("pair_arm", seat, players[seat].pos, {"window": PAIR_SECONDS, "element": "pair"})

func _can_pair() -> bool:
	return destruction >= 0.999 and players.size() == 2 and bool(players[0].connected) and bool(players[1].connected) and not bool(players[0].down) and not bool(players[1].down)

func _pair_ultimate(seat: int) -> void:
	var first: Dictionary = players[0]
	var second: Dictionary = players[1]
	var recipe: Dictionary = Synergy.recipe(first.boss, second.boss)
	var strength: float = 67.0 * sqrt(_mod(first, "damage") * _mod(second, "damage"))
	var radius_mod: float = sqrt(_mod(first, "radius") * _mod(second, "radius"))
	for p: Dictionary in players.values():
		p.inv_until = maxf(float(p.inv_until), clock + 0.92)
		_force_pose(p, "ultimate", 0.72, 0.28)
	var p0: Vector3 = first.pos
	var p1: Vector3 = second.pos
	var center: Vector3 = _ground(p0.lerp(p1, 0.5))
	var origin: Vector3 = _ground(players[seat].pos)
	var facing: float = float(players[seat].yaw)
	var forward := Vector3(sin(facing), 0.0, cos(facing))
	var aside := Vector3(forward.z, 0.0, -forward.x)
	var element: String = recipe.element
	var status: String = recipe.status
	var start_radius: float = minf(20.0, 12.0 * radius_mod)
	_emit("pair_combo", seat, center, {"radius": start_radius, "element": element, "label": recipe.label, "pattern": recipe.pattern,
		"first": first.boss, "second": second.boss})
	_pair_burst(0.26, seat, origin, 8.6 * radius_mod, strength * 0.85, "stun", "pair", 12.0)
	match str(recipe.pattern):
		"forge_bones":
			var necro: int = _seat_of("mortis")
			_pair_burst(0.61, necro, p0 if necro == 0 else p1, 11.3 * radius_mod, strength * 0.93, "mark", "bone", 7.0)
			_pair_burst(1.04, 1 - necro, p1 if necro == 0 else p0, 12.2 * radius_mod, strength * 1.17, "burn", "fire", 10.0)
			_summon_circle(necro, center, "flame_skeleton", 5, 17.0, strength * 0.50)
		"fissure":
			for row: int in range(5):
				var tile: Vector3 = _bounded(origin + forward * (2.0 + row * 3.7))
				_emit("warning", seat, tile, {"radius": 5.7 * radius_mod, "element": element, "duration": 0.29 + row * 0.12})
				_pair_burst(0.39 + row * 0.15, seat, tile, 5.7 * radius_mod, strength * (0.83 + 0.065 * row), status, element, 12.0 + row)
		"plasma":
			for lane: int in range(4):
				var arm: Vector3 = forward.rotated(Vector3.UP, lane * PI * 0.5)
				_pair_shot(0.40 + lane * 0.085, seat, center + arm * -4.0, arm, 23.0, strength * 0.66, element, status, 1.65 * radius_mod)
			_pair_burst(0.96, seat, center, 9.1 * radius_mod, strength * 1.13, "burn", "fire", 8.0)
		"twin_meteors":
			for index: int in range(6):
				var local: Vector3 = forward * (3.2 + (index / 2) * 3.1) + aside * (3.5 if index % 2 else -3.5)
				var at: Vector3 = _bounded(center + local)
				_pair_meteor(0.50 + index * 0.22, index % 2, at, 7.0 * radius_mod, strength * 0.86, element)
		"boiling_pool":
			for pulse: int in range(5):
				var at: Vector3 = p0.lerp(p1, 0.2 + float(pulse % 2) * 0.60)
				_pair_burst(0.50 + pulse * 0.52, pulse % 2, at, 9.2 * radius_mod, strength * 0.62,
					"burn" if pulse % 2 else "acid", "fire" if pulse % 2 else "acid", 5.6)
		"citadel":
			var necro: int = _seat_of("mortis")
			_spawn_minion(necro, center, "titan", 24.0, strength * 0.84, 7.2 * radius_mod)
			for boss: Dictionary in players.values():
				boss.inv_until = maxf(float(boss.inv_until), clock + 2.6)
			_pair_burst(0.65, 1 - necro, origin, 13.0 * radius_mod, strength * 1.44, "stun", "stone", 18.0)
			_summon_circle(necro, center, "elite_skeleton", 3, 19.0, strength * 0.47)
		"necropolis":
			var necro: int = _seat_of("mortis")
			_summon_circle(necro, center, "storm_wisp", 5, 18.0, strength * 0.54)
			for index: int in range(3):
				_queue(0.5 + index * 0.43, {"op": "chain", "seat": 1 - necro, "position": center + aside * (index - 1) * 4.0,
					"direction": forward, "range": 18.5, "spacing": 10.0 * radius_mod, "damage": strength * 1.17,
					"status": "shock", "knockback": 7.0, "element": element, "count": 7})
		"fire_legion":
			var necro: int = _seat_of("mortis")
			_summon_circle(necro, _ground(players[1 - necro].pos), "flame_skeleton", 8, 22.0, strength * 0.56)
			for index: int in range(3):
				_pair_shot(0.42 + index * 0.12, 1 - necro, origin, forward.rotated(Vector3.UP, float(index - 1) * 0.23), 24.0,
					strength * 0.88, element, status, 2.1 * radius_mod)
		"crypt":
			var necro: int = _seat_of("mortis")
			_summon_circle(necro, center, "raised", 4, 17.0, strength * 0.49)
			_summon_circle(1 - necro, center, "slime", 4, 17.0, strength * 0.48)
			for index: int in range(4):
				_pair_burst(0.52 + index * 0.50, index % 2, center, (8.0 + index * 1.1) * radius_mod,
					strength * 0.58, "acid", "acid", 3.2)
		"thunderquake":
			for index: int in range(4):
				_pair_burst(0.39 + index * 0.27, index % 2, center, (6.5 + index * 2.1) * radius_mod,
					strength * (0.72 + index * 0.12), "stun" if index % 2 == 0 else "shock", "stone" if index % 2 == 0 else "storm", 10.0 + index)
		"landslide":
			for index: int in range(5):
				var at: Vector3 = _bounded(center + aside * (index - 2) * 4.2 + forward * (3.0 + index * 1.5))
				_pair_meteor(0.47 + index * 0.11, seat, at, 6.1 * radius_mod, strength * 1.05, "stone")
			_pair_burst(1.10, 1 - seat, center, 11.8 * radius_mod, strength * 0.76, "stun", element, 15.7)
		"slime_toss":
			var slime: int = _seat_of("glups")
			_toss_slime(slime, forward, strength * 1.63, 12.4 * radius_mod, true)
			_pair_burst(0.66, 1 - slime, center, 10.0 * radius_mod, strength * 0.86, "stun", "stone", 16.1)
		"sky_cross":
			for index: int in range(4):
				var ray: Vector3 = forward.rotated(Vector3.UP, index * PI * 0.5 + 0.40)
				_pair_shot(0.42 + index * 0.12, index % 2, center - ray * 6.0, ray, 34.0,
					strength * 1.03, "storm" if index % 2 else "fire", "shock" if index % 2 else "burn", 1.78 * radius_mod)
			_pair_burst(1.15, seat, center, 13.0 * radius_mod, strength * 0.71, "shock", element, 10.0)
		"static_web":
			_summon_circle(_seat_of("glups"), center, "storm_wisp", 5, 15.0, strength * 0.57)
			for index: int in range(5):
				var at: Vector3 = _bounded(center + forward.rotated(Vector3.UP, index * TAU / 5.0) * 8.4)
				_pair_burst(0.42 + index * 0.25, index % 2, at, 6.6 * radius_mod, strength * 0.90, "shock", "storm", 6.2)
		"caramel_rain":
			for index: int in range(5):
				var at: Vector3 = _bounded(center + forward * 5.0 + forward.rotated(Vector3.UP, index * TAU / 5.0) * 6.5)
				_pair_meteor(0.49 + index * 0.18, index % 2, at, 5.9 * radius_mod, strength * 0.87, "fire")
				_pair_burst(1.28 + index * 0.30, index % 2, at, 5.0 * radius_mod, strength * 0.52, "acid", "acid", 4.3)
		_:
			_pair_burst(0.58, 0, p0, 12.0 * radius_mod, strength, status, first.base.get("element", element), 11.0)
			_pair_burst(0.91, 1, p1, 12.0 * radius_mod, strength, status, second.base.get("element", element), 11.0)
			_pair_burst(1.28, seat, center, 15.0 * radius_mod, strength * 1.37, status, element, 15.0)

func _pair_burst(delay: float, seat: int, at: Vector3, radius: float, damage: float, status: String, element: String, force: float) -> void:
	_queue(delay, {"op": "burst", "seat": seat, "position": _ground(at), "radius": minf(40.0, radius), "damage": damage,
		"knockback": force, "status": status, "element": element})

func _pair_meteor(delay: float, seat: int, at: Vector3, radius: float, power: float, element: String) -> void:
	_emit("warning", seat, at, {"radius": radius, "element": element, "duration": delay})
	_queue(maxf(0.02, delay - 0.26), {"op": "meteor_visual", "seat": seat, "position": at, "radius": radius, "element": element, "duration": minf(delay, 0.26)})
	_queue(delay, {"op": "meteor", "seat": seat, "position": _ground(at), "radius": radius, "damage": power,
		"knockback": 10.4, "status": _phase_status(element), "element": element})

func _pair_shot(delay: float, seat: int, at: Vector3, direction: Vector3, reach: float, power: float, element: String, status: String, radius: float) -> void:
	_queue(delay, {"op": "shot", "seat": seat, "position": _ground(at) + Vector3.UP * 1.55, "direction": direction,
		"range": reach, "damage": power, "speed": 29.0, "element": element, "status": status, "radius": radius})

func _summon_circle(seat: int, center: Vector3, kind: String, count: int, life: float, power: float) -> void:
	for index: int in range(count):
		var angle: float = TAU * index / float(count)
		var at: Vector3 = _bounded(center + Vector3(sin(angle), 0.0, cos(angle)) * (3.3 + 0.7 * (index % 2)))
		_spawn_minion(seat, at, kind, life, power, 1.62)
	_emit("summon", seat, center, {"radius": 5.6, "element": "bone" if kind != "storm_wisp" else "storm", "count": count})

func _seat_of(hero: String) -> int:
	return 0 if players.has(0) and str(players[0].boss) == hero else 1

func _toss_slime(seat: int, direction: Vector3, damage: float, radius: float, duo: bool) -> void:
	if not players.has(seat):
		return
	var slime: Dictionary = players[seat]
	if bool(slime.down) or str(slime.boss) != "glups":
		return
	var body: CharacterBody3D = slime.body
	body.velocity.y = 14.1 if duo else 10.5
	_dash(seat, direction, 18.5 if duo else 13.0, 0.54 if duo else 0.39, "jump")
	slime.landing = {"damage": damage, "radius": radius, "status": "acid",
		"knockback": 15.0 if duo else 9.0, "element": "acid"}

func _rescue_gate(helper: Dictionary, fallen: Dictionary) -> int:
	if bool(helper.down) or not bool(helper.connected) or not bool(fallen.connected):
		return Recovery.Aid.NONE
	var range_result := Recovery.range_gate(helper.pos, fallen.pos, float(helper.scale), float(fallen.scale))
	if range_result != Recovery.Aid.READY:
		return range_result
	if float(helper.hurt_until) > clock:
		return Recovery.Aid.HIT
	if float(helper.dash_until) > clock:
		return Recovery.Aid.DASH
	return Recovery.Aid.READY if _line_of_sight(helper.pos, fallen.pos, 1.3) else Recovery.Aid.COVER

func _update_revives(delta: float) -> void:
	_aid_gate = Recovery.Aid.NONE
	for p: Dictionary in players.values():
		p.reviving = false
	for seat: int in range(2):
		if not players.has(seat) or not players.has(1 - seat):
			continue
		var p: Dictionary = players[seat]
		var mate: Dictionary = players[1 - seat]
		if not bool(mate.down):
			mate.revive_progress = 0.0
			continue
		_aid_gate = _rescue_gate(p, mate)
		if _aid_gate != Recovery.Aid.READY or (int(p.held) & 1) == 0:
			mate.revive_progress = 0.0
			continue
		p.reviving = true
		p.pose = "revive"
		mate.revive_progress = minf(1.0, float(mate.revive_progress) + delta / REVIVE_SECONDS)
		if float(mate.revive_progress) >= 0.99995:
			_aid_gate = Recovery.Aid.NONE
			mate.down = false
			mate.revive_progress = 0.0
			mate.hp = float(mate.max_hp) * Recovery.PARTNER_FRACTION
			mate.inv_until = clock + INVULNERABILITY
			p.stats.revives += 1
			p.reviving = false
			_force_pose(mate, "revive", 0.72)
			_refresh_phase(1 - seat, false)
			_emit("revive", 1 - seat, mate.pos, {"radius": 5.4, "element": mate.base.get("element", "neutral"), "helper": seat})

func _refresh_phase(seat: int, triggering: bool) -> void:
	var p: Dictionary = players[seat]
	var ratio: float = float(p.hp) / maxf(1.0, float(p.max_hp))
	var new_phase: int = 3 if ratio <= 0.20 else (2 if ratio <= 0.50 else 1)
	var previous: int = p.phase
	p.phase = new_phase
	if (new_phase == 3) != (previous == 3):
		_rescale_cooldowns(p, 0.60 if new_phase == 3 else (1.0 / 0.60))
	_update_scale(p)
	if not triggering or new_phase <= previous or bool(p.down):
		return
	var bit: int = 1 << (new_phase - 2)
	if (int(p.phase_bits) & bit) != 0:
		return
	p.phase_bits = int(p.phase_bits) | (3 if new_phase == 3 else bit)
	p.inv_until = clock + INVULNERABILITY
	_force_pose(p, "transform", 0.73)
	var radius: float = (9.3 if new_phase == 3 else 7.4) * _mod(p, "radius")
	var element: String = _element(str(p.base.get("element", "neutral")))
	_emit("phase", seat, p.pos, {"phase": new_phase, "radius": radius, "element": element})
	for target: Node3D in _query_enemies(p.pos, radius):
		if target.has_method("receive_impulse"):
			target.call("receive_impulse", p.pos, 16.0 if new_phase == 3 else 12.0)
		else:
			_hit_enemy(target, seat, p.pos, 0.5, 12.0, "", element)
	if new_phase == 3:
		_last_form(seat, p, radius, element)

func _last_form(seat: int, p: Dictionary, radius: float, element: String) -> void:
	var center: Vector3 = _ground(p.pos)
	var heading := Vector3(sin(float(p.yaw)), 0.0, cos(float(p.yaw)))
	var surge: float = 46.0 * _mod(p, "damage")
	match str(p.boss):
		"vulkan":
			for spoke: int in range(4):
				var step: Vector3 = heading.rotated(Vector3.UP, TAU * spoke / 4.0) * (radius * 0.55)
				var at: Vector3 = _bounded(center + step)
				_pair_meteor(0.38 + 0.14 * spoke, seat, at, radius * 0.62, surge * 0.86, "fire")
			_pair_burst(0.30, seat, center, radius * 0.82, surge, "burn", "fire", 9.3)
		"mortis":
			var anchors: Array[Vector3] = []
			for index: int in range(corpses.size() - 1, -1, -1):
				if center.distance_to(corpses[index]) < radius * 1.48:
					anchors.append(corpses[index])
					corpses.remove_at(index)
					if anchors.size() == 4:
						break
			for at: Vector3 in anchors:
				_spawn_minion(seat, at, "elite_skeleton", 18.0, surge * 0.64, 2.1)
			if anchors.is_empty():
				_summon_circle(seat, center, "elite_skeleton", 3, 15.0, surge * 0.58)
			_pair_burst(0.40, seat, center, radius * 1.02, surge * 1.12, "mark", "bone", 10.3)
		"zevron":
			for branch: int in range(3):
				_queue(0.36 + branch * 0.20, {"op": "chain", "seat": seat, "position": center,
					"direction": heading.rotated(Vector3.UP, TAU * branch / 3.0), "range": radius * 1.42,
					"spacing": radius * 0.91, "damage": surge * 1.26, "status": "shock", "knockback": 7.0, "element": "storm", "count": 5})
		"gromm":
			for ring: int in range(3):
				_pair_burst(0.32 + ring * 0.20, seat, center, radius * (0.63 + ring * 0.23), surge * (0.78 + ring * 0.09), "stun", element, 9.0 + ring * 2.0)
		"drakar":
			for breath: int in range(3):
				_pair_shot(0.32 + 0.13 * breath, seat, center, heading.rotated(Vector3.UP, (breath - 1) * 0.29),
					radius * 1.84, surge, "fire", "burn", radius * 0.20)
		"glups":
			for glob: int in range(3):
				var at: Vector3 = _bounded(center + heading.rotated(Vector3.UP, TAU * glob / 3.0) * radius * 0.52)
				for pulse: int in range(3):
					_pair_burst(0.39 + pulse * 0.55 + glob * 0.06, seat, at, radius * 0.66,
						surge * 0.65, "acid", "acid", 4.0)

func _rescale_cooldowns(p: Dictionary, ratio: float) -> void:
	if is_equal_approx(ratio, 1.0) or not is_finite(ratio) or ratio <= 0.0:
		return
	for slot: String in Kits.SLOTS:
		if p.cooldowns.has(slot):
			p.cooldowns[slot] = maxf(0.0, float(p.cooldowns[slot]) * ratio)
		if p.lengths.has(slot):
			p.lengths[slot] = maxf(0.1, float(p.lengths[slot]) * ratio)

func _update_scale(p: Dictionary) -> void:
	var phase_factor: float = [1.0, 1.25, 1.50][clampi(int(p.phase) - 1, 0, 2)]
	var growth: float = 1.0 + float(p.growth) * (0.011 if str(p.boss) == "drakar" else 0.017)
	var expand: float = (3.0 if str(p.boss) == "gromm" else 1.52) if float(p.giant_until) > clock else 1.0
	p.scale = clampf(phase_factor * _mod(p, "scale") * growth * expand, 0.75, 3.72)

func _phase_status(element: String) -> String:
	return str({"fire": "burn", "bone": "mark", "stone": "stun", "storm": "shock", "acid": "acid"}.get(element, "stun"))

func _cast(seat: int, slot: String) -> bool:
	var p: Dictionary = players[seat]
	if float(p.cooldowns.get(slot, 0.0)) > 0.0 or bool(p.down) or float(p.dash_until) > clock:
		return false
	if slot != "dash" and float(p.pose_until) > clock - 0.02 and p.pose in ["attack_1", "attack_2", "attack_3", "special", "cast", "ultimate", "transform"]:
		return false
	if slot == "dash" and p.pose == "transform" and float(p.pose_until) > clock:
		return false
	var spec := _ability(p, slot)
	if spec.is_empty():
		return false
	var aim: float = float(p.get("aim_yaw", p.yaw))
	p.yaw = aim
	var heading := Vector3(sin(aim), 0, cos(aim))
	var scale_factor: float = sqrt(float(p.scale))
	var phase: int = p.phase
	var rate: float = 1.0 if phase < 3 else 0.60
	var force: float = [1.0, 1.30, 1.70][phase - 1]
	var wind: float = clampf(float(spec.get("windup", 0.14)), 0.0, 1.0)
	var style: String = str(spec.get("style", slot))
	if DuoStances.handles(style):
		var reason := DuoStances.blocked(self, seat, style)
		if not reason.is_empty():
			DuoStances.hint(p, slot, reason, clock)
			p.buffer.erase(slot)
			return false # No cast, pose, cooldown or repeat raycast for this input.
		p.erase("stance_hint")
	var cd: float = maxf(0.13, float(spec.get("cooldown", 0.5)) * _mod(p, "cooldown") * rate)
	p.cooldowns[slot] = cd
	p.lengths[slot] = cd
	var count: int = maxi(1, int(spec.get("count", 1)))
	var pose: String = "ultimate" if slot == "ultimate" else ("special" if slot == "special" else "cast")
	var combo: int = 0
	if slot == "primary":
		if style in ["combo", "stone_combo", "fang_combo"]:
			combo = int(p.combo_index) if float(p.combo_until) > clock else 0
			p.combo_index = (combo + 1) % mini(3, maxi(2, count))
			p.combo_until = clock + 1.36
		pose = "attack_%s" % (combo + 1)
	if slot == "dash":
		var move := Vector3(Vector2(p.move).x, 0, Vector2(p.move).y)
		_dash(seat, move.normalized() if move.length_squared() > 0.04 else heading,
			maxf(15.0, float(spec.get("speed", 32.0))), clampf(float(spec.get("duration", 0.22)), 0.12, 0.40))
		return true
	var recovery: float = minf(cd * 0.85, 0.43 if slot == "primary" else 0.68)
	_force_pose(p, pose, maxf(wind + 0.10, recovery), wind)
	var element: String = _element(str(spec.get("element", p.base.get("element", "neutral"))))
	var packet: Dictionary = {"op": "ability", "seat": seat, "slot": slot, "style": style,
		"direction": heading, "radius": clampf(float(spec.get("radius", 5.0)) * _mod(p, "radius") * scale_factor, 0.33, 45.0),
		"range": clampf(float(spec.get("range", 7.0)) * sqrt(scale_factor), 0.0, 50.0),
		"damage": maxf(0.0, float(spec.get("damage", 32.0)) * _mod(p, "damage") * force),
		"status": str(spec.get("status", "")), "duration": float(spec.get("duration", 0.0)),
		"motion": float(spec.get("motion", 0.0)), "count": count, "speed": float(spec.get("speed", 0.0)),
		"knockback": maxf(0.0, float(spec.get("knockback", 4.0))) * (1.0 + 0.18 * (phase - 1)),
		"element": element, "combo": combo, "phase": phase, "slot_primary": slot == "primary", "echo": false}
	_emit("cast", seat, p.pos, {"slot": slot, "direction": heading, "element": element, "radius": packet.radius, "style": style})
	_queue(wind, packet)
	return true

func _dash(seat: int, heading: Vector3, speed: float, duration: float, kind: String = "dash") -> void:
	var p: Dictionary = players[seat]
	p.dash = heading * speed
	p.dash_until = clock + duration
	p.inv_until = maxf(float(p.inv_until), clock + minf(duration, 0.22))
	_force_pose(p, kind, duration + 0.05)
	_emit("dash", seat, p.pos, {"radius": 2.9, "direction": heading, "element": p.base.get("element", "neutral")})

func _force_pose(p: Dictionary, name: String, duration: float, impact: float = -1.0) -> void:
	p.pose = name
	p.pose_until = clock + duration
	p.pose_clock = clock
	p.pose_duration = duration
	p.pose_impact = impact
	p.pose_token = int(p.pose_token) + 1

func _queue(delay: float, event: Dictionary) -> void:
	if schedule.size() >= 144:
		return
	event.at = clock + maxf(0.0, delay)
	schedule.append(event)

func _process_schedule() -> void:
	var due: Array[Dictionary] = []
	for index: int in range(schedule.size() - 1, -1, -1):
		if float(schedule[index].at) <= clock:
			due.push_front(schedule[index])
			schedule.remove_at(index)
	for cast: Dictionary in due:
		match str(cast.op):
			"ability":
				if players.has(int(cast.seat)) and not bool(players[int(cast.seat)].down) and bool(players[int(cast.seat)].connected):
					_resolve_ability(cast)
			"burst":
				_burst(cast.seat, cast.position, cast.radius, cast.damage, cast.status, cast.knockback, cast.element, true, str(cast.get("source", "")))
			"lunge":
				var p: Dictionary = players[int(cast.seat)]
				if not bool(p.down):
					_burst(cast.seat, p.pos, cast.radius, cast.damage, cast.status, cast.knockback, cast.element)
			"field_tick":
				if str(cast.style) == "tornado":
					_relic_pull(cast.position, cast.radius, 7.5)
					cast.knockback = float(cast.knockback) * 0.16
				_burst(cast.seat, cast.position, cast.radius, cast.damage, cast.status, cast.knockback, cast.element,
					true, "", str(cast.style) == "storm")
			"drain_follow":
				var p: Dictionary = players.get(int(cast.seat), {})
				if not p.is_empty() and not bool(p.down) and bool(p.connected):
					var taken: float = _chain(cast.seat, p.pos, cast.direction, cast.range, cast.spacing, cast.damage,
						cast.status, cast.knockback, cast.element, cast.count)
					heal_player(cast.seat, taken * (0.19 if int(cast.phase) == 1 else 0.27))
			"shot":
				_start_projectile(cast.seat, cast.position, cast.direction, cast.range, cast.speed, cast.radius, cast.damage,
					cast.status, 9.0, cast.element, 13, "synergy")
			"chain":
				_chain(cast.seat, cast.position, cast.direction, cast.range, cast.spacing, cast.damage, cast.status, cast.knockback, cast.element, cast.count)
			"meteor_visual":
				_emit("meteor_visual", cast.seat, cast.position, {"radius": cast.radius, "element": cast.element, "duration": cast.duration})
			"meteor":
				_burst(cast.seat, cast.position, cast.radius, cast.damage, cast.status, cast.knockback, cast.element)
			"breath":
				var p: Dictionary = players[int(cast.seat)]
				if not bool(p.down):
					_cone_hit(cast.seat, p.pos, cast.direction, cast.range, cast.radius, cast.damage, cast.status, cast.knockback, cast.element, 0.50)

func _resolve_ability(cast: Dictionary) -> void:
	var seat: int = int(cast.seat)
	var p: Dictionary = players[seat]
	var center: Vector3 = p.pos
	var heading: Vector3 = cast.direction
	var element: String = cast.element
	var style: String = cast.style
	if DuoStances.handles(style):
		DuoStances.resolve(self, cast)
		return # Never duplicate a partner HP debit or a rescue ward via echo.
	var status: String = _status(str(cast.status))
	var radius: float = cast.radius
	var reach: float = cast.range
	var knock: float = cast.knockback
	var power: float = cast.damage
	var phase: int = cast.phase
	var count: int = clampi(int(cast.count), 1, 11)
	var life: float = cast.duration
	var targets: int = clampi(int(p.build.get("extra_targets", 0)), 0, 8)
	if cast.slot == "e" and phase == 3:
		power *= 1.25
		radius *= 1.15
		if status.is_empty():
			status = _phase_status(element)
	match style:
		"combo", "stone_combo", "fang_combo":
			var step: int = cast.combo
			var width: float = 1.52 if step == 0 else (1.83 if step == 1 else 2.30)
			var distance: float = maxf(reach, radius) * (1.17 if step == 2 else 1.0)
			_emit("slash", seat, center, {"direction": heading, "radius": distance * 0.94, "element": element, "width": width, "reverse": step == 1})
			_cone_hit(seat, center, heading, distance, radius, power * (1.42 if step == 2 else 1.0), status, knock * (1.48 if step == 2 else 1.0), element, cos(width * 0.5))
			_damage_terrain(seat, center + heading * minf(distance * 0.54, 4.9), distance * 0.63, power * (1.40 if step == 2 else 0.68))
			if phase >= 2 and step == count - 1:
				_burst(seat, center + heading * (distance * 0.51), distance * 0.63, power * 0.58, _phase_status(element), knock, element)
		"bolt", "shock_bolt", "acid_spit", "boulder", "fire_wave":
			var hit_limit: int = 1 + targets
			if style == "fire_wave":
				hit_limit += 14
			elif style in ["boulder", "acid_spit"]:
				hit_limit += maxi(0, count - 1)
			if phase >= 2:
				hit_limit += 1
			var gate: float = maxf(11.0, float(cast.speed))
			var origin: Vector3 = center + heading * 1.02 + Vector3.UP * (1.0 if style == "fire_wave" else 1.95)
			var visible_origin: Vector3 = origin
			if style != "fire_wave":
				visible_origin = p.rig.socket_position("Cast" if style != "boulder" else "Hand_R", origin)
				var excess: Vector3 = visible_origin - origin
				visible_origin = origin + excess.limit_length(3.0 * minf(2.1, float(p.scale)))
			_start_projectile(seat, origin, heading, maxf(reach, 4.0), gate, radius, power, status, knock, element, hit_limit, style, visible_origin)
		"leap_blast", "slime_leap", "flight":
			var body: CharacterBody3D = p.body
			if style == "flight":
				p.flight_until = clock + maxf(2.0, life)
			body.velocity.y = maxf(body.velocity.y, 10.2 if style != "slime_leap" else 12.1)
			_dash(seat, heading, maxf(10.0, float(cast.motion)), 0.42 if style != "flight" else 0.29, "jump")
			p.landing = {"damage": power, "radius": radius, "status": status, "knockback": knock, "element": element}
			_emit("warning", seat, _bounded(center + heading * minf(reach, 6.0)), {"element": element, "radius": radius, "duration": 0.72})
		"lava_ring", "tornado", "storm", "quake":
			var focal: Vector3 = _bounded(center + heading * minf(7.2, reach * 0.54)) if style == "tornado" else center
			var pulses: int = maxi(count, 3 if style in ["lava_ring", "storm", "tornado"] else (2 if phase >= 2 else 1))
			var cadence: float = maxf(0.28, life / float(pulses))
			if style == "storm":
				focal = Vector3.ZERO
				if cast.slot == "ultimate":
					radius = maxf(radius, ARENA_RADIUS + 1.1)
			if style == "tornado":
				status = "shock"
			_emit("field", seat, focal, {"radius": radius, "element": element, "duration": cadence * float(pulses), "style": style})
			for index: int in range(pulses):
				_queue(float(index) * cadence, {"op": "field_tick", "seat": seat, "position": focal, "radius": radius,
					"damage": power if index == 0 else power * 0.68, "status": status, "element": element,
					"knockback": knock if index == 0 else knock * 0.42, "style": style})
		"meteor_rain", "bombardment":
			if style == "bombardment":
				p.flight_until = clock + minf(3.4, maxf(1.1, life))
				var flyer: CharacterBody3D = p.body
				flyer.velocity.y = maxf(7.8, flyer.velocity.y)
			var focal: Vector3 = _bounded(center + heading * minf(11.8, maxf(4.0, reach * 0.63)))
			var impacts: int = maxi(3, count) + (1 if phase >= 2 else 0)
			var delay: float = clampf(life / float(impacts), 0.27, 0.65)
			for index: int in range(impacts):
				var angle: float = index * 2.39996
				var sector := Vector3(sin(angle), 0, cos(angle)) * (0.0 if index == 0 else (2.6 + 1.1 * float(index % 3)))
				var point: Vector3 = _bounded(focal + sector)
				var landing_time: float = delay * float(index) + 0.34
				_emit("warning", seat, point, {"radius": radius, "element": element, "duration": landing_time})
				_queue(maxf(0.02, landing_time - 0.26), {"op": "meteor_visual", "seat": seat, "position": point, "radius": radius, "element": element, "duration": minf(landing_time, 0.26)})
				_queue(landing_time, {"op": "meteor", "seat": seat, "position": point, "radius": radius,
					"damage": power if index == 0 else power * 0.63, "status": "burn", "element": element, "knockback": knock})
		"drain", "chain":
			var reached: float = _chain(seat, center, heading, reach, maxf(4.2, radius), power, _status(status if not status.is_empty() else ("mark" if style == "drain" else "shock")), knock, element, count + targets + (1 if phase >= 2 else 0))
			if style == "drain" and reached > 0.0:
				heal_player(seat, reached * (0.24 if phase == 1 else 0.33))
				for pulse: int in range(1, 3 if phase >= 2 else 2):
					_queue(float(pulse) * minf(maxf(0.44, life * 0.25), 0.62), {"op": "drain_follow", "seat": seat,
						"direction": heading, "range": reach, "spacing": maxf(4.2, radius), "damage": power * 0.52,
						"status": "mark", "knockback": 0.4, "element": element, "count": count, "phase": phase})
		"skeletons", "split":
			var number: int = mini(10, count + int(p.build.get("extra_minions", 0)) + (1 if phase >= 2 else 0))
			var minion_type: String = "slime" if style == "split" else ("flame_skeleton" if _duet_partner_fire(seat) else "skeleton")
			for index: int in range(number):
				var angle: float = float(index) * TAU / float(number)
				var at: Vector3 = _bounded(center + Vector3(cos(angle), 0.0, sin(angle)) * (3.4 + float(index % 2)))
				_spawn_minion(seat, at, minion_type, maxf(life, 12.0), power * 0.56, maxf(1.3, radius))
			_emit("summon", seat, center, {"radius": 5.6, "element": element})
		"raise":
			var number: int = 0
			for index: int in range(corpses.size() - 1, -1, -1):
				var at: Vector3 = corpses[index]
				if center.distance_to(at) <= maxf(12.0, reach + radius * 1.55) and _line_of_sight(center, at, 1.2):
					corpses.remove_at(index)
					_spawn_minion(seat, at, "elite_skeleton" if phase > 1 else "raised", maxf(life, 12.0), power * 0.72, 1.75)
					number += 1
					if number >= count + int(p.build.get("extra_minions", 0)):
						break
			_emit("summon", seat, center, {"radius": radius, "element": element, "count": number})
			if number == 0:
				p.cooldowns.e = minf(float(p.cooldowns.e), 2.0)
			else:
				_burst(seat, center, radius, power * 0.43, "mark", knock, element)
		"titan":
			var at: Vector3 = _bounded(center + heading * minf(5.3, reach * 0.6))
			if not _line_of_sight(center, at, 1.0):
				at = center
			_spawn_minion(seat, at, "titan", maxf(life, 12.0), power * 0.74, radius * 0.78)
			_burst(seat, at, radius, power, "stun", knock, element)
		"ram":
			var mate: Dictionary = players.get(1 - seat, {})
			if str(mate.get("boss", "")) == "glups" and not bool(mate.get("down", true)) and bool(mate.get("connected", false)) and (int(mate.get("held", 0)) & 1) != 0 and Vector3(mate.pos).distance_to(center) < 5.3 and _line_of_sight(center, mate.pos, 1.3):
				_toss_slime(1 - seat, heading, power * 1.16, radius * 1.42, false)
			_dash(seat, heading, maxf(12.0, float(cast.motion) * 2.2), 0.45)
			for index: int in range(3):
				_queue(float(index) * 0.17, {"op": "lunge", "seat": seat, "radius": radius, "damage": power * 0.67,
					"status": "stun", "element": element, "knockback": knock})
		"blink_storm":
			var objective: Vector3 = _bounded(center + heading * minf(reach, maxf(5.2, float(cast.motion))))
			var hit: Dictionary = _ray(center + Vector3.UP * 1.2, objective + Vector3.UP * 1.2)
			if not hit.is_empty():
				objective = Vector3(hit.position) - heading * 1.15 - Vector3.UP * 1.2
			p.motion_serial += 1
			p.pos = objective
			var body: CharacterBody3D = p.body
			body.global_position = objective
			p.inv_until = clock + 0.35
			_emit("beam", seat, center + Vector3.UP * 1.3, {"end": objective + Vector3.UP * 1.3, "element": element, "width": 0.66})
			_burst(seat, objective, radius, power, status, knock, element)
		"colossus", "slime_form":
			p.giant_until = clock + clampf(life, 6.0, 15.0)
			p.inv_until = clock + 0.75
			_update_scale(p)
			_burst(seat, center, radius, power, _phase_status(element), knock, element)
			if style == "slime_form":
				for index: int in range(4):
					_queue(index * 1.50 + 0.5, {"op": "lunge", "seat": seat, "radius": radius * 0.82,
						"damage": power * 0.43, "status": "acid", "element": element, "knockback": knock * 0.54})
		"breath":
			var sprays: int = maxi(3, count)
			for index: int in range(sprays):
				_queue(float(index) * maxf(0.18, minf(life / float(sprays), 0.40)), {"op": "breath", "seat": seat,
					"direction": heading, "radius": radius, "damage": power * 0.66, "range": reach,
					"status": "burn", "element": element, "knockback": knock})
			_emit("slash", seat, center, {"direction": heading, "radius": reach, "element": element, "width": 1.8})
		"tail":
			_burst(seat, center, radius, power, "stun", knock, element)
			_emit("slash", seat, center, {"direction": -heading, "radius": radius * 0.89, "element": element, "width": 3.55, "reverse": true})
		"devour":
			var chosen: Array[Node3D] = _query_enemies(center, reach + 0.9, heading, 0.36)
			if not chosen.is_empty():
				var enemy: Node3D = chosen[0]
				var alive_before: bool = _enemy_alive(enemy)
				var hp: float = _enemy_health(enemy)
				var finisher: bool = Devour.in_finish_window(hp, float(enemy.get("max_hp")), phase)
				_emit("beam", seat, center + Vector3.UP * 1.9, {"end": enemy.global_position + Vector3.UP * 0.95, "element": element, "width": 0.76})
				var tag: Variant = enemy.get("legend")
				var bite: float = Devour.bite_power(hp, power, phase, finisher, typeof(tag) == TYPE_BOOL and bool(tag), difficulty_tier)
				var eaten: float = _hit_enemy(enemy, seat, center, bite, knock, "acid", element)
				heal_player(seat, eaten * (0.46 if finisher else 0.18))
				if alive_before and not _enemy_alive(enemy) and finisher:
					if float(p.growth) < 20.0:
						p.growth += 1.0
						p.growth_hp += 3.0
						p.max_hp = _p_max_health(p)
						p.hp = minf(float(p.max_hp), float(p.hp) + 3.0)
						_update_scale(p)
		_:
			_burst(seat, center, radius, power, status, knock, element)
	var repeat_chance: float = clampf(float(p.build.get("double_cast", 0.0)), 0.0, 0.48)
	if not bool(cast.get("echo", false)) and not bool(cast.slot_primary) and repeat_chance > 0.0 and rune.randf() < repeat_chance:
		var echo: Dictionary = cast.duplicate()
		echo.echo = true
		echo.damage = power * 0.64
		_queue(0.31, echo)

func _duet_partner_fire(seat: int) -> bool:
	var teammate: Dictionary = players.get(1 - seat, {})
	return str(teammate.get("boss", "")) == "drakar"

func _start_projectile(seat: int, center: Vector3, direction: Vector3, reach: float, speed: float,
		radius: float, damage: float, status: String, knockback: float, element: String,
		hits: int, style: String, visual: Vector3 = Vector3.INF) -> void:
	shot_serial += 1
	var projectile: Dictionary = {"id": shot_serial, "seat": seat, "position": center, "direction": direction,
		"range": reach, "speed": speed, "radius": radius, "damage": damage, "status": status,
		"knockback": knockback, "element": element, "hits": hits, "hit_ids": {}, "style": style}
	if projectiles.size() >= 48:
		var old: Dictionary = projectiles.pop_front()
		_emit("projectile_end", int(old.seat), Vector3(old.position), {"projectile": old.id})
	projectiles.append(projectile)
	_emit("projectile", seat, center, {"direction": direction, "element": element, "range": reach,
		"speed": speed, "radius": radius, "projectile": shot_serial, "style": style, "visual": visual if visual.is_finite() else center})

func _process_projectiles(delta: float) -> void:
	if projectiles.is_empty():
		return
	var enemies: Array[Node3D] = _enemies()
	for index: int in range(projectiles.size() - 1, -1, -1):
		var shot: Dictionary = projectiles[index]
		var origin: Vector3 = shot.position
		var stride: float = minf(float(shot.range), delta * float(shot.speed))
		var direction: Vector3 = shot.direction
		var next: Vector3 = origin + direction * stride
		var cover: Dictionary = _ray(origin, next)
		if not cover.is_empty():
			next = cover.position
		var targets: Dictionary = shot.hit_ids
		var lane: Vector3 = _flat(next - origin)
		var span: float = lane.length_squared()
		var eligible: Array[Array] = []
		for enemy: Node3D in enemies:
			if not _enemy_alive(enemy) or targets.has(enemy.get_instance_id()):
				continue
			var relative: Vector3 = _flat(enemy.global_position - origin)
			var fraction: float = clampf(relative.dot(lane) / maxf(0.00001, span), 0.0, 1.0)
			var close: Vector3 = relative - lane * fraction
			if close.length_squared() > pow(float(shot.radius) + 0.45, 2.0) or absf(enemy.global_position.y - origin.y) > 4.05:
				continue
			if not _line_of_sight(origin - Vector3.UP * 1.0, enemy.global_position, 1.0):
				continue
			eligible.append([fraction, relative.length_squared(), enemy])
		eligible.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) or (is_equal_approx(float(a[0]), float(b[0])) and float(a[1]) < float(b[1])))
		for item: Array in eligible:
			var target: Node3D = item[2]
			if not _enemy_alive(target):
				continue
			targets[target.get_instance_id()] = true
			var damp: float = 1.0 if targets.size() == 1 else 0.86
			var dealt: float = _hit_enemy(target, shot.seat, origin, float(shot.damage) * damp, shot.knockback, shot.status, shot.element)
			if dealt > 0.0:
				shot.hits -= 1
				if str(shot.style) == "shock_bolt" and not bool(shot.get("first_hit", false)):
					shot.first_hit = true
					var wizard: Dictionary = players[shot.seat]
					wizard.blows += 1
					if int(wizard.blows) % 5 == 0:
						_queue(0.07, {"op": "chain", "seat": shot.seat, "position": target.global_position,
							"direction": shot.direction, "range": 8.2, "spacing": 6.6, "damage": float(shot.damage) * 0.88,
							"status": "shock", "knockback": 2.5, "element": "storm", "count": 3})
			if int(shot.hits) <= 0:
				next = target.global_position
				break
		shot.range = float(shot.range) - stride
		shot.position = next
		if float(shot.range) <= 0.01 or not cover.is_empty() or int(shot.hits) <= 0 or _flat(next).length() > ARENA_RADIUS + 2.0:
			if not cover.is_empty() and str(shot.style) in ["fire_wave","acid_spit","boulder"]:
				_damage_terrain(shot.seat, next, maxf(1.0, float(shot.radius) * 0.76), float(shot.damage) * 0.64)
			elif not cover.is_empty() and int(shot.hits) > 0 and str(shot.style) in ["bolt", "shock_bolt"]:
				# Soft bolts still stop harmlessly on all ordinary scenery and on
				# enemies in front of it. Only a directly struck fragile surface opts in.
				var touched := cover.get("collider") as Node3D
				if is_instance_valid(touched) and _belongs(touched) and touched.has_method(&"receive_fragile_ice_bolt"):
					touched.call(&"receive_fragile_ice_bolt",float(shot.damage)*.64,Vector3(cover.position))
			if str(shot.style) == "boulder":
				_burst(shot.seat, next, float(shot.radius) * 1.13, float(shot.damage) * 0.37, "stun", shot.knockback, shot.element)
			_emit("projectile_end", shot.seat, next, {"projectile": shot.id, "element": shot.element})
			projectiles.remove_at(index)

func _burst(seat: int, center: Vector3, radius: float, strength: float, status: String, force: float, element: String, draw: bool = true, source: String = "", from_above: bool = false) -> void:
	if draw:
		_emit("pulse", seat, center, {"radius": radius, "element": element})
	for enemy: Node3D in _query_enemies(center, radius, Vector3.ZERO, -1.0, not from_above):
		var distance: float = _flat(enemy.global_position - center).length()
		var falloff: float = lerpf(1.0, 0.68, clampf(distance / maxf(0.5, radius), 0.0, 1.0))
		_hit_enemy(enemy, seat, center, strength * falloff, force * falloff, status, element, source)
	if strength >= 11.5:
		_damage_terrain(seat, center, radius, strength)

func _damage_terrain(seat: int, center: Vector3, radius: float, strength: float) -> void:
	for near: Node in get_tree().get_nodes_in_group("arena_breakable"):
		if not (near is Node3D and _belongs(near) and near.has_method("receive_terrain_hit")):
			continue
		# A linked piece of scenery may expose a second physical hit region. It is
		# still ONE target, so even a cast reaching both ends only applies one hit.
		if Vector3(near.global_position).distance_to(center) <= radius or (near.has_method(&"extra_terrain_hit_region") and bool(near.call(&"extra_terrain_hit_region", center, radius))):
			near.call("receive_terrain_hit", strength, center)
	for near: Node in get_tree().get_nodes_in_group("combat_breakable"):
		if near is Node3D and _belongs(near) and not near.is_in_group("arena_breakable") and Vector3(near.global_position).distance_to(center) <= radius and near.has_method("receive_blast"):
			near.call("receive_blast", strength, center, seat)

func _cone_hit(seat: int, center: Vector3, heading: Vector3, reach: float, width: float, power: float, status: String, knock: float, element: String, threshold: float) -> void:
	for enemy: Node3D in _query_enemies(center, reach + 0.18, heading, threshold):
		var relative: Vector3 = _flat(enemy.global_position - center)
		var fringe: float = lerpf(1.0, 0.78, clampf(relative.length() / maxf(1.0, reach), 0.0, 1.0))
		if width < 3.2 and relative.length() > 4.3:
			fringe *= 0.92
		_hit_enemy(enemy, seat, center, power * fringe, knock, status, element)

func _chain(seat: int, center: Vector3, heading: Vector3, reach: float, spacing: float, power: float, status: String, knock: float, element: String, capacity: int) -> float:
	var link: Vector3 = center
	var seen: Dictionary = {}
	var total: float = 0.0
	for index: int in range(clampi(capacity, 1, 12)):
		var list: Array[Node3D] = _query_enemies(link, maxf(1.0, reach) if index == 0 else spacing,
			heading if index == 0 else Vector3.ZERO, 0.49 if index == 0 else -1.0)
		var target: Node3D
		for enemy: Node3D in list:
			if not seen.has(enemy.get_instance_id()):
				target = enemy
				break
		if target == null:
			break
		seen[target.get_instance_id()] = true
		var where: Vector3 = target.global_position
		_emit("beam", seat, link + Vector3.UP * (1.92 if index == 0 else 1.04),
			{"end": where + Vector3.UP * 1.12, "element": element, "width": 0.51 if index == 0 else 0.35})
		total += _hit_enemy(target, seat, link, power * pow(0.76, index), knock, status, element)
		link = where
	return total

func _query_enemies(center: Vector3, radius: float, heading: Vector3 = Vector3.ZERO, threshold: float = -1.0, check_cover: bool = true) -> Array[Node3D]:
	var candidates: Array[Node3D] = []
	var r2: float = maxf(0.1, radius) * maxf(0.1, radius)
	for actor: Node3D in _enemies():
		if not _enemy_alive(actor):
			continue
		var to: Vector3 = _flat(actor.global_position - center)
		if to.length_squared() > r2 or absf(actor.global_position.y - center.y) > 4.3:
			continue
		if heading != Vector3.ZERO and to.length_squared() > 2.25 and heading.dot(to.normalized()) < threshold:
			continue
		if not check_cover or _line_of_sight(center, actor.global_position, 1.15):
			candidates.append(actor)
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _flat(a.global_position - center).length_squared() < _flat(b.global_position - center).length_squared())
	return candidates

func _nearest_enemy(center: Vector3, radius: float) -> Node3D:
	var result: Node3D
	var closest: float = radius * radius
	for actor: Node3D in _enemies():
		if not _enemy_alive(actor):
			continue
		var dist: float = _flat(actor.global_position - center).length_squared()
		if dist < closest and absf(actor.global_position.y - center.y) <= 4.3 and _line_of_sight(center, actor.global_position, 1.15):
			result = actor
			closest = dist
	return result

func _enemies() -> Array[Node3D]:
	if enemy_cache_frame and enemy_cache_filled:
		return enemy_step_cache
	var result: Array[Node3D] = []
	for member: Node in get_tree().get_nodes_in_group("combat_enemy"):
		if member is Node3D and _belongs(member) and _enemy_alive(member):
			result.append(member as Node3D)
	if enemy_cache_frame:
		enemy_step_cache = result
		enemy_cache_filled = true
	return result

func _belongs(node: Node) -> bool:
	# Separate battles (e.g. QA host and guest in one process) cannot cross-target each other.
	if node == self or is_ancestor_of(node):
		return true
	var parent: Node = get_parent()
	return parent == null or parent.is_ancestor_of(node)

func _enemy_alive(enemy: Node3D) -> bool:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.has_method("receive_hit"):
		return false
	var paused_twin: Variant = enemy.get("twin_down")
	if typeof(paused_twin) == TYPE_BOOL and bool(paused_twin):
		return false
	if enemy.has_method("is_alive"):
		return bool(enemy.call("is_alive"))
	return _enemy_health(enemy) > 0.0

func _enemy_health(enemy: Node3D) -> float:
	var hp: Variant = enemy.get("hp")
	return float(hp) if _finite_number(hp) else 100.0

func _bind_enemy(enemy: Node3D) -> Dictionary:
	var id: int = enemy.get_instance_id()
	if not known_enemies.has(id):
		if known_enemies.size() >= 275:
			known_enemies.erase(known_enemies.keys()[0])
		known_enemies[id] = {"burn_until": -1.0, "element": "", "element_seat": -1, "element_until": -1.0}
		if enemy.has_signal("killed") and not enemy.is_connected("killed", on_enemy_killed):
			enemy.connect("killed", on_enemy_killed)
	return known_enemies[id]

func _hit_enemy(enemy: Node3D, seat: int, origin: Vector3, power: float, force: float, status: String, element: String, source: String = "") -> float:
	if not _enemy_alive(enemy) or not players.has(seat) or power <= 0.0:
		return 0.0
	var p: Dictionary = players[seat]
	var current: Dictionary = _bind_enemy(enemy)
	var charge: float = clampf(float(p.build.get("crit_chance", 0.0)), 0.0, 0.63)
	var critical: bool = charge > 0.0 and rune.randf() < charge
	if critical:
		power *= maxf(1.45, float(p.build.get("crit_power", 1.0)))
	var berserk: float = clampf(float(p.build.get("berserk", 0.0)), 0.0, 1.0)
	if berserk > 0.0:
		power *= 1.0 + (1.0 - float(p.hp) / maxf(1.0, float(p.max_hp))) * berserk
	if status.is_empty() and bool(p.build.get("frost_heart", false)):
		status = "slow"
	if battle_relics != null and source.is_empty():
		status = battle_relics.hit_status(self, seat, status)
	var before: float = _enemy_health(enemy)
	var enemy_at: Vector3 = enemy.global_position
	var earlier_burn: float = float(current.burn_until)
	var earlier_reason: String = str(current.get("burn_context", ""))
	var earlier_owner: int = int(current.get("burn_owner", -1))
	current.active_context = source
	if status == "burn":
		current.burn_until = clock + 2.52
		current.burn_context = source
		current.burn_owner = seat
	var success: Variant = enemy.call("receive_hit", power, origin, force, seat, status)
	current.erase("active_context")
	if typeof(success) == TYPE_BOOL and not bool(success):
		current.burn_until = earlier_burn
		current.burn_context = earlier_reason
		current.burn_owner = earlier_owner
		return 0.0
	var reacted: bool = false
	if source.is_empty() and element != str(current.element) and clock < float(current.element_until) and int(current.element_seat) != seat:
		reacted = _reaction(element, str(current.element), seat, enemy_at, power)
	current.element = "" if reacted else element
	current.element_seat = seat
	current.element_until = clock + (0.0 if reacted else 1.75)
	var dealt: float = maxf(0.0, before - _enemy_health(enemy))
	if dealt <= 0.0 and not enemy.has_method("is_alive"):
		dealt = minf(before, power)
	if dealt > 0.0:
		if battle_relics != null and battle_relics.tracks_duet_hits and source.is_empty():
			battle_relics.direct_hit(self,seat,enemy,enemy_at)
		p.stats.damage += dealt
		var entity: Variant = enemy.get("entity_id")
		var target_id: int = int(entity) if typeof(entity) == TYPE_INT else enemy.get_instance_id()
		_emit("hit", seat, enemy_at, {"amount": dealt, "damage": dealt, "critical": critical, "element": element, "target": target_id})
		var vamp: float = clampf(float(p.build.get("lifesteal", 0.0)), 0.0, 0.32)
		if vamp > 0.0 and source != "duet_relic":
			if float(p.get("vamp_window", -1.0)) <= clock:
				p.vamp_window = clock + 1.0
				p.vamp_used = 0.0
			var limit: float = maxf(2.0, float(p.max_hp) * 0.07) - float(p.get("vamp_used", 0.0))
			p.vamp_used = float(p.get("vamp_used", 0.0)) + heal_player(seat, minf(dealt * vamp, limit))
	if not enemy.has_signal("killed") and _enemy_health(enemy) <= 0.0:
		current.active_context = source
		on_enemy_killed(enemy, seat)
		current.erase("active_context")
	return dealt

func _reaction(first: String, second: String, seat: int, center: Vector3, strength: float) -> bool:
	var mix: Array[String] = [first, second]
	mix.sort()
	var recipe: String = ":".join(mix)
	if float(reaction_ready.get(recipe, -100.0)) > clock:
		return false
	var damage: float = minf(49.0, strength * 0.61 + 7.0)
	match recipe:
		"fire:storm":
			reaction_ready[recipe] = clock + 0.72
			_relic_burst(0.07, seat, center, 4.6, damage, "burn", "pair", 7.4, "reaction")
		"acid:fire":
			reaction_ready[recipe] = clock + 1.66
			_emit("field", seat, center, {"radius": 4.7, "element": "acid", "duration": 1.57, "style": "boiling_pool"})
			_relic_burst(0.08, seat, center, 4.55, damage * 0.71, "burn", "fire", 4.3, "reaction")
			_relic_burst(0.70, seat, center, 4.7, damage * 0.49, "burn", "fire", 2.0, "reaction")
			_relic_burst(1.28, seat, center, 4.7, damage * 0.43, "acid", "acid", 1.35, "reaction")
		"stone:storm":
			reaction_ready[recipe] = clock + 1.10
			_relic_burst(0.07, seat, center, 4.6, damage * 0.78, "shock", "storm", 7.3, "reaction")
			_relic_burst(0.33, seat, center, 6.08, damage * 0.59, "shock", "stone", 4.1, "reaction")
		_:
			return false
	return true

func record_periodic_damage(seat: int, amount: float, position: Vector3, element: String = "fire", target: int = -1) -> bool:
	if not authoritative or not enabled or not players.has(seat) or not position.is_finite() or not is_finite(amount) or amount <= 0.0:
		return false
	var p: Dictionary = players[seat]
	var actual: float = minf(50000.0, amount)
	p.stats.damage += actual
	_emit("hit", seat, position, {"amount": actual, "damage": actual, "element": _element(element), "critical": false,
		"target": target, "periodic": true})
	return true

func _p_max_health(p: Dictionary) -> float:
	return maxf(1.0, float(p.base.get("max_hp", 300.0)) * _mod(p, "health") + float(p.growth_hp) + float(p.relic_hp))

func _relic_growth(seat: int, hp: float) -> void:
	if not authoritative or not players.has(seat) or not is_finite(hp) or hp <= 0.0:
		return
	var p: Dictionary = players[seat]
	var ratio: float = float(p.hp) / maxf(1.0, float(p.max_hp))
	p.relic_hp = minf(float(p.base.get("max_hp", 300.0)) * 1.52, float(p.relic_hp) + hp)
	p.max_hp = _p_max_health(p)
	p.hp = float(p.max_hp) * ratio

func _relic_pull(center: Vector3, radius: float, force: float) -> void:
	if not authoritative or not center.is_finite() or not is_finite(radius) or not is_finite(force) or radius <= 0.0 or force <= 0.0:
		return
	for target: Node3D in _query_enemies(center, minf(28.0, radius)):
		var gap: Vector3 = _flat(target.global_position - center)
		if target.has_method("receive_impulse") and gap.length_squared() > 0.45:
			target.call("receive_impulse", target.global_position + gap.normalized() * 1.4, minf(11.0, force))

func _relic_burst(delay: float, seat: int, center: Vector3, radius: float, damage: float, status: String, element: String,
		force: float, source: String = "relic") -> void:
	if not authoritative or not players.has(seat) or not center.is_finite() or not is_finite(radius) or not is_finite(damage) or not is_finite(force):
		return
	_queue(clampf(delay, 0.0, 3.0), {"op": "burst", "seat": seat, "position": _ground(center), "radius": clampf(radius, 0.1, 36.0),
		"damage": maxf(0.0, damage), "knockback": clampf(force, 0.0, 20.0), "status": status, "element": element,
		"source": source if not source.is_empty() else "relic"})

func structure_heal(seat: int, amount: float, center: Vector3) -> float:
	if not authoritative or not enabled or wipe or not center.is_finite() or not players.has(seat) or not bool(players[seat].connected):
		return 0.0
	var recovered: float = heal_player(seat, amount)
	if recovered >= 1.0:
		var p: Dictionary = players[seat]
		_emit("beam", seat, center + Vector3.UP * 1.1, {"end": Vector3(p.pos) + Vector3.UP * 1.3, "element": "bone", "width": 0.34})
	return recovered

func structure_summon(seat: int, center: Vector3, elite: bool, level: int) -> bool:
	if not authoritative or not enabled or wipe or not center.is_finite() or not players.has(seat) or not bool(players[seat].connected):
		return false
	var site := Vector2i(roundi(center.x * 4.0), roundi(center.z * 4.0))
	var world_limit: int = 0
	var local_limit: int = 0
	for minion: Dictionary in minions:
		if minion.has("structure"):
			world_limit += 1
			if minion.structure == site:
				local_limit += 1
	if world_limit >= MAX_STRUCTURE_MINIONS or local_limit >= 2 or minions.size() >= MAX_MINIONS:
		return false
	var rank: int = clampi(level, 1, 5)
	var location: Vector3 = _bounded(center + Vector3(1.09 if local_limit == 0 else -1.09, 0.0, 0.56))
	_spawn_minion(seat, location, "portal_guard" if elite else "barrack_goblin",
		(28.0 if elite else 23.0) + rank * 2.8, (21.0 if elite else 11.0) + rank * (4.2 if elite else 2.7),
		2.17 if elite else 1.61, site)
	_emit("summon", seat, location, {"radius": 2.9 if elite else 2.3, "element": "bone" if elite else "acid", "structure": true})
	return true

func _spawn_minion(seat: int, at: Vector3, kind: String, life: float, power: float, radius: float, structure: Variant = null) -> void:
	if structure == null:
		var owned: int = 0
		for member: Dictionary in minions:
			if int(member.seat) == seat and not member.has("structure"):
				owned += 1
		if owned >= MAX_HERO_MINIONS / 2 or minions.size() >= MAX_MINIONS:
			for index: int in range(minions.size()):
				if int(minions[index].seat) == seat and not minions[index].has("structure"):
					minions.remove_at(index)
					break
	if minions.size() >= MAX_MINIONS:
		return
	summon_serial += 1
	var item: Dictionary = {"id": summon_serial, "seat": seat, "pos": Vector3(at.x, 0.0, at.z),
		"kind": kind, "yaw": 0.0, "until": clock + clampf(life, 3.0, 90.0), "next_hit": clock + 0.45,
		"target": null, "scan": 0.0, "power": power, "radius": radius, "moving": false, "strike": 0}
	if structure != null:
		item.structure = structure
	minions.append(item)

func _process_minions(delta: float) -> void:
	for index: int in range(minions.size() - 1, -1, -1):
		var m: Dictionary = minions[index]
		if clock >= float(m.until):
			minions.remove_at(index)
			continue
		var chosen: Variant = m.target
		if clock >= float(m.scan) or (is_instance_valid(chosen) and not _enemy_alive(chosen)):
			chosen = _nearest_enemy(m.pos, 22.0)
			m.target = chosen
			m.scan = clock + 0.30 + (float(int(m.id) % 5) * 0.027)
		var owner: Dictionary = players[m.seat]
		var center: Vector3 = m.pos
		var aim: Vector3 = chosen.global_position if is_instance_valid(chosen) else Vector3(owner.pos)
		if not is_instance_valid(chosen):
			var angle: float = float(int(m.id) % 6) * TAU / 6.0 + float(owner.yaw)
			aim += Vector3(cos(angle), 0, sin(angle)) * 3.4
		var gap: Vector3 = _flat(aim - center)
		var reach: float = float(m.radius) + 0.72
		var large: bool = m.kind == "titan"
		var limit: float = reach * (0.81 if is_instance_valid(chosen) else 1.1)
		if gap.length() > maxf(0.38, limit):
			var step: Vector3 = gap.limit_length((4.9 if large else 7.4) * delta)
			var dest: Vector3 = _bounded(center + step)
			if _line_of_sight(center, dest, 0.55):
				m.pos = dest
				m.moving = true
			else:
				m.moving = false
			m.yaw = atan2(gap.x, gap.z)
		else:
			m.moving = false
		if is_instance_valid(chosen) and gap.length() <= reach and float(m.next_hit) <= clock:
			m.next_hit = clock + (1.38 if large else 1.07)
			m.strike += 1
			m.yaw = atan2(gap.x, gap.z)
			var element: String = "fire" if m.kind == "flame_skeleton" else ("acid" if m.kind == "slime" else ("storm" if m.kind == "storm_wisp" else "bone"))
			var status: String = _phase_status(element)
			if large:
				_burst(m.seat, center, reach, m.power, "stun", 6.8, element)
			else:
				_hit_enemy(chosen, m.seat, center, m.power, 1.2, status, element)
			if clock > float(m.scan) + 0.2:
				m.scan = clock + 0.14

func _status(value: String) -> String:
	return str({"earth": "stun", "corrode": "acid", "drain": "mark", "summon": "mark",
		"giant": "stun", "flight": "burn"}.get(value, value))

func _element(value: String) -> String:
	return "stone" if value == "earth" else value

func apply_build(seat: int, build: Dictionary) -> void:
	set_player_build(seat, build)

func settle_break(difficulty: int = 2) -> void:
	if not authoritative or wipe:
		return
	_aid_gate = Recovery.Aid.NONE
	discard_timed_visuals()
	schedule.clear()
	for shot: Dictionary in projectiles:
		_emit("projectile_end", shot.seat, shot.position, {"projectile": shot.id})
	projectiles.clear()
	for seat: int in range(2):
		if not players.has(seat):
			continue
		var p: Dictionary = players[seat]
		p.dash_until = clock
		p.was_dashing = false
		p.flight_until = clock
		p.landing = {}
		p.horizontal = Vector3.ZERO
		if bool(p.down):
			p.down = false
			p.hp = float(p.max_hp) * Recovery.unattended_fraction(difficulty)
			p.revive_progress = 0.0
			p.inv_until = clock
			_force_pose(p, "revive", 0.6)
			if not Recovery.shares_break_heal(difficulty):
				# Correct the form without a phase attack or an automatic healing credit.
				_refresh_phase(seat, false)
				continue
		heal_player(seat, float(p.max_hp) * Recovery.BREAK_HEAL)

func _character(id: String) -> Dictionary:
	var base: Dictionary = Kits.character(id)
	if catalog != null:
		var supplied: Variant = catalog.get_character(id)
		if supplied is Dictionary and not supplied.is_empty():
			base.merge(supplied, true)
	base.element = _element(str(base.get("element", "neutral")))
	return base

func _ability(p: Dictionary, slot: String) -> Dictionary:
	var id: String = p.boss
	var result: Dictionary = Kits.ability(id, slot)
	if catalog != null:
		var variant: String = str(p.build.get("variants", {}).get(slot, ""))
		var supplied: Variant = catalog.get_ability(id, slot, variant)
		if supplied is Dictionary and not supplied.is_empty():
			result.merge(supplied, true)
	return result

func _mod(p: Dictionary, key: String) -> float:
	var value: Variant = p.build.get(key, 1.0)
	return clampf(float(value), 0.20, 5.1) if _finite_number(value) else 1.0

func _emit(kind: String, seat: int, position: Vector3, extra: Dictionary = {}) -> void:
	event_serial += 1
	var event: Dictionary = {"id": event_serial, "kind": kind, "seat": seat, "position": position, "at": clock}
	event.merge(extra, true)
	if kind in MAJOR_EVENTS:
		major_events.append(event)
		if major_events.size() > 22:
			major_events.pop_front()
	else:
		event_history.append(event)
		if event_history.size() > EVENT_HISTORY:
			event_history.pop_front()
	_present_event(event)

func _present_event(event: Dictionary) -> void:
	var p: Dictionary = players.get(my_seat, {})
	var current: Vector3 = p.get("pos", Vector3.ZERO)
	if is_instance_valid(effects):
		effects.play_event(event, my_seat, current, maxf(0.0, clock - float(event.get("at", clock))))
	if str(event.kind) == "player_hit" and players.has(int(event.seat)):
		var who: Dictionary = players[event.seat]
		who.rig.flash()
	combat_event.emit(event)

func _export_player(p: Dictionary) -> Dictionary:
	var cooldowns: Dictionary = {}
	var seconds: Dictionary = {}
	for slot: String in Kits.SLOTS:
		var remaining: float = float(p.cooldowns.get(slot, 0.0))
		cooldowns[slot] = clampf(remaining / maxf(0.001, float(p.lengths.get(slot, 0.0))), 0.0, 1.0)
		seconds[slot] = remaining
	if not authoritative:
		cooldowns = p.get("replica_normalized", {}).duplicate()
		seconds = p.get("replica_seconds", {}).duplicate()
	var public_view := {"boss": p.boss, "hero": p.boss, "nick": p.nickname, "nickname": p.nickname,
		"pos": p.pos, "yaw": p.yaw, "hp": p.hp, "max_hp": p.max_hp, "phase": p.phase,
		"scale": p.scale, "evolution": p.evolution, "awakened": p.awakened, "down": p.down, "dead": p.down,
		"connected": p.connected, "cooldowns": cooldowns, "cooldown_seconds": seconds, "revive_progress": p.revive_progress,
		"reviving": p.reviving, "invulnerable": (float(p.inv_until) > clock) if authoritative else bool(p.get("invulnerable", false)), "stats": p.stats.duplicate(),
		"speed": p.speed, "pose": p.pose, "pose_token": p.pose_token, "pose_age": maxf(0.0, clock - float(p.pose_clock)),
		"pose_duration": p.pose_duration, "pose_impact": p.pose_impact, "motion": p.motion_serial, "input_seq": p.input_seq,
		"pace": float(p.get("pace", p.base.get("move_speed", 8.0)))}
	var hint: Dictionary = p.get("stance_hint", {})
	if not hint.is_empty() and float(hint.get("until",0.0)) > clock:
		public_view["stance_hint"] = {"slot":str(hint.slot), "reason":str(hint.reason)}
	return public_view

func snapshot() -> Dictionary:
	var all: Dictionary = {}
	for seat: int in range(2):
		if players.has(seat):
			all[seat] = _export_player(players[seat])
	var summons: Array[Dictionary] = []
	var owned: Dictionary = {0: 0} if _solo_practice else {0: 0, 1: 0}
	for minion: Dictionary in minions:
		owned[minion.seat] = int(owned.get(minion.seat, 0)) + 1
		summons.append({"id": minion.id, "seat": minion.seat, "kind": minion.kind, "pos": minion.pos,
			"yaw": minion.yaw, "moving": minion.moving, "strike": minion.strike})
	var send: Array[Dictionary] = []
	for old: Dictionary in event_history:
		if clock - float(old.at) <= 0.90:
			send.append(old)
	for cue: Dictionary in major_events:
		if clock - float(cue.at) <= 1.18:
			send.append(cue)
	send.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	snapshot_serial += 1
	var frame := {"t": clock, "sequence": snapshot_serial, "players": all, "destruction": destruction,
		"pair_ready": _can_pair(), "pair_armed": pair_armed, "pair_window": maxf(0.0, pair_deadline - clock) if pair_armed >= 0 else 0.0,
		"events": send.duplicate(true), "event_serial": event_serial,
		"minions": summons, "minion_counts": owned, "all_down": wipe, "running": enabled}
	if _aid_gate != Recovery.Aid.NONE:
		frame["aid_gate"] = _aid_gate
	return frame

func apply_snapshot(state: Dictionary) -> void:
	if authoritative or players.is_empty():
		return
	var seq: Variant = state.get("sequence", -1)
	if not seq is int or int(seq) <= received_snapshot:
		return
	var remote: Variant = state.get("players", {})
	if not remote is Dictionary:
		return
	received_snapshot = seq
	_aid_gate = clampi(int(state.get("aid_gate", Recovery.Aid.NONE)), Recovery.Aid.NONE, Recovery.Aid.READY)
	var t: Variant = state.get("t", clock)
	if _finite_number(t):
		clock = maxf(clock, float(t))
	destruction = clampf(float(state.get("destruction", 0.0)), 0.0, 1.0)
	wipe = bool(state.get("all_down", false))
	pair_armed = clampi(int(state.get("pair_armed", -1)), -1, 1)
	pair_deadline = clock + clampf(float(state.get("pair_window", 0.0)), 0.0, PAIR_SECONDS)
	for seat: int in range(2):
		if not players.has(seat):
			continue
		var incoming: Variant = remote.get(seat, remote.get(str(seat), {}))
		if not incoming is Dictionary:
			continue
		var arr: Variant = incoming.get("pos", Vector3.ZERO)
		if not arr is Vector3 or not arr.is_finite() or absf(arr.y) > 22.0 or _flat(arr).length() > ARENA_RADIUS + 2.0:
			continue
		var p: Dictionary = players[seat]
		for key: String in ["pos", "yaw", "hp", "max_hp", "phase", "scale", "evolution", "awakened", "down", "connected",
				"revive_progress", "reviving", "speed", "pose", "stats", "input_seq", "pose_token", "pose_duration", "pose_impact", "pose_age", "invulnerable", "pace"]:
			if incoming.has(key):
				p[key] = incoming[key]
		p.motion_serial = int(incoming.get("motion", 0))
		p.replica_normalized = incoming.get("cooldowns", {})
		p.replica_seconds = incoming.get("cooldown_seconds", {})
	var summons: Variant = state.get("minions", [])
	if summons is Array:
		minions.clear()
		for m: Variant in summons:
			if m is Dictionary and m.get("pos") is Vector3 and minions.size() < MAX_MINIONS:
				minions.append(m.duplicate())
	if guest_event_serial < 0:
		guest_event_serial = int(state.get("event_serial", 0))
		return
	var events: Variant = state.get("events", [])
	if not events is Array or events.size() > 85:
		return
	for event: Variant in events:
		if event is Dictionary and event.get("id") is int and event.get("position") is Vector3 and int(event.id) > guest_event_serial:
			guest_event_serial = int(event.id)
			if absf(float(event.get("at", clock)) - clock) <= 1.0:
				_present_event(event)

func _render_bosses(delta: float) -> void:
	for seat: int in range(2):
		if not players.has(seat):
			continue
		var p: Dictionary = players[seat]
		var body: CharacterBody3D = p.body
		var rig: Node3D = p.rig
		var velocity: float = p.speed
		var yaw: float = p.yaw
		var render_state: Dictionary = p
		if not authoritative:
			var target: Vector3 = p.pos
			var snapped: bool = body.global_position.distance_to(target) > 4.6 or int(p.seen_motion) != int(p.motion_serial)
			var previous: Vector3 = body.global_position
			var motion: Vector2 = _local_movement() if seat == my_seat and enabled and input_enabled and not bool(p.down) and not bool(p.reviving) else Vector2.ZERO
			var running_pose: bool = str(p.pose) in ["idle", "walk", "run"]
			if not snapped and seat == my_seat and running_pose and motion.length_squared() > 0.02:
				target = _preview_position(p, motion)
			if snapped:
				body.global_position = target
				p.seen_motion = p.motion_serial
			else:
				body.global_position = body.global_position.lerp(target, 1.0 - exp(-(22.0 if seat == my_seat else 15.0) * delta))
			p.visual_yaw = lerp_angle(float(p.visual_yaw), yaw, 1.0 - exp(-19.0 * delta))
			yaw = p.visual_yaw
			if seat == my_seat and running_pose and enabled and input_enabled:
				yaw = lerp_angle(yaw, atan2(motion.x, motion.y) if motion.length_squared() > 0.035 else camera_yaw, 0.53)
			velocity = maxf(float(p.speed) * 0.49, _flat(body.global_position - previous).length() / maxf(0.002, delta) if not snapped else 0.0)
			if seat == my_seat and running_pose and String(p.pose) == "idle" and not snapped and motion.length_squared() > 0.035 and velocity > 0.6:
				render_state = p.duplicate()
				render_state.pose = "walk" if velocity < 5.7 or Input.is_action_pressed("bb_walk") else "run"
		rig.rotation.y = yaw
		p.visual_time = clock
		if authoritative:
			p.pose_age = maxf(0.0, clock - float(p.pose_clock))
			p.invulnerable = float(p.inv_until) > clock
		render_state.show_rescue = seat != my_seat and bool(p.down) and bool(p.connected)
		rig.paint(delta, render_state, minf(velocity, 17.0), enabled)
		_render_steps(p, render_state, body, rig, velocity)

func _render_steps(p: Dictionary, visual: Dictionary, body: CharacterBody3D, rig: Node3D, speed: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(effects):
		return
	if not enabled or float(p.scale) < 1.18 or body.global_position.y > 0.12 or speed < 1.38 or str(visual.pose) not in ["walk", "run"]:
		p.steps = {}
		return
	var measured: Array[Dictionary] = rig.foot_points()
	var footprints: Dictionary = p.steps
	var floor_y: float = body.global_position.y
	var token: float = float(Time.get_ticks_msec()) * 0.001
	for sample: Dictionary in measured:
		var key: int = int(sample.key)
		var position: Vector3 = sample.position
		var grounded: bool = position.y - floor_y <= float(sample.floor)
		var previous: Dictionary = footprints.get(key, {})
		var old: Vector3 = previous.get("pos", position + Vector3.ONE * 20.0)
		var new_plant: bool = not bool(previous.get("ground", false))
		if grounded and new_plant and old.distance_squared_to(position) > 0.29 and token - float(p.last_step) >= 0.090:
			effects.footfall(Vector3(position.x, floor_y, position.z), rig.rotation.y, float(p.scale), str(p.boss), int(p.phase))
			p.last_step = token
			old = position
		footprints[key] = {"ground": grounded, "pos": old}
	if measured.is_empty() and str(p.boss) == "glups" and token - float(p.last_step) > 0.34:
		effects.footfall(body.global_position, rig.rotation.y, float(p.scale), str(p.boss), int(p.phase))
		p.last_step = token

func _render_rescue() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(effects):
		return
	for seat: int in range(2):
		if not players.has(seat) or not players.has(1 - seat):
			continue
		var p: Dictionary = players[seat]
		var mate: Dictionary = players[1 - seat]
		if bool(p.reviving) and bool(mate.down) and not bool(p.down):
			var start: Vector3 = p.body.global_position + Vector3.UP * (1.41 + float(p.scale) * 0.66)
			var finish: Vector3 = mate.body.global_position + Vector3.UP * (0.52 + float(mate.scale) * 0.61)
			effects.rescue_link(start, finish, float(mate.revive_progress))
			return
	effects.rescue_link(Vector3.ZERO, Vector3.ZERO, 0.0)

func _preview_position(p: Dictionary, intent: Vector2) -> Vector3:
	# Cosmetic prediction only; every hit, camera cue, revive and retarget test reads p.pos.
	# Avoid foot-stutter waiting for one ENet acknowledgement, but never lead past a wall.
	var confirmed: Vector3 = p.pos
	var world_dir := Vector3(intent.x, 0, intent.y)
	var step_age: float = clampf(float(sample_seq - int(p.input_seq)) * 0.041 + sample_time * 0.7, 0.023, 0.125)
	var walk_scale: float = 0.48 if Input.is_action_pressed("bb_walk") else 1.0
	var advance: float = minf(GUEST_LEAD_CAP, float(p.get("pace", 8.0)) * step_age * walk_scale)
	var bound: Vector3 = _bounded(confirmed + world_dir * advance)
	var side: Vector3 = world_dir.normalized().cross(Vector3.UP) * clampf(float(p.base.get("physical_radius", 0.9)) * 0.82, 0.40, 1.0)
	for offset: Vector3 in [Vector3.UP * 1.0, side + Vector3.UP * 0.61, -side + Vector3.UP * 0.61]:
		if not _ray(confirmed + offset, bound + offset).is_empty():
			return confirmed
	return bound

func _paint_minions(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var current: Dictionary = {}
	for m: Dictionary in minions:
		var id: int = m.id
		current[id] = true
		var node: Node3D = minion_views.get(id)
		if not is_instance_valid(node):
			node = _make_summon(str(m.kind))
			add_child(node)
			node.global_position = m.pos
			minion_views[id] = node
		node.global_position = node.global_position.lerp(Vector3(m.pos), 1.0 - exp(-14.0 * delta))
		node.rotation.y = lerp_angle(node.rotation.y, float(m.yaw), 1.0 - exp(-15.0 * delta))
		var moving: bool = enabled and bool(m.get("moving", false))
		var gait: float = float(node.get_meta("gait", 0.0))
		gait += delta * (11.9 if moving else 3.0)
		node.set_meta("gait", gait)
		var swing: float = sin(gait) * (0.15 if moving else 0.024)
		var base: Node3D = node.get_child(0) as Node3D
		var arms: Array = node.get_meta("limbs", [])
		base.position.y = absf(swing) * 1.82
		base.rotation.z = swing * 0.8
		match str(node.get_meta("motion_style", "stride")):
			"hover":
				base.position.y += 0.49 + 0.19 * sin(gait * 0.53)
				base.rotation.y += delta * 1.91
			"squish":
				var squash: float = sin(gait) * (0.12 if moving else 0.045)
				var rest: Vector3 = base.get_meta("rest_size", Vector3.ONE)
				base.scale = rest * Vector3(1.0 + squash,1.0 - squash*1.12,1.0 + squash)
		if int(m.strike) != int(node.get_meta("strike", 0)):
			node.set_meta("age", 0.29)
			node.set_meta("strike", int(m.strike))
		var age: float = maxf(0.0, float(node.get_meta("age", 0.0)) - delta)
		node.set_meta("age", age)
		for index: int in range(arms.size()):
			arms[index].rotation.x = sin(gait + PI * index) * (0.67 if moving else 0.1) - sin(age / 0.29 * PI) * (1.1 if index % 2 == 0 else 0.71)
	for key: Variant in minion_views.keys():
		if not current.has(key):
			var old: Node3D = minion_views[key]
			old.queue_free()
			minion_views.erase(key)

func _make_summon(kind: String) -> Node3D:
	return SummonArt.make(kind)

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if from.distance_squared_to(to) < 0.00001 or not is_inside_tree() or get_world_3d() == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)

func _line_of_sight(a: Vector3, b: Vector3, elevation: float) -> bool:
	var up := Vector3.UP * elevation
	return _ray(a + up, b + up).is_empty()

func _ground(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)

func _bounded(point: Vector3) -> Vector3:
	var xz := Vector2(point.x, point.z).limit_length(ARENA_RADIUS - 0.15)
	return Vector3(xz.x, point.y, xz.y)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _finite_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_finite(float(value))

func set_camera_settings(sensitivity: float, reduced_motion: bool = false, show_numbers: bool = true, shake_enabled: bool = true) -> void:
	camera_sensitivity = clampf(sensitivity, 0.00055, 0.011)
	if is_instance_valid(effects):
		effects.reduced_motion = reduced_motion
		effects.damage_numbers = show_numbers
		effects.camera_shake_enabled = shake_enabled
		if reduced_motion or not shake_enabled:
			effects.shake = 0.0

func _can_watch_partner() -> bool:
	if not enabled or not players.has(my_seat) or not players.has(1 - my_seat):
		return false
	var mine: Dictionary = players[my_seat]
	var other: Dictionary = players[1 - my_seat]
	return bool(mine.down) and bool(mine.connected) and bool(other.connected) and not bool(other.down)

func _end_partner_view() -> void:
	if not _partner_view:
		return
	_partner_view = false
	camera_initialized = false # an immediate cut, never a sweep through the level
	partner_view_changed.emit(false)

func _toggle_partner_view() -> bool:
	if not input_enabled or not _can_watch_partner():
		return false
	if _partner_view:
		_end_partner_view()
	else:
		var other: Dictionary = players[1 - my_seat]
		_partner_orbit = Vector3(float(other.yaw), clampf(camera_pitch, 0.18, 0.8), camera_zoom)
		_partner_view = true
		camera_initialized = false
		partner_view_changed.emit(true)
	return true

func _update_camera(delta: float) -> void:
	if not is_inside_tree() or not is_instance_valid(camera) or not players.has(my_seat) or get_world_3d() == null:
		return
	if _partner_view and not _can_watch_partner():
		_end_partner_view()
	var p: Dictionary = players[1 - my_seat if _partner_view else my_seat]
	var yaw := _partner_orbit.x if _partner_view else camera_yaw
	var pitch := _partner_orbit.y if _partner_view else camera_pitch
	var zoom := _partner_orbit.z if _partner_view else camera_zoom
	var body: CharacterBody3D = p.body
	var scale_amount: float = float(p.rig.scale.x)
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(-cos(yaw), 0.0, sin(yaw))
	var focus: Vector3 = body.global_position + Vector3.UP * (1.71 * scale_amount + 0.51)
	var distance: float = zoom + maxf(0.0, scale_amount - 1.0) * 6.0
	var shift: Vector3 = -forward * cos(pitch) * distance + Vector3.UP * sin(pitch) * distance
	var destination: Vector3 = focus + shift + side * (0.85 + 0.20 * scale_amount)
	if camera_initialized:
		var camera_timing: float = effects.camera_cadence() if is_instance_valid(effects) else 1.0
		destination = _camera_anchor.lerp(destination, 1.0 - exp(-18.0 * delta * camera_timing))
	else:
		camera_initialized = true
	var shake: Vector3 = effects.camera_offset(delta) if is_instance_valid(effects) else Vector3.ZERO
	var picture: Vector2 = get_viewport().get_visible_rect().size
	var padding := CameraClearance.near_radius(camera.near, camera.fov, picture.x / maxf(1.0, picture.y), camera.keep_aspect == Camera3D.KEEP_HEIGHT)
	# Test the final shaken eye, not last frame's centreline. Retain the
	# unshaken anchor so an impact can't leak a sideways kick into the next aim.
	var allowed := _camera_guard.fraction(get_world_3d().direct_space_state, focus, destination + shake, padding)
	var eye := focus.lerp(destination + shake, allowed)
	_camera_anchor = eye - shake * allowed
	var point: Vector3 = focus + forward * 0.69 + side * 0.29 * scale_amount
	if eye.distance_squared_to(point) < 0.002:
		point += forward
	camera.look_at_from_position(eye, point, Vector3.UP)

func _register_controls() -> void:
	var keyboard: Dictionary = {"left": KEY_A, "right": KEY_D, "forward": KEY_W, "back": KEY_S,
		"q": KEY_Q, "e": KEY_E, "ultimate": KEY_R, "dash": KEY_SHIFT, "jump": KEY_SPACE, "pair": KEY_T, "revive": KEY_F, "walk": KEY_CTRL}
	for key: Variant in keyboard:
		var action := StringName("bb_" + str(key))
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var input := InputEventKey.new()
			input.physical_keycode = keyboard[key]
			InputMap.action_add_event(action, input)
	for name: String in ["primary", "special"]:
		var act := StringName("bb_" + name)
		if not InputMap.has_action(act):
			InputMap.add_action(act)
			var input := InputEventMouseButton.new()
			input.button_index = MOUSE_BUTTON_LEFT if name == "primary" else MOUSE_BUTTON_RIGHT
			InputMap.action_add_event(act, input)

func _set_mouse(capture: bool) -> void:
	if DisplayServer.get_name() == "headless" or players.is_empty():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	if enabled and input_enabled:
		_set_mouse(false)

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not input_enabled or players.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key == KEY_C and _toggle_partner_view():
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Captured camera motion is in physical pixels, independent of canvas stretch.
		var pixels: Vector2 = event.screen_relative
		if _partner_view:
			_partner_orbit.x = wrapf(_partner_orbit.x - pixels.x * camera_sensitivity, -PI, PI)
			_partner_orbit.y = clampf(_partner_orbit.y + pixels.y * camera_sensitivity * 0.82, -0.065, 1.24)
		else:
			camera_yaw = wrapf(camera_yaw - pixels.x * camera_sensitivity, -PI, PI)
			camera_pitch = clampf(camera_pitch + pixels.y * camera_sensitivity * 0.82, -0.065, 1.24)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := -1.17 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.17
		if _partner_view:
			_partner_orbit.z = clampf(_partner_orbit.z + step, 7.4, 26.0)
		else:
			camera_zoom = clampf(camera_zoom + step, 7.4, 26.0)
		return
	if _partner_view:
		return
	for action: String in ACTIONS:
		if event.is_action_pressed(StringName("bb_" + action), false):
			sample_counters[action] = int(sample_counters.get(action, 0)) + 1
			get_viewport().set_input_as_handled()
			break

func _sample_intent(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	sample_time += delta
	if sample_time < 0.041:
		return
	sample_time = fposmod(sample_time, 0.041)
	_send_intent()

func _local_movement() -> Vector2:
	if not input_enabled or _partner_view or not InputMap.has_action("bb_left"):
		return Vector2.ZERO
	var move: Vector2 = Input.get_vector("bb_left", "bb_right", "bb_back", "bb_forward")
	var forward := Vector2(sin(camera_yaw), cos(camera_yaw))
	var right := Vector2(-forward.y, forward.x)
	return forward * move.y + right * move.x

func _send_intent() -> void:
	sample_seq += 1
	var held: int = 0
	if input_enabled and not _partner_view and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_action_pressed("bb_revive"):
			held |= 1
		if Input.is_action_pressed("bb_primary"):
			held |= 2
		if Input.is_action_pressed("bb_walk"):
			held |= 4
	var data: Dictionary = {"seq": sample_seq, "move": _local_movement(),
		"yaw": camera_yaw, "pitch": camera_pitch, "held": held}
	data.merge(sample_counters)
	input_sample.emit(data)

func _clear_intentions(local_only: bool = false) -> void:
	for seat: int in range(2):
		if not players.has(seat) or (local_only and seat != my_seat):
			continue
		var p: Dictionary = players[seat]
		p.move = Vector2.ZERO
		p.held = 0
		p.buffer = {}
	if local_only and enabled and DisplayServer.get_name() != "headless":
		_send_intent()
