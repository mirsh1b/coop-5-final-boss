extends SceneTree
## The two native 680x440 seats run sequentially: sibling SubViewports in one
## Window share keyboard focus; two real computers do not. Core separately
## drives both actual concurrently connected ENet clients in the packed game.
const BuildSpec := preload("res://scripts/progression/run_build.gd")
const Offers := preload("res://scripts/progression/upgrade_draft.gd")
const PanelView := preload("res://ui/team_choice_panel.gd")
const META := &"hud_focus_key"
# A --script entry is parsed before project autoload names exist. Compile a
# transport-only probe after the SceneTree boots, always over the actual HUD.
const HUD_PROBE_SOURCE := """
extends "res://ui/hud.gd"
var intents: Array[Dictionary] = []
var private_attempts := 0
var allow_send := true
func _send_team_route_action(id: String, option: String) -> bool:
	intents.append({"id":id, "choice":option})
	return allow_send
func _choose_card(index: int) -> void:
	private_attempts += 1
	super._choose_card(index)
"""

var vp: SubViewport
var hud: Variant
var seat := 0
var original_offers: Array[Dictionary] = []
var errors: Array[String] = []
var checks := 0
var finished := false

func _initialize() -> void:
	create_timer(15.0, true, false, true).timeout.connect(_watchdog)
	_drive.call_deferred()

func _watchdog() -> void:
	if not finished:
		errors.append("native driver did not reach completion in 15 wall-clock seconds")
		_finish()

func _drive() -> void:
	var probe := GDScript.new()
	probe.source_code = HUD_PROBE_SOURCE
	if not _require(probe.reload() == OK and probe.can_instantiate(), "actual HUD loads after the LAN autoload"): return
	var gen := Offers.new()
	gen.configure(2237, "ui-route-real-offer")
	for s in [0,1]:
		original_offers.append(gen.open_offer(s,7,BuildSpec.new("vulkan" if s == 0 else "mortis"),[]))
	for s in [0,1]:
		seat = s
		vp = SubViewport.new()
		vp.size = Vector2i(680,440)
		root.add_child(vp)
		hud = probe.new()
		vp.add_child(hud)
		await _frames()
		await _exercise()
		if finished: return
		vp.queue_free()
		await process_frame
		hud = null
	_finish()

