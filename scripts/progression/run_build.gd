class_name RunBuild
extends RefCounted
## Per-seat progression owned by the simulation host. A snapshot contains value data, not authority.

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const DEFAULT_STATS: Dictionary = {
	"health": 1.0, "damage": 1.0, "radius": 1.0, "cooldown": 1.0,
	"move": 1.0, "scale": 1.0, "gold": 1.0, "crit_power": 1.65,
	"armor": 0.0, "lifesteal": 0.0, "crit_chance": 0.0, "revive_charges": 0,
	"extra_minions": 0, "double_cast": 0.0, "extra_targets": 0, "berserk": 0.0,
}
const PERMANENT_LIMITS: Dictionary = {
	"health": Vector2(.55, 3.8), "damage": Vector2(.55, 4.1), "radius": Vector2(.50, 2.7), "cooldown": Vector2(.43, 1.40),
	"move": Vector2(.65, 1.95), "scale": Vector2(.85, 2.33), "gold": Vector2(1.0, 3.5), "crit_power": Vector2(1.65, 3.8),
	"armor": Vector2(0, .60), "lifesteal": Vector2(0, .26), "crit_chance": Vector2(0, .63), "revive_charges": Vector2(0, 2),
	"extra_minions": Vector2(0, 10), "double_cast": Vector2(0, .42), "extra_targets": Vector2(0, 8), "berserk": Vector2(0, .65),
}
const TEMPORARY_LIMITS: Dictionary = {
	"damage": Vector2(.55, 4.95), "radius": Vector2(.50, 3.25), "cooldown": Vector2(.35, 1.40), "armor": Vector2(0, .72),
}
const INTEGER_KEYS: Array[String] = ["revive_charges", "extra_minions", "extra_targets"]
const AWAKEN_AFTER: int = 5
const EFFECT_LABELS: Dictionary = {
	"health": "Здоровье", "damage": "Урон", "radius": "Радиус", "cooldown": "Перезарядка", "move": "Скорость", "scale": "Размер", "gold": "Золото",
	"armor": "Броня", "lifesteal": "Исцеление от урона", "crit_chance": "Шанс крита", "crit_power": "Урон крита", "extra_targets": "Доп. цели",
	"extra_minions": "Прислужники", "revive_charges": "Возвращения", "double_cast": "Шанс повтора", "berserk": "Макс. бонус раненого",
}
const FRACTIONS: Array[String] = ["armor", "lifesteal", "crit_chance", "double_cast", "berserk"]
const SLOT_LABELS: Dictionary = {"primary": "ЛКМ", "special": "ПКМ", "q": "Q", "e": "E", "ultimate": "R", "dash": "Shift"}
# The production resolver only consumes these counters for styles that expand a summon or hit list.
const STYLE_FEATURES: Dictionary = {
	"extra_minions": ["skeletons", "split", "raise"],
	"extra_targets": ["bolt", "shock_bolt", "acid_spit", "boulder", "fire_wave", "drain", "chain"],
}

var character_id: String
var _character: Dictionary
var _owned: Dictionary = {}
var _evolution: int = 0
var _awakened: bool = false
var _completed_wave: int = 0
var _count: int = 0
var _revision: int = 0
var _boon: String = ""
var _boon_after_wave: int = -1
var _stats_cache: Dictionary = {}
var _base_stats_cache: Dictionary = {}
var _recipes: Array[Dictionary] = []
var _variants: Dictionary = {}
var _relics: Array[String] = []
var _feature_support: Dictionary = {}

func _init(chosen_character: String = "vulkan") -> void:
	_character = Catalog.get_character(chosen_character)
	if _character.is_empty():
		chosen_character = "vulkan"
		_character = Catalog.get_character(chosen_character)
	character_id = chosen_character
	_recipes = Catalog.resonances()
	_feature_support = _kit_features(_variants)

