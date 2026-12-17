extends SceneTree
## Run with `godot4 --headless --path . --script res://tests/progression_mutation_test.gd`.
## Checks the real offer layer for all six characters, all twelve attack replacements.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const VARIANTS: Array = [
	["vulkan", "ember_ledger.crater_seal", "special", "lava_ring"],
	["vulkan", "mutation.forge_breath", "e", "breath"],
	["mortis", "bone_registry.grave_warden", "q", "titan"],
	["mortis", "mutation.borrowed_breath", "e", "drain"],
	["gromm", "mutation.siege_anchor", "e", "tail"],
	["gromm", "mutation.rolling_quarry", "q", "lava_ring"],
	["zevron", "mutation.grounded_step", "q", "quake"],
	["zevron", "mutation.sky_needle", "special", "fire_wave"],
	["drakar", "mutation.embers_nest", "e", "lava_ring"],
	["drakar", "mutation.sun_spear", "special", "fire_wave"],
	["glups", "mutation.silt_field", "q", "lava_ring"],
	["glups", "mutation.borrowed_bubbles", "e", "drain"],
]
var failed: int = 0
var checked: int = 0

func _initialize() -> void:
	for row: Array in VARIANTS:
		var boss: String = row[0]
		var card: String = row[1]
		var slot: String = row[2]
		var style: String = row[3]
		var original: Dictionary = Catalog.get_ability(boss, slot)
		var new_build: Build = Build.new(boss)
		var offer: Dictionary = new_build.preview_upgrade(card)
		var preview: Dictionary = offer.get("ability_change", {})
		_check(not preview.is_empty() and str(preview.get("slot")) == slot and str(preview.get("from")) == str(original.label), card + " exact player-facing replacement")
		var definition: Dictionary = Catalog.get_upgrade(card)
		var wave: int = int(definition.get("min_wave", 0))
		if wave > 0:
			_check(not new_build.can_apply_upgrade(card, wave - 1), card + " gate before intended break")
		_check(new_build.apply_upgrade(card, wave), card + " applied once")
		_check(not new_build.apply_upgrade(card, wave), card + " can't reapply")
		var snapshot: Dictionary = new_build.snapshot()
		var variant: String = str(snapshot.variants.get(slot, ""))
		var changed: Dictionary = Catalog.get_ability(boss, slot, variant)
		var base_delay: Dictionary = preview.get("base_cooldown", {})
		_check(is_equal_approx(float(base_delay.get("before", -1)), float(original.cooldown))
			and is_equal_approx(float(base_delay.get("after", -1)), float(changed.cooldown)), card + " preview reads exact both base casting timers")
		_check(str(base_delay.get("display", "")).begins_with("Базовая перезарядка") and str(offer.effect_text).contains(str(base_delay.display)),
			card + " cooldown tradeoff clearly labeled base rather than real-time")
		_check(changed.get("style") == style and str(original.style) != style and str(changed.label) == str(preview.get("to")), card + " routes to a distinct real cast definition")
		var wrong: Build = Build.new("gromm" if boss == "vulkan" else "vulkan")
		_check(not wrong.can_apply_upgrade(card, wave), card + " is unavailable to the wrong boss")
		_check(Build.new(boss).snapshot().variants.is_empty() and Catalog.get_ability(boss, slot) == original, card + " doesn't affect a new run or original template")

	var seen: Dictionary = {}
	for hero: Dictionary in Catalog.roster():
		var id: String = str(hero.id)
		for seed: int in range(12):
			var seat: int = seed % 2
			var player: Build = Build.new(id)
			var draft: Draft = Draft.new()
			var other: Draft = Draft.new()
			draft.configure(seed * 2048 + 3, "early-mut-%d-A" % seed)
			other.configure(seed * 2048 + 3, "early-mut-%d-B" % seed)
			for wave: int in [1, 4, 8]:
				player.advance_evolution(wave, 15)
				var open: Dictionary = draft.open_offer(seat, wave, player)
				var replay: Dictionary = other.open_offer(seat, wave, player)
				_check(open.get("cards", []).size() == 3 and open.cards == replay.get("cards", []), "%s reproducible independent three cards at break %d" % [id, wave])
				if open.get("cards", []).size() != 3:
					continue
				var unique: Dictionary = {}
				for card: Dictionary in open.cards:
					unique[str(card.id)] = true
					_check(str(card.id) not in ["ember_ledger.crater_seal", "bone_registry.grave_warden"], "unowned pack didn't enter open pool")
				_check(unique.size() == 3, "no repeated card in a personal offer")
				if wave == 4:
					var lesson: Dictionary = open.cards[0]
					_check(not lesson.get("ability_change", {}).is_empty(), id + " obvious gameplay pivot in a quick room")
					var choice: Dictionary = draft.choose(seat, str(open.offer_id), str(lesson.id), player)
					_check(bool(choice.get("ok", false)), id + " committed fresh slot through the same offer authority")
					seen[str(lesson.id)] = true
	_check_dependent_traits()
	if failed == 0:
		print("Mutation catalogue PASS: %d assertions, %d real ability swaps, all six early kit choices." % [checked, VARIANTS.size()])
	quit(1 if failed > 0 else 0)

