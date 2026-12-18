extends RefCounted
## A personal purchase quote inside an existing unready LAN room. It never
## changes room rules, calls a peer, replaces an owned pack, or chooses a card.

class PurchasePanel extends VBoxContainer:
	const PackSkin = preload("res://ui/skin.gd")
	var profile: RefCounted
	var still_allowed: Callable
	var after_purchase: Callable
	var picker: OptionButton
	var detail: VBoxContainer
	var caption: Label
	var feedback: Label
	var cancel: Button
	var confirm: Button
	var quoted := {}
	var view := {}

	static func rows(summary: Dictionary) -> Array[Dictionary]:
		var available: Array[Dictionary] = []
		if not str(summary.get("read_error", "")).is_empty(): return available
		for item: Dictionary in summary.get("catalog", []):
			var cost := int(item.get("cost",-1))
			if item.get("category") == "draft_pack" and item.get("implemented",false) and not item.get("unlocked",false) and item.get("can_purchase",false) and cost >= 0 and cost <= int(summary.get("crystals",0)):
				available.append(item)
		return available

	func build(summary: Dictionary) -> void:
		name = "RoomPackPurchase"
		add_theme_constant_override("separation", 4)
		picker = OptionButton.new()
		picker.name = "PackPicker"
		picker.accessibility_name = "Купить набор за личные кристаллы"
		picker.fit_to_longest_item = false
		picker.custom_minimum_size.y = 38
		add_child(picker)
		picker.item_selected.connect(_choose)
		detail = PackSkin.column(4)
		detail.name = "Quote"
		add_child(detail)
		caption = PackSkin.label("", 15, PackSkin.PAPER, true)
		caption.name = "Caption"
		detail.add_child(caption)
		var actions := HFlowContainer.new()
		actions.name = "Actions"
		detail.add_child(actions)
		cancel = PackSkin.button("Отмена", _cancel)
		cancel.name = "Cancel"
		actions.add_child(cancel)
		confirm = PackSkin.button("Открыть", _confirm,true)
		confirm.name = "Confirm"
		actions.add_child(confirm)
		feedback = PackSkin.label("",14,PackSkin.GOLD,true)
		feedback.name = "Feedback"
		feedback.accessibility_live = AccessibilityServer.LIVE_POLITE
		feedback.hide()
		add_child(feedback)
		_refresh(summary)

	func _refresh(summary: Dictionary) -> void:
		view = summary
		quoted.clear()
		detail.hide()
		picker.clear()
		picker.add_item("Купить новый набор…")
		picker.set_item_metadata(0,"")
		for item: Dictionary in rows(summary):
			picker.add_item("%s · %d крист." % [item.name,item.cost])
			var ix := picker.item_count - 1
			picker.set_item_metadata(ix,str(item.id))
			picker.get_popup().set_item_tooltip(ix,str(item.get("description","")))
		picker.select(0)
		picker.visible = picker.item_count > 1

	func _permitted() -> bool:
		return is_inside_tree() and is_visible_in_tree() and not is_queued_for_deletion() and still_allowed.is_valid() and bool(still_allowed.call())

	func _choose(ix: int) -> void:
		if not _permitted() or ix <= 0 or ix >= picker.item_count:
			_cancel()
			return
		var id := str(picker.get_item_metadata(ix))
		for item: Dictionary in rows(view):
			if item.id != id: continue
			quoted = {"id":id,"balance":int(view.crystals),"cost":int(item.cost)}
			var disposition := "Набор займёт свободное место." if view.get("equipped_packs",[]).size() < 2 else "Оба места заняты: набор останется в запасе, текущие наборы не изменятся."
			caption.text = "%s. %s\nЦена: %d из %d личных кристаллов. Останется %d. %s" % [item.name,item.get("description",""),quoted.cost,quoted.balance,quoted.balance-quoted.cost,disposition]
			confirm.text = "Открыть за %d крист." % quoted.cost
			feedback.hide()
			detail.show()
			cancel.grab_focus()
			return
		_cancel()

	func _cancel() -> void:
		quoted.clear()
		detail.hide()
		picker.select(0)
		if picker.is_visible_in_tree(): picker.grab_focus()

	func _confirm() -> void:
		if quoted.is_empty() or not detail.is_visible_in_tree() or not _permitted():
			_cancel()
			return
		var offer := quoted.duplicate()
		_cancel() # Consume the confirm edge before any synchronous profile signals.
		# The real store rereads the wallet *under its lock* before a single debit.
		var receipt: Dictionary = profile.call("purchase",offer.id,offer.balance)
		if receipt.get("ok",false):
			_refresh(receipt.profile)
			if after_purchase.is_valid(): after_purchase.call(receipt)
			return
		_refresh(profile.call("load_from_disk"))
		match str(receipt.get("error","")):
			"stale_quote", "not_enough_crystals": feedback.text = "Баланс изменился. Кристаллы не списаны; проверьте новую цену и остаток."
			"already_unlocked": feedback.text = "Набор уже открыт. Повторного списания не было."
			"profile_busy": feedback.text = "Профиль занят. Кристаллы не списаны; попробуйте ещё раз."
			_: feedback.text = "Не удалось сохранить покупку. Наборы не изменены."
		feedback.show()

static func attach(parent: Container, profile: RefCounted, summary: Dictionary, still_allowed: Callable, after_purchase: Callable) -> VBoxContainer:
	if not is_instance_valid(parent) or not is_instance_valid(profile) or not profile.has_method("purchase") or not still_allowed.is_valid() or PurchasePanel.rows(summary).is_empty(): return null
	var panel := PurchasePanel.new()
	panel.profile = profile
	panel.still_allowed = still_allowed
	panel.after_purchase = after_purchase
	panel.build(summary)
	parent.add_child(panel)
	return panel
