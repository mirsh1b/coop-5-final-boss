extends CharacterBody3D
## The owner steps this only on the host. Proxies use apply_snapshot and _process.
signal killed(enemy: Node3D, killer_id: int)
signal enemy_event(data: Dictionary)

const Catalog = preload("res://enemies/enemy_catalog.gd")
const Pattern = preload("res://enemies/attack_pattern.gd")
const Visual = preload("res://enemies/enemy_visual.gd")
const Warning = preload("res://enemies/enemy_warning.gd")
const Deploy = preload("res://enemies/deploy_position.gd")
const Ward = preload("res://enemies/enemy_ward.gd")
const Orders = preload("res://enemies/squad_orders.gd")

var entity_id: int = 0
var kind: String = "swordsman"
var role: StringName = &"swordsman"
var wave: int = 1
var encounter: int = 0
var boss_slot: int = 0
var squad: int = 0
var label: String = "Мечник"
var hp: float = 52
var max_hp: float = 52
var boss_phase: int = 1
var elite: bool = false
var legend: bool = false
var gold: bool = false
var twin_down: bool = false
var twin_wait: float = 0.0
var revives: int = 0

var _provider: Callable
var _damage_player: Callable
var _profile: Dictionary = Catalog.get_profile("swordsman")
var _authority := true
var _sim_enabled := true
var _configured := false
var _dead := false
var _damage_scale := 1.0
var _phase_guard := 0.0
var _last_source := -1
var _hurt := 0.0
var _slow := 0.0
var _stun := 0.0
var _mark := 0.0
var _acid := 0.0
var _burn_left := 0.0
var _burn_tick := 0.0
var _burn_damage := 0.0
var _burn_source := -1
var _rally_left := 0.0
var _rally_strength := 0.0
var _barrier_left := 0.0
var _ward_left := 0.0
var _ward_radius := 0.0
var _ward_pos := Vector3.ZERO
var _ward_visual: Node3D
var _cooldown := 0.7
var _thought := 0.0
var _cast_number := 0
var _has_deployed := false
var _intent: Dictionary = {}
var _intent_time := 0.0
var _target: Dictionary = {}
# Allocated only after a real collision with optional wide, authored cover.
# Chase targets, sight checks, attacks and positions still use real physics.
var _walkaround := PackedVector3Array()
var _walkaround_body: Node
var _walkaround_goal := Vector3.ZERO
var _walkaround_stamp := -1
var _walkaround_left := 0.0
var _support: Node3D
var _screening: Node3D
var _retreat_healer: Node3D
var _retreat_left := 0.0
var _retreat_cooldown := 0.0
var _flank_left := 0.0
var _flank_cooldown := 0.0
var _flank_fallback := Vector3.BACK
var _separation := Vector3.ZERO
var _push := Vector3.ZERO
var _summon_time := 0.0
var _summons: Array[Dictionary] = []
var _skin: Node3D
var _marker: MeshInstance3D
var _shape: CollisionShape3D
var _role_tag := "idle"
var _remote_goal := Vector3.ZERO
var _remote_yaw := 0.0
var _received := false
# Presentation only. Recovery reacts to a confirmed end, never to a local
# prediction of damage. No extra network field or combat timer is needed.
var _proxy_released := false
var _proxy_frame_age := 0.0
var _proxy_last_host_left := -1.0
var _proxy_windup_held := false
var _replica_held := false
var _last_held_sample: Dictionary = {}


func configure(spec: Dictionary, targets: Callable = Callable(), hurt_player: Callable = Callable()) -> void:
	_configured = true
	_walkaround.clear()
	_walkaround_body = null
	_walkaround_left = 0.0
	_provider = targets
	_damage_player = hurt_player
	_authority = bool(spec.get("authority", true))
	entity_id = int(spec.get("id", spec.get("spawn_id", 0)))
	kind = str(spec.get("kind", "swordsman"))
	if not Catalog.TYPES.has(kind):
		kind = "swordsman"
	role = StringName(kind)
	wave = maxi(1, int(spec.get("wave", 1)))
	encounter = int(spec.get("encounter", 0))
	boss_slot = int(spec.get("boss_slot", 0))
	squad = int(spec.get("batch_id", 0))
	elite = bool(spec.get("elite", false))
	legend = bool(spec.get("legend", Catalog.is_legend(kind)))
	gold = bool(spec.get("gold", false))
	_profile = Catalog.get_profile(kind)
	label = str(spec.get("label", ""))
	if label.is_empty():
		label = str(_profile["name"])
	var start_point: Variant = spec.get("pos", position)
	if start_point is Vector3 and start_point.is_finite():
		position = Pattern.ground(start_point)
	rotation.y = float(spec.get("yaw", atan2(-position.x, -position.z)))
	max_hp = float(_profile["hp"]) * clampf(float(spec.get("hp_scale", 1.0)), 0.5, 6.0)
	hp = max_hp
	_damage_scale = clampf(float(spec.get("damage_scale", 1.0)), 0.2, 4.0)
	_cooldown = 0.52 + float(posmod(entity_id, 9)) * 0.091
	_thought = 0.0
	if is_node_ready():
		_rebuild_body()
		set_process(not _authority)


