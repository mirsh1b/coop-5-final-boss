extends SceneTree
## Real local store and draft, newly earned themed deck is never a free combat stat.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const PACK := "draft.storm_mason"
const GROMM := "storm_mason.lodestone_mill"
const ZEVRON := "storm_mason.heart_storm"
var failed: int = 0
var checked: int = 0

func _initialize() -> void:
	var dir: String = "user://storm-mason-qa-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var path: String = dir.path_join("test-profile.json")
	var profile: Profile = Profile.new(path)
	_check(not profile.purchase(PACK).ok and profile.draft_unlocks().is_empty(), "new deck requires earned crystals")
	var full: Dictionary = profile.award_run({"run_id":"tested-published-receipt", "boss":"vulkan", "mode":"quick", "difficulty":2, "waves_cleared":15, "outcome":"win"})
	_check(full.ok and full.crystals == 39, "unchanged standard crystal reward")
	var unlock: Dictionary = profile.purchase(PACK)
	_check(unlock.ok and unlock.equipped and unlock.profile.crystals == 17, "real optional loadout at 22, equipped within two slots")
	_check(not profile.purchase(PACK).ok, "cannot buy the same book twice")
	var repeated: Profile = Profile.new(path)
	repeated.load_from_disk()
	_check(repeated.draft_unlocks() == [PACK], "repeat process restores only the equipped thematic book")

	for row: Array in [["gromm", GROMM, "special", "tornado"], ["zevron", ZEVRON, "e", "storm"]]:
		for seed: int in range(12):
			var id: String = row[0]
			var card: String = row[1]
			var slot: String = row[2]
			var build: Build = Build.new(id)
			var draft: Draft = Draft.new()
			var locked: Draft = Draft.new()
			draft.configure(seed + 2026, "themed-%s-%d" % [id,seed])
			locked.configure(seed + 2026, "unowned-%s-%d" % [id,seed])
			var seat: int = seed % 2
			var first: Dictionary = draft.open_offer(seat, 1, build, repeated.draft_unlocks())
			_check(_count(first, card) == 0, "not unlocked before the advertised first chance")
			var choices: Dictionary = draft.open_offer(seat, 2, build, repeated.draft_unlocks())
			_check(choices.get("cards", []).size() == 3 and _count(choices, card) == 1, "book curates an early real third-card opportunity, no extra pick")
			var preview_rows: Array = (choices.get("cards", []) as Array).filter(func(item: Dictionary) -> bool: return item.get("id") == card)
			if not preview_rows.is_empty():
				var preview: Dictionary = preview_rows[0]
				var expected_hint: String = "7,7 → 9,9 с" if id == "gromm" else "9,8 → 15,7 с"
				_check(str(preview.effect_text).contains(expected_hint) and str(preview.ability_change.base_cooldown.display).begins_with("Базовая "),
					id + " exact accessible cooldown tradeoff shown in the real book offer")
			_check(_count(locked.open_offer(seat, 2, build), card) == 0, "unowned deck never leaks into private offer")
			_check(build.snapshot().variants.is_empty(), "equipping book gives no automatic skill or stats")
			var chosen: Dictionary = draft.choose(seat, str(choices.offer_id), card, build)
			var picked: String = str(build.snapshot().variants.get(slot, ""))
			_check(chosen.get("ok", false) and picked != "" and Catalog.get_ability(id,slot,picked).get("style") == row[3], "accepted choice changes exactly expected production ability slot")
			_check(not draft.choose(seat, str(choices.offer_id), card, build).ok, "replayed offer can't apply another ability")
			_check(_count(draft.open_offer(seat, 6, build, repeated.draft_unlocks()), card) == 0, "unstackable cast does not dilute a future deck")
	for other_hero: String in ["vulkan", "mortis", "drakar", "glups"]:
		var spare: Draft = Draft.new()
		spare.configure(2026, "other-equipped-book")
		var normal: Dictionary = spare.open_offer(0, 2, Build.new(other_hero), repeated.draft_unlocks())
		_check(normal.get("cards", []).size() == 3 and _count(normal, GROMM) == 0 and _count(normal, ZEVRON) == 0, "foreign themed book adds no irrelevant card and no empty slot")
	_check(repeated.set_draft_pack(PACK, false).ok and repeated.draft_unlocks().is_empty() and repeated.is_unlocked(PACK), "deselection removes offers without losing purchase")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	if failed == 0:
		print("Storm mason PASS: %d checks, two earned optional spell replacements and exactly three personal options." % checked)
	quit(1 if failed else 0)

func _count(offer: Dictionary, id: String) -> int:
	return (offer.get("cards", []) as Array).filter(func(row: Dictionary) -> bool: return str(row.get("id", "")) == id).size()

func _check(ok: bool, reason: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		push_error(reason)
