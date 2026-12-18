extends RefCounted
## Host-local, per-run state. No profile writes, no extra inputs/RPCs, no passive
## stat modifiers. Both copies of an item share one cooldown, not two procs.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const RELAY := "relay_seal"
const BELL := "wake_bell"
const WIRE := "storm_wire"
const IDS := [RELAY, BELL, WIRE]
const MAX_TAGS := 12
const SCAN_PERIOD := 0.16
const MAX_SAMPLES := 18
const BRACE_MOVE_SQ := 0.81
const CROSS_DEADBAND := 0.32
var slots: Array[Dictionary] = [{},{}]
var recovery := {}
var chains: Array[Dictionary] = [{},{}]
var wire := {}
var wire_turn := 0 # Only decides credit if both players individually obtained the shared trap.
var scan_at := 0.0
var prime_visual_at := 0.0
var tracks_hits := false
var tracks_kills := false
var tracks_line := false

func reset() -> void:
	slots = [{},{}]
	wire_turn = 0
	recovery.clear()
	interrupt()
	tracks_hits = false
	tracks_kills = false
	tracks_line = false

func interrupt() -> void:
	# A paused view is not an attack. Preserve already-paid cooldowns, but never
	# treat a reconnect, wave handover or teleport as an enemy crossing a line.
	chains = [{},{}]
	wire.clear()
	scan_at = 0.0
	prime_visual_at = 0.0

func set_seat(seat: int, claims: Array) -> void:
	var owned := {}
	for id: String in IDS:
		if claims.has(id): owned[id] = slots[seat].get(id,{})
		if owned.has(id) and owned[id].is_empty(): owned[id] = Catalog.get_relic(id)
	if not owned.has(RELAY): chains[seat].clear()
	# Remember the first *actual* holder, not the numerical host. Repeated
	# build sync/rejoin must never steal or reset an existing seat's turn.
	if owned.has(WIRE) and not tracks_line: wire_turn = seat
	slots[seat] = owned
	tracks_hits = slots[0].has(RELAY) or slots[1].has(RELAY)
	tracks_kills = slots[0].has(BELL) or slots[1].has(BELL)
	tracks_line = slots[0].has(WIRE) or slots[1].has(WIRE)
	if not tracks_line: wire.clear()