func _ready() -> void:
	if not _configured:
		configure({})
	add_to_group("combat_enemy")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_rebuild_body()
	set_physics_process(false)
	set_process(not _authority)


func _rebuild_body() -> void:
	if is_inside_tree() and _authority and (kind == "paladin" or (kind == "general" and boss_slot == 4)):
		add_to_group("enemy_ward_caster")
	elif is_in_group("enemy_ward_caster"):
		remove_from_group("enemy_ward_caster")
	if is_inside_tree() and _authority and kind == "shieldbearer":
		add_to_group("enemy_squad_screen")
	elif is_in_group("enemy_squad_screen"):
		remove_from_group("enemy_squad_screen")
	collision_layer = 4 if _authority and not _dead else 0
	collision_mask = 1 if _authority and not _dead else 0
	if _shape == null:
		_shape = CollisionShape3D.new()
		add_child(_shape)
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(_profile["radius"])
	capsule.height = maxf(2.04 * capsule.radius, float(_profile["height"]) * 0.91)
	_shape.shape = capsule
	_shape.position.y = capsule.height * 0.5 + 0.03
	if _skin == null:
		_skin = Visual.new()
		add_child(_skin)
	_skin.call("build", kind, _profile, elite, gold, boss_slot)
	if _marker == null:
		_marker = Warning.new()
		add_child(_marker)


func set_sim_enabled(enabled: bool) -> void:
	_sim_enabled = enabled


func is_alive() -> bool:
	return not _dead


func _pos() -> Vector3:
	return global_position if is_inside_tree() else position


func _emit(event_type: String, fields: Dictionary = {}) -> void:
	var payload := {"type": event_type, "enemy_id": entity_id, "kind": kind, "pos": _pos(), "wave": wave}
	payload.merge(fields, true)
	enemy_event.emit(payload)


func _phase_limit() -> int:
	if kind in ["king", "archmage", "dragon_slayer"]:
		return 3
	return 2 if kind in ["captain", "paladin"] else 1


func _next_threshold() -> float:
	var tiers := _phase_limit()
	if tiers <= boss_phase:
		return 0.0
	return max_hp * (0.66 if boss_phase == 1 and tiers == 3 else (0.50 if tiers == 2 else 0.31))


func receive_hit(amount: float, origin: Vector3, knockback: float, source: int, status: String = "") -> bool:
	if not _authority or _dead or twin_down or _phase_guard > 0.0 or not is_finite(amount) or amount <= 0.0 or not origin.is_finite():
		return false
	var damage: float = minf(max_hp * 3.0, amount)
	var angle: Vector3 = (origin - _pos()).slide(Vector3.UP).normalized()
	var front := Vector3(sin(rotation.y), 0, cos(rotation.y))
	var shield: bool = (kind == "shieldbearer" or (kind == "general" and boss_slot == 1)) and _intent.is_empty() and _stun <= 0.0 and _acid <= 0.0
	if shield and angle.dot(front) > 0.31 and status not in ["acid", "shock"]:
		damage *= 0.49
		_emit("enemy_block", {"source": source, "amount": damage})
	if kind in Orders.SCREENED and status not in ["acid", "shock"]:
		var guard: Node3D = _covering_guard(origin)
		if guard != null:
			damage *= 0.83
			guard.call("_present_shield_assist", entity_id, source, damage)
	if _has_ward_protection():
		damage *= 0.73
	if _mark > 0.0:
		damage *= 1.12
	_last_source = source if source >= 0 else _last_source
	match status:
		"burn":
			_burn_left = maxf(_burn_left, 2.4)
			if _burn_damage <= 0.0:
				_burn_tick = 0.4
			_burn_damage = maxf(_burn_damage, maxf(0.8, damage * 0.075))
			_burn_source = _last_source
		"stun":
			_stun = maxf(_stun, 0.19 if legend else 0.63)
		"slow", "ice":
			_slow = maxf(_slow, 1.29 if legend else 2.05)
		"acid":
			_slow = maxf(_slow, 1.05)
			_acid = maxf(_acid, 3.0)
		"mark":
			_mark = maxf(_mark, 2.8)
		"shock":
			_stun = maxf(_stun, 0.12 if legend else 0.32)
	if kind != "turret" and is_finite(knockback) and knockback > 0.0:
		_push = (_push - angle * minf(12.0, knockback) * (0.33 if legend else 1.0)).limit_length(14.5)
	_hurt = 0.21
	_apply_damage(damage, _last_source)
	return true


func _apply_damage(damage: float, source: int) -> void:
	if _dead or twin_down or _phase_guard > 0:
		return
	var threshold: float = _next_threshold()
	if threshold > 0 and hp - damage <= threshold:
		hp = threshold
		_enter_phase()
		return
	hp = maxf(0, hp - damage)
	if hp <= 0.0:
		if kind == "twins":
			_down_twin(source)
		else:
			_finish_death(source)


