extends Node
## Only legal player/menu inputs. Two real peers plus a fresh guest process verify
## the selected physical map, breakable on both peers, and a persisted local setting.
const MAIN := preload("res://main.tscn")
var region := "sun_palace"
var region_title := "Дворец полудня"
var game: Node
var role := ""
var port := 0
var room_config: Dictionary = {}
var last: Dictionary = {}
var seen := {}
var connected_times := 0
var selected := false
var ready_sent := -1
var new_consent_after := 0
var ready_retry := 0
var selection_at := 0
var chosen_at := 0
var sequence := 0
var inputs := {"primary":0,"special":0,"q":0,"e":0,"ultimate":0,"dash":0,"jump":0,"pair":0}
var frost_sealed_at := -1
const FROST_WALK := [Vector2(0,-5.35),Vector2(-6.40,-2.85),Vector2(-6.40,2.85),Vector2(0,2.65)]
var frost_walk := false
var frost_waypoint := 0
var frost_attacker := "vulkan"
var frost_seen_shots := {}
var frost_face_impacts := 0
var frost_trace_due := 0
var frost_traces := 0
var cadence := 0.0
var ending := false
var _failed := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		_fail("role and UDP port required")
		return
	role=args[0]; port=int(args[1])
	if OS.get_environment("BB_QA_REGION")=="sky_terrace":
		region="sky_terrace"; region_title="Парящие сады"
	elif OS.get_environment("BB_QA_REGION")=="astral_borough":
		region="astral_borough"; region_title="Звёздный квартал"
	elif OS.get_environment("BB_QA_REGION")=="frostkeep":
		region="frostkeep"; region_title="Ледяная крепость"
		frost_walk=OS.get_environment("BB_FROST_WALK")=="1"
		var requested:=OS.get_environment("BB_FROST_ATTACKER")
		if requested in ["mortis","zevron","glups"]:frost_attacker=requested
	game=MAIN.instantiate(); add_child(game)
	Lan.match_started.connect(_started)
	Lan.snapshot_received.connect(func(frame: Dictionary) -> void: last=frame)
	Lan.seat_status_changed.connect(_seat)
	Lan.connection_status_changed.connect(func(status: String, detail: String) -> void:
		if status in ["error","unreachable","rejected"]: _fail(detail))
	Engine.time_scale=1.35
	if role=="home":
		if not _click("Создать сервер LAN"): return
		var choice:=_arena_picker()
		if choice==null:
			# The current setup screen uses saved rules openly in the lobby,
			# not a second map selector. Open the real room UI to verify them.
			var menu: Node=game.get("real_menu")
			var adapter:=menu.find_child("RoomAdapter",true,false) as OptionButton
			if adapter==null:
				_fail("could not find the room adapter in the restored setup");return
			for i in adapter.item_count:
				if str(adapter.get_item_metadata(i))=="127.0.0.1":
					adapter.select(i);adapter.item_selected.emit(i);break
			if not _click("Открыть комнату"):return
			for frame in 6:await get_tree().process_frame
			_open_room_rules()
			for frame in 3:await get_tree().process_frame
			choice=_arena_picker()
		if choice==null or choice.get_selected_metadata()!=region or choice.get_item_text(choice.selected)!=region_title:
			_fail("fresh host did not restore its last chosen arena in the visible selector")
			return
		mark("PREFERENCES")
		finish()
	elif role=="host":
		if Lan.start_host("Ведущий", "mortis" if region=="frostkeep" and frost_attacker=="vulkan" else "vulkan", "quick", 1, "127.0.0.1", port, "citadel")!=OK:
			_fail("dynamic private room did not open");return
		mark("OPEN")
	elif role=="guest":
		if Lan.join_host("127.0.0.1:%d"%port,"Напарник",frost_attacker if region=="frostkeep" else "mortis")!=OK:
			_fail("could not join the room")
	elif role in ["return","ice-return"]:
		if not Lan.can_reconnect() or not _click("Переподключиться"):
			_fail("fresh guest could not return to its existing place")
	else: _fail("unknown role")

func _button(title: String) -> Button:
	var menu: Node=game.get("real_menu")
	for node in menu.find_children("*","Button",true,false):
		if node is Button and node.is_visible_in_tree() and node.text==title:
			return node
	return null

