class_name UpgradeDraft
extends RefCounted
## Host-owned per-wave drafts. Public offers contain descriptions, not a client-supplied effect.

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const BuildModel = preload("res://scripts/progression/run_build.gd")
const ORDER: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
const WEIGHTS: Array[int] = [50, 25, 15, 8, 2]
const CHOICES: int = 3
const LINK_INTERVAL := 4
const FIRST_LINK_BREAK := 3

var _seed: int = 1
var _run_key: String = ""
var _records: Dictionary = {}
var _configured: bool = false

func configure(run_seed: int, run_id: Variant = "") -> void:
	var requested: String = str(run_id).strip_edges()
	if requested.is_empty():
		requested = Crypto.new().generate_random_bytes(12).hex_encode()
	var key: String = requested.sha256_text().substr(0, 20)
	if _configured and key == _run_key and run_seed == _seed:
		return
	_seed = run_seed
	_run_key = key
	_configured = true
	_records.clear()

static func rarity_for_roll(roll: int) -> String:
	var cursor: int = posmod(roll, 100)
	for index: int in range(ORDER.size()):
		cursor -= WEIGHTS[index]
		if cursor < 0:
			return ORDER[index]
	return ORDER.back()

func _public(record: Dictionary) -> Dictionary:
	if record.is_empty():
		return {}
	return {"wave": int(record.wave), "offer_id": str(record.offer_id), "cards": (record.cards as Array).duplicate(true), "chosen_id": str(record.chosen_id)}

func offer_for(seat: int) -> Dictionary:
	return _public(_records.get(seat, {}))