func _enter_phase() -> void:
	boss_phase += 1
	_phase_guard = 1.60 if kind in ["king", "captain"] else 0.90
	_cooldown = 1.33
	_intent.clear()
	_intent_time = 0
	_burn_left = 0
	_burn_damage = 0
	_emit("enemy_phase", {"phase": boss_phase, "label": label, "duration": 1.05})
	if kind in ["captain", "king"]:
		var kinds: Array = ["shieldbearer", "swordsman"]
		if kind == "king":
			kinds = ["shieldbearer", "fire_mage", "swordsman"] if boss_phase == 2 else ["golem", "shieldbearer", "healer", "archer"]
		_queue_support(kinds)
	if kind == "king":
		_emit("terrain_impact", {"radius": 4.2 + float(boss_phase - 2) * 1.5, "strength": 1.0, "phase": boss_phase})


func _queue_support(kinds: Array) -> void:
	_summons.clear()
	var at := _pos()
	var dots: Array[Vector3] = []
	var people := _hero_points()
	for i in kinds.size():
		var angle: float = float(i) / float(kinds.size()) * TAU + float(boss_phase) * 0.41
		var desired := at + Vector3(sin(angle), 0, cos(angle)) * (3.2 if kind == "king" else 2.8)
		var spec: Dictionary = Catalog.get_profile(kinds[i])
		var resolved: Variant = Deploy.find_open(get_world_3d() if is_inside_tree() else null,
			desired, float(spec["radius"]) + 0.16, dots, people, true)
		if not resolved is Vector3:
			continue
		dots.append(resolved)
		_summons.append({"kind": kinds[i], "pos": resolved, "wave": wave, "group": "escort",
			"hp_scale": 1.0 + mini(wave, 35) * 0.032, "damage_scale": _damage_scale})
	if not _summons.is_empty():
		_summon_time = 1.55
		_emit("summon_warning", {"positions": dots, "duration": _summon_time, "label": "Подкрепление"})


func _hero_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for target in _targets():
		result.append(target["position"])
	return result


func _other_twin() -> Node3D:
	if not is_inside_tree():
		return null
	for mate in get_tree().get_nodes_in_group("combat_enemy"):
		if mate != self and mate is Node3D and mate.get_parent() == get_parent() and mate.get("kind") == "twins" and mate.get("wave") == wave and mate.call("is_alive"):
			if int(mate.get("boss_slot")) != boss_slot:
				return mate as Node3D
	return null


func _down_twin(source: int) -> void:
	var mate := _other_twin()
	if mate == null or revives >= 3:
		_finish_death(source)
		return
	_last_source = source
	twin_down = true
	twin_wait = 9.4 + float(revives) * 1.6
	_intent.clear()
	_intent_time = 0.0
	_role_tag = "kneel"
	_emit("twin_down", {"remaining": twin_wait, "label": label})
	if bool(mate.get("twin_down")):
		mate.call("_finish_death", int(mate.get("_last_source")))
		_finish_death(source)


func _finish_death(source: int) -> void:
	if _dead:
		return
	_dead = true
	twin_down = false
	hp = 0.0
	_role_tag = "dead"
	velocity = Vector3.ZERO
	_intent.clear()
	_intent_time = 0
	_summons.clear()
	_ward_left = 0.0
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	_emit("enemy_defeated", {"source": source, "gold": gold, "legend": legend})
	killed.emit(self, source)


func heal_from_ally(amount: float) -> void:
	if _authority and not _dead and not twin_down and not legend:
		hp = minf(max_hp, hp + minf(max_hp * 0.32, maxf(0, amount)))


func rally(left: float, strength: float, barrier: bool = false) -> void:
	if not _authority or _dead or twin_down:
		return
	_rally_left = maxf(_rally_left, left)
	_rally_strength = maxf(_rally_strength, clampf(strength, 0, 0.28))
	if barrier:
		_barrier_left = maxf(_barrier_left, left)




func receive_impulse(origin: Vector3, strength: float) -> bool:
	if not _authority or _dead or twin_down or kind == "turret" or not origin.is_finite() or not is_finite(strength) or strength <= 0:
		return false
	var aim := (_pos() - origin).slide(Vector3.UP).normalized()
	_push = (_push + aim * minf(12, strength) * (0.33 if legend else 1.0)).limit_length(14.5)
	return true


func _targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	if not _provider.is_valid():
		return targets
	var received: Variant = _provider.call()
	if not received is Array:
		return targets
	for entry in received:
		if not entry is Dictionary:
			continue
		var point: Variant = entry.get("position", entry.get("pos", null))
		var seat := int(entry.get("id", entry.get("seat", -1)))
		var usable := bool(entry.get("alive", true)) and not bool(entry.get("down", false)) and not bool(entry.get("dead", false)) and bool(entry.get("connected", true))
		if seat < 0 or seat > 1 or not usable or not point is Vector3 or not point.is_finite():
			continue
		targets.append({
			"id": seat, "position": point,
			"hp": float(entry.get("hp", 1.0)), "max_hp": maxf(1, float(entry.get("max_hp", 1.0))),
		})
		var facing: Variant = entry.get("forward")
		var yaw: Variant = entry.get("yaw")
		if facing is Vector3 and facing.is_finite() and facing.length_squared() >= 0.30:
			targets[-1]["forward"] = facing.slide(Vector3.UP).normalized()
		elif (yaw is float or yaw is int) and is_finite(float(yaw)):
			targets[-1]["forward"] = Orders.forward(float(yaw))
	return targets


