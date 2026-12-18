extends VBoxContainer
## Private presentation of the host's public route ballot. This component never
## sends an RPC, invents a vote, or reads either player's private card offers.
const Kit := preload("res://ui/skin.gd")
const KEY := &"hud_focus_key"
const STATES := ["open", "normal", "accepted", "active", "earned", "missed"]
const NORMAL := "Обычный путь"
const RISK := "Перехватить обоз"

var _id := ""
var _vote: Callable
var _back: Callable
var _clock: Label
var _subtitle: Label
var _terms: Label
var _seat_lines: Array[Label] = []
var _verdict: Label
var _normal: Button
var _risk: Button
var _return: Button


static func read(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var row: Dictionary = value
	var id: Variant = row.get("id")
	var stage: Variant = row.get("state")
	var votes: Variant = row.get("votes")
	if not id is String or id.is_empty() or id.length() > 200 or not stage is String or not stage in STATES or not votes is Dictionary:
		return {}
	var target := _whole(row.get("target_wave"), 9999)
	var reward := _whole(row.get("reward"), 999999)
	var total := _whole(row.get("total"), 24)
	var limit := _whole(row.get("limit"), 360)
	var remaining := _whole(row.get("remaining", total), total)
	var paid := _whole(row.get("paid", reward), reward)
	var time: Variant = row.get("seconds_left")
	if remaining < 0 or paid < 0 or not (time is int or time is float) or not is_finite(float(time)): return {}
	if target <= 0 or reward <= 0 or total <= 0 or limit <= 0: return {}
	var confirmed: Array[String] = []
	for seat in [0, 1]:
		# Missing data is not an explicit empty ballot. JSON and native
		# transport may encode seat keys differently, but may not disagree.
		if not votes.has(seat) and not votes.has(str(seat)): return {}
		if votes.has(seat) and votes.has(str(seat)) and votes[seat] != votes[str(seat)]: return {}
		var selection: Variant = votes.get(seat, votes.get(str(seat)))
		if not selection is String or selection not in ["", "normal", "risk"]: return {}
		confirmed.append(selection)
	# The ordinary break clock is not the fixed combat subtask timer.
	var time_limit := 86400 if stage == "open" else limit
	return {"id": id, "state":stage, "votes":confirmed, "target_wave":target,
		"reward":reward, "paid":paid, "total":total, "remaining":remaining,
		"limit":limit, "seconds_left":ceili(clampf(float(time), 0.0, float(time_limit)))}


static func _whole(value: Variant, highest: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)) or float(value) < 0.0 or float(value) > highest: return -1
	return int(value)


static func vote_text(choice: String) -> String:
	return "обычный" if choice == "normal" else ("перехват" if choice == "risk" else "нет голоса")


static func ballot_label(card: Dictionary, seat: int) -> String:
	if card.is_empty() or seat not in [0, 1]: return ""
	return "Маршрут вдвоём [M] · Вы: %s · Напарник: %s" % [vote_text(card.votes[seat]), vote_text(card.votes[1-seat])]


static func compact(card: Dictionary, seat: int) -> String:
	if card.is_empty() or seat not in [0, 1]: return ""
	match str(card.state):
		"open": return ballot_label(card, seat)
		"normal": return "Маршрут: обычный · без дополнительной задачи"
		"accepted": return "Оба за перехват · волна %d: ждите стражей с меткой «ОБОЗ»" % int(card.target_wave)
		"active": return "Обоз · осталось %d/%d · %d с" % [int(card.remaining), int(card.total), int(card.seconds_left)]
		"earned": return "Перехват удался · +%d общего золота" % int(card.paid) if int(card.paid) > 0 else "Перехват удался · казна уже полна"
		"missed": return "Перехват не засчитан · без добавочного золота"
	return ""


## The run authority includes this optional ledger entry only for an actively
## commissioned interception. Never infer a payout from a live HUD frame, a
## private profile balance, or completion of the surrounding wave.
static func result_caption(value: Variant) -> String:
	if not value is Dictionary: return ""
	var receipt: Dictionary = value
	var wave := _whole(receipt.get("target_wave"), 9999)
	var paid := _whole(receipt.get("paid"), 70)
	if wave < 1 or paid < 0: return ""
	match receipt.get("state"):
		"earned":
			return "Волна %d · Перехват: +%d золота в казну забега." % [wave, paid] if paid > 0 else "Волна %d · Перехват выполнен. Казна забега была полна." % wave
		"missed":
			if paid == 0: return "Волна %d · Перехват не засчитан. Добавочного золота нет." % wave
	return ""


