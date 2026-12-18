extends SceneTree
## Compact earned spellbook copy in the actual player's HUD, with the real private draft model.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const CASES: Array[Dictionary] = [
	{"boss":"gromm", "id":"storm_mason.lodestone_mill", "slot":"special", "style":"tornado",
		"terms":["дальнего валуна", "три ударных пульса", "перед Громмом"], "delay":"7,7 → 9,9 с",
		"old":"ПКМ оставляет три ударных пульса перед Громмом. Они хорошо держат одну точку, но не долетают до дальнего строя вместо валуна. До конца забега."},
	{"boss":"zevron", "id":"storm_mason.heart_storm", "slot":"e", "style":"storm",
		"terms":["Три слабых пульса", "центра арены", "смерча по прицелу"], "delay":"9,8 → 15,7 с",
		"old":"E разражается тремя слабее бьющими волнами в центре арены, не в месте прицела. Гроза значительно шире смерча, но восстанавливается дольше. До конца забега."},
]
var failures: int = 0

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(680, 440)
	root.add_child(vp)
	var hud: Variant = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	vp.add_child(hud)
	await _layout()
	for row: Dictionary in CASES:
		var build: Build = Build.new(row.boss)
		var draft: Draft = Draft.new()
		var offer: Dictionary = {}
		var views: Array = []
		# The book's earned slot can now contain either branch. Find a natural
		# board for the spell whose exact real three-pulse UI is under test.
		for sample: int in range(1451,1483):
			draft.configure(sample,"compact-" + str(row.boss))
			offer = draft.open_offer(0,2,build,["draft.storm_mason"])
			views = offer.get("cards",[]).filter(func(card: Dictionary) -> bool: return str(card.id)==str(row.id))
			if views.size()==1: break
		if views.size() != 1:
			_check(false, "exact earned card resolves in public offer")
			continue
		var model: Dictionary = views[0]
		for term: String in row.terms:
			_check(str(model.description).contains(term), "clear changed targeting: " + term)
		_check(str(model.description).contains("До конца забега."), "explicit per-run duration")
		_check(str(model.description).begins_with(str(model.ability_change.description)), "tooltip and preview agree")
		hud.start_match({"match_id":"compact-" + str(row.boss)})
		hud._offline = false
		hud.apply_snapshot({"wave":{"wave":2,"phase":"break","seconds_left":10}})
		hud.show_offer(offer)
		await _layout()
		_check(vp.size == Vector2i(680,440) and hud._surface.size == Vector2(680,440) and hud._showing_modal == "draft", "actual 680x440 draft")
		var desc: Label
		var effect: Label
		for part: Node in hud._panel.find_children("*","Label",true,false):
			var child: Label = part as Label
			if child.text == str(model.description):
				desc = child
			if child.text == str(model.effect_text):
				effect = child
		if desc == null or effect == null:
			_check(false, "full new description and before/after preview render")
			continue
		var button: Button = desc.get_parent().get_parent().get_parent() as Button
		_check(button != null and button.is_visible_in_tree(), "enabled native card in draft")
		_check(effect.text.contains(str(row.delay)) and effect.text.contains(str(model.ability_change.to)), "exact base cooldown and actual changed skill visible")
		_check(effect.get_global_rect().end.y < button.get_global_rect().end.y, "whole effect text fits card without clipping")
		var concise_lines: int = desc.get_line_count()
		desc.text = row.old
		await _layout()
		var old_lines: int = desc.get_line_count()
		_check(old_lines > concise_lines, "shorter real layout for " + str(row.boss))
		var receipt: Dictionary = draft.choose(0, str(offer.offer_id), row.id, build)
		var actual: Dictionary = Catalog.get_ability(row.boss,row.slot,str(build.snapshot().variants.get(row.slot,"")))
		_check(receipt.ok and actual.style == row.style and int(actual.count) == 3, "chosen card keeps real action and three pulse model")
		_check(is_equal_approx(float(actual.cooldown),float(model.ability_change.base_cooldown.after)), "actual base cooldown equals visible preview")
		print("%s at 680x440: %d → %d description lines, cooldown: %s" % [row.boss,old_lines,concise_lines,row.delay])
	vp.queue_free()
	await process_frame
	if failures == 0:
		print("Storm Mason HUD PASS: clear shorter copy at real 680x440 with unchanged real cast selection and timings.")
	quit(1 if failures else 0)

func _layout() -> void:
	for frame: int in range(8):
		await process_frame

func _check(valid: bool, text: String) -> void:
	if not valid:
		failures += 1
		push_error(text)