func _choose_target(rows: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var score := INF
	for row in rows:
		var point: Vector3 = row["position"]
		var d: float = _pos().distance_to(point)
		var health: float = clampf(float(row["hp"]) / float(row["max_hp"]), 0.0, 1.0)
		var preference: float = Orders.target_bias(kind, health)
		if int(row["id"]) == int(_target.get("id", -1)):
			preference -= 1.8
		if d + preference < score:
			score = d + preference
			best = row
	return best


func _allies() -> Array[Node3D]:
	var friends: Array[Node3D] = []
	if not is_inside_tree():
		return friends
	for entity in get_tree().get_nodes_in_group("combat_enemy"):
		if entity != self and entity is Node3D and entity.get_parent() == get_parent() and entity.has_method("is_alive") and entity.call("is_alive") and not bool(entity.get("twin_down")):
			friends.append(entity as Node3D)
	return friends


func _consider_support(friends: Array[Node3D]) -> Node3D:
	var skill: String = str(_profile["skill"])
	if skill not in ["heal", "rally", "paladin", "general"]:
		return null
	if skill == "general" and boss_slot != 4:
		return null
	var best: Node3D
	var score: float = INF
	for ally in friends:
		var d: float = _pos().distance_to(ally.global_position)
		if d > (9.2 if skill == "heal" else 6.1):
			continue
		var ratio: float = float(ally.get("hp")) / maxf(1, float(ally.get("max_hp")))
		if skill == "heal" and (ratio > 0.82 or bool(ally.get("legend"))):
			continue
		var cost: float = ratio * 2.3 + d * 0.12
		if cost < score:
			best = ally
			score = cost
	return best


func _crowd_offset(friends: Array[Node3D]) -> Vector3:
	var total := Vector3.ZERO
	for ally in friends:
		var diff: Vector3 = (_pos() - ally.global_position).slide(Vector3.UP)
		var ds: float = diff.length_squared()
		if ds > 0.0003 and ds < 2.05:
			total += diff.normalized() * (1.0 - sqrt(ds / 2.05))
	return total.limit_length(0.92)


func _reconsider_formation(friends: Array[Node3D]) -> void:
	if kind == "shieldbearer":
		var pick: Node3D
		var best := INF
		for ally in friends:
			if str(ally.get("kind")) not in Orders.SCREENED:
				continue
			var d: float = _pos().distance_to(ally.global_position)
			if d > 7.8:
				continue
			var same_squad_bonus := 0.85 if squad > 0 and int(ally.get("squad")) == squad else 0.0
			var stick := 0.6 if ally == _screening else 0.0
			if d - same_squad_bonus - stick < best:
				pick = ally
				best = d - same_squad_bonus - stick
		_screening = pick
	if legend or kind in ["healer", "turret", "siege", "berserker"] or _retreat_cooldown > 0.0 or hp > max_hp * 0.37:
		return
	var healer: Node3D
	var nearest := 11.0
	for ally in friends:
		if str(ally.get("kind")) != "healer":
			continue
		var d: float = _pos().distance_to(ally.global_position)
		if d < nearest:
			nearest = d
			healer = ally
	if healer != null:
		_retreat_healer = healer
		_retreat_left = 3.55
		_retreat_cooldown = 10.0


func _covering_guard(strike_from: Vector3) -> Node3D:
	if not is_inside_tree():
		return null
	for mate in get_tree().get_nodes_in_group("enemy_squad_screen"):
		if mate != self and mate.get_parent() == get_parent() and mate.has_method("_can_screen") and mate.call("_can_screen", self, strike_from):
			return mate as Node3D
	return null


func _can_screen(friend: Node3D, strike_from: Vector3) -> bool:
	return (_authority and not _dead and _screening == friend and _retreat_left <= 0
		and _stun <= 0 and _intent.is_empty()
		and Orders.is_between(strike_from, friend.global_position, _pos(), Orders.forward(rotation.y)))


func _present_shield_assist(ally_id: int, source: int, amount: float) -> void:
	_hurt = maxf(_hurt, 0.09)
	_emit("enemy_block", {"source": source, "amount": amount, "protected_id": ally_id})


func _move_formation(dt: float, aim: Vector3, dir: Vector3, reach: float, distance: float, speed: float) -> bool:
	if _retreat_left > 0.0:
		if not is_instance_valid(_retreat_healer) or not _retreat_healer.call("is_alive") or hp >= max_hp * 0.62:
			_retreat_left = 0.0
		elif distance > reach * 0.64 or _cooldown > 0.0:
			var destination: Vector3 = _retreat_healer.global_position
			var toward: Vector3 = Pattern.direction(_pos(), destination) if _pos().distance_squared_to(destination) > 2.15 else Vector3.ZERO
			_face(toward if toward.length_squared() > 0.01 else dir, dt)
			_role_tag = "retreat"
			_present(dt, _travel(dt, toward + _separation * 0.34, speed * 1.03))
			return true
	if kind == "shieldbearer" and distance > reach * 0.97 and is_instance_valid(_screening) and _screening.call("is_alive"):
		var ally_position: Vector3 = _screening.global_position
		if ally_position.distance_squared_to(aim) >= 5.3 and ally_position.distance_squared_to(_pos()) <= 63.0:
			var line := Pattern.direction(ally_position, aim)
			var side := Vector3(line.z, 0, -line.x) * (0.30 if entity_id % 2 == 0 else -0.30)
			var ideal := Pattern.ground(ally_position + line * 1.84 + side)
			var amount := (ideal - _pos()).slide(Vector3.UP)
			var toward := amount.limit_length(0.92) if amount.length_squared() > 0.10 else Vector3.ZERO
			_face(dir, dt)
			_role_tag = "screen"
			_present(dt, _travel(dt, toward + _separation * 0.25, speed))
			return true
	if kind == "assassin" and distance > 0.73 and distance < 9.8:
		var radial := -dir
		if _flank_cooldown <= 0 and _cooldown < 0.32:
			_flank_fallback = radial
			var heading: Vector3 = _target.get("forward", radial)
			if radial.dot(-heading) < 0.42:
				_flank_left = 1.43
				_flank_cooldown = 5.7
		if _flank_left > 0:
			var heading: Vector3 = _target.get("forward", _flank_fallback)
			if heading.length_squared() < 0.10:
				heading = _flank_fallback
			if radial.dot(-heading) > 0.61:
				_flank_left = 0.0
			else:
				var orbit := Orders.curve_around(radial, heading, distance, 1.0 if entity_id % 2 == 0 else -1.0)
				_face(orbit, dt)
				_role_tag = "flank"
				_present(dt, _travel(dt, orbit, speed))
				return true
	return false


func _cover_clear(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree() or from.distance_squared_to(to) < 0.015:
		return true
	var scene := get_world_3d()
	if scene == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.64, to + Vector3.UP * 0.64, 1, [get_rid()])
	return scene.direct_space_state.intersect_ray(query).is_empty()


func _face(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.006:
		return
	rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1, delta * 10.0))


