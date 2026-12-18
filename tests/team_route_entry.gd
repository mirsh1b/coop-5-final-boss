extends SceneTree
## All game scenes, votes, awards and actors come from the selected player pack.
## Seven stock waves and earlier draft clocks are accelerated to reach the earned break.
## agree: normal combat inputs at a controlled meeting point, two actual socket outages.
## lapse: staged partial/late damage checks the deadline and disconnection without claiming play skill.
## field: original full-health spawn and real hero positions; normal controllers, live timers and pressure.
## --recap-ui also reads both actual result controls and both isolated ordinary profile ledgers.
const Plan = preload("res://waves/wave_plan.gd")
var role := ""
var local := -1
var scenario := ""
var directory := ""
var port := 0
var lan: Variant
var game: Node
var room: Variant
var hud: Variant
var failed := false
var lost := false
var starts := 0
var seq := 330
var pulse := 0
var targets_seen: Array[int] = []
var _fighting := false
var _sent_input := 0
var _last_input := 0
var _terminal_packet: Dictionary = {}
var _field_tier := "hard"
var _field_gap := 0.0
var _field_seconds := 0.0
var _field_stock := 0

func _initialize() -> void: _boot.call_deferred()

func _mark(key: String) -> void:
	var f := FileAccess.open(directory.path_join(key),FileAccess.WRITE)
	if f: f.store_string("ok")

func _marked(key: String) -> bool: return FileAccess.file_exists(directory.path_join(key))

func _check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed=true
		push_error("CHARTER ENTRY FAIL %s/%s: %s" % [scenario,role,why]); quit(1)
	return ok

func _until(test: Callable, why: String, timeout_ms := 14000) -> bool:
	var until := Time.get_ticks_msec()+timeout_ms
	while not bool(test.call()):
		if failed or Time.get_ticks_msec()>=until:
			return _check(false,why)
		await process_frame
	return true

func _key(k: Key) -> void:
	for down: bool in [true,false]:
		var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=down
		root.push_input(e,true)

func _route() -> Dictionary:
	return hud._waves.get("team_choice", {}) if hud != null else {}

func _button(key: String) -> Button:
	for node: Node in hud._panel.find_children("*","Button",true,false):
		if str(node.get_meta(&"hud_focus_key","")) == key and (node as Button).is_visible_in_tree(): return node as Button
	return null

func _vote(value: String) -> bool:
	if not await _until(func() -> bool: return hud._showing_modal=="draft" and _route().get("state")=="open" and _button("route:open")!=null, "real nonblocking charter link in original private chooser"): return false
	_key(KEY_M)
	if not await _until(func() -> bool: return hud._showing_modal=="route" and _button("route:"+value)!=null,"physical M opens the two real choices"): return false
	var b:=_button("route:"+value)
	if not _check(not b.disabled,"own immutable vote still available"): return false
	# Sending ui_accept through the actual focused button also covers keyboard ownership.
	b.grab_focus(); _key(KEY_ENTER)
	return await _until(func() -> bool: return _route().get("votes",{}).get(local,"")==value, "my seat's published decision, not a local optimistic label")

func _cards() -> bool:
	if hud._showing_modal=="route": _key(KEY_ESCAPE)
	if not await _until(func() -> bool: return hud._showing_modal=="draft" and lan.current_offer().get("cards",[]).size()==3,"separate private draft survives route page"): return false
	_key(KEY_1 if local==0 else KEY_3)
	return await _until(func() -> bool: return not str(hud._last_pick).is_empty() or lan.current_offer().is_empty(),"my different private keyboard pick confirmed")

