extends SceneTree
## External harness around the production entry, real ENet and independent
## wallets. Only the first two waves are advanced. Wave 3 uses real enemy bodies,
## guest projectiles and network snapshots. Targets are positioned/wounded to
## make normal-vs-downed-vs-cooldown outcomes repeatable, not to award a proc.
const Profile = preload("res://scripts/progression/profile_store.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")
const PACK := "draft.bone_registry"
const CARD := "bone_registry.wake_bell"
const HERO := ["vulkan","mortis"]
var role := ""
var seat := -1
var lan: Variant
var live: Variant
var app: Variant
var profile: Profile
var failed := false
var prepared := false
var ready_sent := false
var starting := false
var prefix := -1
var chosen_seed := -1
var latest := {}
var selections := {}
var seq := 80000
var stage := -1
var pending := false
var victim_id := -1
var guard_id := -1
var guard: Variant
var reserved_victims: Array = []
var victim_point := Vector3.ZERO
var impulse_direction := Vector3.ZERO
var original := Vector3.ZERO
var pulses := 0
var kills_seen := 0
var seen_pulse := false
var guest_baseline := Vector3.ZERO
var guest_locked := false
var client_stage := -1
var guest_fired := 0
var next_at := 0.0
var elapsed := 0.0
var done := false
var exit_sent := false
var tab_proved := false
var channel_start := -1.0
var guest_saw_channel := false

func _initialize() -> void: _boot.call_deferred()

func check(ok: bool, why: String) -> bool:
	if not ok and not failed:
		failed=true; push_error("RELIC ENTRY FAIL: %s %s"%[role,why]); quit(1)
	return ok

func path_for(id: String) -> String: return OS.get_environment("BB_RELIC_SYNC").path_join(id)
func mark(id: String,data: Dictionary={}) -> void:
	var f:=FileAccess.open(path_for(id),FileAccess.WRITE)
	if check(f!=null,"barrier is isolated and writable"): f.store_string(JSON.stringify(data)); f.close()

func _forecast(run_seed: int) -> bool:
	var b:=Build.new(HERO[1]); var d:=Draft.new(); d.configure(run_seed,"forecast-only")
	b.advance_evolution(1,15); var first:=d.open_offer(1,1,b,[PACK])
	if first.cards.size()!=3 or not d.choose(1,first.offer_id,first.cards[0].id,b).ok: return false
	b.advance_evolution(2,15); var next:=d.open_offer(1,2,b,[PACK])
	return next.cards.any(func(c: Dictionary)->bool: return c.id==CARD)