func _travel(delta: float, toward: Vector3, speed: float) -> float:
	if kind == "turret":
		velocity = Vector3.ZERO
		return 0.0
	var start := _pos()
	var direction := toward.slide(Vector3.UP)
	if direction.length_squared() > 1:
		direction = direction.normalized()
	if not _walkaround.is_empty():
		_walkaround_left -= delta
		var goal: Vector3 = _target.get("position",start)
		if _walkaround_left <= 0.0 or goal.distance_squared_to(_walkaround_goal)>12.25 or not is_instance_valid(_walkaround_body) or int(_walkaround_body.call("arena_detour_revision"))!=_walkaround_stamp:
			_walkaround.clear()
		else:
			while not _walkaround.is_empty() and (start-_walkaround[0]).slide(Vector3.UP).length_squared()<.10:
				_walkaround.remove_at(0)
			# Don't move an actor deliberately holding its ground (or idle in its cast).
			if not _walkaround.is_empty() and direction.length_squared()>.09:
				direction = (_walkaround[0] - start).slide(Vector3.UP).normalized() * direction.length()
	var desired: Vector3 = direction * speed + _push
	if Vector2(start.x, start.z).length() > 30.6:
		desired += Pattern.direction(start, Vector3.ZERO) * 3.0
	velocity = desired
	if desired.length_squared() > 0.0004:
		if is_inside_tree():
			var slide := move_and_collide(desired * delta)
			if slide:
				var barrier := slide.get_collider() as Node
				if _walkaround.is_empty() and is_instance_valid(barrier) and barrier.has_method(&"arena_chase_detour") and _target.has("position"):
					var target_pos: Vector3 = _target.position
					if direction.dot((target_pos-start).slide(Vector3.UP).normalized())>.45:
						_walkaround = barrier.call(&"arena_chase_detour",start,target_pos,float(_profile.get("radius",.60)),entity_id)
						if not _walkaround.is_empty():
							_walkaround_body=barrier
							_walkaround_stamp=int(barrier.call(&"arena_detour_revision"))
							_walkaround_goal=target_pos
							_walkaround_left=7.5
				var remainder: Vector3 = slide.get_remainder().slide(slide.get_normal())
				if remainder.length_squared() > 0.0004:
					move_and_collide(remainder)
				elif direction.length_squared() > 0.09:
					var wall: Vector3 = slide.get_normal()
					var along := Vector3(wall.z, 0, -wall.x) * (1 if posmod(entity_id, 2) == 0 else -1)
					move_and_collide(along * speed * delta * 0.56)
		else:
			position += desired * delta
	_push = _push.lerp(Vector3.ZERO, minf(1.0, delta * 5.7))
	return _pos().distance_to(start)


