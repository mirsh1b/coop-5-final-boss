extends SceneTree

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
var failures: Array[String] = []

func check(value: bool, why: String) -> void:
	if not value:
		failures.append(why)

func valid_cards(offer: Dictionary) -> bool:
	var seen: Dictionary = {}
	for card: Dictionary in offer.get("cards", []):
		if seen.has(card.id) or str(card.name).is_empty() or str(card.description).is_empty():
			return false
		seen[card.id] = true
	return seen.size() == 3

func ids(offer: Dictionary) -> Array:
	var out: Array = []
	for card: Dictionary in offer.get("cards", []):
		out.append(card.id)
	return out

func _initialize() -> void:
	var counts: Dictionary = {}
	for i: int in range(100):
		var rarity: String = Draft.rarity_for_roll(i)
		counts[rarity] = int(counts.get(rarity, 0)) + 1
	check(counts == {"common": 50, "uncommon": 25, "rare": 15, "epic": 8, "legendary": 2}, "specified rarity weights")
	check(Catalog.upgrades().size() >= 45, "substantive upgrade pool")

	var host_build: Build = Build.new("vulkan")
	var guest_build: Build = Build.new("mortis")
	var draft: Draft = Draft.new()
	draft.configure(404, "first-room")
	var host: Dictionary = draft.open_offer(0, 1, host_build)
	var guest: Dictionary = draft.open_offer(1, 1, guest_build)
	check(valid_cards(host) and valid_cards(guest), "three nonduplicating cards per seat at first break")
	check(str(host.offer_id) != str(guest.offer_id), "independent offer tokens")
	check(ids(host) != ids(guest), "per-seat RNG and identity")
	for offer: Dictionary in [host, guest]:
		var first: Dictionary = Catalog.get_upgrade(str(offer.cards[0].id))
		check(bool(first.get("signature", false)), "first break guarantees a signature effect")
	var vampirical: Dictionary = guest_build.snapshot()
	check(not bool(draft.choose(0, str(guest.offer_id), str(guest.cards[0].id), host_build).get("ok", false)), "cannot steal another seat's offer")
	check(not bool(draft.choose(0, str(host.offer_id), str(host.cards[0].id), guest_build).get("ok", false)), "cannot use wrong build instance")
	check(not bool(draft.choose(0, str(host.offer_id), "wrong_card", host_build).get("ok", false)), "cannot submit unoffered upgrade")
	host.cards[0].id = "mutation_from_the_client"
	var same: Dictionary = draft.offer_for(0)
	check(str(same.cards[0].id) != "mutation_from_the_client", "client cannot mutate the host's offer")
	var honest_id: String = str(same.cards[0].id)
	check(draft.choose(0, str(same.offer_id), honest_id, host_build).ok, "one honest card is accepted")
	check(not draft.choose(0, str(same.offer_id), honest_id, host_build).ok, "repeated submission denied")
	check(host_build.owned_count(honest_id) == 1 and host_build.snapshot().picks == 1, "award precisely once")
	check(host_build.snapshot().damage > 1.0, "first Vulkan card changes a real combat stat")
	check(guest_build.snapshot() == vampirical, "host's commit did not touch guest")
	check(draft.offer_for(0).chosen_id == honest_id, "reconnect remembers one accepted choice")
	draft.configure(404, "first-room")
	check(draft.open_offer(0, 1, host_build).chosen_id == honest_id, "repeat setup must not reopen a consumed offer")
	var new_draft: Draft = Draft.new()
	new_draft.configure(404, "second-room")
	var fresh: Dictionary = new_draft.open_offer(0, 1, Build.new("vulkan"))
	check(ids(fresh) == ids(same) and fresh.offer_id != same.offer_id, "fixed seed reproducible but rejects cross-run replay")

	var standard: Build = Build.new("mortis")
	check(not standard.advance_evolution(4, 30), "no early forced evolution")
	check(standard.advance_evolution(5, 30) and standard.snapshot().awakened and standard.snapshot().extra_minions >= 1, "visible and meaningful awakening at wave five")
	check(not standard.advance_evolution(9, 30) and standard.snapshot().evolution == 0, "before first long-run form")
	check(standard.advance_evolution(10, 30) and standard.snapshot().evolution == 1, "first form at ten")
	check(standard.advance_evolution(20, 30) and standard.snapshot().evolution == 2, "second form at twenty")
	check(not standard.advance_evolution(8, 30) and standard.snapshot().evolution == 2, "stale wave cannot undo evolution")
	var quick: Build = Build.new("vulkan")
	check(quick.advance_evolution(5, 15) and quick.snapshot().awakened and quick.snapshot().scale > 1.0, "quick-mode early change")
	check(quick.advance_evolution(8, 15) and quick.snapshot().evolution == 1, "quick first form before final act")
	check(quick.advance_evolution(12, 15) and quick.snapshot().evolution == 2, "quick second form before last three waves")

	var marathon: Build = Build.new("mortis")
	marathon.advance_evolution(50, 0)
	for pass_index: int in range(12):
		for def: Dictionary in Catalog.upgrades():
			if not bool(def.get("boon", false)) and marathon.can_apply_upgrade(str(def.id), 50):
				marathon.apply_upgrade(str(def.id), 50)
	var all_capped: bool = true
	for def: Dictionary in Catalog.upgrades():
		if not bool(def.get("boon", false)) and marathon.can_apply_upgrade(str(def.id), 50):
			all_capped = false
	check(all_capped, "long-run fixture reaches all permanent caps for this boss")
	var late: Draft = Draft.new()
	late.configure(404, "late-room")
	var before: Dictionary = marathon.snapshot()
	var fallback: Dictionary = late.open_offer(1, 50, marathon)
	check(valid_cards(fallback), "full caps still offer three viable recovery cards")
	for card: Dictionary in fallback.get("cards", []):
		check(bool(Catalog.get_upgrade(str(card.id)).get("boon", false)), "fully capped card is a real temporary boon")
	var chosen: String = str(fallback.cards[0].id)
	check(late.choose(1, str(fallback.offer_id), chosen, marathon).ok, "eligible late boon accepted")
	var stacked: Dictionary = marathon.snapshot()
	check(stacked.active_boon == chosen and stacked.boon_expires_after_wave == 51, "only the next wave")
	var differs: bool = false
	for key: String in ["damage", "armor", "radius", "cooldown"]:
		if float(stacked[key]) != float(before[key]):
			differs = true
	check(differs, "even at caps the selected recovery has a real combat effect")
	check(marathon.advance_evolution(51, 0), "end of next wave removes boon and triggers sync")
	var after: Dictionary = marathon.snapshot()
	check(after.active_boon == "" and after.stats_revision > stacked.stats_revision, "expiry advances revision")
	for key: String in ["damage", "armor", "radius", "cooldown"]:
		check(float(after[key]) == float(before[key]), "recovery never grows or decays permanent stacks: " + key)
	check(valid_cards(late.open_offer(1, 51, marathon)), "repeat endless board still viable")

	if failures.is_empty():
		print("Draft/progression PASS: exact rarity table, three private deterministic choices, one award, early signature, 15/30-wave forms, independently viable capped replay")
	else:
		for failure: String in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)
