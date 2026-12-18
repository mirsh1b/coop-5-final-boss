extends SceneTree
## Public rendered controls over real shipped draft card data. Free of any
## campaign time acceleration; authority-side keypad acceptance is separately
## exercised by the real two-process lan_resume_choice case.
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
var vp: SubViewport
var hud: Variant
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_drive.call_deferred()

func _drive() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(680,440)
	root.add_child(vp)
	hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	vp.add_child(hud)
	await _frames()
	var build := Build.new("mortis")
	var draft := Draft.new()
	draft.configure(445, "draft-keyboard-fixture")
	var offer := draft.open_offer(0, 3, build, ["draft.bone_registry"])
	check(offer.cards.size() == 3, "real progression system supplied full local offer")
	hud.start_match({"match_id":"nav-hud"})
	hud._offline = false
	var frame := {"wave":{"wave": 3,"phase":"break","seconds_left":12.0},"economy":{"gold":19,"buildings":[{"id":"tower","name":"Башня","description":"Защита","level":0,"cost":12,"available":true}]}}
	hud.apply_snapshot(frame)
	hud.show_offer(offer)
	await _frames()
	var cards := _buttons("draft:")
	if not check(cards.size() == 3, "real offer exposes three identified keyboard controls"):
		_finish()
		return
	for i in range(3):
		var model: Dictionary = offer.cards[i]
		var card: Button = cards[i]
		check(str(card.accessibility_name).begins_with("%d. %s" % [i+1, model.title]), "each empty-text card names index and actual item")
		check(str(card.accessibility_name).contains(str(model.rarity_label)), "rarity not indicated only by color")
		check(str(card.accessibility_description).contains(str(model.description)) and str(card.accessibility_description).contains(str(model.effect_text)), "matches visible description and numerical effect")
	check(vp.gui_get_focus_owner() == cards[0], "fresh offer begins at first action")
	await _key(KEY_TAB)
	check(vp.gui_get_focus_owner() == cards[1], "Tab actually highlights second card")
	await _key(KEY_B)
	check(hud._showing_modal == "build", "B opens constructions without selecting highlighted card")
	var quotes := _buttons("shop:buy:")
	check(quotes.size() == 1 and str(quotes[0].accessibility_name).contains("Башня") and str(quotes[0].accessibility_name).contains("12") and str(quotes[0].accessibility_description).contains("общей казны"), "spoken quote identifies construction, price and shared gold")
	await _key(KEY_B)
	cards = _buttons("draft:")
	check(hud._showing_modal == "draft" and cards.size() == 3 and vp.gui_get_focus_owner() == cards[1], "same-offer return rebuilds but restores actual second card")
	check(hud._pending_pick == "" and hud._last_pick == "", "navigation has not submitted a private choice")
	await _key(KEY_B)
	var shop_focus := vp.gui_get_focus_owner()
	hud.show_offer(offer.duplicate(true))
	await _frames()
	check(hud._showing_modal == "build" and vp.gui_get_focus_owner() == shop_focus, "reliable same-offer redelivery must not dismiss an open shared shop")
	var later: Dictionary = offer.duplicate(true)
	later["offer_id"] = str(offer.offer_id) + "-next"
	hud.show_offer(later)
	# Production brings a *new* offer to the front immediately. Pressing B at
	# this point would reopen the shop, not close it. Observe that transition.
	await _frames()
	cards = _buttons("draft:")
	check(hud._showing_modal == "draft" and cards.size() == 3 and vp.gui_get_focus_owner() == cards[0], "same card IDs under another offer must not restore old cursor")
	await _key(KEY_TAB)
	var newest: Dictionary = later.duplicate(true)
	newest["offer_id"] = str(offer.offer_id) + "-third"
	hud.show_offer(newest)
	await _frames()
	cards = _buttons("draft:")
	check(hud._showing_modal == "draft" and cards.size() == 3 and vp.gui_get_focus_owner() == cards[0], "replacement while already reading a draft focuses the new first card, never a freed control")
	vp.queue_free()
	await process_frame
	_finish()

func _buttons(prefix: String) -> Array[Button]:
	var rows: Array[Button] = []
	for n in hud._panel.find_children("*", "Button", true, false):
		if n is Button and n.is_visible_in_tree() and str(n.get_meta("hud_focus_key", "")).begins_with(prefix): rows.append(n)
	return rows

func _frames() -> void:
	for _i in range(5): await process_frame

func _key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		vp.push_input(key, true)
	await _frames()

func check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok: failures.append(why)
	return ok

func _finish() -> void:
	for why in failures: push_error("DRAFT NAV FAIL " + why)
	if failures.is_empty(): print("PASS same-offer cursor through actual B/Tab, new offer resets; explicit item/rarity/effect/price labels; checks=", checks)
	quit(0 if failures.is_empty() else 1)