func _begin_cast(at: Vector3) -> void:
	var target: Vector3 = _support.global_position if is_instance_valid(_support) and kind == "healer" else at
	_intent = Pattern.make(str(_profile["skill"]), _pos(), target, _cast_number, boss_phase, boss_slot,
		float(_profile["windup"]), float(_profile["damage"]) * _damage_scale * (1 + _rally_strength if _rally_left > 0 else 1), float(_profile["reach"]), is_instance_valid(_support))
	if kind == "engineer" and not _has_deployed:
		var direction := Pattern.direction(_pos(), at)
		var construction: Variant = Deploy.find_open(get_world_3d() if is_inside_tree() else null,
			_pos() + direction * 2.15, 0.56, [_pos()], _hero_points())
		if construction is Vector3 and _pos().distance_squared_to(construction) <= 19.36:
			_intent = Pattern.construction(_pos(), construction)
	_cast_number += 1
	_intent_time = float(_intent["duration"])
	_role_tag = "windup"
	_emit("attack_warning", {"telegraph": _intent.duplicate(true), "duration": _intent_time, "cast_id": _cast_number})


func _ward_contains(at: Vector3) -> bool:
	return not _dead and _ward_left > 0 and _ward_radius > 0 and _ward_pos.distance_squared_to(Pattern.ground(at)) <= _ward_radius * _ward_radius


func _has_ward_protection() -> bool:
	if _barrier_left > 0 or _ward_contains(_pos()):
		return true
	if not is_inside_tree():
		return false
	for friend in get_tree().get_nodes_in_group("enemy_ward_caster"):
		if friend != self and friend.get_parent() == get_parent() and friend.has_method("_ward_contains"):
			if friend.call("_ward_contains", _pos()):
				return true
	return false


func _heal_or_rally(intent: Dictionary) -> int:
	var touched := 0
	var skill: String = str(_profile["skill"])
	var sanctuary: bool = str(intent["flavor"]) == "sanctuary"
	if sanctuary:
		_ward_pos = intent["pos"]
		_ward_radius = float(intent["radius"])
		_ward_left = 4.6
	for ally in _allies():
		if not Pattern.contains(intent, ally.global_position, 0.16):
			continue
		if skill == "heal":
			if is_instance_valid(_support) and ally == _support:
				ally.call("heal_from_ally", 17.0 + float(wave) * 0.36)
				touched += 1
		else:
			ally.call("rally", 4.6, 0.19, skill != "rally" and not sanctuary)
			touched += 1
	return touched


func _land_cast() -> void:
	if _intent.is_empty():
		return
	var strike: Dictionary = _intent
	_intent = {}
	_intent_time = 0
	_role_tag = "recover"
	var count := 0
	if str(strike["flavor"]) == "gear_build":
		_has_deployed = true
		_emit("summon", {"units": [{"kind": "turret", "pos": strike["pos"], "wave": wave,
			"group": "construct", "hp_scale": 1.0 + mini(wave, 35) * 0.021, "damage_scale": _damage_scale}]})
	elif bool(strike["support"]):
		count = _heal_or_rally(strike)
	else:
		var impact: Vector3 = strike["pos"]
		for person: Dictionary in _targets():
			var at: Vector3 = person["position"]
			if str(strike["shape"]) in ["arc", "line"] and at.y > 1.28:
				continue
			if Pattern.contains(strike, at) and _cover_clear(impact, at):
				var status: String = str(strike["status"])
				var flavor: String = str(strike["flavor"])
				if _damage_player.is_valid():
					_damage_player.call(int(person["id"]), float(strike["damage"]), impact, status if not status.is_empty() else flavor)
				count += 1
		if bool(strike["terrain"]):
			_emit("terrain_impact", {"pos": impact, "radius": float(strike["radius"]), "strength": 0.9, "phase": boss_phase})
		if bool(strike["charge"]):
			var end: Vector3 = strike["end"]
			var dir: Vector3 = Pattern.direction(_pos(), end)
			var amount: float = minf(4.3 if kind == "rider" else 2.9, _pos().distance_to(end))
			if amount > 0.18:
				_push = (_push + dir * amount * 4.2).limit_length(14.5)
	_emit("enemy_attack", {"telegraph": strike, "hit_count": count, "cast_id": _cast_number})
	_cooldown = float(_profile["recover"])
	if kind == "berserker" and hp < max_hp * 0.43:
		_cooldown *= 0.67


func _decay(delta: float) -> void:
	_hurt = maxf(0, _hurt - delta)
	_slow = maxf(0, _slow - delta)
	_stun = maxf(0, _stun - delta)
	_mark = maxf(0, _mark - delta)
	_acid = maxf(0, _acid - delta)
	_phase_guard = maxf(0, _phase_guard - delta)
	_rally_left = maxf(0, _rally_left - delta)
	_barrier_left = maxf(0, _barrier_left - delta)
	_ward_left = maxf(0.0, _ward_left - delta)
	_retreat_left = maxf(0.0, _retreat_left - delta)
	_retreat_cooldown = maxf(0.0, _retreat_cooldown - delta)
	_flank_left = maxf(0.0, _flank_left - delta)
	_flank_cooldown = maxf(0.0, _flank_cooldown - delta)
	if _burn_left > 0:
		_burn_left -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick += 0.40
			var before: float = hp
			var source: int = _burn_source
			_apply_damage(_burn_damage, source)
			var amount: float = maxf(0.0, before - hp)
			if amount > 0.0 and source in [0, 1]:
				_emit("periodic_damage", {"source": source, "amount": amount, "element": "fire"})
		if _burn_left <= 0.0:
			_burn_damage = 0
	if not _summons.is_empty():
		_summon_time -= delta
		if _summon_time <= 0.0:
			var ready: Array[Dictionary] = _summons.duplicate(true)
			_summons.clear()
			_emit("summon", {"units": ready})