func _exercise() -> void:
	_match("one")
	var first := _route("session-A:8","open",["",""])
	_publish(first)
	hud.show_offer(original_offers[seat])
	await _frames()
	if not _require(_cards().size() == 3, "three real private choices"): return
	check(vp.gui_get_focus_owner() == _cards()[0] and hud._showing_modal == "draft", "ballot must not steal fresh private focus")
	check(_visible(_button("route:open")), "optional compact route link visible without scrolling past cards")
	await _key(KEY_TAB)
	check(vp.gui_get_focus_owner()==_cards()[1], "Tab highlights a real private card")
	await _key(KEY_M,true)
	check(hud._showing_modal=="draft", "modified M never opens a team decision")
	if seat == 0: await _key(KEY_M)
	else: await _click(_button("route:open"))
	if not _require(hud._showing_modal=="route","explicitly opening a route works"): return
	check(vp.gui_get_focus_owner()==_button("route:normal"), "fresh voluntary page focuses the safe ordinary vote")
	for k in ["route:normal","route:risk","route:back"]:
		check(_visible(_button(k)), "compact control fully visible: "+k)
	check(_label("Seat0").contains("Лена") and _label("Seat1").contains("Маша") and _label("Seat%d"%seat).begins_with("Вы"), "both actual names and correct local perspective")
	check(_label("BreakClock").contains("До 11 с") and hud._route_view._subtitle.text.contains("до выбора обеих личных карт"), "actual upper time bound and early-close explanation")
	check(_label("Seat0").contains("нет голоса") and _label("Seat1").contains("нет голоса"), "empty votes are not silently ordinary votes")
	check(hud._route_view._terms.text.contains("70") and hud._route_view._terms.text.contains("24") and hud._route_view._terms.text.contains("удар любого игрока") and _button("route:risk").accessibility_description.contains("ваша башня"), "reward, time, team hit credit and eligible tower finish are explained before any vote")
	for model: Dictionary in original_offers[1-seat].cards:
		check(not _all_text().contains(str(model.title)), "team panel contains no other player's private card titles")
	var about_to_close := first.duplicate(true)
	about_to_close["seconds_left"]=1.2
	_publish(about_to_close)
	check(_label("BreakClock").contains("До 2 с"), "both private picks shorten actual ballot time below ordinary break time")
	_publish(first)
	await _key(KEY_KP_2)
	check(hud.intents.is_empty() and hud.private_attempts==0 and hud._pending_pick.is_empty(), "numpad on team page neither votes nor attempts to claim a hidden card")
	await _key(KEY_ESCAPE)
	if not _require(hud._showing_modal=="draft" and vp.gui_get_focus_owner()==_cards()[1],"Back restores the unspent second card"): return
	await _key(KEY_M)
	var old_view: int = hud._route_view.get_instance_id()
	var focus_before := vp.gui_get_focus_owner()
	hud.show_offer(original_offers[seat].duplicate(true))
	_publish(first)
	await _frames()
	check(hud._showing_modal=="route" and vp.gui_get_focus_owner()==focus_before, "repeated private offer and public snapshot do not dismiss or steal focus")
	var before_local: Array = ["",""] if seat==1 else ["","risk"]
	_publish(_route("session-A:8","open",before_local))
	if seat==0:
		check(_label("Seat1").contains("перехват") and vp.gui_get_focus_owner()==focus_before,"confirmed remote vote appears without moving the local cursor")
	else:
		await _key(KEY_TAB)
		check(vp.gui_get_focus_owner()==_button("route:risk"),"guest deliberately focuses risk")
	var choice := "normal" if seat==0 else "risk"
	await _key(KEY_ENTER)
	check(hud.intents==[{"id":"session-A:8","choice":choice}], "one wire intent with exact quoted token and chosen option")
	check(_label("Seat%d"%seat).contains("нет голоса") and _label("Verdict").contains("Отправляем"),"pending request is not an authoritative vote")
	hud._vote_team_route("session-A:8","normal",hud._route_view.get_instance_id())
	check(hud.intents.size()==1,"repeated signal while waiting cannot send even a different vote")
	if seat==1:
		_publish(_route("session-A:8","open",["","risk"]))
		check(_label("Seat1").contains("перехват") and _button("route:risk").disabled and _button("route:normal").disabled and not _button("route:back").disabled, "immutable first vote stays visible and leaves safe Back available")
	_publish(_route("session-A:8","normal",["normal","risk"]))
	check(_label("Verdict").contains("разделились") and _label("Seat0").contains("обычный") and _label("Seat1").contains("перехват"),"split verdict preserves both decisions and ordinary route")
	check(hud.private_attempts==0 and hud._pending_pick.is_empty() and hud._last_pick.is_empty(), "team vote never attempted a private card")
	if seat==0: await _key(KEY_ESCAPE)
	else: await _click(_button("route:back"))
	check(hud._showing_modal=="draft" and vp.gui_get_focus_owner()==_cards()[1],"settled ballot yields same unspent draft/card")
	check(_button("route:open").text.contains("обычный") and _button("route:open").text.contains("перехват"),"settled draft shortcut retains each actual vote")
	_publish({},"wave",8)
	check(hud._showing_modal.is_empty(), "wave starts without any ballot or card overlay")

	_match("two")
	_publish(_route("session-B:8","open",["",""]))
	hud.show_offer(original_offers[seat])
	await _frames()
	await _key(KEY_M)
	hud._vote_team_route("session-A:8","risk",old_view)
	hud._vote_team_route("session-B:8","risk",old_view)
	check(hud.intents.size()==1, "stale token and stale panel instance cannot cast into current route")
	hud.set_local_sync_wait(true)
	check(_button("route:risk").disabled and _label("Verdict").contains("связи"),"same-socket reconciliation forbids voting")
	hud.set_local_sync_wait(false)
	hud.allow_send=false
	await _click(_button("route:risk"))
	check(_label("Verdict").contains("не отправлен") and _label("Seat%d"%seat).contains("нет голоса"),"rejected transport cannot invent consent")
	hud.allow_send=true
	await _click(_button("route:risk"))
	check(hud.intents.back()=={"id":"session-B:8","choice":"risk"},"player can retry an actually live offer")
	_publish(_route("session-B:8","accepted",["risk","risk"]))
	check(_label("Verdict").contains("Оба за перехват") and _button("route:risk").disabled,"consensus visible, no new votes")
	_publish(_route("session-B:8","accepted",["risk","risk"]),"wave",8)
	check(hud._showing_modal.is_empty() and hud._route_banner.text.contains("ждите стражей") and not hud._route_banner.text.contains("24 с"),"no countdown before marked targets actually arrive")
	_publish(_route("session-B:8","active",["risk","risk"],2,10.2),"wave",8)
	check(hud._showing_modal.is_empty() and hud._route_banner.visible and hud._route_banner.text.contains("2/3") and hud._route_banner.text.contains("11 с"),"actual remaining count, rounded-up deadline, no modal during combat")
	await _key(KEY_M)
	check(hud._showing_modal.is_empty(),"combat key cannot reopen a closed vote")
	hud.set_local_sync_wait(true)
	check(hud._route_banner.text.contains("на паузе") and hud._route_banner.text.contains("11 с"),"frozen field distinguishes paused timer")
	hud.set_local_sync_wait(false)
	check(not hud._route_banner.text.contains("на паузе"),"resume removes only freeze note")
	_publish(_route("session-B:8","earned",["risk","risk"],0,2.0),"wave",8)
	check(hud._route_banner.text.contains("+70") and hud._route_banner.text.contains("общего"),"credited team gold, not a private wallet receipt")
	var capped := _route("session-B:8","earned",["risk","risk"],0,2.0)
	capped["paid"]=9
	_publish(capped,"wave",8)
	check(hud._route_banner.text.contains("+9") and not hud._route_banner.text.contains("70"), "only actual credit at the treasury cap")
	capped["paid"]=0
	_publish(capped,"wave",8)
	check(hud._route_banner.text.contains("казна уже полна") and not hud._route_banner.text.contains("+"), "full treasury does not pretend a second reward")
	_publish(_route("session-B:8","missed",["risk","risk"],1,0.0),"wave",8)
	check(hud._route_banner.text.contains("не засчитан") and hud._route_banner.text.contains("без добавочного") and not hud._route_banner.text.contains("ушёл") and not hud._route_banner.text.contains("+70"),"missed credit is not an earned reward or a claim that survivors vanished")
	_publish({},"wave",9)
	check(not hud._route_banner.visible,"absent authoritative route clears the old marker")

	_match("three")
	_publish({},"break",7)
	hud.show_offer(original_offers[seat].duplicate(true))
	await _frames()
	await _key(KEY_M)
	check(hud._showing_modal=="draft" and _button("route:open")==null and vp.gui_get_focus_owner()==_cards()[0],"ordinary/daily snapshot leaves first private card undisturbed")
	_publish(_route("session-C:8","open",["",""]))
	await _key(KEY_M)
	var preempted: int = hud._route_view.get_instance_id()
	var new_offer: Dictionary = original_offers[seat].duplicate(true)
	new_offer["offer_id"]=str(new_offer.offer_id)+"-true-new"
	hud.show_offer(new_offer)
	await _frames()
	check(hud._showing_modal=="draft" and vp.gui_get_focus_owner()==_cards()[0],"genuinely new private offer preempts even an explicitly open team page")
	var count_before: int = hud.intents.size()
	hud._vote_team_route("session-C:8","risk",preempted)
	check(hud.intents.size()==count_before,"preempted button cannot submit over fresh private cards")
	var malformed := _route("x","open",["risk","outsider"])
	check(PanelView.read(malformed).is_empty() and PanelView.read({"state":"open"}).is_empty(),"malformed/future ballot data does not surface actionable controls")
	var partial := _route("x","open",["",""])
	partial.votes.erase(1)
	check(PanelView.read(partial).is_empty(),"missing seat is not a recorded empty vote")
	partial["votes"]={0:"risk","0":"normal",1:""}
	check(PanelView.read(partial).is_empty(),"contradictory duplicate seat keys cannot choose the displayed consent")
	var numeric_text := _route("session-C:8","open",["normal","risk"])
	numeric_text["votes"]={"0":"normal","1":"risk"}
	check(PanelView.read(numeric_text).votes==["normal","risk"],"well-formed text seat keys retain both decisions")
	_publish(_route("session-C:8","open",["",""]),"break",9)
	await _key(KEY_M)
	check(hud._showing_modal!="route" and not hud._route_banner.visible,"plausible old ballot attached to a newer break cannot reopen or advertise an action")

	_match("wiped")
	_publish(_route("session-D:8","active",["risk","risk"],1,3.8),"wave",8)
	check(hud._route_banner.visible and hud._route_banner.text.contains("4 с"),"unfinished objective was actually visible before terminal result")
	hud.show_result({"match_id":"wiped", "victory":false, "completed_waves":7})
	_publish(_route("session-D:8","active",["risk","risk"],1,3.2),"wave",8)
	hud._vote_team_route("session-D:8","risk",preempted)
	check(hud._showing_modal=="result" and not hud._route_banner.visible and hud._route_card.is_empty() and hud._route_pending.is_empty() and hud.intents.size()==count_before,"wipe retires countdown and old callbacks even if a late world frame arrives")
	await _check_debrief()