static func milestones(max_waves: int) -> Array[int]:
	if max_waves > 0 and max_waves <= 15:
		return [AWAKEN_AFTER, 8, 12]
	return [AWAKEN_AFTER, 10, 20]

## Call once on the host when a wave clears. Large jumps and resumed saves are monotone.
func advance_evolution(completed_wave: int, max_waves: int) -> bool:
	if completed_wave < _completed_wave:
		return false
	var thresholds: Array[int] = milestones(max_waves)
	_completed_wave = completed_wave
	var changed: bool = false
	if not _boon.is_empty() and completed_wave > _boon_after_wave:
		_boon = ""
		_boon_after_wave = -1
		changed = true
	if not _awakened and completed_wave >= thresholds[0]:
		_awakened = true
		changed = true
	var tier: int = 2 if completed_wave >= thresholds[2] else (1 if completed_wave >= thresholds[1] else 0)
	if tier > _evolution:
		_evolution = tier
		changed = true
	if changed:
		_revision += 1
		_invalidate_stats()
	return changed

func _invalidate_stats() -> void:
	_stats_cache.clear()
	_base_stats_cache.clear()

func _base_values() -> Dictionary:
	if _base_stats_cache.is_empty():
		_base_stats_cache = _calculate("", false)
	return _base_stats_cache

func _active_resonances(counts: Dictionary) -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	for recipe: Dictionary in _recipes:
		var characters: Array = recipe.get("characters", [])
		if not characters.is_empty() and not characters.has(character_id):
			continue
		var requirements: Dictionary = recipe.get("requires", {})
		if requirements.is_empty():
			continue
		var ready: bool = true
		for id: Variant in requirements:
			if int(counts.get(id, 0)) < int(requirements[id]):
				ready = false
				break
		if ready:
			active.append(recipe)
	return active

func _resonance_label(recipe: Dictionary) -> Dictionary:
	return {"id": str(recipe.id), "name": str(recipe.name), "description": str(recipe.description) + _style_note(recipe)}

func _kit_features(variants: Dictionary) -> Dictionary:
	var available: Dictionary = {"extra_minions": false, "extra_targets": false}
	var abilities: Dictionary = _character.get("abilities", {})
	var alternates: Dictionary = _character.get("alternates", {})
	for slot: String in Catalog.SLOTS:
		var base: Dictionary = abilities.get(slot, {})
		var change: Dictionary = alternates.get(str(variants.get(slot, "")), {})
		var after: Dictionary = change.get("ability", {})
		var style: String = str(after.get("style", base.get("style", "")))
		for key: String in STYLE_FEATURES:
			if STYLE_FEATURES[key].has(style):
				available[key] = true
	return available

func _style_note(effect: Dictionary) -> String:
	var inc: Dictionary = effect.get("add", {})
	if not bool(_feature_support.get("extra_minions", false)) and float(inc.get("extra_minions", 0)) > 0.0:
		return " Бонус к числу прислужников не действует с текущими заменами."
	if not bool(_feature_support.get("extra_targets", false)) and float(inc.get("extra_targets", 0)) > 0.0:
		return " Бонус к числу целей не действует с текущими заменами."
	return ""

func _links_for_upgrade(id: String) -> Array[Dictionary]:
	var links: Array[Dictionary] = []
	var counts: Dictionary = _owned.duplicate()
	counts[id] = int(counts.get(id, 0)) + 1
	for recipe: Dictionary in _active_resonances(counts):
		var needed: Dictionary = recipe.get("requires", {})
		if needed.has(id) and int(_owned.get(id, 0)) < int(needed[id]):
			links.append(_resonance_label(recipe))
	return links

func owned_count(id: String) -> int:
	return int(_owned.get(id, 0))