func _update_twin(delta: float) -> void:
	twin_wait = maxf(0, twin_wait - delta)
	var mate := _other_twin()
	if mate == null or bool(mate.get("twin_down")):
		if mate != null:
			mate.call("_finish_death", int(mate.get("_last_source")))
		_finish_death(_last_source)
	elif twin_wait <= 0.0:
		twin_down = false
		revives += 1
		hp = max_hp * 0.37
		_cooldown = 1.15
		_hurt = 0.14
		_emit("twin_revived", {"label": label, "revives": revives})


func step_host(delta: float) -> void:
	if not _authority or not _sim_enabled or not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(0.14, delta)
	if _dead:
		_present(dt, 0)
		return
	if twin_down:
		_update_twin(dt)
		_present(dt, 0)
		return
	_decay(dt)
	if _dead or twin_down:
		_present(dt, 0)
		return

	if not _intent.is_empty():
		var released := false
		if _stun <= 0.0:
			_intent_time -= dt
			if _intent_time <= 0.0:
				_land_cast()
				released = true
		_present(dt, _travel(dt, Vector3.ZERO, 0), released)
		return
	_cooldown = maxf(0.0, _cooldown - dt)
	_thought -= dt
	if _thought <= 0:
		_thought = 0.18 + float(posmod(entity_id, 7)) * 0.012
		_target = _choose_target(_targets())
		var friends: Array[Node3D] = _allies()
		_support = _consider_support(friends)
		_separation = _crowd_offset(friends)
		_reconsider_formation(friends)
	if _target.is_empty() or _stun > 0.0 or _phase_guard > 0:
		_role_tag = "idle"
		_present(dt, _travel(dt, Vector3.ZERO, 0))
		return
	var aim: Vector3 = _target["position"]
	var flat_distance: float = _pos().distance_to(Pattern.ground(aim))
	var dir: Vector3 = Pattern.direction(_pos(), aim)
	var reach: float = float(_profile["reach"])
	var speed: float = float(_profile["speed"]) * (0.68 if _slow > 0 else 1.0) * (1.17 if kind == "berserker" and hp < max_hp * 0.43 else 1.0)
	if _move_formation(dt, aim, dir, reach, flat_distance, speed):
		return
	var can_aid: bool = is_instance_valid(_support) and str(_profile["skill"]) in ["heal", "rally", "paladin", "general"]
	# A failed cast check and the next movement check use the same points
	# and unchanged physics space. Reuse only that blocked result in this step.
	var blocked_at_cast := false
	if _cooldown <= 0.0 and (can_aid or flat_distance <= reach):
		blocked_at_cast = not can_aid and not _cover_clear(_pos(), aim)
		if not blocked_at_cast:
			_face(dir, dt)
			_begin_cast(aim)
			_present(dt, 0.0)
			return
	var is_ranged: bool = kind in ["archer", "fire_mage", "frost_mage", "healer", "banner", "engineer", "siege", "hunter", "archmage", "dragon_slayer"]
	var movement := Vector3.ZERO
	if flat_distance > (reach * 0.74 if is_ranged else reach * 0.83) or blocked_at_cast or not _cover_clear(_pos(), aim):
		movement = dir
	elif is_ranged and flat_distance < reach * 0.44 and _cooldown > 0.24 and _cooldown < 0.90 and Vector2(_pos().x, _pos().z).length() < 28.2:
		movement = -dir * 0.65
	_face(dir, dt)
	var travelled: float = _travel(dt, movement + _separation * 0.50, speed)
	_role_tag = "walk" if travelled > 0.003 else "idle"
	_present(dt, travelled)


func _present(delta: float, moved: float, released: bool = false) -> void:
	var windup: float = 0.0 if _intent.is_empty() else clampf(1.0 - _intent_time / maxf(0.01, float(_intent.get("duration", 1.0))), 0, 1)
	if _skin != null:
		_skin.call("pose", delta, moved, windup, boss_phase, _hurt, twin_down, _dead, not _intent.is_empty(), released, bool(_intent.get("support",false)))
	if _marker != null:
		_marker.call("update_marker", _intent, windup)
	if _ward_left > 0 and _ward_visual == null and is_inside_tree():
		_ward_visual = Ward.new()
		add_child(_ward_visual)
	if _ward_visual != null:
		_ward_visual.call("update_ward", _ward_pos, _ward_radius, _ward_left)