func _boot() -> void:
	var args:=OS.get_cmdline_user_args(); role=args[0]; seat=0 if role=="host" else 1
	lan=root.get_node("Lan"); app=(load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate();root.add_child(app)
	profile=app.get("_profile")
	if not check(profile.summary().total_runs==0,"isolated clean profile"): return
	if not check(profile.award_run({"run_id":"prior-valid-"+role,"boss":HERO[seat],"mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"}).ok,"actual prior receipt for this seat"): return
	if seat==1:
		if not check(profile.purchase(PACK,39).ok and profile.draft_unlocks()==[PACK] and profile.summary().crystals==17,"only guest bought a deck with their own real receipt"): return
	elif not check(profile.draft_unlocks().is_empty() and profile.summary().crystals==39,"owner keeps original wallet/no pack"): return
	lan.match_started.connect(_match); lan.snapshot_received.connect(func(frame: Dictionary)->void: latest=frame)
	prepared=true
	if seat==0:
		for k: int in range(260):
			seed(k); var n:=randi()
			if _forecast(n): prefix=k; chosen_seed=n; break
		if not check(prefix>=0 and lan.start_host("Ведущий",HERO[0],"quick",4,"127.0.0.1",int(args[1]))==OK,"real host bound and found a legal private natural offer"): return
		print("RELIC OPEN seed=",chosen_seed)
	else: check(lan.join_host("127.0.0.1:%s"%args[1],"Напарник",HERO[1])==OK,"guest connecting")

func _match(config: Dictionary) -> void:
	live=app.get_node_or_null("LanMatch")
	if not check(is_instance_valid(live) and config.difficulty==4 and str(config.players[0].boss)==HERO[0] and str(config.players[1].boss)==HERO[1],"two correct real heroes and tier"): return
	if seat==0:
		if not check(config.seed==chosen_seed and live.run.unlocked_drafts[0].is_empty() and live.run.unlocked_drafts[1]==[PACK],"authority preserves private pack ownership"): return
		live.combat.combat_event.connect(_event)

func _pick() -> void:
	if not is_instance_valid(live.hud) or live.hud._showing_modal!="draft": return
	var offer: Dictionary=live.hud._draft; var wave:=int(offer.get("wave",0))
	if wave not in [1,2] or selections.has(wave) or offer.get("cards",[]).size()!=3: return
	var choice: Dictionary=offer.cards[0]
	if seat==0:
		for c: Dictionary in offer.cards:
			if not check(c.id!=CARD,"private guest card never enters no-deck host's panel"): return
	elif wave==2:
		choice={}
		for c: Dictionary in offer.cards:
			if c.id==CARD: choice=c
		if not check(not choice.is_empty() and choice.relic_change.id=="wake_bell" and str(choice.effect_text).contains("5,5"),"earned private choice describes its actual spatial condition"): return
	for b: Node in live.hud._panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and str(b.tooltip_text).begins_with(str(choice.name)+" · "):
			selections[wave]=choice.id; b.pressed.emit(); print("RELIC PICK ",role," wave=",wave," ",choice.id); return

func _skip_two() -> void:
	for _i: int in range(12):
		if live.run.director.wave>2: return
		if live.run.director.phase=="wave":
			for e: Variant in live.opponents.values():
				if is_instance_valid(e) and e.is_alive(): e.receive_hit(99999.0,e.global_position,0.0,0,"acid")
		elif live.run.director.phase=="break":
			if not (live.run._ready_choices.get(0,false) and live.run._ready_choices.get(1,false)): return
		else: return
		live.run.advance(.25,live.opponents.size(),true)

func _event(e: Dictionary) -> void:
	if not pending: return
	if e.get("relic","")=="wake_bell" and e.get("kind","")=="pulse":
		pulses+=1
		check(stage==1 and e.seat==1 and is_instance_valid(guard) and Vector3(guard._push).dot(impulse_direction)>1.0,"only real guest kill near fallen host generated a physical impulse")
	if e.get("kind","")=="kill" and e.get("seat",-1)==1 and Vector3(e.position).distance_to(victim_point)<1.0:
		kills_seen+=1

func _try_stage(next: int) -> void:
	if pending: return
	var w: Variant=live.combat; var host_pos: Vector3=w.players[0].pos; var guest_pos: Vector3=w.players[1].pos
	var axis: Vector3=(host_pos-guest_pos).slide(Vector3.UP).normalized()
	if not check(axis.length_squared()>.8 and host_pos.distance_to(guest_pos)<=10.5,"real spawns preserve a fair rescue line"): return
	impulse_direction=axis.cross(Vector3.UP).normalized()
	if guard==null:
		var candidates: Array=[]
		for e: Variant in live.opponents.values():
			if is_instance_valid(e) and e.is_alive() and not e.legend and str(e.kind) not in ["turret","shieldbearer","healer","banner"]: candidates.append(e)
		# Reserve all three already-created wave enemies before starting. Never
		# let a future enemy batch silently consume the 11 s cooldown window.
		if candidates.size()<4: return
		guard=candidates.pop_back(); guard_id=int(guard.entity_id)
		guard.set_sim_enabled(false); guard.global_position=host_pos+impulse_direction*2.8
		for i: int in range(3):
			var sample: Variant=candidates[i]; sample.set_sim_enabled(false)
			sample.global_position=host_pos+impulse_direction*(8.0+i*2.0)-axis*3.0
			reserved_victims.append(sample)
	var victim: Variant=reserved_victims[next]
	if not check(is_instance_valid(victim) and victim.is_alive(),"reserved genuine wave enemy survived until its trial"): return
	victim.set_sim_enabled(false); victim_id=int(victim.entity_id); victim_point=host_pos-axis*1.35; victim.global_position=victim_point
	if not check(victim.receive_hit(float(victim.hp)-1.0,guest_pos,0.0,0,"acid") and victim.hp>0.0 and victim.hp<=16.0,"ordinary earned wave enemy genuinely wounded, not killed or converted"): return
	if next==1:
		w.players[0].inv_until=w.clock
		if not check(w.damage_player(0,9999.0) and w.players[0].down and not w.players[1].down,"authority downs the host through actual normal damage"): return
		original=guard.global_position
	stage=next; pending=true
	mark("stage-%d"%stage,{"target":victim_id,"guard":guard_id})

func _host_stage() -> void:
	var w: Variant=live.combat
	w.players[1].inv_until=w.clock+.45
	if stage==3:
		var fallen: Dictionary=w.players[0]
		if fallen.down:
			if float(fallen.revive_progress)>0.001 and channel_start<0.0: channel_start=float(w.clock)
			return
		if not check(channel_start>=0.0 and float(w.clock)-channel_start>=3.80 and w.players[1].stats.revives==1 and pulses==1 and is_equal_approx(float(fallen.hp),float(fallen.max_hp)*.38),"only actual held F restored 38 percent and one personal revive after a full channel"): return
		mark("finished"); done=true
		print("RELIC PASS host: normal / actual down / immediate repeat; guest kills=",kills_seen,"; pulses=",pulses,"; real outward motion, then a separate held-F rescue in ",snappedf(float(w.clock)-channel_start,.01)," combat seconds; host wallet 39")
		return
	if stage<1 and not w.players[0].down: w.players[0].inv_until=w.clock+.45
	if not pending:
		if stage<2: _try_stage(stage+1)
		return
	if kills_seen<stage+1: return
	if stage==0:
		if not check(pulses==0 and not w.players[0].down,"genuine guest projectile killed while host healthy, no pulse"): return
	elif stage==1:
		if not check(pulses==1 and w.players[0].down and w.players[0].hp==0.0 and w.players[0].revive_progress==0 and w.players[1].stats.revives==0,"fallen host not revived; no fake credit"): return
		if guard.global_position.distance_squared_to(original)<.001:
			guard.set_sim_enabled(true); guard.step_host(.095); guard.set_sim_enabled(false)
		if not check((Vector3(guard.global_position)-original).dot(impulse_direction)>.015,"actual production enemy moved outward after relic impulse"): return
		if not FileAccess.file_exists(path_for("guest-observed")): return
	else:
		if not check(pulses==1 and w.players[0].down and profile.summary().crystals==39,"second true kill inside cooldown does nothing; host wallet untouched"): return
		# Only after all three projectile kills and the verified zero-progress
		# control may the guest approach and hold the real F input for four seconds.
		stage=3; mark("manual-start")
	pending=false

func _guest_stage() -> void:
	var players: Dictionary=latest.get("players",{}); var entities: Array=latest.get("enemies",[])
	if not players.has(0) or not players.has(1): return
	for ev: Dictionary in latest.get("combat",{}).get("events",[]):
		if ev.get("kind","")=="pulse" and ev.get("relic","")=="wake_bell": seen_pulse=true
	for n: int in [0,1,2]:
		if n>client_stage and FileAccess.file_exists(path_for("stage-%d"%n)):
			var ref: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path_for("stage-%d"%n)))
			victim_id=int(ref.target); guard_id=int(ref.guard); client_stage=n; guest_locked=false
	if FileAccess.file_exists(path_for("manual-start")):
		if float(players[0].get("revive_progress",0.0))>.12: guest_saw_channel=true
		if players[0].down and elapsed>=next_at:
			next_at=elapsed+.09; seq+=1
			var towards: Vector3=Vector3(players[0].pos)-Vector3(players[1].pos)
			var travel:=Vector2(towards.x,towards.z)
			var in_range:=travel.length()<3.8
			lan.submit_input({"seq":seq,"move":Vector2.ZERO if in_range else travel.normalized(),"yaw":atan2(towards.x,towards.z),"pitch":0.0,"held":1 if in_range else 0})
		if FileAccess.file_exists(path_for("finished")) and not players[0].down:
			if not check(guest_saw_channel and seen_pulse and guest_fired>=3 and int(players[1].stats.revives)==1 and profile.summary().crystals==17,"guest confirmed true progressive F channel, revived host, exact personal credit and unchanged own wallet"): return
			done=true; print("RELIC PASS guest: actual individually purchased/drafted relic, ENet primary presses=",guest_fired,"; replicated enemy displacement, down and one relic pulse; genuine held F, wallet 17")
		return
	if client_stage<0: return
	var aim := Vector3.INF; var body := Vector3.INF
	for entity: Dictionary in entities:
		if int(entity.get("id",-1))==victim_id: aim=entity.pos
		if int(entity.get("id",-1))==guard_id: body=entity.pos
	if client_stage==1 and not guest_locked and body.is_finite() and players[0].down and aim.is_finite():
		guest_baseline=body; guest_locked=true
	if client_stage==1 and guest_locked and seen_pulse and body.is_finite() and guest_baseline.distance_to(body)>.015 and players[0].down and players[0].revive_progress==0.0:
		mark("guest-observed")
	if aim.is_finite() and (client_stage!=1 or guest_locked) and elapsed>=next_at:
		next_at=elapsed+.15; seq+=1; guest_fired+=1
		var diff: Vector3=aim-Vector3(players[1].pos)
		lan.submit_input({"seq":seq,"move":Vector2.ZERO,"yaw":atan2(diff.x,diff.z),"pitch":0.0,"primary":guest_fired,"held":0})