func _accumulate(stats: Dictionary, additions: Dictionary, effect: Dictionary, stacks: int = 1) -> void:
	var multipliers: Dictionary = effect.get("multiply", {})
	var added: Dictionary = effect.get("add", {})
	for key: Variant in multipliers:
		if DEFAULT_STATS.has(key):
			stats[key] = float(stats.get(key, 1.0)) * pow(float(multipliers[key]), stacks)
	for key: Variant in added:
		if DEFAULT_STATS.has(key):
			additions[key] = float(additions.get(key, 0.0)) + float(added[key]) * stacks

func _limit(key: String, value: float, temporary: bool = false) -> float:
	var range_pair: Vector2 = PERMANENT_LIMITS[key]
	if temporary and TEMPORARY_LIMITS.has(key):
		range_pair = TEMPORARY_LIMITS[key]
	return clampf(value, range_pair.x, range_pair.y)

func _calculate(extra_id: String = "", include_boon: bool = true) -> Dictionary:
	var multipliers: Dictionary = {}
	var increments: Dictionary = {}
	if _awakened:
		_accumulate(multipliers, increments, _character.get("awakening", {}))
	var forms: Array = _character.get("evolutions", [])
	for tier: int in range(mini(_evolution, forms.size())):
		_accumulate(multipliers, increments, forms[tier])
	var counts: Dictionary = _owned.duplicate()
	if not extra_id.is_empty():
		counts[extra_id] = int(counts.get(extra_id, 0)) + 1
	var ids: Array = counts.keys()
	ids.sort()
	for id: Variant in ids:
		_accumulate(multipliers, increments, Catalog.get_upgrade(str(id)), int(counts[id]))
	for recipe: Dictionary in _active_resonances(counts):
		_accumulate(multipliers, increments, recipe)
	var support: Dictionary = _feature_support
	if not extra_id.is_empty():
		var candidate: Dictionary = Catalog.get_upgrade(extra_id)
		if candidate.has("variant"):
			var mutation: Dictionary = _variant_change(candidate)
			if not mutation.is_empty():
				var revised: Dictionary = _variants.duplicate()
				revised[str(mutation.slot)] = str(mutation.id)
				support = _kit_features(revised)
	var values: Dictionary = DEFAULT_STATS.duplicate()
	for key: Variant in values:
		if STYLE_FEATURES.has(key) and not bool(support.get(key, false)):
			continue
		var value: float = _limit(str(key), float(values[key]) * float(multipliers.get(key, 1.0)) + float(increments.get(key, 0.0)))
		values[key] = roundi(value) if INTEGER_KEYS.has(key) else value
	if include_boon and not _boon.is_empty():
		return _temporary_values(values, Catalog.get_upgrade(_boon))
	return values

func _temporary_values(values: Dictionary, boost: Dictionary) -> Dictionary:
	var copy: Dictionary = values.duplicate()
	var temporary_mul: Dictionary = boost.get("multiply", {})
	var temporary_add: Dictionary = boost.get("add", {})
	for key: Variant in copy:
		if temporary_mul.has(key) or temporary_add.has(key):
			copy[key] = _limit(str(key), float(copy[key]) * float(temporary_mul.get(key, 1.0)) + float(temporary_add.get(key, 0.0)), true)
	return copy

func _variant_change(upgrade: Dictionary) -> Dictionary:
	var id: String = str(upgrade.get("variant", ""))
	if id.is_empty():
		return {}
	var alternates: Dictionary = _character.get("alternates", {})
	var spec: Dictionary = alternates.get(id, {})
	var slot: String = str(spec.get("slot", ""))
	if not bool(spec.get("enabled", false)) or not Catalog.SLOTS.has(slot) or _variants.has(slot):
		return {}
	var current: Dictionary = Catalog.get_ability(character_id, slot)
	var after: Dictionary = Catalog.get_ability(character_id, slot, id)
	if current.is_empty() or after.is_empty() or str(current.get("style", "")) == str(after.get("style", "")):
		return {}
	var shown: Dictionary = {"id": id, "slot": slot, "key": str(SLOT_LABELS.get(slot, slot)), "from": str(current.label),
		"to": str(after.label), "description": str(spec.get("description", ""))}
	var before_delay: float = float(current.get("cooldown", 0.0))
	var after_delay: float = float(after.get("cooldown", 0.0))
	if is_finite(before_delay) and is_finite(after_delay) and before_delay > 0.0 and after_delay > 0.0:
		var hint: String = ""
		if not is_equal_approx(before_delay, after_delay):
			hint = "Базовая перезарядка %s → %s с" % [_short_time(before_delay), _short_time(after_delay)]
		shown["base_cooldown"] = {"before": before_delay, "after": after_delay, "display": hint}
	return shown