func _weighted(pool: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var buckets: Dictionary = {}
	for def: Dictionary in pool:
		var rarity: String = str(def.get("rarity", "common"))
		if not buckets.has(rarity):
			buckets[rarity] = []
		(buckets[rarity] as Array).append(def)
	var sum: int = 0
	for index: int in range(ORDER.size()):
		if buckets.has(ORDER[index]):
			sum += WEIGHTS[index]
	if sum == 0:
		return pool[rng.randi_range(0, pool.size() - 1)]
	var roll: int = rng.randi_range(0, sum - 1)
	for index: int in range(ORDER.size()):
		if not buckets.has(ORDER[index]):
			continue
		roll -= WEIGHTS[index]
		if roll < 0:
			var set: Array = buckets[ORDER[index]]
			return set[rng.randi_range(0, set.size() - 1)]
	return pool[0]

func _focused(pool: Array[Dictionary], used_families: Array[String], completed_wave: int, slot: int) -> Array[Dictionary]:
	var varied: Array[Dictionary] = []
	for def: Dictionary in pool:
		if not used_families.has(str(def.get("family", ""))):
			varied.append(def)
	var available: Array[Dictionary] = varied if not varied.is_empty() else pool
	var preferred: Array[Dictionary] = []
	# The fourth intermission shows a real alternative playstyle even on a short run.
	# Only eligible, unclaimed slots and locally equipped packs enter the pool.
	if slot == 0 and completed_wave % 4 == 0:
		for def: Dictionary in available:
			if not str(def.get("variant", "")).is_empty():
				preferred.append(def)
		if not preferred.is_empty():
			return preferred
	# An equipped pack must be discoverable in a short run; one existing slot is curated,
	# not an extra reward. It first appears at break two, then every four completed waves.
	if slot == CHOICES - 1 and completed_wave % 4 == 2:
		for def: Dictionary in available:
			if not str(def.get("unlock", "")).is_empty():
				preferred.append(def)
		if preferred.is_empty():
			for def: Dictionary in pool:
				if not str(def.get("unlock", "")).is_empty():
					preferred.append(def)
		if not preferred.is_empty():
			return preferred
	if completed_wave <= 2:
		for def: Dictionary in available:
			var family: String = str(def.get("family", ""))
			if slot == 0 and bool(def.get("signature", false)):
				preferred.append(def)
			elif slot == 1:
				# Offer a real tradeoff: defend if the first ability leans offensive, or attack/accelerate otherwise.
				var guard: bool = used_families.has("guard")
				if (guard and family in ["force", "tempo", "swarm"]) or (not guard and family == "guard"):
					preferred.append(def)
	return preferred if not preferred.is_empty() else available

## This is an option, not an extra pick or a rarity promotion. Keep the two natural
## alternatives and their family diversity, especially the first/timeout card.
func _link_alternative(rolled: Dictionary, allowed: Array[Dictionary], shown: Array[Dictionary], build: BuildModel, rng: RandomNumberGenerator) -> Dictionary:
	var finishers := build.resonance_finishers()
	if finishers.is_empty() or finishers.has(rolled.id):
		return rolled
	for card: Dictionary in shown:
		if finishers.has(card.id):
			return rolled
	var matched: Array[Dictionary] = []
	for candidate: Dictionary in allowed:
		if candidate.rarity == rolled.rarity and finishers.has(candidate.id):
			matched.append(candidate)
	return rolled if matched.is_empty() else matched[rng.randi_range(0, matched.size() - 1)]

func open_offer(seat: int, completed_wave: int, build: BuildModel, unlock_ids: Array = [], solo := false) -> Dictionary:
	if seat not in [0, 1] or completed_wave < 1 or not is_instance_valid(build):
		return {}
	if not _configured:
		configure(1)
	var current: Dictionary = _records.get(seat, {})
	if not current.is_empty():
		if int(current.wave) == completed_wave:
			return _public(current) if int(current.build_id) == build.get_instance_id() else {}
		if int(current.wave) > completed_wave:
			return {}
	var pool: Array[Dictionary] = []
	var temporary: Array[Dictionary] = []
	for def: Dictionary in Catalog.upgrades():
		if solo and "team" in def.get("tags", []):
			continue # No impossible-to-use partner cards in a one-seat run.
		var unlock: String = str(def.get("unlock", ""))
		if not unlock.is_empty() and not unlock_ids.has(unlock):
			continue
		if not build.can_apply_definition(def, completed_wave):
			continue
		if bool(def.get("boon", false)):
			temporary.append(def)
		else:
			pool.append(def)
	var rng := RandomNumberGenerator.new()
	# Seat and completed wave are separate streams. A different session ID blocks old packets
	# but does not change a player's fixed-seed draft or a daily challenge.
	rng.seed = ("boss-brothers-draft-v1:%s:%s:%s:%s" % [str(_seed), str(seat), str(completed_wave), build.character_id]).hash()
	var cards: Array[Dictionary] = []
	var families: Array[String] = []
	for slot: int in range(CHOICES):
		var current_pool: Array[Dictionary] = pool if not pool.is_empty() else temporary
		if current_pool.is_empty():
			break
		var allowed: Array[Dictionary] = _focused(current_pool, families, completed_wave, slot)
		var chosen: Dictionary = _weighted(allowed, rng)
		if slot == CHOICES - 1 and completed_wave % LINK_INTERVAL == FIRST_LINK_BREAK and not pool.is_empty():
			chosen = _link_alternative(chosen, allowed, cards, build, rng)
		var card: Dictionary = Catalog.card_summary(str(chosen.id))
		if not card.is_empty():
			card.merge(build.preview_upgrade(str(chosen.id)), true)
			cards.append(card)
			families.append(str(chosen.get("family", "")))
		current_pool.erase(chosen)
	if cards.size() != CHOICES:
		return {}
	var offer: Dictionary = {
		"wave": completed_wave,
		"offer_id": "draft-%s-%d-%d" % [_run_key, completed_wave, seat],
		"cards": cards, "build_id": build.get_instance_id(), "chosen_id": "",
	}
	_records[seat] = offer
	return _public(offer)

func choose(seat: int, offer_id: String, card_id: String, build: BuildModel) -> Dictionary:
	var record: Dictionary = _records.get(seat, {})
	if record.is_empty() or str(record.offer_id) != offer_id or not is_instance_valid(build) or int(record.build_id) != build.get_instance_id():
		return {"ok": false, "error": "stale_offer"}
	if not str(record.chosen_id).is_empty():
		return {"ok": false, "error": "already_chosen", "chosen_id": str(record.chosen_id)}
	var allowed: bool = false
	for card: Dictionary in record.cards:
		if str(card.id) == card_id:
			allowed = true
			break
	if not allowed:
		return {"ok": false, "error": "invalid_card"}
	if not build.apply_upgrade(card_id, int(record.wave)):
		return {"ok": false, "error": "unavailable_card"}
	record.chosen_id = card_id
	_records[seat] = record
	return {"ok": true, "wave": int(record.wave), "offer_id": offer_id, "choice_id": card_id, "build": build.snapshot()}