func build(card: Dictionary, vote: Callable, back: Callable) -> void:
	_id = str(card.id)
	_vote = vote
	_back = back
	name = "TeamRoute"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 14)
	top.add_theme_constant_override("v_separation", 1)
	add_child(top)
	var title := Kit.title("Маршрут вдвоём", 25)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(title)
	_clock = Kit.label("", 14, Kit.GOLD)
	_clock.name = "BreakClock"
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.accessibility_description = "Верхняя граница времени: если обе личные карты выбраны, волна может начаться раньше."
	top.add_child(_clock)
	_subtitle = Kit.label("", 15, Kit.PAPER, true)
	add_child(_subtitle)
	_terms = Kit.label("", 14, Kit.DIM, true)
	add_child(_terms)
	var recorded := Kit.column(2)
	recorded.name = "RecordedVotes"
	add_child(Kit.card(recorded, Color("#211b32"), Kit.LINE, 7, 0))
	for seat in [0, 1]:
		var line := Kit.label("", 15, Kit.TEAL if seat == 1 else Kit.GOLD, true)
		line.name = "Seat%d" % seat
		line.accessibility_live = AccessibilityServer.LIVE_POLITE
		recorded.add_child(line)
		_seat_lines.append(line)
	_verdict = Kit.label("", 14, Kit.PAPER, true)
	_verdict.name = "Verdict"
	_verdict.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(_verdict)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 7)
	actions.add_theme_constant_override("v_separation", 5)
	add_child(actions)
	_normal = Kit.button(NORMAL, _pressed.bind("normal"), true)
	_risk = Kit.button(RISK, _pressed.bind("risk"))
	for b: Button in [_normal, _risk]:
		b.custom_minimum_size.y = 38
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		actions.add_child(b)
	_normal.set_meta(KEY, "route:normal")
	_risk.set_meta(KEY, "route:risk")
	_normal.accessibility_description = "Ваш необратимый голос за обычную волну, без дополнительной задачи."
	_return = Kit.button("Назад [Esc]", _go_back)
	_return.custom_minimum_size.y = 36
	_return.set_meta(KEY, "route:back")
	_return.accessibility_description = "Вернуться к своей передышке, не отправляя новый голос."
	_return.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	actions.add_child(_return)


func _pressed(choice: String) -> void:
	if is_inside_tree() and is_visible_in_tree() and not is_queued_for_deletion() and _vote.is_valid():
		_vote.call(_id, choice, get_instance_id())


func _go_back() -> void:
	if is_inside_tree() and is_visible_in_tree() and _back.is_valid(): _back.call()


func show_state(card: Dictionary, seat: int, names: Array[String], may_vote: bool, pending: String, note: String, seconds_left: float) -> void:
	if card.is_empty() or card.id != _id or seat not in [0, 1]: return
	_clock.visible = card.state == "open" and seconds_left >= 0.0
	if _clock.visible:
		_write(_clock, "До %d с на голос" % ceili(seconds_left) if may_vote else "Голосование на паузе")
	_write(_subtitle, "Волна %d. Перехват — только по двум голосам. Успейте до выбора обеих личных карт: передышка не продлевается." % int(card.target_wave))
	var facts := "Стражи «ОБОЗ»: %d. По каждому нужен удар любого игрока. Победите всех за %d с после появления: +%d в общую казну." % [int(card.total), int(card.limit), int(card.reward)]
	_write(_terms, facts)
	_risk.tooltip_text = "Можно поделить цели. Если стража ранил игрок, его может добить и ваша башня."
	_risk.accessibility_description = facts + " " + _risk.tooltip_text
	for idx in [0, 1]:
		var who := "Вы" if idx == seat else "Напарник"
		var nick := names[idx] if idx < names.size() else ""
		if not nick.is_empty(): who += " (%s)" % nick
		_write(_seat_lines[idx], "%s: %s" % [who, vote_text(card.votes[idx])])
	var open: bool = card.state == "open"
	var own: String = card.votes[seat]
	var state := ""
	if not note.is_empty(): state = note
	elif not open:
		state = compact(card, seat)
		if card.state == "normal" and card.votes.has("risk") and card.votes.has("normal"):
			state = "Голоса разделились. Будет обычный путь."
	elif not own.is_empty(): state = "Ваш голос принят. Изменить его нельзя; можно вернуться к личным картам."
	elif not pending.is_empty(): state = "Отправляем голос. В списке выше только голоса, принятые ведущим."
	elif not may_vote: state = "Ждём связи с напарником. Новый голос пока не отправлен."
	else: state = "Один голос на игрока. Его нельзя изменить. Кнопка «Назад» не голосует."
	_write(_verdict, state)
	var was_vote_focus := _normal.has_focus() or _risk.has_focus()
	var locked: bool = not open or not own.is_empty() or not pending.is_empty() or not may_vote
	_normal.disabled = locked
	_risk.disabled = locked
	# An accepted/outdated click must not fall through to the other vote.
	if was_vote_focus and locked and _return.is_visible_in_tree(): _return.grab_focus()


static func _write(label: Label, value: String) -> void:
	if label.text != value: label.text = value
