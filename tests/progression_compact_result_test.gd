extends SceneTree
## Real ScrollContainer geometry after focus settles at the smallest supported viewport.
const Profile = preload("res://scripts/progression/profile_store.gd")
const SIZE := Vector2i(680,440)
const SAMPLE := {
	"run_id":"compact-career-first-win", "boss":"vulkan", "partner_boss":"mortis",
	"victory":true, "outcome":"win", "mode":"quick", "difficulty":2, "completed_waves":15, "waves_cleared":15,
	"active_seconds":891.833, "arena_id":"citadel",
	"players":{0:{"boss":"vulkan","nickname":"Испытатель — ведущий","kills":301,"damage":28973,"downs":0},
		1:{"boss":"mortis","nickname":"Испытатель — напарник","kills":380,"damage":36255,"downs":0}}
}
var failures: int = 0

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	root.add_child(vp)
	var profile: Profile = Profile.new("user://compact-result-qa.json")
	var granted: Dictionary = profile.award_run(SAMPLE)
	_check(granted.ok and int(granted.crystals) == 39 and int(granted.xp) == 590, "genuine result-view reward fixture")
	var hud: Variant = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	vp.add_child(hud)
	await _layout()
	hud.start_match({"match_id":"first-compact"})
	hud.show_result(SAMPLE)
	hud.set_local_reward(granted)
	await _layout()
	var shown: Rect2 = hud._scroll.get_global_rect().intersection(Rect2(Vector2.ZERO,Vector2(SIZE)))
	_assert_summary(hud, shown, "guest")
	var more_badges: Array = hud._panel.find_children("*", "MenuButton", true, false)
	if _check_result(more_badges.size() == 1, "all new achievements are inspectable on the result screen"):
		var popup: PopupMenu = more_badges[0].get_popup()
		_check(popup.item_count == granted.new_achievements.size(), "no earned badge is hidden behind only a number")
		for i: int in range(popup.item_count):
			_check(popup.get_item_text(i) == str(granted.new_achievements[i].name), "native popup lists the actual earned names")

	_check(_label(hud._panel,"Можно остаться в комнате") != null, "guest can still wait for their host")
	_check(_focus_action(hud, "В главное меню") != null, "guest has the same return action")
	await _layout()
	_assert_summary(hud, shown, "after guest focus-follow")
	hud._scroll.scroll_vertical = int(hud._scroll.get_v_scroll_bar().max_value)
	await _layout()
	_check(_in_view(_label(hud._panel,"Испытатель — напарник"),shown), "both-seat stats remain reachable by scrolling")
	_check(hud._scroll.scroll_vertical > 0, "small result can scroll through all stats")

	var lan: Variant = root.get_node("Lan")
	var udp := PacketPeerUDP.new()
	if _check_result(udp.bind(0,"127.0.0.1") == OK, "scoped loopback lobby port"):
		var port := udp.get_local_port()
		udp.close()
		if _check_result(lan.start_host("Проверка","vulkan","quick",2,"127.0.0.1",port) == OK, "actual host result controls"):
			hud.start_match({"match_id":"host-compact"})
			hud.show_result(SAMPLE)
			# A real receipt often reaches the pane after the result.
			await _layout()
			_check(_focus_action(hud, "Вернуться в лобби") != null, "host focuses same return-to-lobby action")
			await _layout()
			hud.set_local_reward(granted)
			await _layout()
			shown = hud._scroll.get_global_rect().intersection(Rect2(Vector2.ZERO,Vector2(SIZE)))
			_assert_summary(hud, shown, "after host focus and delayed receipt")
			_check(_focus_action(hud, "Вернуться в лобби") != null, "host return still reachable")
			await _layout()
			_assert_summary(hud, shown, "after host focus-follow")
			hud.set_local_reward({"ok":false,"error":"profile_busy"})
			await _layout()
			_check(_in_view(_label(hud._panel,"Не удалось сохранить награду"),shown), "real save error stays visible")
			_check(_label(hud._panel,"Можно открыть") == null, "no unsaved/disputed next-boss claim")
			lan.leave(false)

	var menu: Variant = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	menu.bind_profile(profile)
	vp.add_child(menu)
	menu._show_page("profile")
	await _layout()
	var buy: Button
	for candidate: Node in menu._content.find_children("*", "Button", true, false):
		if candidate.text == "32 кристаллов":
			buy = candidate as Button
			break
	if _check_result(buy != null and not buy.disabled, "the result hint leads to the actual affordable shop button"):
		buy.pressed.emit()
	await _layout()
	var visible_shop: Rect2 = menu._scroller.get_global_rect().intersection(Rect2(Vector2.ZERO,Vector2(SIZE)))
	_check(profile.can_select_boss("gromm") and _in_view(_label(menu._content,"Достижение: Третий претендент"), visible_shop), "paid hero unlock announces its badge in the compact viewport")
	var after_buy: String = hud.get_script()._next_boss_hint({"ok":true,"profile":profile.summary()})
	_check(after_buy == "Зеврон: ещё 41 крист. до открытия.", "after purchase, skip unlocked hero and reflect actual balance")
	var no_heroes: Dictionary = profile.summary()
	for item: Variant in no_heroes.catalog:
		if item is Dictionary and item.get("category") == "hero":
			item["unlocked"] = true
	_check(hud.get_script()._next_boss_hint({"ok":true,"profile":no_heroes}).is_empty(), "no obsolete prompt after unlocking every boss")
	hud.queue_free()
	await _layout()
	menu._show_page("profile")
	await _layout()
	var menu_view: Rect2 = menu._scroller.get_global_rect().intersection(Rect2(Vector2.ZERO,Vector2(SIZE)))
	_check(_in_view(_label(menu._content,"КРИСТАЛЛЫ ВЛАСТИ   7"),menu_view), "existing profile shows actual remaining bank")
	_check(_in_view(_label(menu._content,"Мастерство"),menu_view), "existing profile mastery section remains visible")
	menu._show_page("career")
	await _layout()
	for term: String in ["Рекорды", "Достижения"]:
		_check(_in_view(_label(menu._content,term),menu_view), "existing career heading remains visible: " + term)
	vp.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://compact-result-qa.json"))
	if failures == 0:
		print("COMPACT RESULT PASS: 680x440 first view, delayed actual receipts, both seat controls, scrollable team stats, actual next unlock and unchanged profile/career views.")
	quit(1 if failures else 0)

