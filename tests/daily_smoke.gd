extends Node
## Tests UTC and authoritative rules in separate host, guest and fresh returning Godot processes.

var role := ""
var port := 0
var changed_rules := false
var started := false
var local_vote := ""
var frozen: Dictionary = {}
var hosts_seen := 0
var happened_before := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	Lan.lobby_updated.connect(_lobby)
	Lan.match_started.connect(_match)
	Lan.seat_status_changed.connect(_seat)
	Lan.match_ended.connect(_result)
	_begin.call_deferred()


func _begin() -> void:
	if role == "host":
		check(Lan.start_host("День", "vulkan", "classic", 3, "127.0.0.1", port, "frostkeep") == OK, "normal Classic configured before challenge")
		check(Lan.set_ready(true), "host voted while normal rules shown")
		print("DAILY_HOST_OPEN")
	elif role == "first":
		check(Lan.configure_daily(true) == ERR_UNAUTHORIZED, "guest never controls the daily rules")
		check(Lan.join_host("127.0.0.1:%d" % port, "Ночь", "mortis") == OK, "normal guest join")
	else:
		check(Lan.can_reconnect(), "guest has a local authenticated ticket")
		check(Lan.reconnect_last() == OK, "fresh process reconnects without using its wall day")


func _lobby(board: Dictionary) -> void:
	if started or bool(board.running) or bool(board.finished):
		return
	if role == "host":
		if board.players[0].ready and board.players[1].get("ready", false):
			if not changed_rules:
				changed_rules = true
				_enable_and_check.call_deferred()
			elif board.daily:
				started = true
				_start.call_deferred()
	elif role == "first" and bool(board.players[1].get("connected", false)):
		var revision := "%s:%s" % [board.revision, board.challenge_day]
		if revision != local_vote and not bool(board.players[1].ready):
			local_vote = revision
			_ready_later.call_deferred(revision)


func _ready_later(revision: String) -> void:
	await get_tree().create_timer(.18).timeout
	if not started and local_vote == revision:
		check(Lan.set_ready(true), "guest consents to known current UTC rules")


func _enable_and_check() -> void:
	check(Lan.configure_daily(true) == OK, "enabled daily once")
	var board := Lan.lobby()
	var real_day := Time.get_date_string_from_system(true)
	check(board.daily and board.challenge_day == real_day, "host clock uses UTC, not its timezone")
	check(board.mode == "quick" and board.difficulty == 2 and board.arena_id == "citadel", "daily uses ordinary Quick15 Normal Citadel")
	check(not board.players[0].ready and not board.players[1].ready, "enabling daily resets both ready flags")
	check(Lan.configure("classic", 3) == ERR_UNAUTHORIZED and Lan.configure_arena("frostkeep") == ERR_UNAUTHORIZED,
		"challenge rules cannot be quietly changed")
	check(Lan.configure_daily(false) == OK, "normal rules can be restored")
	board = Lan.lobby()
	check(not board.daily and board.challenge_day.is_empty() and board.mode == "classic" and board.difficulty == 3 and board.arena_id == "frostkeep",
		"toggle-off restores previous normal mode, difficulty and arena")
	check(Lan.configure_daily(true) == OK and Lan.set_ready(true), "fresh daily ready on the current UTC date")
	var before := Lan.lobby()
	var tomorrow := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 86400)
	check(Lan.daily_setup(tomorrow).seed != Lan.daily_setup(real_day).seed, "another date gets a fresh seeded raid")
	check(Lan._refresh_daily_day(tomorrow), "simulated rollover while still in the lobby")
	check(Lan.lobby().revision > before.revision and not Lan.lobby().players[0].ready, "UTC rollover revokes consent to yesterday")
	check(Lan._refresh_daily_day(real_day), "restored actual UTC date after rollover simulation")
	check(Lan.set_ready(true), "host confirms actual current date")
	print("DAILY_ROLLOVER_BEFORE_MATCH")


func _start() -> void:
	check(Lan.request_start(), "started only when both accepted current daily rules")


func _match(config: Dictionary) -> void:
	started = true
	frozen = config
	var utc := Time.get_date_string_from_system(true)
	var expected := Lan.daily_setup(utc)
	check(config.challenge_day == utc and config.seed == expected.seed and config.seed > 0, "matches host's deterministic daily seed")
	check(config.mode == "quick" and config.difficulty == 2 and config.arena_id == expected.arena_id, "unchanged regular game rules")
	var receipt := {"phase": role, "day": config.challenge_day, "seed": config.seed, "arena": config.arena_id,
		"local_day": Time.get_date_string_from_system(), "utc": utc, "protocol": Lan.PROTOCOL, "match_id": config.match_id}
	print("DAILY_CONFIG " + JSON.stringify(receipt))
	check(Lan.submit_action("world_ready", {}), "world acknowledges the expected seeded stage")
	if role == "return":
		_returned.call_deferred()


func _returned() -> void:
	await get_tree().create_timer(.28).timeout
	check(Lan.world_pair_ready(), "fresh process reports its loaded world")
	print("DAILY_REJOIN_WORLD")


func _seat(seat: int, online: bool) -> void:
	if role != "host" or seat != 1:
		return
	if online:
		hosts_seen += 1
		if hosts_seen == 2:
			_finish.call_deferred()
	elif started and Lan.is_running():
		var next_day := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 86400)
		check(not Lan._refresh_daily_day(next_day), "an active paused match cannot roll over to tomorrow")
		check(Lan.lobby().challenge_day == frozen.challenge_day, "keeps the agreed date while guest is away")
		print("DAILY_FROZEN_AFTER_DROP")


func _finish() -> void:
	while not Lan.world_pair_ready():
		await get_tree().process_frame
	await get_tree().create_timer(.48).timeout
	check(Lan.publish_match_end({"outcome": "win", "mode": "quick", "completed_waves": 15}), "existing Quick result path")
	await get_tree().create_timer(0.7).timeout
	get_tree().quit()


func _result(result: Dictionary) -> void:
	check(result.challenge_day == frozen.challenge_day and result.arena_id == frozen.arena_id and result.match_id == frozen.match_id
		and result.mode == "quick", "standard result carries frozen daily context, not guest settings")
	print("DAILY_RESULT_PASS " + role)
	if role == "return":
		get_tree().quit()


func check(ok: bool, hint: String) -> void:
	if not ok:
		printerr("DAILY QA FAIL [", role, "]: ", hint)
		get_tree().quit(1)