static func _short_time(seconds: float) -> String:
	return ("%.2f" % seconds).trim_suffix("0").trim_suffix("0").trim_suffix(".").replace(".", ",")

func can_apply_upgrade(id: String, completed_wave: int = -1) -> bool:
	return can_apply_definition(Catalog.get_upgrade(id), completed_wave)

## The dictionary version avoids duplicate resource copies when drafting many candidates.
func can_apply_definition(upgrade: Dictionary, completed_wave: int = -1) -> bool:
	if upgrade.is_empty():
		return false
	var id: String = str(upgrade.get("id", ""))
	if id.is_empty():
		return false
	var wave: int = _completed_wave if completed_wave < 0 else completed_wave
	if wave < int(upgrade.get("min_wave", 0)):
		return false
	var character_list: Array = upgrade.get("characters", [])
	if not character_list.is_empty() and not character_list.has(character_id):
		return false
	if bool(upgrade.get("boon", false)):
		return _boon.is_empty() or wave > _boon_after_wave
	if owned_count(id) >= int(upgrade.get("max_stacks", 1)):
		return false
	if upgrade.has("variant"):
		return not _variant_change(upgrade).is_empty()
	var relic: String = str(upgrade.get("relic", ""))
	if not relic.is_empty():
		return not _relics.has(relic) and not Catalog.get_relic(relic).is_empty()
	# Do not show a permanent card once all its effective stats have reached their caps.
	# Compare the true stack solution (not a rounded UI preview) even for mixed trade-offs.
	var mul: Dictionary = upgrade.get("multiply", {})
	var inc: Dictionary = upgrade.get("add", {})
	for key: String in STYLE_FEATURES:
		# Once the hero gave up the relevant cast, don't offer a card with an advertised dead bonus.
		if not _feature_support.get(key, false) and float(inc.get(key, 0)) > 0.0:
			return false
	var before: Dictionary = _base_values()
	var after: Dictionary = _calculate(id, false)
	for key: Variant in mul:
		if not before.has(key):
			continue
		var factor: float = float(mul[key])
		if factor < 1.0 and key == "cooldown" and float(after[key]) < float(before[key]) - .00001:
			return true
		if factor > 1.0 and key != "cooldown" and float(after[key]) > float(before[key]) + .00001:
			return true
	for key: Variant in inc:
		if before.has(key) and float(inc[key]) > 0.0 and float(after[key]) > float(before[key]) + .00001:
			return true
	if not _links_for_upgrade(id).is_empty():
		for key: Variant in before:
			var delta: float = float(after[key]) - float(before[key])
			if (key == "cooldown" and delta < -.00001) or (key != "cooldown" and delta > .00001):
				return true
	return false

static func _signed(value: float) -> String:
	return ("+" if value >= 0.0 else "−") + ("%.1f" % absf(value)).trim_suffix(".0").replace(".", ",")