func _click(title: String) -> bool:
	var b:=_button(title)
	if b==null or b.disabled:
		_fail("missing available player button: "+title); return false
	b.pressed.emit(); return true

func _arena_picker() -> OptionButton:
	var menu: Node=game.get("real_menu")
	for item in menu.find_children("*","OptionButton",true,false):
		var picker:=item as OptionButton
		if not picker.is_visible_in_tree():continue
		for i in picker.item_count:
			if picker.get_item_metadata(i)==region and picker.get_item_text(i)==region_title:
				return picker
	return null

func _open_room_rules() -> void:
	var menu: Node=game.get("real_menu")
	var panel:=menu.find_child("RoomRules",true,false) as Control
	var choose:=menu.find_child("RoomRulesToggle",true,false) as Button
	if is_instance_valid(panel) and not panel.is_visible_in_tree() and is_instance_valid(choose) and choose.is_visible_in_tree() and not choose.disabled:
		choose.grab_focus()
		choose.pressed.emit()

func _close_room_rules() -> void:
	var menu: Node=game.get("real_menu")
	var panel:=menu.find_child("RoomRules",true,false) as Control
	var choose:=menu.find_child("RoomRulesToggle",true,false) as Button
	if is_instance_valid(panel) and panel.is_visible_in_tree() and is_instance_valid(choose) and choose.is_visible_in_tree() and not choose.disabled:
		choose.grab_focus()
		choose.pressed.emit()

func _seat(i: int, online: bool) -> void:
	if role!="host" or i!=1:return
	if online:
		connected_times+=1
		return
	if region=="frostkeep":
		if connected_times==1 and not room_config.is_empty(): mark("FROST_GAP_INTACT")
		elif connected_times==2 and seen.has("CLEAR"): mark("GAP")
		elif connected_times==3 and seen.has("CLEAR"): mark("HOST_DONE");finish()
		return
	if connected_times==1 and not room_config.is_empty(): mark("GAP")
	elif connected_times==2 and seen.has("CLEAR"):
		mark("HOST_DONE"); finish()

func _started(config: Dictionary) -> void:
	var m: Variant=game.get_node_or_null("LanMatch")
	if not room_config.is_empty() or config.get("arena_id")!=region or not is_instance_valid(m) or not is_instance_valid(m.hud):
		_fail("normal game root did not mount the agreed new arena and HUD");return
	var landmark := "IslandHorizon/Island0" if region=="sky_terrace" else "PalaceHorizon/AudienceHall0"
	if region=="astral_borough": landmark="DistrictSkyline/ClockNorth"
	elif region=="frostkeep": landmark="Breakables/Prop15/WestMoraine"
	if m._arena.scene_file_path!="res://arena/%s.tscn"%region or m._arena.arena_id()!=region or not m._arena.has_node(landmark):
		_fail("the selected arena fell back to the default scene");return
	if region=="frostkeep" and role=="host":m.combat.connect(&"combat_event",_frost_action_receipt)
	room_config=config.duplicate(true); mark("MATCH",str(config.match_id))

