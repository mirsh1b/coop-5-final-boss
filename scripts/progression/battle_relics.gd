class_name BattleRelics
extends RefCounted
## One host-authoritative instance per combat world. No wall clock, packets, profile or extra nodes.

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const DuetRelics = preload("res://scripts/progression/duet_relics.gd")
const SRC := "relic"
const SKIP_SCAN := 0.45
const CLUSTER_SAMPLES := 10
const SUPPORTED := ["hit_status", "kill_burst", "kill_growth", "timed_pull", "timed_meteor"]
var _seats: Array[Dictionary] = [{}, {}]
var _combat_time: float = 0.0
var _duet := DuetRelics.new()
var tracks_duet_hits := false

func reset() -> void:
	_seats = [{}, {}]
	_combat_time = 0.0
	_duet.reset()
	tracks_duet_hits = false

func interrupt_duets() -> void:
	_duet.interrupt()

func direct_hit(world: Node3D, seat: int, enemy: Node3D, point: Vector3) -> void:
	_duet.direct_hit(world,seat,enemy,point,_combat_time)

func set_build(seat: int, stats: Dictionary) -> void:
	if not seat in [0, 1]:
		return
	var claims: Variant = stats.get("relics", [])
	if not claims is Array:
		return
	_duet.set_seat(seat,claims)
	tracks_duet_hits = _duet.tracks_hits
	var existing: Dictionary = _seats[seat]
	var live: Dictionary = {}
	for option: Variant in claims:
		if not option is String or live.has(option) or option in DuetRelics.IDS:
			continue
		var id: String = str(option)
		if existing.has(id):
			live[id] = existing[id]
			continue
		var config: Dictionary = Catalog.get_relic(id)
		var kind: String = str(config.get("kind", ""))
		if not kind in SUPPORTED:
			continue
		var first: float = float(config.get("interval", 0.0)) if kind.begins_with("timed_") else 0.0
		live[id] = {"spec": config, "left": first, "next_kill": 0.0, "kills": 0, "triggers": 0}
	_seats[seat] = live

func _actor(world: Node3D, seat: int) -> Dictionary:
	var all: Variant = world.get("players")
	if not all is Dictionary:
		return {}
	var boss: Dictionary = all.get(seat, {})
	if boss.is_empty() or not bool(boss.get("connected", false)) or bool(boss.get("down", false)):
		return {}
	return boss

func _damage(world: Node3D, seat: int, base: float) -> float:
	var factor: Variant = world.call("_mod", _actor(world, seat), "damage")
	return base * clampf(float(factor), .2, 4.2) if factor is float or factor is int else base

func step(world: Node3D, dt: float) -> void:
	if not is_instance_valid(world) or not is_finite(dt) or dt <= 0.0:
		return
	var slice: float = minf(dt, 0.25)
	_combat_time += slice
	if _duet.tracks_line: _duet.tick(world,_combat_time)
	for seat: int in [0, 1]:
		if _seats[seat].is_empty():
			continue
		var p: Dictionary = _actor(world, seat)
		if p.is_empty():
			continue
		var center: Vector3 = p.get("pos", Vector3.ZERO)
		if not center.is_finite():
			continue
		for record: Dictionary in _seats[seat].values():
			var spec: Dictionary = record.spec
			var kind: String = str(spec.get("kind", ""))
			if not kind.begins_with("timed_"):
				continue
			record.left = float(record.left) - slice
			if float(record.left) > 0.00001:
				continue
			var fired: bool = _timed(world, seat, center, spec)
			# Don't burn a cooldown during a spawn gap, or search an empty arena every physics tick.
			record.left = maxf(0.1, float(spec.get("interval", 15.0))) if fired else SKIP_SCAN

func _timed(world: Node3D, seat: int, center: Vector3, spec: Dictionary) -> bool:
	var kind: String = str(spec.kind)
	var radius: float = float(spec.get("radius", 6.0))
	var element: String = str(spec.get("element", "neutral"))
	var targets: Array = world.call("_query_enemies", center, float(spec.get("search_radius", radius)))
	if targets.is_empty():
		return false
	if kind == "timed_pull":
		world.call("_emit", "pulse", seat, center, {"radius": radius, "element": element, "relic": spec.id})
		world.call("_relic_pull", center, radius, float(spec.force))
	elif kind == "timed_meteor":
		var landing: Vector3 = _center_of_cluster(targets, radius)
		var delay: float = float(spec.get("delay", 0.72))
		world.call("_emit", "warning", seat, landing, {"radius": radius, "duration": delay, "element": element, "relic": spec.id})
		world.call("_emit", "meteor_visual", seat, landing, {"radius": radius, "duration": delay, "element": element, "relic": spec.id})
		world.call("_relic_burst", delay, seat, landing, radius, _damage(world, seat, float(spec.damage)), str(spec.status), element, float(spec.force), SRC)
	else:
		return false
	return true

func _center_of_cluster(targets: Array, radius: float) -> Vector3:
	var target: Node3D = targets[0]
	var center: Vector3 = target.global_position
	var found: int = 0
	# The authority's nearest-first list is stable; equal-density groups keep the nearer sample.
	var spread: float = radius * radius
	for i: int in range(mini(CLUSTER_SAMPLES, targets.size())):
		var pick: Node3D = targets[i]
		var pos: Vector3 = pick.global_position
		var score: int = 0
		for candidate: Node3D in targets:
			var shift: Vector3 = candidate.global_position - pos
			if shift.x * shift.x + shift.z * shift.z <= spread and absf(shift.y) < 4.3:
				score += 1
		if score > found:
			found = score
			center = pos
	return center

func on_kill(world: Node3D, seat: int, point: Vector3, source: String) -> void:
	# Secondary splash or burn from any relic and innate explosion must not mint another proc.
	if not source.is_empty() or not seat in [0, 1] or not point.is_finite() or (_seats[seat].is_empty() and not _duet.tracks_kills) or _actor(world, seat).is_empty():
		return
	if _duet.tracks_kills: _duet.direct_kill(world,seat,point,_combat_time)
	for record: Dictionary in _seats[seat].values():
		var spec: Dictionary = record.spec
		match str(spec.kind):
			"kill_burst":
				if _combat_time < float(record.next_kill):
					continue
				record.next_kill = _combat_time + float(spec.get("interval", 1.0))
				world.call("_relic_burst", .09, seat, point, float(spec.radius), _damage(world, seat, float(spec.damage)), str(spec.status), str(spec.element), float(spec.force), SRC)
			"kill_growth":
				if int(record.triggers) >= int(spec.max_triggers):
					continue
				record.kills = int(record.kills) + 1
				if int(record.kills) >= int(spec.kills):
					record.kills = 0
					record.triggers = int(record.triggers) + 1
					world.call("_relic_growth", seat, float(spec.health))
					var pos: Vector3 = _actor(world, seat).get("pos", point)
					world.call("_emit", "pulse", seat, pos, {"radius": 3.4, "element": "bone", "relic": spec.id})

func hit_status(world: Node3D, seat: int, existing: String) -> String:
	if not existing.is_empty() or not seat in [0, 1] or _actor(world, seat).is_empty():
		return existing
	for record: Dictionary in _seats[seat].values():
		var spec: Dictionary = record.spec
		if spec.get("kind", "") == "hit_status":
			return str(spec.get("status", existing))
	return existing
