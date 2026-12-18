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
		if choice==null or choice.get_selected_metadata()!=region or choice.get_item_text(choice.selected)!=region_title:
			_fail("fresh host did not restore its last chosen arena in the visible selector")
			return
		mark("PREFERENCES")
		finish()
	elif role=="host":
		if Lan.start_host("Ведущий", "vulkan", "quick", 1, "127.0.0.1", port, "citadel")!=OK:
			_fail("dynamic private room did not open");return
		mark("OPEN")
	elif role=="guest":
		if Lan.join_host("127.0.0.1:%d"%port,"Напарник","mortis")!=OK:
			_fail("could not join the room")
	elif role=="return":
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

func _seat(i: int, online: bool) -> void:
	if role!="host" or i!=1:return
	if online: connected_times+=1
	elif connected_times==1 and not room_config.is_empty(): mark("GAP")
	elif connected_times==2 and seen.has("CLEAR"):
		mark("HOST_DONE"); finish()

func _started(config: Dictionary) -> void:
	var m: Variant=game.get_node_or_null("LanMatch")
	if not room_config.is_empty() or config.get("arena_id")!=region or not is_instance_valid(m) or not is_instance_valid(m.hud):
		_fail("normal game root did not mount the agreed new arena and HUD");return
	var landmark := "IslandHorizon/Island0" if region=="sky_terrace" else "PalaceHorizon/AudienceHall0"
	if region=="astral_borough": landmark="DistrictSkyline/ClockNorth"
	if m._arena.scene_file_path!="res://arena/%s.tscn"%region or m._arena.arena_id()!=region or not m._arena.has_node(landmark):
		_fail("the selected arena fell back to the default scene");return
	room_config=config.duplicate(true); mark("MATCH",str(config.match_id))

func _process(delta: float) -> void:
	if _failed or ending or role=="home":return
	if room_config.is_empty():
		_lobby();return
	if last.is_empty() or not Lan.world_pair_ready() or str(last.get("phase"))!="wave":return
	var m: Variant=game.get_node_or_null("LanMatch")
	if not is_instance_valid(m):return
	var state: Dictionary=last.get("arena",{})
	if state.get("arena_id")!=region:return
	var hero: Dictionary=(last.get("players",{}) as Dictionary).get(Lan.local_seat(),{})
	if hero.is_empty():return
	var map3d: Node3D=m._arena
	var prop:=map3d.get_node("Breakables/Prop1") as Node3D
	if not (last.get("enemies",[]) as Array).is_empty():mark("LIVE",str(last.wave.run_id))
	if region=="astral_borough" and not seen.has("SEALED") and role in ["host","guest"]:
		var gate:Node3D=map3d.get_node("CoveredMarket/Ward1")
		if not bool(gate.get("opened")) and not map3d.call("is_clear_ground",gate.global_position):
			mark("SEALED")
	if role=="host" and not (state.get("broken_props",[]) as Array).has(1):
		cadence+=delta
		if cadence>=.09:
			cadence=0.0
			var position: Vector3=hero.pos
			var aim:=prop.global_position-position
			aim.y=0
			var movement:=Vector2(aim.x,aim.z).normalized() if aim.length()>2.35 else Vector2.ZERO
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
			if not far_end and aim.length()<5.7:
				for k: String in ["primary","special","e"]:
					if sequence%int({"primary":3,"special":9,"e":19}[k])==1:
						inputs[k]=int(inputs[k])+1
			var packet:={"seq":sequence,"move":movement,"yaw":atan2(aim.x,aim.z),"pitch":0.0,"held":2 if not far_end and aim.length()<5.7 else 0}
			packet.merge(inputs);Lan.submit_input(packet)
	# Confirm both the authoritative broken ID and the *local* disabled collision.
	# The check waits one physics step rather than trusting a wire flag alone.
	if (state.get("broken_props",[]) as Array).has(1) and prop.get("broken") and map3d.call("is_clear_ground",prop.global_position):
		if role=="host" and int(inputs.primary)==0:
			_fail("no actual player cast before cover opening");return
		if region=="sky_terrace" and not (map3d.get_node("SpringFalls/OpenedSpring1") as MeshInstance3D).visible:
			_fail("first sluice broke but this peer did not restore the waterfall");return
		if region=="astral_borough":
			var gate:Node3D=map3d.get_node("CoveredMarket/Ward1")
			if not bool(gate.get("opened")) or not map3d.call("is_clear_ground",gate.global_position): return
		mark("CLEAR",str(last.wave.run_id))
		if role=="return" and seen.has("LIVE"):
			if chosen_at==0: chosen_at=Time.get_ticks_msec()
			elif Time.get_ticks_msec()-chosen_at>=600:
				mark("RESUMED",str(last.wave.run_id));finish()

func _lobby() -> void:
	if role not in ["host","guest"]: return
	var lobby:=Lan.lobby();var players: Dictionary=lobby.get("players",{})
	if not bool(players.get(1,{}).get("connected",false)):return
	var picker:=_arena_picker()
	if picker==null:return
	var active:=str(lobby.get("arena_id",""))
	var revision:=int(lobby.get("revision",-1))
	var me: Dictionary=players.get(Lan.local_seat(),{})
	if active==region:
		if picker.get_selected_metadata()!=region or (role=="guest" and not picker.disabled):return
		if not seen.has("CONSENT"):
			if bool(me.get("ready",false)):
				_fail("changing an arena silently retained the old Ready consent");return
			mark("CONSENT")
			new_consent_after = Time.get_ticks_msec()+250
	var now := Time.get_ticks_msec()
	if not bool(me.get("ready",false)) and now>=new_consent_after and (ready_sent!=revision or now>=ready_retry):
		var ready:=_button("Я готов")
		if ready!=null and not ready.disabled:
			ready_sent=revision; ready_retry=now+900; ready.pressed.emit()
	if role=="host" and bool(players.get(0,{}).get("ready",false)) and bool(players.get(1,{}).get("ready",false)):
		if active=="citadel" and not selected:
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