func _assert_summary(hud: Variant, shown: Rect2, scenario: String) -> void:
	for term: String in ["Трон выстоял", "+39 КРИСТАЛЛОВ", "+590 опыта мастерства · уровень 7", "Можно открыть: Громм · 32 крист."]:
		var shown_label: Label = _label(hud._panel,term)
		_check(_in_view(shown_label, shown), scenario + " readable: " + term)
		print("%s: %s %s" % [scenario, term, str(shown_label.get_global_rect()) if shown_label != null else "missing"])

func _focus_action(hud: Variant, text: String) -> Button:
	for node: Node in hud._panel.find_children("*","Button",true,false):
		var button := node as Button
		if button.text == text:
			button.grab_focus()
			# An isolated offscreen viewport has no OS keyboard; exercise the same
			# ScrollContainer visibility request used for a focused real control.
			hud._scroll.ensure_control_visible(button)
			return button
	return null

func _label(root_node: Node, chunk: String) -> Label:
	for node: Node in root_node.find_children("*","Label",true,false):
		var row := node as Label
		if chunk.to_lower() in row.text.to_lower():
			return row
	return null

func _in_view(caption: Label, shown: Rect2) -> bool:
	return caption != null and caption.is_visible_in_tree() and shown.encloses(caption.get_global_rect())

func _layout() -> void:
	for frame: int in range(12):
		await process_frame

func _check_result(expressed: bool, detail: String) -> bool:
	_check(expressed, detail)
	return expressed

func _check(expressed: bool, detail: String) -> void:
	if not expressed:
		failures += 1
		push_error(detail)