func _tab_key() -> void:
	for press: bool in [true,false]:
		var e:=InputEventKey.new(); e.keycode=KEY_TAB; e.physical_keycode=KEY_TAB; e.pressed=press
		root.push_input(e,true)

func _check_inventory() -> bool:
	if tab_proved: return true
	if not str(live.hud._showing_modal).is_empty(): return false
	if seat==1 and not live.hud._local_build.get("relics",[]).has("wake_bell"): return false
	_tab_key()
	if not check(live.hud._showing_modal=="stats","TAB actually opened the existing player inventory"): return false
	var named := false
	for line: Node in live.hud._panel.find_children("*","Label",true,false):
		if str(line.text).contains("Колокол дозора") and str(line.text).contains("5,5"): named=true
	if not check(named==(seat==1),"TAB explicitly describes only this seat's selected relic and spatial rule"): return false
	_tab_key()
	if not check(live.hud._showing_modal=="","TAB returned to normal input before test shots"): return false
	tab_proved=true
	return true

func _leave_together() -> void:
	if exit_sent: return
	var mine := path_for(role+"-verified")
	if not FileAccess.file_exists(mine): mark(role+"-verified")
	if FileAccess.file_exists(path_for("host-verified")) and FileAccess.file_exists(path_for("guest-verified")):
		exit_sent=true
		# Actual menu shutdown closes ENet, stops active voices and drains the
		# audio thread. The Python parent requires a natural zero exit for both.
		app.call_deferred("request_quit")

func _process(dt: float) -> bool:
	if not prepared or failed: return false
	if done:
		_leave_together()
		return false
	elapsed+=dt
	if not is_instance_valid(live):
		var members: Dictionary=lan.lobby().get("players",{})
		if not ready_sent and members.get(seat,{}).get("connected",false): ready_sent=lan.set_ready(true)
		if seat==0 and not starting and members.get(0,{}).get("ready",false) and members.get(1,{}).get("ready",false): seed(prefix); starting=lan.request_start()
		return false
	if not lan.is_world_ready(0) or not lan.is_world_ready(1): return false
	_pick()
	if seat==0 and live.run.director.wave<=2: _skip_two(); return false
	if int(latest.get("wave",{}).get("wave",0))!=3 or latest.get("phase")!="wave": return false
	var builds: Dictionary=latest.get("builds",{})
	if builds.size()!=2: return false
	if not check(selections.size()==2 and builds[0].picks==2 and builds[1].picks==2 and not builds[0].relics.has("wake_bell") and builds[1].relics.has("wake_bell"),"two genuine picks per seat, only guest owns new behavior"): return false
	if not _check_inventory(): return false
	if seat==0: _host_stage()
	else: _guest_stage()
	return false