func _pair(world: Node3D, both_up: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not bool(world.get("authoritative")) or not bool(world.get("enabled")) or bool(world.get("wipe")): return result
	var players: Dictionary = world.get("players")
	for seat: int in [0,1]:
		var p: Dictionary = players.get(seat,{})
		if not p.get("connected",false) or (both_up and p.get("down",true)): return []
		var pos: Vector3 = p.get("pos",Vector3.INF)
		if not pos.is_finite(): return []
		result.append(p)
	return result

func direct_hit(world: Node3D, seat: int, enemy: Node3D, at: Vector3, now: float) -> void:
	if not tracks_hits or now < float(recovery.get(RELAY,0.0)): return
	var pair := _pair(world,true)
	if pair.size() != 2:
		chains[0].clear(); chains[1].clear()
		return
	var key := enemy.get_instance_id()
	var surviving := bool(world.call("_enemy_alive",enemy))
	for owner: int in [0,1]:
		if not slots[owner].has(RELAY): continue
		var spec: Dictionary = slots[owner][RELAY]
		var tags: Dictionary = chains[owner]
		var tag: Dictionary = tags.get(key,{})
		if not tag.is_empty() and now > float(tag.expires):
			tags.erase(key)
			tag = {}
		if tag.is_empty():
			if seat == owner and surviving:
				if tags.size() >= MAX_TAGS: tags.erase(tags.keys()[0])
				tags[key] = {"stage":1,"expires":now+float(spec.window)}
			continue
		if seat == owner and int(tag.stage) == 1 and surviving:
			# The most recent genuine opening hit starts the time window. A
			# player already attacking shouldn't lose a valid recent three-hit
			# exchange merely because their first hit was several seconds ago.
			tag.expires = now + float(spec.window)
			tags.erase(key); tags[key] = tag
		elif seat != owner and int(tag.stage) == 1 and surviving:
			tag.stage = 2
			# One thin return cue tells the owner which body the ally primed.
			# Multi-target swings do not emit a fan of overlapping beams.
			if now >= prime_visual_at:
				prime_visual_at = now + 0.85
				world.call("_emit","beam",owner,at+Vector3.UP*1.35,{"end":Vector3(pair[owner].pos)+Vector3.UP*0.95,"width":0.22,"element":"pair","relic_signal":RELAY})
		elif seat == owner and int(tag.stage) == 2:
			# Consume before publishing or scheduling any follow-up effect.
			recovery[RELAY] = now + float(spec.interval)
			chains[0].clear(); chains[1].clear()
			world.call("_emit","pulse",owner,at,{"radius":float(spec.radius),"element":"pair","relic":RELAY})
			# Keep the actual contact floor. The generic old relic burst
			# projects to ground zero, which would hit a different level.
			world.call("_queue",0.08,{"op":"burst","seat":owner,"position":at,"radius":float(spec.radius),"damage":float(spec.damage),"status":"stun","element":"pair","knockback":5.0,"source":"duet_relic"})
			return
		elif not surviving: tags.erase(key)

func direct_kill(world: Node3D, seat: int, point: Vector3, now: float) -> void:
	if not tracks_kills or not slots[seat].has(BELL) or now < float(recovery.get(BELL,0.0)): return
	var pair := _pair(world,false)
	if pair.size() != 2 or pair[seat].get("down",true) or not pair[1-seat].get("down",false): return
	var spec: Dictionary = slots[seat][BELL]
	var anchor: Vector3 = pair[1-seat].pos
	var caster: Vector3 = pair[seat].pos
	if anchor.distance_squared_to(point) > pow(float(spec.kill_near),2) or anchor.distance_squared_to(caster) > pow(float(spec.reach),2): return
	if not bool(world.call("_line_of_sight",caster,anchor,1.15)) or not bool(world.call("_line_of_sight",point,anchor,1.15)): return
	var nearby: Array = world.call("_query_enemies",anchor,float(spec.radius))
	var moved := 0
	for i: int in range(mini(MAX_SAMPLES,nearby.size())):
		var actor: Node3D = nearby[i]
		if moved >= 12: break
		if not actor.has_method("receive_impulse"): continue
		var from := anchor
		if (actor.global_position-anchor).slide(Vector3.UP).length_squared() < 0.04:
			var away := (anchor-caster).slide(Vector3.UP).normalized()
			from = actor.global_position - (away if away.length_squared()>0.5 else Vector3.RIGHT)
		if bool(actor.call("receive_impulse",from,float(spec.force))): moved += 1
	if moved == 0: return # A dead victim or an immovable turret isn't a rescued corridor.
	recovery[BELL] = now + float(spec.interval)
	world.call("_emit","pulse",seat,anchor,{"radius":float(spec.radius),"element":"bone","relic":BELL})

static func projection(point: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var axis := Vector2(b.x-a.x,b.z-a.z)
	var local := Vector2(point.x-a.x,point.z-a.z)
	return Vector2(local.dot(axis)/maxf(0.001,axis.length_squared()), axis.cross(local)/maxf(0.001,axis.length()))

func tick(world: Node3D, now: float) -> void:
	if not tracks_line or now < scan_at: return
	scan_at = now + SCAN_PERIOD
	if now < float(recovery.get(WIRE,0.0)): return
	var pair := _pair(world,true)
	if pair.size() != 2:
		wire.clear()
		return
	var owner := wire_turn if slots[wire_turn].has(WIRE) else 1-wire_turn
	var spec: Dictionary = slots[owner][WIRE]
	var a: Vector3 = pair[0].pos
	var b: Vector3 = pair[1].pos
	var gap := a.distance_to(b)
	if gap < float(spec.min_range) or gap > float(spec.max_range) or absf(a.y-b.y)>2.0 or not bool(world.call("_line_of_sight",a,b,1.15)):
		wire.clear()
		return
	if wire.is_empty() or a.distance_squared_to(wire.a)>BRACE_MOVE_SQ or b.distance_squared_to(wire.b)>BRACE_MOVE_SQ:
		wire = {"a":a,"b":b,"at":now+float(spec.brace),"armed":false,"preview_at":now,"memory":{}}
		return
	if now < float(wire.at): return
	# Once armed the line is fixed, not a sweeper attached to two moving players.
	a = wire.a; b = wire.b
	if not wire.armed or now >= float(wire.preview_at):
		var first := not bool(wire.armed)
		wire.armed = true
		wire.preview_at = now + 0.80
		world.call("_emit","beam",owner,a+Vector3.UP*0.72,{"end":b+Vector3.UP*0.72,"width":0.24,"element":"storm","relic":WIRE,"armed":first,"wire_preview":true,"duration":0.96})
	var center := (a+b)*0.5
	var visible: Array = world.call("_query_enemies",center,gap*0.5+3.0,Vector3.ZERO,-1.0,false)
	var last: Dictionary = wire.memory
	var next := {}
	var corridor: Array[Node3D] = []
	var crossed: Node3D = null
	for i: int in range(mini(MAX_SAMPLES,visible.size())):
		var target: Node3D = visible[i]
		var p := target.global_position
		var uv := projection(p,a,b)
		if uv.x < 0.04 or uv.x > 0.96 or absf(p.y-center.y)>2.4: continue
		var key := target.get_instance_id()
		var previous: Dictionary = last.get(key,{})
		if absf(uv.y) >= CROSS_DEADBAND:
			next[key] = {"side":uv.y,"pos":p}
			if crossed == null and not previous.is_empty() and float(previous.side)*uv.y < 0.0 and Vector3(previous.pos).distance_squared_to(p)<=25.0 and bool(world.call("_line_of_sight",center,p,1.15)):
				crossed = target
		elif not previous.is_empty(): next[key] = previous
		if absf(uv.y) <= float(spec.radius): corridor.append(target)
	wire.memory = next
	if crossed == null: return
	# Real cross, then at most two other actually exposed enemies on this line.
	recovery[WIRE] = now + float(spec.interval)
	# When both drafted this same team action, share its actual damage/kill
	# attribution fairly. Arming, moving, repeated builds and pauses do not
	# consume a turn, and there is still only one team-wide discharge.
	if slots[1-owner].has(WIRE): wire_turn = 1-owner
	wire.clear()
	var ordered: Array[Node3D] = [crossed]
	for target: Node3D in corridor:
		if ordered.size() >= int(spec.max_targets): break
		if target != crossed and bool(world.call("_line_of_sight",center,target.global_position,1.15)): ordered.append(target)
	world.call("_emit","beam",owner,a+Vector3.UP*1.1,{"end":b+Vector3.UP*1.1,"width":0.68,"element":"storm","relic":WIRE,"discharge":true})
	for target: Node3D in ordered:
		world.call("_hit_enemy",target,owner,center,float(spec.damage),2.2,"shock","pair","duet_relic")
