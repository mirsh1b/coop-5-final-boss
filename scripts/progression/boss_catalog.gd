class_name BossCatalog
extends RefCounted
## Shared read-only content API. File data stay private to the cache: callers get copies.

const CHARACTER_PATH: String = "res://data/characters.json"
const UPGRADE_PATH: String = "res://data/upgrades.json"
const RESONANCE_PATH: String = "res://data/resonances.json"
const RELIC_PATH: String = "res://data/relics.json"
const SLOTS: Array[String] = ["primary", "special", "q", "e", "ultimate", "dash"]

static var _cache: Dictionary = {}

static func _read(path: String) -> Dictionary:
	if not _cache.has(path):
		if not FileAccess.file_exists(path):
			return {}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("Invalid BOSS BROTHERS data: " + path)
			return {}
		_cache[path] = parsed
	return _cache[path]

## Native alternate casts that can be chosen before a run. A start is a replacement,
## never a copy of a card's scalar effects or a skill added on top of the original.
static func mastery_openings(id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var character: Dictionary = _read(CHARACTER_PATH).get("characters", {}).get(id, {})
	var keys := {"primary":"ЛКМ", "special":"ПКМ", "q":"Q", "e":"E", "ultimate":"R", "dash":"Shift"}
	for rule: Dictionary in character.get("mastery_openings", []):
		var variant := str(rule.get("variant", ""))
		var option: Dictionary = character.get("alternates", {}).get(variant, {})
		var slot := str(option.get("slot", ""))
		var base: Dictionary = character.get("abilities", {}).get(slot, {})
		var cast: Dictionary = option.get("ability", {})
		if not bool(option.get("enabled", false)) or not SLOTS.has(slot) or base.is_empty() or cast.is_empty() or str(cast.get("style", "")) == str(base.get("style", "")):
			continue
		rows.append({"id":variant, "level":int(rule.level), "requires_pack":str(rule.get("requires_pack", "")),
			"slot":slot, "key":str(keys[slot]), "from":str(base.label), "name":str(cast.label), "description":str(option.get("description", ""))})
	return rows

static func has_character(id: String) -> bool:
	var catalog: Dictionary = _read(CHARACTER_PATH).get("characters", {})
	return catalog.has(id)

static func get_character(id: String) -> Dictionary:
	var catalog: Dictionary = _read(CHARACTER_PATH).get("characters", {})
	var entry: Dictionary = catalog.get(id, {})
	if entry.is_empty():
		return {}
	var copy: Dictionary = entry.duplicate(true)
	copy["base"] = {
		"max_hp": float(copy.get("max_hp", 400.0)), "move_speed": float(copy.get("move_speed", 8.0)),
		"physical_radius": float(copy.get("physical_radius", 1.0)), "height": float(copy.get("height", 4.8)),
	}
	return copy

static func get_ability(id: String, slot: String, variant: String = "") -> Dictionary:
	if not SLOTS.has(slot):
		return {}
	var character: Dictionary = get_character(id)
	var abilities: Dictionary = character.get("abilities", {})
	var base: Dictionary = abilities.get(slot, {})
	if not variant.is_empty():
		var alternates: Dictionary = character.get("alternates", {})
		var alternate: Dictionary = alternates.get(variant, {})
		if alternate.get("slot", "") == slot and bool(alternate.get("enabled", false)):
			var override: Dictionary = alternate.get("ability", {})
			base.merge(override, true)
	return base

static func roster(include_unavailable: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var character_order: Array = _read(CHARACTER_PATH).get("order", [])
	for id: Variant in character_order:
		var character: Dictionary = get_character(str(id))
		if character.is_empty() or (not include_unavailable and not bool(character.get("enabled", false))):
			continue
		var names: Dictionary = {}
		var abilities: Dictionary = character.get("abilities", {})
		for slot: String in SLOTS:
			var ability: Dictionary = abilities.get(slot, {})
			names[slot] = str(ability.get("label", slot))
		var entry: Dictionary = {}
		for key: String in ["id", "name", "role", "description", "icon", "color", "accent_color", "portrait", "unlock_cost", "enabled", "starter", "element", "tags", "model", "evolved_model", "passive", "awakening", "evolutions"]:
			if character.has(key):
				entry[key] = character[key]
		entry["ability_names"] = names
		out.append(entry)
	return out

static func is_enabled(id: String) -> bool:
	return bool(get_character(id).get("enabled", false))

static func get_upgrade(id: String) -> Dictionary:
	var catalog: Dictionary = _read(UPGRADE_PATH).get("upgrades", {})
	var upgrade: Dictionary = catalog.get(id, {})
	return upgrade.duplicate(true)

static func upgrades() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var upgrade_doc: Dictionary = _read(UPGRADE_PATH)
	var order: Array = upgrade_doc.get("order", [])
	var by_id: Dictionary = upgrade_doc.get("upgrades", {})
	for id: Variant in order:
		var upgrade: Dictionary = by_id.get(str(id), {})
		if not upgrade.is_empty():
			out.append(upgrade.duplicate(true))
	return out

static func resonances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var recipes: Array = _read(RESONANCE_PATH).get("resonances", [])
	for recipe: Variant in recipes:
		if recipe is Dictionary:
			out.append(recipe.duplicate(true))
	return out

static func get_relic(id: String) -> Dictionary:
	var relics: Dictionary = _read(RELIC_PATH).get("relics", {})
	var relic: Dictionary = relics.get(id, {})
	return relic.duplicate(true)

static func rarity_catalog() -> Dictionary:
	var rarities: Dictionary = _read(UPGRADE_PATH).get("rarities", {})
	return rarities.duplicate(true)

static func card_summary(id: String) -> Dictionary:
	var upgrade: Dictionary = get_upgrade(id)
	if upgrade.is_empty():
		return {}
	var rarity_id: String = str(upgrade.get("rarity", "common"))
	var rarities: Dictionary = _read(UPGRADE_PATH).get("rarities", {})
	var rarity: Dictionary = rarities.get(rarity_id, {})
	var title: String = str(upgrade.get("name", id))
	return {
		"id": id, "name": title, "title": title, "description": str(upgrade.get("description", "")),
		"rarity": rarity_id, "rarity_label": str(rarity.get("label", rarity_id)),
		"color": str(rarity.get("color", "#D6E0EF")), "icon": str(upgrade.get("icon", "★")),
		"family": str(upgrade.get("family", "")), "tags": (upgrade.get("tags", []) as Array).duplicate(),
	}
