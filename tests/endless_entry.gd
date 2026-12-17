extends Node
## Ordinary game entry + real ENet; host chooses Endless, then the pair lets real opponents finish it.
## A disposable profile seeds the prior victory required to expose Endless; current fights are not seeded.
const Game := preload("res://main.tscn")
const Profile := preload("res://scripts/progression/profile_store.gd")
const SLOTS := ["primary","special","q","e","ultimate","dash","jump","pair"]
var host: bool
var port: int
var game: Node
var lobby_ready := false
var started := false
var sent_tick := 0
var last_frame: Dictionary = {}
var began: int
var _timer := 0.0
var _last_clock := 0.0
var _one_down := false
var _saw_enemies := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("args")
		return
	host = args[0] == "leader"
	port = int(args[1])
	began = Time.get_ticks_msec()
	if host:
		var profile := Profile.new()
		profile.load_from_disk()
		var previous := profile.award_run({
			"run_id":"qa-prior-quick-win-00001", "boss":"vulkan", "mode":"quick",
			"waves_cleared":15, "difficulty":1, "outcome":"win",
		})
		if not bool(previous.get("ok", false)):
			_fail("failed to seed disposable prior Quick win")
			return
	game = Game.instantiate()
	add_child(game)
	Lan.match_started.connect(_match)
	Lan.snapshot_received.connect(_frame)
	Lan.match_ended.connect(_ended)
	Engine.time_scale = 1.9
	if host:
		if not _check(Lan.start_host("Тестовый вулкан","vulkan","endless",4,"127.0.0.1",port) == OK,"normal host creates already unlocked endless"):
			return
		print("ENDLESS OPEN")
	else:
		if not _check(Lan.join_host("127.0.0.1:%d"%port,"Тестовый мортис","mortis")==OK,"normal guest joins correct endpoint"):
			return

func _match(config: Dictionary) -> void:
	if not _check(config.get("mode","")=="endless","same endless mode on both seats"):
		return
	print("ENDLESS MATCH ",Lan.local_seat())

func _process(delta: float) -> void:
	if Time.get_ticks_msec()-began>136000:
		_fail("a legitimate team defeat did not happen in the test budget")
		return
	var players: Dictionary=Lan.lobby().get("players",{})
	if not lobby_ready and bool((players.get(Lan.local_seat(),{}) as Dictionary).get("connected",false)):
		lobby_ready=Lan.set_ready(true)
	if host and not started and bool((players.get(0,{}) as Dictionary).get("ready",false)) and bool((players.get(1,{}) as Dictionary).get("ready",false)):
		started=Lan.request_start()
	if _one_down or host or last_frame.get("phase","")!="endless":
		return
	_timer+=delta
	if _timer<0.11:
		return
	_timer=0.0
	# Let the host be pressured first. The guest circles instead of attacking, then stops when the first boss falls.
	var seat: Dictionary=(last_frame.get("players",{}) as Dictionary).get(1,{})
	var point: Vector3=seat.get("pos",Vector3.ZERO)
	var t:=_last_clock*0.65
	var dest:=Vector2(cos(t)*11.0,sin(t)*11.0)
	var n: Vector2=(dest-Vector2(point.x,point.z)).limit_length(1.0)
	sent_tick+=1
	var packet:={"seq":sent_tick,"held":0,"move":n,"yaw":atan2(n.x,n.y),"pitch":0.2}
	for slot: String in SLOTS:
		packet[slot]=0
	Lan.submit_input(packet)

func _frame(state: Dictionary) -> void:
	last_frame=state
	var chart: Dictionary=state.get("waves",{})
	_last_clock=float(chart.get("active_elapsed",0.0))
	var actors: Array=state.get("enemies",[])
	if not actors.is_empty() and not _saw_enemies:
		_saw_enemies=true
		if not _check(bool(state.get("world_pair_ready",true)) and String(state.get("phase",""))=="endless","actual enemies appear only in active real Endless"):
			return
		print("ENDLESS LIVE")
	var pair: Dictionary=state.get("players",{})
	if pair.size()==2:
		var a:=bool((pair.get(0,{}) as Dictionary).get("down",false))
		var b:=bool((pair.get(1,{}) as Dictionary).get("down",false))
		if a!=b and not _one_down:
			_one_down=true
			if not _check(Lan.is_running(),"one down does not finish the run"):
				return
			print("ENDLESS ONE STILL STANDING")

func _ended(result: Dictionary) -> void:
	if not _check(_saw_enemies and _one_down and not bool(result.get("victory",true)) and result.get("mode","")=="endless","only the actual double fall finishes the run"):
		return
	if host:
		var match_node: Variant=game.get_node("LanMatch")
		var combat_state: Dictionary=match_node.combat.snapshot()
		var pair: Dictionary=combat_state.get("players",{})
		if not _check(bool(pair[0]["down"]) and bool(pair[1]["down"]),"host live combat confirms both fell"):
			return
	print("ENDLESS DEFEAT ",String(result.get("run_id","")), " ticks=",int(_last_clock))
	get_tree().create_timer(1.0,true,false,true).timeout.connect(func():game.call("request_quit"))

func _check(yes:bool,why:String)->bool:
	if not yes:
		_fail(why)
	return yes

func _fail(why:String)->void:
	push_error("ENDLESS TEST FAIL: "+why)
	get_tree().quit(1)
