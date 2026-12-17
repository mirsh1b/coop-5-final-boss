extends SceneTree

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
var failures: Array[String] = []

func check(value: bool, why: String) -> void:
	if not value:
		failures.append(why)

func _initialize() -> void:
	var recipe_ids: Dictionary = {}
	for recipe: Dictionary in Catalog.resonances():
		check(not recipe_ids.has(recipe.id) and (recipe.requires as Dictionary).size() > 1, "independent resonance recipe")
		recipe_ids[recipe.id] = true
		for id: Variant in recipe.requires:
			check(not Catalog.get_upgrade(str(id)).is_empty(), "resonance points to an actual card: " + str(id))
	check(recipe_ids.size() == 12, "twelve distinct two-card resonances")
	var vulkan: Build = Build.new("vulkan")
	var base: Dictionary = vulkan.snapshot()
	check(vulkan.apply_upgrade("forge_dance"), "first card")
	var solo: Dictionary = vulkan.snapshot()
	check((solo.resonances as Array).is_empty(), "one card alone cannot activate a link")
	var forecast: Dictionary = vulkan.preview_upgrade("hot_horizon")
	check((forecast.new_resonances as Array).size() == 1 and str(forecast.new_resonances[0].id) == "forge_counterpoint", "names the soon-to-be active link")
	check(str(forecast.effect_text).contains("Радиус"), "effect forecast not merely a title")
	check(vulkan.apply_upgrade("hot_horizon"), "second card completes combo")
	var combo: Dictionary = vulkan.snapshot()
	check(is_equal_approx(float(combo.radius), 1.24 * 1.12) and is_equal_approx(float(combo.damage), 1.17 * 1.10 * 1.08), "actual stats include the two named resonance effects")
	check(float(combo.radius) > float(base.radius) and (combo.resonances as Array).size() == 1, "no fake visual-only synergy")
	for effect: Dictionary in forecast.effects:
		check(is_equal_approx(float(effect.after), float(combo[effect.id])), "preview equals host state after commit: " + str(effect.id))
	var reversed: Build = Build.new("vulkan")
	reversed.apply_upgrade("hot_horizon")
	reversed.apply_upgrade("forge_dance")
	check(reversed.snapshot() == combo, "permanent recipe order never changes the build or grants twice")
	var wave: Build = Build.new("vulkan")
	wave.advance_evolution(5, 15)
	var pact: Dictionary = wave.preview_upgrade("half_throne.gate")
	check(str(pact.effect_text).contains("Скорость −") and str(pact.effect_text).contains("Здоровье +"), "preview states a real cost and benefit")
	var draft: Draft = Draft.new()
	draft.configure(90421, "preview-room")
	var offer: Dictionary = draft.open_offer(0, 5, wave)
	check((offer.cards as Array).size() == 3, "preview keeps offer protocol intact")
	for card: Dictionary in offer.cards:
		check(not str(card.get("effect_text", "")).is_empty(), "every current offer has truthful marginal stats")
		check(not (card.get("effects", []) as Array).is_empty() or not (card.get("ability_change", {}) as Dictionary).is_empty()
			or not (card.get("relic_change", {}) as Dictionary).is_empty(), "structured preview is an actual stat, matching skill swap, or active relic")
	var timed: Dictionary = wave.preview_upgrade("relic.black_hole")
	check(timed.effects.is_empty() and timed.relic_change.id == "black_hole" and str(timed.effect_text).contains("15"),
		"a periodic relic has an exact interval but no invented immediate stat delta")
	for definition: Array in [
		["vulkan", "ember_ledger.crater_seal", "special", "crater_seal", "fire_wave", "lava_ring"],
		["mortis", "bone_registry.grave_warden", "q", "grave_warden", "skeletons", "titan"],
	]:
		var hero: String = definition[0]
		var card_id: String = definition[1]
		var slot: String = definition[2]
		var variant: String = definition[3]
		var mutation: Build = Build.new(hero)
		var preview: Dictionary = mutation.preview_upgrade(card_id)
		check(str(preview.ability_change.slot) == slot and str(preview.effect_text).contains("→"), hero + " mutation clearly signals old and new ability")
		check(Catalog.get_ability(hero, slot).style == definition[4], hero + " default remains unchanged")
		check(mutation.apply_upgrade(card_id), hero + " mutates exactly one ability")
		check(mutation.snapshot().variants == {slot: variant}, hero + " host sends precise slot/variant mapping")
		check(Catalog.get_ability(hero, slot, variant).style == definition[5], hero + " runtime has distinct real style")
		check(not mutation.apply_upgrade(card_id), hero + " mutation not duplicated")
		check(not Build.new("gromm").apply_upgrade(card_id), "mutation only belongs to supported boss")

	if failures.is_empty():
		print("Build resonance PASS: twelve recipes, cap-aware exact previews, explicit trade-offs, order-independent stack and real effects")
	else:
		for failure: String in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)