func _process(delta: float) -> void:
	if _failed or ending or role=="home":return
	if room_config.is_empty():
		_lobby();return
	if region=="frostkeep" and role in ["host","ice-return"]:
		_frost_trace()
	if last.is_empty() or not Lan.world_pair_ready() or str(last.get("phase"))!="wave":return
	var m: Variant=game.get_node_or_null("LanMatch")
	if not is_instance_valid(m):return
	var state: Dictionary=last.get("arena",{})
	if state.get("arena_id")!=region:return
	var hero: Dictionary=(last.get("players",{}) as Dictionary).get(Lan.local_seat(),{})
	if hero.is_empty():return
	var map3d: Node3D=m._arena
	var prop_id: int=15 if region=="frostkeep" else 1
	var prop:=map3d.get_node("Breakables/Prop%d"%prop_id) as Node3D
	if not (last.get("enemies",[]) as Array).is_empty():mark("LIVE",str(last.wave.run_id))
	if region=="astral_borough" and not seen.has("SEALED") and role in ["host","guest"]:
		var gate:Node3D=map3d.get_node("CoveredMarket/Ward1")
		if not bool(gate.get("opened")) and not map3d.call("is_clear_ground",gate.global_position):
			mark("SEALED")
	if region=="frostkeep" and not seen.has("SEALED") and role in ["host","guest","ice-return"]:
		if not bool(prop.get("broken")) and _frost_local_geometry(map3d,prop,false):
			frost_sealed_at=Time.get_ticks_msec();mark("SEALED")
	# For Frostkeep specifically the returned guest, not the authority process,
	# makes the physical opening using ordinary move/ability packets.
	var drives: bool=role=="ice-return" if region=="frostkeep" else role=="host"
	if region=="frostkeep" and frost_walk and role in ["host","ice-return"]:
		_frost_observe_walk(prop,bool(prop.get("broken")))
	if region=="frostkeep" and drives and (frost_sealed_at<0 or Time.get_ticks_msec()-frost_sealed_at<950):return
	if drives and not (state.get("broken_props",[]) as Array).has(prop_id):
		cadence+=delta
		if cadence>=.09:
			cadence=0.0
			var position: Vector3=hero.pos
			var aim:=prop.global_position-position
			aim.y=0
			var movement:=Vector2(aim.x,aim.z).normalized() if aim.length()>2.35 else Vector2.ZERO
			var frost:=region=="frostkeep"
			var frost_strike:=false
			if frost:
				sequence=maxi(sequence,int(hero.get("input_seq",-1)))
				var spot:=Vector2(0,-2.65)
				var staging:=false
				if frost_walk:
					spot=FROST_WALK[mini(frost_waypoint,FROST_WALK.size()-1)]
					staging=frost_waypoint<FROST_WALK.size()-1
				var target:=prop.to_global(Vector3(spot.x,0,spot.y))-position
				target.y=0.0
				movement=Vector2(target.x,target.z).normalized() if target.length()>.45 else Vector2.ZERO
				if staging and target.length()<.82: frost_waypoint+=1
				frost_strike=not staging and target.length()<.85
				if frost_strike:
					mark("FROST_AIM")
					if sequence%3==1: inputs.primary=int(inputs.primary)+1
			var far_end := region=="astral_borough" and OS.get_environment("BB_QA_SHUTTER")=="1"
			if far_end:
				var door:Node3D=map3d.get_node("CoveredMarket/Ward1")
				var approach:=door.global_position-door.global_basis.z*3.1-position
				approach.y=0
				movement=Vector2(approach.x,approach.z).normalized() if approach.length()>.45 else Vector2.ZERO
				aim=door.global_position-position;aim.y=0
				# Never attack from the lamp end, never use an area spell to clip it.
				if approach.length()<.8 and position.distance_to(prop.global_position)>6.25:
					mark("SHUTTER_AIM")
					if sequence%3==1: inputs.primary=int(inputs.primary)+1
			sequence+=1
			if not frost and not far_end and aim.length()<5.7:
				for k: String in ["primary","special","e"]:
					if sequence%int({"primary":3,"special":9,"e":19}[k])==1:
						inputs[k]=int(inputs[k])+1
			var packet:={"seq":sequence,"move":movement,"yaw":atan2(aim.x,aim.z),"pitch":0.0,"held":2 if frost_strike or (not frost and not far_end and aim.length()<5.7) else 0}
			packet.merge(inputs);Lan.submit_input(packet)
	# Confirm both the authoritative broken ID and the *local* disabled collision.
	# The check waits one physics step rather than trusting a wire flag alone.
	if (state.get("broken_props",[]) as Array).has(prop_id) and prop.get("broken") and map3d.call("is_clear_ground",prop.global_position):
		if drives and int(inputs.primary)==0:
			_fail("no actual player cast before cover opening");return
		if region=="sky_terrace" and not (map3d.get_node("SpringFalls/OpenedSpring1") as MeshInstance3D).visible:
			_fail("first sluice broke but this peer did not restore the waterfall");return
		if region=="astral_borough":
			var gate:Node3D=map3d.get_node("CoveredMarket/Ward1")
			if not bool(gate.get("opened")) or not map3d.call("is_clear_ground",gate.global_position): return
		if region=="frostkeep" and not _frost_local_geometry(map3d,prop,true):return
		mark("CLEAR",str(last.wave.run_id))
		if role=="ice-return" and frost_walk and not seen.has("FROST_WALKED_THROUGH"):
			cadence+=delta
			if cadence>=.075:
				cadence=0.0
				var across:=prop.to_global(Vector3(0,0,-3.1))-Vector3(hero.pos);across.y=0.0
				var intent:=Vector2(across.x,across.z).normalized() if across.length()>.30 else Vector2.ZERO
				sequence=maxi(sequence,int(hero.get("input_seq",-1)))+1
				var walk_packet:={"seq":sequence,"move":intent,"yaw":atan2(across.x,across.z),"pitch":0.0,"held":0}
				walk_packet.merge(inputs);Lan.submit_input(walk_packet)
		if role=="return" and seen.has("LIVE"):
			if chosen_at==0: chosen_at=Time.get_ticks_msec()
			elif Time.get_ticks_msec()-chosen_at>=600:
				mark("RESUMED",str(last.wave.run_id));finish()