func _check_debrief() -> void:
	# Start each view cold, as if this client never received the last active
	# wave frame. The final host record alone must explain the result.
	var cases: Array[Dictionary] = [
		{"id":"paid","entry":{"state":"earned","target_wave":8,"paid":70},"want":"+70 золота в казну забега","wave":8},
		{"id":"capped","entry":{"state":"earned","target_wave":14,"paid":9},"want":"+9 золота в казну забега","wave":14},
		{"id":"full","entry":{"state":"earned","target_wave":8,"paid":0},"want":"Казна забега была полна","wave":8},
		{"id":"miss","entry":{"state":"missed","target_wave":14,"paid":0},"want":"Добавочного золота нет","wave":14},
		{"id":"ordinary","want":""},
		{"id":"daily","day":"2026-12-18","entry":{"state":"earned","target_wave":8,"paid":70},"want":""},
		{"id":"invalid","entry":{"state":"missed","target_wave":8,"paid":70},"want":""},
		{"id":"pending","entry":{"state":"active","target_wave":8,"paid":0},"want":""},
		{"id":"noamount","entry":{"state":"earned","target_wave":8},"want":""}
	]
	for c: Dictionary in cases:
		var id := "debrief-%s-%d"%[str(c.id),seat]
		_match(id)
		var end := {"match_id":id,"completed_waves":15,"victory":true}
		if c.has("entry"): end["team_route_receipt"]=c.entry
		if c.has("day"): end["challenge_day"]=c.day
		hud.show_result(end)
		await _frames()
		var line := hud._panel.find_child("TeamRouteRecap",true,false) as Label
		if str(c.want).is_empty():
			check(line==null,"no invented receipt or extra ordinary result row: "+str(c.id))
		else:
			check(line!=null and line.text.contains(str(c.want)) and line.text.contains("Волна %d"%int(c.wave)) and line.focus_mode==Control.FOCUS_NONE,"cold/rejoined result preserves the precise terminal wave, bonus and noninteractive line: "+str(c.id))
			check(line!=null and vp.gui_get_focus_owner() is Button and not line.text.contains("крист"),"recap neither steals the results action nor claims permanent currency")