func _boot() -> void:
	var args:=OS.get_cmdline_user_args();role=args[0];port=int(args[1]);scenario=args[2];directory=args[3]
	local=0 if role=="host" else 1
	_field_tier="nightmare" if args.has("field:nightmare") else "hard"
	if scenario=="field": physics_frame.connect(_field_input_tick)
	lan=root.get_node("Lan")
	game=(load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate();root.add_child(game)
	lan.match_started.connect(func(_cfg: Dictionary) -> void: starts+=1)
	lan.match_ended.connect(func(result: Dictionary) -> void: _terminal_packet=result.duplicate(true))
	lan.seat_status_changed.connect(func(seat: int,online: bool) -> void:
		if seat==1 and not online and lan.is_running(): lost=true)
	if role=="host":
		if not _check(lan.start_host("Ведущий","vulkan","quick",(4 if _field_tier=="nightmare" else 3) if scenario=="field" else 1,"127.0.0.1",port)==OK,"start LAN host"):return
		_mark("host-open")
	elif not _check(lan.join_host("127.0.0.1:%d"%port,"Напарник","mortis")==OK,"join actual guest"):return
	if not await _until(func() -> bool: return lan.seat_connected(1),"room with its original pair"):return
	if not _check(lan.set_ready(true),"local ready"):return
	if local==0:
		if not await _until(func() -> bool:return bool(lan.lobby().players[1].get("ready")),"guest ready") or not _check(lan.request_start(),"launch run"):return
	if not await _until(func() -> bool:return starts==1 and lan.world_pair_ready() and game.get_node_or_null("LanMatch")!=null,"both actual worlds mounted"):return
	room=game.get_node("LanMatch");hud=room.hud
	if not await _until(func() -> bool:return room._battle_active,"first wave really started"):return
	if local==0: await _host()
	else: await _guest()
	if failed:return
	_mark(role+"-done")
	if not await _until(func() -> bool:return _marked("host-done") and _marked("guest-done"),"both views verified"):return
	if args.has("terminal"):
		if not await _terminal_receipt(args.has("recap_ui")): return
		_mark(role+"-terminal")
		if not await _until(func() -> bool:return _marked("host-terminal") and _marked("guest-terminal"),"both exact terminal packets verified before leaving room"):return
	print("CHARTER PASS ",scenario," ",role," actual_input_samples=",_sent_input," starts=",starts," terminal_receipt=", _terminal_packet.get("team_route_receipt",{}).get("state","none"), " field=",_field_tier+" gap=%.1fm active=%.2fs stock=%d"%[_field_gap,_field_seconds,_field_stock] if scenario=="field" else "controlled")
	# Honour the real menu shutdown: release ENet and let the audio thread retire
	# its streaming playbacks before Godot destroys the original process.
	game.call("request_quit")

func _terminal_receipt(check_visual: bool) -> bool:
	if local==0:
		if not await _until(func()->bool: return room._battle_active or not _terminal_packet.is_empty(),"existing reconnect protection completes before staged terminal combat"):return false
		# Normal damage/down path. Earned revives and their usual invulnerability
		# run out naturally; no forced result, wallet or private reward writes.
		var end:=Time.get_ticks_msec()+8500
		while _terminal_packet.is_empty() and Time.get_ticks_msec()<end:
			for seat: int in [0,1]: room.combat.damage_player(seat,99999.0)
			await create_timer(.15).timeout
	if not await _until(func()->bool:return not _terminal_packet.is_empty() and hud._showing_modal=="result", "real two-seat end packet and result screen"):return false
	var expected := {}
	if scenario in ["agree","field"]: expected={"state":"earned","target_wave":8,"paid":70}
	elif scenario=="lapse": expected={"state":"missed","target_wave":8,"paid":0}
	var got: Dictionary=_terminal_packet.get("team_route_receipt",{})
	if not _check(got==expected and hud._result.get("team_route_receipt",{})==expected and _terminal_packet.has("team_route_receipt")== (not expected.is_empty()),"the real end packet/screen, not a local clock or wallet, reports precisely the commissioned outcome"):return false
	if check_visual:
		var label := (hud._panel as Control).find_child("TeamRouteRecap",true,false) as Label
		var words := "Волна 8 · Перехват: +70 золота в казну забега." if scenario in ["agree","field"] else "Волна 8 · Перехват не засчитан. Добавочного золота нет."
		if not _check(label==null if expected.is_empty() else (is_instance_valid(label) and label.is_visible_in_tree() and label.text==words),"the optional real results label reports exactly the verified amount or failure and is absent on normal runs"):return false
	var ledger: Dictionary=game.get("_profile").summary()
	return _check(int(ledger.get("total_runs",0))==1 and not ledger.has("team_route_receipt"),"both private ledgers bank the regular run once, without a new profile field")

func _clear_regular() -> void:
	for actor: Node3D in room.opponents.values():
		if not actor.has_meta(&"charter_mark") and actor.call("is_alive"):
			actor.call("receive_hit",99999.0,actor.global_position,0.0,0,"fire")

func _host() -> void:
	# Spawn/clear seven genuine encounter recipes and spend earlier private draft clocks.
	var steps:=0
	while not (room.run.director.wave==7 and room.run.director.phase=="break"):
		if not _check(steps<5000,"reachable seventh earned break"):return
		for _n in 12:
			if room.run.director.wave==7 and room.run.director.phase=="break":break
			if room.run.director.phase in ["wave","endless"]:_clear_regular()
			room.run.advance(.25,room.opponents.size(),true);steps+=1
		await process_frame
	if not await _until(func() -> bool:return _route().get("state")=="open" and _marked("guest-offer"),"same special break on both screens"):return
	var token:=str(_route().id)
	var saved_offer: Dictionary=room.run.pending_offer(1).duplicate(true)
	var gold:=int(room.run.team_gold)
	var seed_value:=int(room.run.seed_value)
	if not _check(saved_offer.cards.size()==3 and int(room.run.build_for(0).picks)==6,"six earlier real private picks preserved"):return
	if scenario=="default":
		while room.run.director.phase=="break":room.run.advance(.25,room.opponents.size(),true)
	elif scenario=="split":
		if not await _vote("normal"):return
		_mark("host-normal")
		if not await _until(func()->bool:return _route().get("state")=="normal" and _marked("guest-settled"),"split goes normal on both screens"):return
		if not _check(room.run.team_gold==gold and room.run.pending_offer(1)==saved_offer,"split neither spends gold nor consumes cards"):return
		_mark("pick-now")
		if not await _cards():return
	elif scenario in ["lapse","field"]:
		if not await _until(func()->bool:return _route().get("votes",{}).get(1,"")=="risk","guest voted to attempt the live-deadline case"):return
		if not await _vote("risk"):return
		if not await _until(func()->bool:return _route().get("state")=="accepted" and _marked("guest-settled"),"both views accepted no-guarantee attempt"):return
		_mark("pick-now")
		if not await _cards():return
	else:
		if not await _until(func()->bool:return _route().get("votes",{}).get(1,"")=="risk" and _marked("guest-stopped"),"guest voted once before its real connection drops"):return
		var n:=root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
		var peer:=n.get_peer(root.multiplayer.get_peers()[0]);peer.ping_interval(60);peer.set_timeout(4,240,1000);peer.ping()
		if not await _until(func()->bool:return lost and not lan.seat_connected(1),"authority observes original guest lost"):return
		var hold:=float(room.run.director._break_elapsed);_mark("disconnected")
		await create_timer(.48).timeout
		if not _check(is_equal_approx(hold,room.run.director._break_elapsed) and room.run.pending_offer(1)==saved_offer and room.run.snapshot().team_choice.votes[1]=="risk", "both independent pending contracts survive the disconnected wait"):return
		_mark("may-rejoin")
		if not await _until(func()->bool:return _marked("guest-restored") and lan.world_pair_ready(),"same guest regains own previously submitted vote"):return
		if not await _vote("risk"):return
		if not await _until(func()->bool:return _route().get("state")=="accepted" and _marked("guest-settled"),"both explicitly selected risk"):return
		if not _check(room.run.team_gold==gold and room.run.pending_offer(1)==saved_offer and not room.run.vote_team_choice(1,token,"risk"),"no debits, private consumption, or duplicate consent"):return
		_mark("pick-now")
		if not await _cards():return
	if not await _until(func()->bool:return room.run.director.wave==8 and room._battle_active,"next genuine playing wave"):return
	if not _check(int(room.run.build_for(0).picks)==7 and int(room.run.build_for(1).picks)==7,"both personal picks bank independently"):return
	var baseline:Dictionary=Plan.make_plan(8,15,_field_tier if scenario=="field" else "story",seed_value)
	if scenario not in ["agree","lapse","field"]:
		if not _check(room.run.director._recipe==baseline and not room.run.snapshot().has("team_choice") and not room.run.vote_team_choice(0,token,"risk"),"unanswered/split recipe equals exact original including all costs, actors, waves and timers"):return
		_mark("normal-confirmed");return
	if not _check(room.run.director._recipe.planned==baseline.planned+3,"one accepted escort, exactly three additional actors"):return
	while room.run.team_route.state!="active":
		if not _check(room.run.director.wave==8 and room.run.director.wave_elapsed<90,"marked squad enters before the wave closes"):return
		for _i in 8:
			if room.run.team_route.state=="active":break
			var cursor:=int(room.run.director._batch_index)
			var queue:Array=room.run.director._batches
			# Retain the preceding full native squad at the real field gate. Only
			# the small socket-contract cases isolate the three marked actors.
			if scenario!="field" or cursor>=queue.size() or str(queue[cursor].get("group",""))!="charter_convoy": _clear_regular()
			room.run.advance(.25,room.opponents.size(),true)
		await process_frame
	if scenario!="field": _clear_regular()
	if not await _until(func()->bool:return _marked("guest-saw-guards") and _route().get("state")=="active","three entity markers on actual remote actors before fighting"):return
	var guards:Array=[]
	for actor:Node3D in room.opponents.values():
		if actor.has_meta(&"charter_mark"):guards.append(actor)
	if not _check(guards.size()==3 and guards.all(func(a:Node3D)->bool:return a.get_node_or_null("CharterSeal")!=null and a.get("hp")>0),"three living labelled native opponents"):return
	if scenario=="lapse":
		await _lapse_host(guards, token)
		return
	if scenario=="field":
		await _field_host(guards)
		return
	# Keep the fixture affordable: put the squad and heroes together in clear central
	# ground. HP, actor controllers, real combat, hit attribution and timing stay live.
	var center:=Vector3(0,0,1.8)
	for seat:int in [0,1]:
		var p:Dictionary=room.combat.players[seat];p.body.global_position=center+Vector3(-1.35 if seat==0 else 1.35,0,-1.85);p.pos=p.body.global_position;p.motion_serial+=1
	for actor:Node3D in guards:
		var q:=int(actor.get_meta(&"charter_mark"));actor.global_position=center+Vector3(float(q-2)*.79,0,.7);targets_seen.append(int(actor.get("entity_id")))
	gold=int(room.run.team_gold)
	_mark("fight-now");_fighting=true
	if not await _until(func()->bool:return room.run.team_route.state in ["earned","missed"],"normal two-seat inputs defeat the marked native actors within their real deadline",27000):return
	_fighting=false
	if not _check(room.run.team_route.state=="earned" and room.run.team_route.paid==70 and int(room.run.team_gold)==gold+70 and _sent_input>0,"only native defeats of all three earn exactly 70 once"):return
	var banked:=int(room.run.team_gold)
	for eid:int in targets_seen:
		if not _check(not room.run.record_kill(eid,1,0),"duplicate no longer a registered kill"):return
	if not _check(not room.run.vote_team_choice(1,token,"risk") and int(room.run.team_gold)==banked,"delayed vote and all repeated death notifications cannot mint twice"):return
	_mark("earned-checked")
	if not await _until(func()->bool:return _marked("receipt-stopped"),"guest saw the 70 before a second real network drop"):return
	var net_again:=root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var paid_peer:=net_again.get_peer(root.multiplayer.get_peers()[0]);paid_peer.ping_interval(65);paid_peer.set_timeout(4,240,1000);paid_peer.ping()
	if not await _until(func()->bool:return not lan.seat_connected(1),"finalized route survives an actual later disconnect"):return
	if not _check(int(room.run.team_gold)==banked and room.run.snapshot().team_choice.paid==70,"authority does not refund or pay again when the earning guest leaves"):return
	_mark("receipt-rejoin")
	if not await _until(func()->bool:return lan.world_pair_ready() and _marked("receipt-restored"),"returning seat confirms the same single deposit"):return
	if not _check(int(room.run.team_gold)==banked and room.run.team_route.state=="earned" and not room.run.vote_team_choice(1,token,"risk"),"paid amount cannot replay when the original guest remounts"):return

func _guest() -> void:
	if not await _until(func()->bool:return _route().get("state")=="open" and hud._showing_modal=="draft" and lan.current_offer().get("wave")==7,"guest receives its own seventh draft and separate optional team route",28000):return
	var token:=str(_route().id);var mine:Dictionary=lan.current_offer().duplicate(true);_mark("guest-offer")
	if scenario=="split":
		if not await _until(func()->bool:return _marked("host-normal") and _route().get("votes",{}).get(0,"")=="normal","guest still gets its own vote after the host declines first"):return
		if not await _vote("risk"):return
	elif scenario in ["lapse","field"]:
		if not await _vote("risk"):return
	elif scenario=="agree":
		if not await _vote("risk"):return
		var conn:ENetPacketPeer=(root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1);conn.ping_interval(70);conn.set_timeout(4,240,1450)
		multiplayer_poll=false;_mark("guest-stopped")
		if not await _until(func()->bool:return _marked("disconnected") and _marked("may-rejoin"),"genuine underlying disconnect and room hold"):return
		multiplayer_poll=true
		if not await _until(func()->bool:return lost and lan.world_pair_ready() and _route().get("id")==token and _route().get("votes",{}).get(1,"")=="risk" and hud._showing_modal in ["draft","route"],"same seat, vote, and private page return"):return
		if not _check(starts==1 and lan.current_offer()==mine,"no second match or different private card pool on return"):return
		_mark("guest-restored")
	if scenario!="default":
		var want: String="accepted" if scenario in ["agree","lapse","field"] else "normal"
		if not await _until(func()->bool:return _route().get("state")==want,"same resolved choice on guest"):return
		_mark("guest-settled")
		if not await _until(func()->bool:return _marked("pick-now"),"start independent private picks"):return
		if not await _cards():return
	if not await _until(func()->bool:return int(hud._waves.get("wave",0))==8 and room._battle_active,"guest reaches exact next wave") : return
	if scenario not in ["agree","lapse","field"]:
		if not await _until(func()->bool:return _marked("normal-confirmed") and _route().is_empty(),"default wave has no stale route button, state or targets"):return
		return
	if not await _until(func()->bool:return _route().get("state")=="active" and _living_badges()==3 and is_instance_valid(hud._route_banner) and hud._route_banner.visible, "actual replicated ranked markers and active nonmodal HUD"):return
	for key: Variant in room.ghosts:
		if (room.ghosts[key] as Node3D).has_meta(&"charter_mark"):targets_seen.append(int(key))
	_mark("guest-saw-guards")
	if scenario=="lapse":
		await _lapse_guest(token)
		return
	if scenario=="field":
		await _field_guest()
		return
	if not await _until(func()->bool:return _marked("fight-now"),"two seats attack together"):return
	_fighting=true
	if not await _until(func()->bool:return _route().get("state")=="earned" and _marked("earned-checked"),"paid chart on original returned seat",27000):return
	_fighting=false
	if not _check(int(_route().remaining)==0 and int(_route().paid)==70 and _sent_input>0,"no duplicate or unearned guest reward"):return
	var banked:=int(hud._model.team_gold)
	var paid_conn:ENetPacketPeer=(root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
	paid_conn.ping_interval(70);paid_conn.set_timeout(4,240,1450); multiplayer_poll=false; _mark("receipt-stopped")
	if not await _until(func()->bool:return _marked("receipt-rejoin"),"host observed second disconnect after finalized reward"):return
	multiplayer_poll=true
	if not await _until(func()->bool:return lan.world_pair_ready() and _route().get("id")==token and _route().get("state")=="earned" and float(hud._model.get("rejoin_seconds",0))>0,"returned original seat sees the exact already-paid result during normal countdown"):return
	if not _check(int(hud._model.team_gold)==banked and int(_route().paid)==70 and starts==1,"the same seat, original run and single team deposit survive its second reconnect"):return
	_mark("receipt-restored")

func _field_host(guards: Array) -> void:
	# No player/enemy relocation, HP edits or director acceleration from this
	# checkpoint until the target is earned or expires. Other live waves continue.
	_field_gap=INF
	for actor: Node3D in guards:
		if not _check(is_equal_approx(float(actor.get("hp")),float(actor.get("max_hp"))),"field guards enter unmodified at full native health"):return
		for seat: int in [0,1]:
			var player: Vector3=room.combat.players[seat].pos
			_field_gap=minf(_field_gap,player.distance_to(actor.global_position))
	for regular:Node3D in room.opponents.values():
		if not regular.has_meta(&"charter_mark") and regular.call("is_alive"): _field_stock+=1
	if not _check(_field_gap>=15.0 and _field_stock>0 and str(room.run.director.difficulty_key)==_field_tier,"real authored gate with actual ordinary opposition, not a staged or empty melee"):return
	var treasury:=int(room.run.team_gold)
	_mark("field-combat"); _fighting=true
	if not await _until(func()->bool:return room.run.team_route.state in ["earned","missed"],"normal two-seat field attempt reaches a truthful verdict",28500):return
	_fighting=false
	_field_seconds=float(room.run.director.wave_elapsed)-float(room.run.team_route._start)
	if room.run.team_route.state!="earned":
		var survivors:=[]
		for actor: Node3D in room.opponents.values():
			if actor.has_meta(&"charter_mark"): survivors.append([actor.get("kind"),roundi(float(actor.get("hp"))),actor.global_position])
		print("FIELD observation ",_field_tier," initial_gap=",_field_gap," active=",_field_seconds," survivors=",survivors," hero0=",room.combat.players[0].pos," hero1=",room.combat.players[1].pos)
	if not _check(room.run.team_route.state=="earned" and room.run.team_route.paid==70 and int(room.run.team_gold)>=treasury+70 and _sent_input>0 and _field_seconds<=24.1,"two ordinary controllers can earn the objective from its original gate within the real active clock"):return
	_mark("field-earned")
	if not await _until(func()->bool:return _marked("field-read"),"same original remote seat confirms earned field outcome"):return

func _field_guest() -> void:
	var mine:Vector3=hud._state(local).get("pos",Vector3.ZERO)
	_field_gap=INF
	for ghost:Node3D in room.ghosts.values():
		if ghost.has_meta(&"charter_mark"): _field_gap=minf(_field_gap,mine.distance_to(ghost.global_position))
		elif ghost.call("is_alive"): _field_stock+=1
	if not await _until(func()->bool:return _marked("field-combat"),"partner engages from the actual registered location"):return
	var initial:=float(hud._waves.wave_elapsed)
	_fighting=true
	if not await _until(func()->bool:return _route().get("state")=="earned" and _marked("field-earned"),"remote ordinary movement and attacks share the accomplished field objective",28500):return
	_fighting=false; _field_seconds=float(hud._waves.wave_elapsed)-initial
	if not _check(int(_route().paid)==70 and _sent_input>0,"original guest saw the field reward for normal play"):return
	_mark("field-read")

func _field_steer(at: Vector3, toward: Vector2) -> Vector2:
	# A low-cost local controller navigation decision, not a physics override:
	# try straight first, then steer around the real cover visible to this seat.
	var space:PhysicsDirectSpaceState3D=(room.combat as Node3D).get_world_3d().direct_space_state
	var side:float=1.0 if local==0 else -1.0
	var eye:=at+Vector3.UP*.85
	for offset:float in [0.0,.62*side,-.62*side,1.10*side,-1.10*side,1.52*side,-1.52*side]:
		var heading:=toward.rotated(offset)
		var query:=PhysicsRayQueryParameters3D.create(eye,eye+Vector3(heading.x,0,heading.y)*2.8,1)
		if space.intersect_ray(query).is_empty():return heading
	return toward

func _lapse_host(guards:Array, token:String) -> void:
	# One normal registered actor death suffices for the partial-progress test.
	# The agree case independently kills the entire full-health squad with real player inputs.
	var gold := int(room.run.team_gold)
	var one:Node3D=guards[0]
	one.call("receive_hit",99999.0,one.global_position,0.0,0,"fire")
	if not await _until(func()->bool:return _route().get("remaining")==2 and _marked("active-stopped"),"guest saw one authentic death and stops polling this active wave"):return
	var net:=root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var peer:=net.get_peer(root.multiplayer.get_peers()[0]);peer.ping_interval(65);peer.set_timeout(4,240,1000);peer.ping()
	if not await _until(func()->bool:return lost and not lan.seat_connected(1),"real socket drop within the unfinished objective"):return
	var left:=float(room.run.snapshot().team_choice.seconds_left)
	await create_timer(.62).timeout
	if not _check(is_equal_approx(left,room.run.snapshot().team_choice.seconds_left) and room.run.snapshot().team_choice.remaining==2 and room.run.team_gold==gold,"no clock, partial payout or goal reset while partner is offline"):return
	_mark("active-rejoin")
	if not await _until(func()->bool:return _marked("active-restored") and lan.world_pair_ready() and room._battle_active,"original pair sees active objective and finishes the genuine protected rejoin countdown"):return
	var steps:=0
	while room.run.team_route.state=="active" and steps<112:
		room.run.advance(.25,room.opponents.size(),true);steps+=1
	if not _check(room.run.team_route.state=="missed" and room.run.snapshot().team_choice.remaining==2 and room.run.team_gold==gold,"normal active wave time expires the opportunity, not the hero or the run"):return
	_mark("expired-before-cleanup")
	if not await _until(func()->bool:return _marked("expired-unmarked"),"two living but unpaid guards are no longer marked on either viewport"):return
	for actor:Node3D in room.opponents.values():
		if actor.has_meta(&"charter_mark") and actor.call("is_alive"):
			if not _check(not (actor.get_node("CharterSeal") as Label3D).visible,"host no longer advertises expired targets"):return
			actor.call("receive_hit",99999.0,actor.global_position,0.0,1,"bone")
	if not _check(room.run.team_route.paid==0 and room.run.team_gold==gold and not room.run.vote_team_choice(1,token,"risk") and room.run.director.phase=="wave","two late real kills and a stale vote never pay or end normal play"):return
	_mark("missed-checked")

func _lapse_guest(token:String)->void:
	if not await _until(func()->bool:return _route().get("remaining")==2 and _route().get("state")=="active","first actual registered guard is gone"):return
	var conn:ENetPacketPeer=(root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
	conn.ping_interval(70);conn.set_timeout(4,240,1450); multiplayer_poll=false; _mark("active-stopped")
	if not await _until(func()->bool:return _marked("active-rejoin"),"host observed and held the interrupted team objective"):return
	multiplayer_poll=true
	if not await _until(func()->bool:return lost and lan.world_pair_ready() and _route().get("id")==token and _route().get("remaining")==2 and _route().get("state")=="active" and float(hud._model.get("rejoin_seconds",0))>0,"same seat observes same target IDs/count with normal three-second protection"):return
	if not _check(starts==1 and _living_badges()==2 and _route().votes[0]=="risk" and _route().votes[1]=="risk","both explicit votes and remaining marked actors survived reconnect"):return
	_mark("active-restored")
	if not await _until(func()->bool:return _marked("expired-before-cleanup") and _route().get("state")=="missed" and _living_badges()==0,"normal living enemies no longer look like paying objectives"):return
	var still_living := 0
	for id: int in targets_seen:
		var ghost := room.ghosts.get(id) as Node3D
		if is_instance_valid(ghost) and ghost.call("is_alive"): still_living+=1
	if not _check(still_living==2,"expiry did not erase living opponents to make hardcore easier"):return
	_mark("expired-unmarked")
	if not await _until(func()->bool:return _marked("missed-checked") and _route().get("state")=="missed","honest no-payout state reaches the real guest"):return
	if not _check(int(_route().paid)==0 and not hud._route_banner.text.is_empty(),"no invented team payout on the guest"):return

func _living_badges() -> int:
	var count:=0
	for a:Node3D in room.ghosts.values():
		var b:=a.get_node_or_null("CharterSeal") as Label3D
		if b!=null and b.visible:count+=1
	return count

func _process(_delta:float)->bool:
	return false if scenario=="field" else _controller_tick()

func _field_input_tick() -> void:
	_controller_tick() # steering queries run on the native physics frame

func _controller_tick()->bool:
	if not _fighting or room==null or not room._battle_active:return false
	var now:=Time.get_ticks_msec()
	if now-_last_input<42:return false
	_last_input=now
	var mine:Dictionary=hud._state(local);var at:Vector3=mine.get("pos",Vector3.ZERO)
	var actors:Dictionary=room.opponents if local==0 else room.ghosts
	var nearest:Node3D;var best:=INF;var score:=INF
	for actor:Node3D in actors.values():
		if not actor.has_meta(&"charter_mark") or not actor.call("is_alive"):continue
		var dist:=at.distance_to(actor.global_position)
		var priority:=dist-(9.0 if scenario=="field" and str(actor.get("kind"))=="healer" and dist<11.0 else 0.0)
		if priority<score:nearest=actor;best=dist;score=priority
	if nearest==null:return false
	var off:=nearest.global_position-at;var heading:=Vector2(off.x,off.z).normalized();seq+=1;pulse+=1;_sent_input+=1
	if scenario=="field":
		var move:=_field_steer(at,heading) if best>2.3 else Vector2.ZERO
		var packet:={"seq":seq,"move":move,"yaw":atan2(heading.x,heading.y),"held":2 if best<=7.5 else 0}
		if best>12.0 and pulse%18==2: packet["dash"]=pulse
		if best<11.0: packet["special"]=pulse
		if best<7.5:
			for action: String in ["primary","q","e"]: packet[action]=pulse
		if best<5.4:
			packet["ultimate"]=pulse;packet["pair"]=pulse
		lan.submit_input(packet)
		return false
	lan.submit_input({"seq":seq,"move":heading if best>2.6 else Vector2.ZERO,"yaw":atan2(heading.x,heading.y),"held":2,"primary":pulse,"q":pulse,"special":pulse})
	return false