func snapshot() -> Dictionary:
	var state := {
		"id": entity_id, "kind": kind, "pos": _pos(), "hp": hp, "max_hp": max_hp, "yaw": rotation.y,
		"windup": _intent_time, "telegraph": _intent.duplicate(true), "boss_phase": boss_phase,
		"phase": boss_phase, "mode": _role_tag, "dead": _dead, "twin_down": twin_down, "twin_wait": twin_wait,
		"elite": elite, "legend": legend, "gold": gold, "label": label, "hurt": _hurt,
		"wave": wave, "encounter": encounter, "boss_slot": boss_slot, "rallied": _rally_left > 0.0,
	}
	if _ward_left > 0:
		state["ward"] = {"pos": _ward_pos, "radius": _ward_radius, "left": _ward_left}
	return state


func set_replica_hold(held: bool) -> void:
	if _authority or _replica_held == held:
		return
	_replica_held = held
	_last_held_sample = {}
	if held:
		_sample_held_pose()


func _sample_held_pose() -> void:
	if not _received or not is_inside_tree():
		return
	# Do not hide a genuine warning or keep interpolating the weapon after
	# the two players have been shown a frozen countdown. Sample confirmed
	# positions/cast progress, never advance an attack to contact locally.
	global_position = _remote_goal
	rotation.y = _remote_yaw
	_present(0.0, 0.0, _proxy_released)
	_proxy_released = false


func apply_snapshot(data: Dictionary) -> void:
	if _replica_held and not _last_held_sample.is_empty() and _last_held_sample == data:
		return
	var target: Variant = data.get("pos", null)
	if not target is Vector3 or not target.is_finite():
		return
	if not _received:
		var config: Dictionary = data.duplicate()
		config["authority"] = false
		configure(config)
		_received = true
	elif _authority:
		return
	_remote_goal = target
	_remote_yaw = float(data.get("yaw", rotation.y))
	if _pos().distance_to(_remote_goal) > 7.0:
		if is_inside_tree():
			global_position = _remote_goal
		else:
			position = _remote_goal
	max_hp = maxf(1, float(data.get("max_hp", max_hp)))
	hp = clampf(float(data.get("hp", hp)), 0, max_hp)
	_dead = bool(data.get("dead", hp <= 0.0)) and not bool(data.get("twin_down", false))
	twin_down = bool(data.get("twin_down", false))
	twin_wait = float(data.get("twin_wait", 0.0))
	_hurt = maxf(0, float(data.get("hurt", 0.0)))
	var previous_phase := boss_phase
	boss_phase = clampi(int(data.get("boss_phase", data.get("phase", 1))), 1, 3)
	_role_tag = str(data.get("mode", "idle"))
	var incoming: Variant = data.get("telegraph", {})
	var was_winding := not _intent.is_empty()
	var host_left := maxf(0, float(data.get("windup", 0)))
	# During a stun the authoritative cast clock stays still across frames.
	# Don't repeatedly run ahead, then jerk the rig backward. A duplicate
	# first snapshot in the same frame counts as just one sample.
	if not was_winding or not is_equal_approx(host_left, _proxy_last_host_left) or incoming != _intent:
		_proxy_windup_held = false
	elif _proxy_frame_age > 0.0:
		_proxy_windup_held = true
	_proxy_last_host_left = host_left
	_intent = incoming.duplicate(true) if incoming is Dictionary else {}
	if not _intent.is_empty() or _dead or twin_down or previous_phase != boss_phase:
		_proxy_released = false
	elif was_winding:
		_proxy_released = true
	_proxy_frame_age = 0.0
	_intent_time = host_left
	_ward_left = 0.0
	var ward: Variant = data.get("ward", {})
	if ward is Dictionary and not _dead:
		var anchor: Variant = ward.get("pos")
		var radius := float(ward.get("radius", 0))
		var left := float(ward.get("left", 0))
		if anchor is Vector3 and anchor.is_finite() and is_finite(radius) and is_finite(left):
			_ward_pos = Pattern.ground(anchor)
			_ward_radius = clampf(radius, 0.0, 7.0)
			_ward_left = clampf(left, 0.0, 4.6)
	if _replica_held:
		_last_held_sample = data.duplicate(true)
		_sample_held_pose()


func _process(delta: float) -> void:
	if _authority or not _received or _replica_held:
		return
	var before := _pos()
	var blend: float = 1.0 - exp(-14.0 * delta)
	global_position = global_position.lerp(_remote_goal, blend)
	rotation.y = lerp_angle(rotation.y, _remote_yaw, blend)
	_hurt = maxf(0, _hurt - delta)
	_ward_left = maxf(0.0, _ward_left - delta)
	_proxy_frame_age += delta
	if not _proxy_windup_held or _proxy_frame_age > 0.24:
		_intent_time = maxf(0, _intent_time - delta)
	# A stun can hold the cast: wait for the next host snapshot before
	# playing its release. Don't leave a stale marker on a dead connection.
	if _intent_time <= 0.0 and _proxy_frame_age > 0.24:
		_intent.clear()
	_present(delta, before.distance_to(_pos()), _proxy_released)
	_proxy_released = false