func _frost_observe_walk(prop:Node3D,opened:bool)->void:
	var remote:Dictionary=(last.get("players",{}) as Dictionary).get(1,{})
	if remote.is_empty():return
	var p:=prop.to_local(Vector3(remote.pos))
	if not opened:
		if p.x< -5.21 and absf(p.z)<1.5:mark("FROST_WEST_TRACE")
		if seen.has("FROST_WEST_TRACE") and p.z>1.85:mark("FROST_WALKED_AROUND")
	elif seen.has("FROST_WALKED_AROUND"):
		if absf(p.x)<1.24 and absf(p.z)<1.25:mark("FROST_CENTER_TRACE")
		if seen.has("FROST_CENTER_TRACE") and p.z < -2.05 and absf(p.x)<1.24:mark("FROST_WALKED_THROUGH")

func _frost_action_receipt(event:Dictionary) -> void:
	# Observes native authoritative outputs, never submits a result or damage.
	if int(event.get("seat",-1))!=1 or connected_times<2:return
	var m:Variant=game.get_node_or_null("LanMatch")
	if not is_instance_valid(m):return
	var cut:Node3D=m._arena.get_node("Breakables/Prop15")
	var kind:=str(event.get("kind",""))
	var at:Vector3=event.get("position",Vector3.INF)
	if not at.is_finite():return
	if kind=="projectile_end":
		var id:=int(event.get("projectile",-1))
		if not frost_seen_shots.has(id):return
		frost_seen_shots.erase(id)
		var hit:=cut.to_local(at)
		if absf(hit.x)>1.87 or absf(hit.z)>.66 or hit.y<.15 or hit.y>2.91:return
		frost_face_impacts+=1
		mark("FROST_FACE_IMPACT",frost_attacker+" "+str(hit))
		if frost_face_impacts>=5 and OS.get_environment("BB_FROST_EXPECT_SOLID")=="1" and not bool(cut.get("broken")) and is_equal_approx(float(cut.get("hp")),float(cut.get("max_hp"))):
			mark("FROST_BOLTS_RETAINED",frost_attacker)
		return
	if kind not in ["projectile","slash"]:return
	var style:=str(event.get("style",""))
	if frost_attacker=="vulkan" and kind!="slash":return
	if frost_attacker!="vulkan" and (kind!="projectile" or style!=str({"mortis":"bolt","zevron":"shock_bolt","glups":"acid_spit"}.get(frost_attacker,""))):return
	var towards:=cut.global_position-at;towards.y=0.0
	var heading:Vector3=event.get("direction",Vector3.ZERO)
	heading.y=0.0
	var cosine:=heading.normalized().dot(towards.normalized())
	if cosine<.93:return
	if kind=="projectile":frost_seen_shots[int(event.get("projectile",-1))]=true
	mark("FROST_CAST",frost_attacker+" "+kind+":"+style+" aim_cos="+str(cosine))

