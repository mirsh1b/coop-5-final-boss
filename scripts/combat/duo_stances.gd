extends RefCounted
## Two opt-in, host-resolved co-op sidegrades. No new input or target coordinates
## come from a peer. A chosen nearby partner is never moved, downed or revived.

const WARD := "wing_ward"
const GIFT := "slime_gift"
const WARD_RANGE := 14.0
const GIFT_RANGE := 9.0
const DONOR_FLOOR := 0.40
const DONOR_CAP := 0.20
const RECEIVER_CAP := 0.18
const HINTS := {
	"away":"Нет связи", "down":"Нужен подъём", "full":"Все HP", "reserve":"Мало HP",
	"range":"Подойдите", "cover":"Нет обзора", "cancel":"Не вышло",
}

static func handles(style: String) -> bool:
	return style == WARD or style == GIFT

static func transfer_amount(hp: float, maximum: float, ally_hp: float, ally_maximum: float) -> float:
	if not is_finite(hp) or not is_finite(maximum) or not is_finite(ally_hp) or not is_finite(ally_maximum):
		return 0.0
	if maximum <= 0.0 or ally_maximum <= 0.0 or hp <= 0.0 or ally_hp <= 0.0:
		return 0.0
	var available := minf(hp - maximum * DONOR_FLOOR, maximum * DONOR_CAP)
	var useful := minf(ally_maximum - ally_hp, ally_maximum * RECEIVER_CAP)
	var amount := minf(available, useful)
	return amount if amount >= 1.0 else 0.0

static func blocked(world: Variant, seat: int, style: String) -> String:
	if seat not in [0,1] or not handles(style):
		return "cancel"
	var me: Dictionary = world.players.get(seat, {})
	var ally: Dictionary = world.players.get(1-seat, {})
	if not world.authoritative or not world.enabled or world.wipe or not me.get("connected",false) or me.get("down",true) or not ally.get("connected",false):
		return "away"
	if style == GIFT:
		if ally.get("down",true):
			return "down"
		if float(ally.max_hp) - float(ally.hp) < 1.0:
			return "full"
		if transfer_amount(float(me.hp), float(me.max_hp), float(ally.hp), float(ally.max_hp)) <= 0.0:
			return "reserve"
	var origin: Vector3 = me.pos
	var target: Vector3 = ally.pos
	var reach := WARD_RANGE if style == WARD else GIFT_RANGE
	if not origin.is_finite() or not target.is_finite() or origin.distance_squared_to(target) > reach * reach:
		return "range"
	return "" if world._line_of_sight(origin, target, 1.3) else "cover"

static func hint(p: Dictionary, slot: String, reason: String, clock: float) -> void:
	p["stance_hint"] = {"slot":slot, "reason":reason, "until":clock + 1.65}

static func resolve(world: Variant, cast: Dictionary) -> void:
	var slot := str(cast.slot)
	var style := str(cast.style)
	var seat := int(cast.seat)
	var p: Dictionary = world.players[seat]
	# Recheck after windup: the partner could have moved, healed, disconnected,
	# or fallen since the input edge. There is no charge for a lost target.
	var why := blocked(world, seat, style)
	if not why.is_empty():
		hint(p, slot, why, float(world.clock))
		p.cooldowns[slot] = 0.0
		return
	p.erase("stance_hint")
	var ally: Dictionary = world.players[1-seat]
	var target: Vector3 = ally.pos
	world._emit("beam", seat, Vector3(p.pos) + Vector3.UP * 1.55, {"end":target + Vector3.UP * 1.25, "element":"pair" if style == WARD else "acid", "width":0.41})
	if style == WARD:
		# Claim the patch where the teammate stood, not a homing shield or a stun
		# at the caster. A downed teammate gets cover, never automatic F progress.
		# Use the actual support surface, including raised decks or a partner in
		# the air, rather than flattening every arena to world Y=0.
		var ground: Dictionary = world._ray(target + Vector3.UP * .20, target + Vector3.DOWN * 8.0)
		var anchor: Vector3 = ground.get("position", target)
		var radius := float(cast.radius)
		world._emit("field", seat, anchor, {"radius":radius,"element":"pair","duration":0.98,"style":WARD})
		for pulse: int in range(2):
			world._queue(0.10 + 0.68 * pulse, {"op":"burst", "seat":seat, "position":anchor, "radius":radius, "damage":float(cast.damage) * (1.0 if pulse == 0 else .65), "knockback":float(cast.knockback), "element":"fire", "status":"burn"})
		return
	var amount := transfer_amount(float(p.hp), float(p.max_hp), float(ally.hp), float(ally.max_hp))
	# Redistribution isn't healing output. Do not trigger donor hit, ally heal,
	# transformation burst, lifesteal, XP or rescue credit. No double-cast echo.
	p.hp = float(p.hp) - amount
	ally.hp = float(ally.hp) + amount
	world._refresh_phase(seat, false)
	world._refresh_phase(1-seat, false)
	world._emit("pulse", seat, target, {"radius":2.1,"element":"acid","gift":amount})