func _match(id: String) -> void:
	hud.start_match({"match_id":id,"players":{0:{"nickname":"Лена","boss":"vulkan"},1:{"nickname":"Маша","boss":"mortis"}}})
	hud._local_seat=seat
	hud._offline=false

func _route(id: String,stage: String,votes: Array,rem:=3,sec:=24.0) -> Dictionary:
	return {"id":id,"state":stage,"votes":{0:votes[0],1:votes[1]},"target_wave":8,"reward":70,"total":3,"remaining":rem,"seconds_left":sec,"limit":24}

func _publish(route: Dictionary,phase: String="break",wave: int=7) -> void:
	hud.apply_snapshot({"wave":{"wave":wave,"phase":phase,"team_choice":route,"seconds_left":11.0},"world_pair_ready":true})

func _button(key: String) -> Button:
	for n: Node in hud._panel.find_children("*","Button",true,false):
		if n is Button and n.is_visible_in_tree() and str(n.get_meta(META,""))==key: return n
	return null

func _cards() -> Array[Button]:
	var cards: Array[Button]=[]
	for n: Node in hud._panel.find_children("*","Button",true,false):
		if n is Button and str(n.get_meta(META,"")).begins_with("draft:"): cards.append(n)
	return cards

func _visible(c: Control) -> bool:
	return is_instance_valid(c) and c.is_visible_in_tree() and hud._scroll.get_global_rect().intersection(Rect2(Vector2.ZERO,Vector2(vp.size))).encloses(c.get_global_rect())

func _label(key: String) -> String:
	var line := hud._panel.find_child(key,true,false) as Label
	return line.text if line else ""

func _all_text() -> String:
	var labels: Array[String]=[]
	for n: Node in hud._panel.find_children("*","Label",true,false):
		if n is Label: labels.append(n.text)
	return " ".join(labels)

func _key(code: Key, ctrl:=false) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode=code; key.physical_keycode=code; key.pressed=down; key.ctrl_pressed=ctrl
		vp.push_input(key,true)
	await _frames()

func _click(button: Button) -> void:
	if not _require(is_instance_valid(button) and not button.disabled,"mouse target exists and is enabled"): return
	hud._scroll.ensure_control_visible(button)
	await _frames()
	var pos := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new(); move.position=pos; move.global_position=pos
	vp.push_input(move,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new(); click.button_index=MOUSE_BUTTON_LEFT; click.pressed=down; click.position=pos; click.global_position=pos
		vp.push_input(click,true)
	await _frames()

func _frames() -> void:
	for _i in range(5): await process_frame

func check(ok: bool, why: String) -> void:
	checks+=1
	if not ok: errors.append("seat %d: %s"%[seat,why])

func _require(ok: bool,why: String) -> bool:
	check(ok,why)
	if not ok: _finish()
	return ok

func _finish() -> void:
	if finished: return
	finished = true
	if not errors.is_empty():
		for issue in errors: push_error("TEAM ROUTE HUD: "+issue)
	else: print("TEAM ROUTE HUD PASS: %d checks; two isolated 680×440 native perspectives, real M/Tab/Enter/Esc and mouse, independent real card offers, exact public votes and timed objective. Public snapshots injected; separate ENet transport gate required."%checks)
	quit(0 if errors.is_empty() else 1)