func _check_dependent_traits() -> void:
	var slime: Build = Build.new("glups")
	slime.advance_evolution(8, 15)
	_check(slime.apply_upgrade("loyal_rib") and slime.snapshot().extra_minions > 1, "Glups's original Q still expands with class gear and evolution")
	var lost: Array = slime.preview_upgrade("mutation.silt_field").effects
	_check(_lost_feature(lost, "extra_minions"), "Slime's Q sidegrade openly previews dependent summon loss")
	_check(slime.apply_upgrade("mutation.silt_field") and slime.snapshot().extra_minions == 0, "selecting the puddle stops phantom summon count")
	_check(not slime.can_apply_upgrade("army_of_dusk") and not slime.can_apply_upgrade("loyal_rib"), "after losing summon, no falsely advertised class-summon cards")
	_check("не действует" in str(slime.snapshot().form_description), "evolution description explicitly notes a dormant summon effect")

	var skull: Build = Build.new("mortis")
	skull.advance_evolution(12, 15)
	_check(skull.apply_upgrade("loyal_rib") and skull.apply_upgrade("small_siphon"), "real summon resonance equipped first")
	var before: int = int(skull.snapshot().extra_minions)
	_check(skull.apply_upgrade("bone_registry.grave_warden") and skull.snapshot().extra_minions == before, "Mortis guardian Q still leaves the active corpse-raising E")
	_check(_lost_feature(skull.preview_upgrade("mutation.borrowed_breath").effects, "extra_minions"), "second mutation previews when the last expandable summon is lost")
	_check(skull.apply_upgrade("mutation.borrowed_breath") and skull.snapshot().extra_minions == 0, "both Mortis replacements disable only exhausted summon trait")
	_check(float(skull.snapshot().lifesteal) > .03 and "не действует" in str(skull.snapshot().resonances[0].description), "other learned resonance effects survive and dead component is explicit")
	_check(not skull.can_apply_upgrade("bone_registry.dawn") and skull.can_apply_upgrade("hungry_edge"), "unrelated choices are still available")

	var storm: Build = Build.new("zevron")
	storm.advance_evolution(8, 15)
	_check(storm.apply_upgrade("stolen_lightning"), "stacked targets from class gear")
	var original: int = int(storm.snapshot().extra_targets)
	_check(storm.apply_upgrade("mutation.sky_needle") and storm.snapshot().extra_targets == original and original >= 2, "new piercing spell still uses the existing target count")

func _lost_feature(effects: Array, id: String) -> bool:
	return effects.any(func(row: Dictionary) -> bool: return str(row.id) == id and int(row.get("before", 0)) > 0 and int(row.get("after", -1)) == 0)

func _check(condition: bool, reason: String) -> void:
	checked += 1
	if not condition:
		failed += 1
		push_error(reason)