## Preview the actual permanent change, or the one-wave boon relative to permanent stats.
## No modifier from the HP-phase or authored attack is implied by these build-level numbers.
func preview_upgrade(id: String) -> Dictionary:
	var upgrade: Dictionary = Catalog.get_upgrade(id)
	if upgrade.is_empty():
		return {}
	var temporary: bool = bool(upgrade.get("boon", false))
	var before: Dictionary = _base_values()
	var after: Dictionary = _temporary_values(before, upgrade) if temporary else _calculate(id, false)
	var fragments: Array[String] = []
	var effects: Array[Dictionary] = []
	for key: Variant in EFFECT_LABELS:
		var delta: float = float(after[key]) - float(before[key])
		if absf(delta) <= .00001:
			continue
		var value: String
		if INTEGER_KEYS.has(key):
			value = _signed(delta)
		elif FRACTIONS.has(key):
			value = _signed(delta * 100.0) + " п. п."
		else:
			value = _signed(delta / maxf(.00001, float(before[key])) * 100.0) + "%"
		fragments.append(str(EFFECT_LABELS[key]) + " " + value)
		effects.append({"id": key, "before": before[key], "after": after[key], "display": value})
	var links: Array[Dictionary] = []
	if not temporary:
		links = _links_for_upgrade(id)
	var mutation: Dictionary = _variant_change(upgrade)
	if not mutation.is_empty():
		fragments.append("%s: %s → %s" % [mutation.key, mutation.from, mutation.to])
		var hint: String = str(mutation.get("base_cooldown", {}).get("display", ""))
		if not hint.is_empty():
			fragments.append(hint)
	var relic: Dictionary = Catalog.get_relic(str(upgrade.get("relic", ""))) if upgrade.has("relic") else {}
	var relic_change: Dictionary = {}
	if not relic.is_empty():
		relic_change = {"id": str(relic.id), "summary": str(relic.get("summary", ""))}
		fragments.append(str(relic_change.summary))
	return {"effect_text": " · ".join(fragments), "effects": effects, "new_resonances": links,
		"ability_change": mutation, "relic_change": relic_change, "one_wave": temporary}

func apply_upgrade(id: String, completed_wave: int = -1) -> bool:
	var upgrade: Dictionary = Catalog.get_upgrade(id)
	if not can_apply_definition(upgrade, completed_wave):
		return false
	if bool(upgrade.get("boon", false)):
		_boon = id
		_boon_after_wave = maxi(_completed_wave, completed_wave)
	else:
		var mutation: Dictionary = _variant_change(upgrade)
		if not mutation.is_empty():
			_variants[str(mutation.slot)] = str(mutation.id)
			_feature_support = _kit_features(_variants)
		var relic: String = str(upgrade.get("relic", ""))
		if not relic.is_empty():
			_relics.append(relic)
		_owned[id] = owned_count(id) + 1
	_count += 1
	_revision += 1
	_invalidate_stats()
	return true

func snapshot() -> Dictionary:
	if _stats_cache.is_empty():
		_stats_cache = _calculate()
	var result: Dictionary = _stats_cache.duplicate()
	result["character_id"] = character_id
	result["completed_wave"] = _completed_wave
	result["awakened"] = _awakened
	result["evolution"] = _evolution
	result["stats_revision"] = _revision
	result["upgrades"] = _owned.duplicate()
	result["variants"] = _variants.duplicate()
	result["relics"] = _relics.duplicate()
	var links: Array[Dictionary] = []
	for recipe: Dictionary in _active_resonances(_owned):
		links.append(_resonance_label(recipe))
	result["resonances"] = links
	result["picks"] = _count
	result["active_boon"] = _boon
	result["boon_expires_after_wave"] = _boon_after_wave + 1 if not _boon.is_empty() else 0
	var identity: Dictionary = {}
	if _evolution > 0:
		var forms: Array = _character.get("evolutions", [])
		if forms.size() >= _evolution:
			identity = forms[_evolution - 1]
	elif _awakened:
		identity = _character.get("awakening", {})
	result["form_name"] = str(identity.get("name", _character.get("name", "")))
	result["form_description"] = str(identity.get("description", "")) + _style_note(identity)
	result["look"] = str(identity.get("look", "base"))
	return result
