extends SceneTree
## Compare equal personal boards with/without the optional synergy slot, not just tooltips.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")

class Unguided extends Draft:
	func _link_alternative(rolled: Dictionary, _allowed: Array[Dictionary], _shown: Array[Dictionary], _build: Build, _rng: RandomNumberGenerator) -> Dictionary:
		return rolled

var failures: Array[String] = []
var checks := 0

func _check(test: bool, reason: String) -> void:
	checks += 1
	if not test and failures.size() < 15:
		failures.append(reason)

func _initialize() -> void:
	var recipe_count := 0
	for recipe: Dictionary in Catalog.resonances():
		var hero: String = recipe.get("characters", ["vulkan"])[0]
		var model = Build.new(hero)
		var ids: Array = recipe.requires.keys()
		_check(model.resonance_finishers().is_empty(), "empty build has no free combination")
		_check(model.apply_upgrade(ids[0]) and model.resonance_finishers().has(ids[1]), str(recipe.id) + " needs the real matching card")
		_check(model.apply_upgrade(ids[1]) and not model.resonance_finishers().has(ids[1]), str(recipe.id) + " no repeat bonus")
		recipe_count += 1
	var guided := 0
	var ordinary := 0
	var replaced := 0
	for hero: Dictionary in Catalog.roster():
		for sample: int in range(18):
			var build = Build.new(hero.id)
			# Every fixture begins with an actual, eligible half of an authored recipe.
			build.apply_upgrade(["sure_step", "growing_shell", "bright_rebate"][sample % 3])
			var random_draft = Unguided.new()
			var linked := Draft.new()
			var seat := sample % 2
			for dealer: Draft in [random_draft, linked]:
				dealer.configure(2341 + 983 * sample, "same-run")
			for wave: int in [2,3,4,5,7,8,11]:
				build.advance_evolution(wave, 15)
				var plain: Dictionary = random_draft.open_offer(seat, wave, build, ["draft.half_throne"])
				var open: Dictionary = linked.open_offer(seat, wave, build, ["draft.half_throne"])
				if plain.cards != open.cards:
					_check(wave in [3,7,11], "never takes a pack, signature or skill lesson")
					_check(plain.cards.slice(0,2) == open.cards.slice(0,2), "timeout and second choice stay untouched")
					_check(plain.cards[2].rarity == open.cards[2].rarity, "no rarity inflation")
					_check(not (open.cards[2].new_resonances as Array).is_empty(), "choice actually unlocks a labelled combo")
					replaced += 1
				var unique := {}
				for card: Dictionary in open.cards: unique[card.id] = true
				_check(unique.size() == 3 and linked.offer_for(seat) == open, "three distinct options; stored selection is not re-rolled")
				if wave in [3,7,11]:
					ordinary += int(plain.cards.any(_new_link))
					guided += int(open.cards.any(_new_link))
				if wave == 11 and open.cards.any(_new_link):
					var card: Dictionary = (open.cards as Array).filter(_new_link)[0]
					var previous: Dictionary = build.snapshot()
					var chosen := linked.choose(seat, open.offer_id, card.id, build)
					_check(chosen.ok and chosen.build.resonances.size() > previous.resonances.size(), "accepting the option installs the advertised real link")
					for effect: Dictionary in card.effects:
						_check(is_equal_approx(float(chosen.build[effect.id]),float(effect.after)), "server installs previewed stat exactly")
	_check(replaced > 24 and guided > ordinary * 1.65, "measurable improvement across equal, unchanged-rarity boards")
	if failures.is_empty():
		print("Optional links PASS: %d recipes, %d checks; equal board sample %d→%d offers with a real combo (%d same-rarity replacements)." % [recipe_count,checks,ordinary,guided,replaced])
	else:
		for failure: String in failures: push_error(failure)
	quit(int(not failures.is_empty()))

static func _new_link(card: Dictionary) -> bool:
	return not (card.new_resonances as Array).is_empty()
