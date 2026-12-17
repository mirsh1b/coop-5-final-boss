extends SceneTree
## Pure coordinator endurance test. No human timing, graphics, connection, or save file.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const CLASS_PACK: Dictionary = {
	"vulkan": "draft.ember_ledger", "drakar": "draft.ember_ledger",
	"mortis": "draft.bone_registry", "glups": "draft.bone_registry",
	"gromm": "draft.storm_mason", "zevron": "draft.storm_mason",
}
var choices_seen: Dictionary = {}
var failed: int = 0
var checks: int = 0
var boards: int = 0
var valid_choices: int = 0
var capped_boards: int = 0
var max_offer_bytes: int = 0

func _initialize() -> void:
	var begun: int = Time.get_ticks_msec()
	for hero: Dictionary in Catalog.roster():
		for route: int in range(3):
			_exercise(str(hero.id), route)
		_force_caps(str(hero.id))
	print("Endless gear: %d/%d assertions, %d native coordinator boards through wave 65, %d accepted choices, %d fully capped rotations, %d distinct cards seen, offer max %d UTF-8 bytes, %.2f s wall." % [
		checks-failed, checks, boards, valid_choices, capped_boards, choices_seen.size(), max_offer_bytes, float(Time.get_ticks_msec() - begun)/1000.0
	])
	quit(1 if failed else 0)

func _packs(hero: String, route: int) -> Array:
	if route == 0:
		return []
	return [CLASS_PACK.get(hero, "draft.half_throne"), "draft.half_throne"]

func _exercise(hero: String, route: int) -> void:
	var salt: int = (hero + str(route)).hash()
	var model: Build = Build.new(hero)
	var other: Build = Build.new("vulkan" if hero != "vulkan" else "mortis")
	var draft: Draft = Draft.new()
	var seat: int = route % 2
	draft.configure(salt, "endless-case-%s-%d" % [hero,route])
	var old: String = ""
	var equipped: Array = _packs(hero, route)
	for wave: int in range(1,66):
		model.advance_evolution(wave, 30)
		var prior: Dictionary = model.snapshot()
		if wave in [5,10,20]:
			_check(bool(prior.awakened) and int(prior.evolution) == (0 if wave == 5 else (1 if wave == 10 else 2)), hero+" exact known thresholds in endless")
		var offer: Dictionary = draft.open_offer(seat, wave, model, equipped)
		if not _board_ok(offer, hero, equipped, wave):
			continue
		_check(str(offer.offer_id) != old, "nonce doesn't repeat at a new wave")
		_check(draft.open_offer(seat, wave, model, equipped) == offer, "repeated reads return one stable board")
		_check(draft.open_offer(seat, wave, other, equipped).is_empty(), "wrong build cannot rebind a board")
		var card: Dictionary = offer.cards[(wave + route) % 3]
		var choice: Dictionary = draft.choose(seat, str(offer.offer_id), str(card.id), model)
		_check(bool(choice.get("ok", false)), "all sampled offered choices are still privately legal")
		if choice.get("ok", false):
			valid_choices += 1
		_check(int(model.snapshot().picks) == int(prior.picks) + 1 and other.snapshot().picks == 0, "only the owner receives one upgrade")
		_check(not draft.choose(seat, str(offer.offer_id), str(card.id), model).ok, "repeat or retry doesn't grant another choice")
		old = str(offer.offer_id)

func _force_caps(hero: String) -> void:
	var run: Build = Build.new(hero)
	var equipped: Array = _packs(hero, 2)
	run.advance_evolution(75, 30)
	for _attempt: int in range(13):
		for item: Dictionary in Catalog.upgrades():
			var unlock: String = str(item.get("unlock", ""))
			if not bool(item.get("boon", false)) and (unlock.is_empty() or equipped.has(unlock)):
				run.apply_upgrade(str(item.id), 75)
	var draft: Draft = Draft.new()
	draft.configure(85, "fully-capped-"+hero)
	var rest: Dictionary = run.snapshot()
	for wave: int in range(75,81):
		run.advance_evolution(wave, 30)
		var offer: Dictionary = draft.open_offer(0,wave,run,equipped)
		if not _board_ok(offer,hero,equipped,wave):
			continue
		capped_boards += 1
		for card: Dictionary in offer.cards:
			_check(bool(card.one_wave) and not (card.effects as Array).is_empty(), hero+" still has three actual one-wave boosts after exhaustion")
		var id: String = str(offer.cards[wave%3].id)
		_check(draft.choose(0,str(offer.offer_id),id,run).ok and run.snapshot().boon_expires_after_wave == wave+1, "actual one-wave recovery is installed")
		_check(run.advance_evolution(wave+1,30) and run.snapshot().active_boon == "", "the next clear reliably expires recovery")
		for key: String in ["radius","damage","cooldown","armor","extra_minions","extra_targets"]:
			_check(is_equal_approx(float(run.snapshot()[key]),float(rest[key])), "cap-safe boons do not grow permanent stats")

func _board_ok(offer: Dictionary, hero: String, equipped: Array, wave: int) -> bool:
	boards += 1
	if offer.get("cards", []).size() != 3:
		_check(false, "%s lost a card at wave %d" % [hero,wave])
		return false
	max_offer_bytes = maxi(max_offer_bytes, JSON.stringify(offer).to_utf8_buffer().size())
	var local: Dictionary = {}
	for card: Dictionary in offer.cards:
		var id: String = str(card.id)
		_check(not local.has(id) and not str(card.effect_text).is_empty(), "three unique options show a real effect")
		_check(not (card.effects as Array).is_empty() or not (card.ability_change as Dictionary).is_empty() or not (card.relic_change as Dictionary).is_empty(), "effect is encoded structurally")
		local[id] = true
		choices_seen[id] = true
		var data: Dictionary = Catalog.get_upgrade(id)
		var family: Variant = data.get("characters", [])
		var unlock: String = str(data.get("unlock", ""))
		_check((family.is_empty() or family.has(hero)) and (unlock.is_empty() or equipped.has(unlock)), "offers never expose locked abilities for another loadout")
	return true

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 35:
			push_error(reason)
