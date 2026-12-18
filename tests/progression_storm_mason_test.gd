extends SceneTree
## Real local store and draft, newly earned themed deck is never a free combat stat.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const PACK := "draft.storm_mason"
const GROMM := "storm_mason.lodestone_mill"
const ZEVRON := "storm_mason.heart_storm"
const WIRE := "storm_mason.storm_wire"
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
		var old_seen := 0
		var wire_seen := 0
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
			_check(_count(first, card) == 0 and _count(first, WIRE) == 0, "not unlocked before the advertised first chance")
			var choices: Dictionary = draft.open_offer(seat, 2, build, repeated.draft_unlocks())
			var offered: Array = choices.get("cards", [])
			_check(offered.size() == 3 and str(offered[2].id) in [card,WIRE], "book still curates a genuine eligible third card out of exactly three")
			var original := _count(choices,card) == 1
			old_seen += int(original)
			wire_seen += int(_count(choices,WIRE) == 1)
			var selected: String = card if original else WIRE
			var preview_rows: Array = (choices.get("cards", []) as Array).filter(func(item: Dictionary) -> bool: return item.get("id") == card)
			if not preview_rows.is_empty():
				var preview: Dictionary = preview_rows[0]
				var expected_hint: String = "7,7 → 9,9 с" if id == "gromm" else "9,8 → 15,7 с"
				_check(str(preview.effect_text).contains(expected_hint) and str(preview.ability_change.base_cooldown.display).begins_with("Базовая "),
					id + " exact accessible cooldown tradeoff shown in the real book offer")
			var locked_offer := locked.open_offer(seat, 2, build)
			_check(_count(locked_offer, card) == 0 and _count(locked_offer, WIRE) == 0, "unowned book leaks neither the original nor the optional new card")
			_check(build.snapshot().variants.is_empty(), "equipping book gives no automatic skill or stats")
			if not original:
				_check(not draft.choose(seat,str(choices.offer_id),card,build).ok,"an eligible original card cannot be chosen if a different legal option actually rolled")
			var chosen := draft.choose(seat,str(choices.offer_id),selected,build)
			var snap := build.snapshot()
			var picked: String = str(snap.variants.get(slot,""))
			if original:
				_check(bool(chosen.ok) and picked != "" and Catalog.get_ability(id,slot,picked).get("style") == row[3], "actual original card still changes exactly the expected ability slot")
			else:
				_check(bool(chosen.ok) and picked.is_empty() and (snap.relics as Array).has("storm_wire"),"the genuinely chosen second branch installs a relic, not a free spell replacement")
			_check(not draft.choose(seat,str(choices.offer_id),selected,build).ok,"replayed offer cannot apply either branch twice")
			var later := draft.open_offer(seat,6,build,repeated.draft_unlocks())
			_check(_count(later,selected)==0 and _count(later,WIRE if original else card)==1,"the accepted unstackable branch disappears and the other original/earned option remains attainable")
		_check(old_seen>0 and wire_seen>0,"both the old spell replacement and new paid branch are actually offered across fixed private boards")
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
