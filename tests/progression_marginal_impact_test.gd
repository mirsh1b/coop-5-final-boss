extends SceneTree
## A printed +13% is not a real +13% when the cap only has +0.7% left.
const Build = preload("res://scripts/progression/run_build.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
var errors: Array[String] = []
var checked := 0

func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok and errors.size() < 15: errors.append(label)

func make_build(ids: Array) -> RefCounted:
	var model = Build.new("vulkan")
	for id: String in ids:
		check(model.apply_upgrade(id), "legal real setup card: " + id)
	return model

func _initialize() -> void:
	var hit := make_build(["forge_dance", "forge_dance", "hot_lunch", "hot_lunch", "shattered_heavens", "kingmaker"])
	var blocked := hit.preview_upgrade("hungry_edge") as Dictionary
	check(str(blocked.effect_text).contains("+0,7%"), "reproduced +13% nominal with only a +0.7% effective increase")
	check(not hit.can_apply_upgrade("hungry_edge"), "a sub-one-percent pure damage perk is not a paid pick")
	check(not hit.apply_upgrade("hungry_edge"), "server cannot award the hollow card even on a direct request")
	check(hit.can_apply_upgrade("long_shadow"), "new meaningful radius remains available at damage cap")
	var life := make_build(["hedged_organ", "hedged_organ", "body_of_palace", "body_of_palace", "titan_growth"])
	check(str(life.preview_upgrade("hedged_organ").effect_text).contains("+1,3%"), "real capped health tradeoff reproduced")
	check(not life.can_apply_upgrade("hedged_organ"), "trading five percent speed for the last one percent health is suppressed")
	var rich := make_build(["coin_bell", "bright_rebate", "bright_rebate", "crown_coffer"])
	check(not rich.can_apply_upgrade("coin_bell"), "a three-percent tail at the income cap is not a paid pick")
	var recording := make_build(["bright_rebate", "bright_rebate", "debt_collector", "crown_coffer"])
	check(recording.can_apply_upgrade("coin_bell") and not recording.preview_upgrade("coin_bell").new_resonances.is_empty(), "the same coin remains meaningful if an actual uncompleted +8% health link is in reach")
	check(rich.can_apply_upgrade("crown_coffer"), "mixed cards survive if their other genuine damage benefit is material")
	var vampire := make_build(["small_siphon", "small_siphon", "small_siphon", "small_siphon", "give_back", "give_back"])
	check(is_zero_approx(float(vampire.snapshot().crit_chance)), "known zero-crit build")
	check(not vampire.can_apply_upgrade("red_watch"), "zero crit chance and capped lifesteal cannot turn crit multiplier into real damage")
	check(vampire.apply_upgrade("sharp_eye") and vampire.apply_upgrade("sharp_eye"), "a real crit route can alter viability")
	check(vampire.can_apply_upgrade("red_watch"), "improved critical damage is worth a pick again with a genuine critical chance")
	# A first equipped life-steal, integer extra target or slot replacement must not
	# be wrongly filtered by a single relative 'damage' threshold.
	check(Build.new("vulkan").can_apply_upgrade("small_siphon"), "first life-steal has a substantive new mechanical effect")
	check(Build.new("zevron").can_apply_upgrade("stolen_lightning"), "multiple real projectile targets remain a choice")
	check(Build.new("zevron").can_apply_upgrade("mutation.grounded_step", 3), "an unlocked alternate kit is not a stat-only offer")
	var dealer := Draft.new()
	for i: int in range(32):
		dealer.configure(9791+i, "caps-"+str(i))
		var offer := dealer.open_offer(i%2,7,hit)
		check(offer.cards.size() == 3, "still presents three playable options")
		for card: Dictionary in offer.cards:
			check(card.id != "hungry_edge" and hit.can_apply_upgrade(card.id,7), "late host offers no token or ineligible picks")
	if errors.is_empty(): print("Material upgrades PASS: %d checks; real +0.7%% damage and +1.3%% health leftovers excluded; integer, healing, new-style and useful secondary effects survive." % checked)
	else:
		for msg: String in errors: push_error(msg)
	quit(int(not errors.is_empty()))