func _frost_trace() -> void:
	var now:=Time.get_ticks_msec()
	if frost_traces>=16 or now<frost_trace_due:return
	var m: Node=game.get_node_or_null("LanMatch")
	if not is_instance_valid(m) or last.is_empty():return
	var p:Dictionary=(last.get("players",{}) as Dictionary).get(1,{})
	var cut:Node3D
	var arena:Variant=m.get("_arena")
	if is_instance_valid(arena):cut=arena.get_node_or_null("Breakables/Prop15")
	if p.is_empty() or not is_instance_valid(cut):return
	var at:Vector3=p.get("pos",Vector3.ZERO)
	var target:=cut.to_global(Vector3(0,0,2.65 if frost_walk else -2.65))
	print("FROST TRACE ",role," pair=",Lan.world_pair_ready()," phase=",last.get("phase")," hero=",p.get("boss")," pos=",at," approach_error=",Vector2(at.x-target.x,at.z-target.z).length()," down=",p.get("down")," hp=",p.get("hp")," pose=",p.get("pose")," sent=",sequence," accepted=",p.get("input_seq")," casts=",inputs.primary," real_cover_hp=",cut.get("hp")," broken=",cut.get("broken"))
	frost_traces+=1;frost_trace_due=now+(950 if frost_traces<8 else 4500)

func _frost_local_geometry(map3d: Node3D, prop: Node3D, opened: bool) -> bool:
	# Consult this peer's 3D space, not just the snapshot bit or scene visibility.
	for x: float in [0.0,-3.22,2.77,-6.20,5.75]:
		var a:=prop.to_global(Vector3(x,1.30,-3.10))
		var b:=prop.to_global(Vector3(x,1.30,3.10))
		var ray:=PhysicsRayQueryParameters3D.create(a,b,1)
		var actual: bool=not map3d.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		var want: bool=not opened if x==0.0 else (x==-3.22 or x==2.77)
		if actual!=want:return false
	return bool(prop.get_node("StandingIce").get("visible"))==(not opened) and bool(prop.get_node("BrokenIce").get("visible"))==opened

func _lobby() -> void:
	if role not in ["host","guest"]: return
	var lobby:=Lan.lobby();var players: Dictionary=lobby.get("players",{})
	if not bool(players.get(1,{}).get("connected",false)):return
	var active:=str(lobby.get("arena_id",""))
	var picker:=_arena_picker()
	if not seen.has("CONSENT") and picker==null:
		_open_room_rules()
		return
	var revision:=int(lobby.get("revision",-1))
	var me: Dictionary=players.get(Lan.local_seat(),{})
	if active==region and not seen.has("CONSENT"):
		if picker.get_selected_metadata()!=region or (role=="guest" and not picker.disabled):return
		if bool(me.get("ready",false)):
			_fail("changing an arena silently retained the old Ready consent");return
		mark("CONSENT")
		_close_room_rules()
		new_consent_after = Time.get_ticks_msec()+250
	var now := Time.get_ticks_msec()
	if not bool(me.get("ready",false)) and now>=new_consent_after and (ready_sent!=revision or now>=ready_retry):
		var ready:=_button("Я готов")
		if ready!=null and not ready.disabled:
			ready_sent=revision; ready_retry=now+900; ready.pressed.emit()
	if role=="host" and bool(players.get(0,{}).get("ready",false)) and bool(players.get(1,{}).get("ready",false)):
		if active=="citadel" and not selected and is_instance_valid(picker):
			for i in picker.item_count:
				if picker.get_item_metadata(i)==region:
					selected=true;picker.select(i);picker.item_selected.emit(i);return
		elif active==region and seen.has("CONSENT"):
			# Give the guest time to display the acceptance before entering the game.
			if selection_at==0:selection_at=Time.get_ticks_msec()
			if Time.get_ticks_msec()-selection_at>170:
				var start:=_button("Начать забег")
				if start!=null and not start.disabled:start.pressed.emit()

func mark(key: String, value: String="") -> void:
	if seen.has(key):return
	seen[key]=true;print("PALACE ",key," ",value)

func finish() -> void:
	if ending:return
	ending=true
	await get_tree().create_timer(.75,true,false,true).timeout
	game.call("request_quit")

func _fail(why: String) -> void:
	if _failed:return
	_failed=true;push_error("PALACE ENTRY FAILURE: "+why);get_tree().quit(1)
