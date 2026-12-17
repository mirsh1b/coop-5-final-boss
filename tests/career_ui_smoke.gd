extends Node
## Optional menu contract check with a synthetic local-only profile summary.
## The data/receipt validator is separately tested by the production profile suite.

const Menu := preload("res://ui/main_menu.tscn")

class Sheet extends RefCounted:
	signal changed(profile: Dictionary)
	const PROGRESS := {"records":[{"id":"best","label":"Быстрее всех","value":163,"unit":"сек"},{"id":"hits","label":"Лучший урон","value":2900,"unit":"HP"}],
		"achievements":[{"id":"first","name":"Первый рубеж","description":"Отразить пять волн.","progress":5,"target":5,"unlocked":true},
			{"id":"next","name":"Летописец","description":"Завершить ещё один забег.","progress":1,"target":2,"unlocked":false}],
		"completed":1,"total":2,"next":[{"id":"next","name":"Летописец","description":"Завершить ещё один забег.","progress":1,"target":2,"unlocked":false}]}
	func load_from_disk() -> Dictionary:
		return summary()
	func summary() -> Dictionary:
		return {"crystals":11,"career":PROGRESS.duplicate(true),"nightmare_unlocked":false,"wins":0}
	func draft_unlocks() -> Array[String]:
		return []
	func can_select_boss(id: String) -> bool:
		return id in ["vulkan","mortis"]


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	var ui := Menu.instantiate()
	ui.bind_profile(Sheet.new())
	add_child(ui)
	await frames()
	click("Постоянная прокачка")
	await frames()
	check(text("ДОСТИЖЕНИЯ   1 / 2") and text("Летописец · 1 / 2"), "summary shows progress and nearest goal")
	click("Рекорды и достижения")
	await frames()
	check(text("02:43") and text("2900 HP"), "records formatted with time and value units")
	check(text("Достижения · 1 / 2") and text("ПОЛУЧЕНО"), "accessible actual badge progress")
	var dropdown: OptionButton = under(self, "OptionButton")[0]
	dropdown.select(1)
	dropdown.item_selected.emit(1)
	await frames()
	check(text("Первый рубеж") and not text("Летописец"), "earned-only filter")
	dropdown = under(self, "OptionButton")[0]
	dropdown.select(2)
	dropdown.item_selected.emit(2)
	await frames()
	check(not text("Первый рубеж") and text("Летописец"), "next-goal filter")
	click("К постоянной прокачке")
	await frames()
	check(text("Постоянная прокачка"), "returns to existing profile page")
	print("PASS records/units, actual progress, career filters and back to profile")
	get_tree().quit()


func frames() -> void:
	for _i in range(3):
		await get_tree().process_frame


func click(name: String) -> void:
	for b: Variant in under(self, "Button"):
		if b.text == name:
			check(not b.disabled, "button enabled: " + name)
			b.pressed.emit()
			return
	check(false, "button found: " + name)


func text(value: String) -> bool:
	return under(self, "Label").any(func(label: Label) -> bool: return label.text == value)


func under(root: Node, kind: String) -> Array:
	var found := []
	for n in root.get_children():
		if n.is_class(kind) and n is Control and n.is_visible_in_tree():
			found.append(n)
		found.append_array(under(n, kind))
	return found


func check(ok: bool, hint: String) -> void:
	if not ok:
		printerr("CAREER UI FAIL: ", hint)
		get_tree().quit(1)
