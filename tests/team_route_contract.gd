extends SceneTree
## Pure host/director contract. No player saves, timers, menu shortcuts or links needed.
const Session = preload("res://scripts/run_host.gd")
const Route = preload("res://waves/team_route.gd")
const Plan = preload("res://waves/wave_plan.gd")
const Wire = preload("res://autoload/lan_session.gd")
var checks := 0
var errors := 0

func ck(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("CHARTER CONTRACT: " + why)

func _initialize() -> void:
	for w: int in [8,14]:
		for tier: String in ["story","normal","hard","nightmare"]:
			for seed_value: int in [0,5,39,173,1249,2147483640]:
				var stock: Dictionary = Plan.make_plan(w, 15 if w == 8 else 30, tier, seed_value)
				var optional: Dictionary = stock.duplicate(true)
				Route.add_squad(optional, tier, seed_value)
				_check_recipe(stock, optional)
	for mode: String in ["quick","classic","endless","practice"]:
		var wanted := 7 if mode == "quick" else 13
		var a := Route.new()
		for w in range(1,35):
			a.open_after(w, mode, true, "daily")
		ck(a.state.is_empty(), "daily does not offer a charter: " + mode)
		for w in range(1,35):
			a.open_after(w, mode, false, "ordinary")
		ck((a.target_wave == wanted+1 and a.state == "open") if mode != "practice" else a.state.is_empty(), "one mode-specific offer")
	_check_real_modes()
	var blank: Variant = _at_offer()
	var initial: Dictionary = blank.snapshot().team_choice
	var personal: Dictionary = blank.pending_offer(0).duplicate(true)
	ck(not blank.vote_team_choice(2, initial.id, "risk") and not blank.vote_team_choice(0, "stale", "risk") and not blank.vote_team_choice(0, initial.id, "more"), "unknown seat, old round, unknown choice cannot affect route")
	ck(blank.vote_team_choice(0,initial.id,"risk") and not blank.vote_team_choice(0,initial.id,"normal"), "one immutable vote, independent of the private draft")
	var exposed: Dictionary = blank.snapshot().team_choice
	exposed.votes[0] = "normal"
	ck(blank.snapshot().team_choice.votes[0] == "risk" and blank.pending_offer(0) == personal, "chart is a value copy; all three private cards remain unspent")
	var prior: Dictionary = blank.snapshot().team_choice
	for _i in range(50): blank.advance(.25,0,false)
	ck(blank.snapshot().team_choice == prior and is_equal_approx(blank.director._break_elapsed, 0.0), "disconnected pair spends none of its normal break time")
	for _i in range(47):
		if blank.director.phase != "break": break
		blank.advance(.25,0,true)
	ck(blank.director.wave == 8 and not blank.snapshot().has("team_choice") and blank.director._recipe == Plan.make_plan(8,15,"normal",51), "single risk + natural timeout obeys exact stock recipe")
	ck(blank.build_for(0).picks == 1 and blank.build_for(1).picks == 1,"both private timeout cards awarded normally")
	var on_edge: Variant = _at_offer()
	var edge_id: String=on_edge.team_route.id
	on_edge.vote_team_choice(0,edge_id,"risk")
	for _i in range(18): on_edge.advance(.25,0,true)
	for seat: int in [0,1]:
		var private_card: Dictionary=on_edge.pending_offer(seat)
		ck(on_edge.choose(seat,private_card.offer_id,private_card.cards[seat].id),"either private card still works after minimum time")
	ck(on_edge.director.phase=="break" and on_edge.snapshot().team_choice.state=="normal" and not on_edge.vote_team_choice(1,edge_id,"risk"),"between the final private click and the next physics tick a zero-second ballot is already closed")
	on_edge.advance(.01,0,true)
	ck(on_edge.director._recipe==Plan.make_plan(8,15,"normal",51),"a queued late consent never mutates the stock wave after both private picks have already ended voting")
	var split: Variant = _at_offer()
	var key: String = split.snapshot().team_choice.id
	ck(split.vote_team_choice(1,key,"risk") and split.vote_team_choice(0,key,"normal") and split.snapshot().team_choice.state == "normal", "split resolves normal, not random tie-breaking")
	_finish_picks(split)
	ck(split.director._recipe == Plan.make_plan(8,15,"normal",51) and not split.snapshot().has("team_choice"), "actively declined route exactly equals default, including seeded actors and gold flags")
	split.team_fell(); split.advance(.01, 0, true)
	ck(not split.result().has("team_route_receipt"),"an ordinary route has no speculative or unpaid result card")
	for first: int in [0,1]:
		for first_vote: String in ["normal","risk"]:
			for second_vote: String in ["normal","risk"]:
				var symmetric := Route.new()
				symmetric.open_after(7,"quick",false,"unique-run")
				ck(symmetric.vote(first,symmetric.id,first_vote) and symmetric.state=="open", "first peer cannot erase its partner's voice, regardless of chosen route")
				ck(symmetric.vote(1-first,symmetric.id,second_vote) and symmetric.votes[first]==first_vote and symmetric.votes[1-first]==second_vote and symmetric.state == ("accepted" if first_vote=="risk" and second_vote=="risk" else "normal"), "both seat orders record both real votes; only unanimous risk changes the wave")
	var agreed: Variant = _at_offer()
	key = str(agreed.snapshot().team_choice.id)
	ck(agreed.vote_team_choice(1,key,"risk") and agreed.vote_team_choice(0,key,"risk"), "two independent consents")
	ck(not agreed.vote_team_choice(0,key,"risk") and int(agreed.team_gold) == 40, "repeated vote is not a purchase, payout or new wave")
	_finish_picks(agreed)
	_check_recipe(Plan.make_plan(8,15,"normal",51),agreed.director._recipe)
	var r: Variant = agreed.team_route
	for _i in range(300):
		if r.state == "active": break
		agreed.advance(.25,0,true)
	ck(r.state == "active" and r._guards.size() == 3, "actual director emitted all three marked spawn receipts before the deadline began")
	var clock_before := float(agreed.director.wave_elapsed)
	for _i in range(200): agreed.advance(.25,3,false)
	ck(is_equal_approx(clock_before, agreed.director.wave_elapsed) and is_equal_approx(agreed.snapshot().team_choice.seconds_left,24.0), "disconnection never consumes the 24-second active encounter clock")
	var ids: Array = r._guards.keys()
	var purse := int(agreed.team_gold)
	ck(agreed.record_kill(998877,0,0) and r._credited==0, "ordinary enemy does not advance charter")
	for j in range(ids.size()):
		ck(agreed.record_kill(ids[j],j%2,0) and not agreed.record_kill(ids[j],j%2,0), "each real marked death counted once")
		ck(agreed.team_gold == purse + (70 if j == 2 else 0), "third credited defeat alone pays exactly one team reward")
	ck(agreed.snapshot().team_choice.state == "earned" and agreed.snapshot().team_choice.paid == 70 and agreed.snapshot().team_choice.remaining == 0, "paid receipt explains the shared amount")
	agreed.director._begin_wave(9); agreed.advance(.01,0,true)
	ck(not agreed.snapshot().has("team_choice") and not agreed.result().has("team_route_receipt"),"the next ordinary wave retires its live chart; a running match is not a second receipt")
	agreed.team_fell(); agreed.advance(.01, 0, true)
	ck(not agreed.snapshot().has("team_choice") and agreed.team_route.state.is_empty() and agreed.result().team_gold==purse+70 and agreed.result().team_route_receipt=={"state":"earned","target_wave":8,"paid":70},"a finished match retains the authoritative old-wave recap without reclaiming a previously paid deposit")
	var cut_short: Variant = _at_offer()
	var aborted_id: String = cut_short.team_route.id
	cut_short.vote_team_choice(0,aborted_id,"risk"); cut_short.vote_team_choice(1,aborted_id,"risk")
	_finish_picks(cut_short)
	for _i in range(300):
		if cut_short.team_route.state=="active": break
		cut_short.advance(.25,0,true)
	var unfinished: Array = cut_short.team_route._guards.keys()
	var unspent := int(cut_short.team_gold)
	ck(unfinished.size()==3 and cut_short.record_kill(unfinished[0],0,0),"partial objective registered before the team fell")
	cut_short.team_fell(); cut_short.advance(.01,2,true)
	ck(cut_short.team_route.state=="missed" and cut_short.team_route.paid==0 and not cut_short.snapshot().has("team_choice") and not cut_short.record_kill(unfinished[1],1,0) and cut_short.result().team_gold==unspent and cut_short.result().team_route_receipt=={"state":"missed","target_wave":8,"paid":0},"a team wipe retires incomplete objective, ignores late deaths and keeps the original treasury")
	# The promise is team gold, not a way around the existing treasury ceiling.
	# Check both a partially filled cap and a wallet already entirely full.
	for space: int in [0,11]:
		var capped: Variant = _at_offer()
		var ticket: String = capped.team_route.id
		capped.vote_team_choice(0,ticket,"risk");capped.vote_team_choice(1,ticket,"risk")
		_finish_picks(capped)
		for _i in range(300):
			if capped.team_route.state=="active": break
			capped.advance(.25,0,true)
		capped.team_gold = Session.MAX_GOLD-space
		for id_key: int in capped.team_route._guards: capped.record_kill(id_key,0,0)
		ck(capped.team_route.state=="earned" and capped.snapshot().team_choice.paid==space and capped.team_gold==Session.MAX_GOLD,"displayed receipt is actual single deposit, even at existing near/full treasury cap")
		capped.team_fell(); capped.advance(.01,0,true)
		ck(capped.result().team_route_receipt=={"state":"earned","target_wave":8,"paid":space},"final acknowledged amount is exactly what fit, including zero on a full treasury")
	var late := Route.new()
	late.open_after(7,"quick",false,"r"); late.vote(0,late.id,"risk"); late.vote(1,late.id,"risk")
	for key_id in range(1,4): late.spawned({"wave":8,"group":Route.GROUP,"route_guard":true,"spawn_id":key_id},3.0)
	ck(late.defeated(1,0,4.0)==0 and late.defeated(2,1,7.0)==0 and late.defeated(3,0,27.0)==0 and late.state=="missed","deadline boundary closes without unearned or duplicate payout")
	for bad in [{},{"id":9,"choice":"risk"},{"id":"x","choice":"free"},{"id":"x","choice":"risk","reward":70}]:
		ck(not Wire._valid_action("team_choice",bad),"wire accepts neither an invented price nor an implicit choice")
	ck(Wire._valid_action("team_choice",{"id":"r:charter:7","choice":"normal"}), "typed real vote uses existing action protocol")
	print("%s Team charter contract: %d/%d checks, %d failures; 48 actual seeded map-independent plans, opt-in, exact ordinary recipe, private drafts, save-free bounded reward and disconnect clock." % ["PASS" if errors==0 else "FAIL",checks-errors,checks,errors])
	quit(0 if errors==0 else 1)

func _check_real_modes() -> void:
	# Exercise the exact day-bearing config produced by the room, not merely
	# an isolated boolean. The dated ledger and original seeded recipe survive.
	var day := Wire.daily_setup("2026-12-18")
	day["players"] = {0:{"boss":"vulkan"},1:{"boss":"mortis"}}
	var dated := Session.new()
	ck(dated.configure(day) and dated.begin(),"real UTC-day LAN configuration reaches host")
	dated.advance(.01,0,true); dated.director._begin_wave(7); dated.director._batches.clear(); dated.advance(.01,0,true)
	ck(dated.director.phase=="break" and not dated.snapshot().has("team_choice") and not dated.vote_team_choice(0,dated.run_id+":charter:7","risk"),"even a plausible private token cannot open a route in the real UTC room")
	_finish_picks(dated)
	ck(dated.director._recipe==Plan.make_plan(8,15,"normal",int(day.seed)),"original UTC eighth wave, with its own seed and ordinary private draft, remains exactly unchanged")
	dated.team_fell(); dated.advance(.01,0,true)
	ck(not dated.result().has("team_route_receipt"),"Daily never receives an optional route result")
	for mode: String in ["classic","endless"]:
		var session := Session.new()
		ck(session.configure({"players":day.players,"seed":27,"mode":mode,"difficulty":4}) and session.begin(),"real long-form mode begins: "+mode)
		session.advance(.01,0,true); session.director._begin_wave(13); session.director._batches.clear(); session.advance(.01,0,true)
		var offer: Dictionary=session.snapshot().get("team_choice",{})
		ck(offer.get("state")=="open" and offer.get("target_wave")==14 and session.vote_team_choice(1,offer.id,"risk") and session.vote_team_choice(0,offer.id,"risk"),"13th clear's two native seats can opt into exactly the next long-form wave")
		_finish_picks(session,14)
		ck(session.director.phase==("endless" if mode=="endless" else "wave"),"optional route never replaces the underlying long-form mode")
		_check_recipe(Plan.make_plan(14,30,"nightmare",27),session.director._recipe)

func _at_offer() -> Variant:
	var run := Session.new()
	ck(run.configure({"players":{0:{"boss":"vulkan"},1:{"boss":"mortis"}},"seed":51,"mode":"quick","difficulty":2}) and run.begin(),"regular two-seat run configured")
	run.advance(.01,0,true)
	# Jump only to the fixture checkpoint; all lifecycle, offers, votes, batches and payments are production.
	run.director._begin_wave(7)
	run.director._batches.clear()
	run.advance(.01,0,true)
	ck(run.director.phase=="break" and run.snapshot().team_choice.state=="open" and run.snapshot().team_choice.target_wave==8 and run.team_gold==40,"only special break has one live charter; no coins earned by opening it")
	return run

func _finish_picks(run: Variant, expected_wave := 8) -> void:
	for seat: int in [0,1]:
		var draft: Dictionary = run.pending_offer(seat)
		ck(draft.cards.size()==3 and run.choose(seat,draft.offer_id,draft.cards[seat].id), "ordinary independent private card")
	var ticks := 0
	while run.director.phase=="break" and ticks<20:
		run.advance(.25,0,true); ticks+=1
	ck(ticks==17 and run.director.wave==expected_wave,"optional vote never holds both privately-ready seats beyond normal minimum break")

func _check_recipe(stock: Dictionary, optional: Dictionary) -> void:
	var filtered: Array = []; var extra: Dictionary = {}; var distinct := {}
	for part: Dictionary in optional.batches:
		ck(not distinct.has(part.batch_id),"unique batch ID")
		distinct[part.batch_id]=true
		if part.group==Route.GROUP: extra=part
		else: filtered.append(part)
	ck(filtered==stock.batches and int(optional.planned)==int(stock.planned)+3 and optional.max_alive==stock.max_alive and optional.nominal_active_seconds==stock.nominal_active_seconds,"unchanged stock actors, original order, cap and last timetable")
	ck(not extra.is_empty() and extra.units.size()==3 and extra.lead>=1.8 and extra.units.all(func(u: Dictionary) -> bool: return bool(u.route_guard) and not bool(u.gold) and u.pos.distance_to(Vector3.ZERO) < 28.0),"three marked targets spawn at one already signposted safe gate")
