extends SceneTree
## Whole legal Quick careers, not independent pools: consume the existing default
## each break until a new relic is actually offered, then take it once. Counts
## are first exposures; never claim an equip grants a card or a timed guarantee.
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const CASES := [
	["vulkan", "draft.half_throne", "half_throne.relay_seal"],
	["mortis", "draft.bone_registry", "bone_registry.wake_bell"],
	["gromm", "draft.storm_mason", "storm_mason.storm_wire"],
]
const SAMPLES := 18
const LAST_BREAK := 14
var failures: Array[String] = []
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok and failures.size() < 12: failures.append(message)

func sample(hero: String, deck: String, wanted: String, index: int, paid: bool) -> int:
	var model := Build.new(hero)
	var dealer := Draft.new()
	var seat := index % 2
	dealer.configure(5417 + 9749 * index, "legal-career-exposure-%d" % index)
	var first := 0
	for wave: int in range(1, LAST_BREAK + 1):
		model.advance_evolution(wave, 15)
		var offer := dealer.open_offer(seat, wave, model, [deck] if paid else [])
		var cards: Array = offer.get("cards", [])
		check(cards.size() == 3, "actual private board still has three choices")
		if cards.size() != 3: return first
		var choice: String = str(cards[0].id)
		var distinct := {}
		for card: Dictionary in cards:
			distinct[card.id] = true
			if card.id == wanted:
				check(paid and wave >= 2 and first == 0, "unauthorized, repeated or premature paid relic")
				if first == 0:
					first = wave
					choice = wanted
		check(distinct.size() == 3, "no duplicate option displaced a genuine card")
		var response := dealer.choose(seat, offer.offer_id, choice, model)
		check(bool(response.get("ok", false)) and int(response.get("build", {}).get("picks", 0)) == wave, "only one real choice accepted per completed wave")
	return first

func _initialize() -> void:
	var results: Dictionary = {}
	for spec: Array in CASES:
		var seen2 := 0
		var seen6 := 0
		var seen14 := 0
		var free := 0
		var times: Array[int] = []
		for index: int in range(SAMPLES):
			var first := sample(str(spec[0]), str(spec[1]), str(spec[2]), index, true)
			if first > 0:
				times.append(first)
				seen2 += int(first <= 2)
				seen6 += int(first <= 6)
				seen14 += 1
			free += int(sample(str(spec[0]), str(spec[1]), str(spec[2]), index, false) > 0)
		times.sort()
		results[spec[0]] = {"n": SAMPLES, "by2": seen2, "by6": seen6, "by14": seen14, "default": free, "first_breaks": times}
		check(free == 0 and seen14 > 0, "real discoverability comes from the owner's earned deck, not from shared unlock leakage")
	if failures.is_empty():
		print("DUET RELIC OPPORTUNITY PASS: %d complete non-boss Quick break boards; %d invariants; first genuine choices %s" % [CASES.size()*SAMPLES*LAST_BREAK*2, checks, JSON.stringify(results)])
	else:
		for problem: String in failures: push_error(problem)
	quit(int(not failures.is_empty()))
