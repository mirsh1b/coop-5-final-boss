extends Node
## Real main scene and ENet. The fixture accelerates the host wave clock and pays out after
## regular enemy lifecycle events. This is not a measured playthrough or an extra game mode.

const Profile = preload("res://scripts/progression/profile_store.gd")
var game: Node
var role: String
var port: int
var started: bool = false
var voted_ready: bool = false
var host_clock: int = 0
var setup_at: int
var first_result: String = ""
var selections: Dictionary = {}
var seen_forms: Dictionary = {}
var digest: Dictionary = {}
var latest: Dictionary = {}
var confirmed_native: Dictionary = {}
var slot_change: Dictionary = {}
var mutation_readable: bool = false

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not _check(args.size() == 2, "pass role and port"):
		return
	role = args[0]
	port = int(args[1])
	var main_scene := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	if not _check(main_scene != null, "normal project entry exists"):
		return
	game = main_scene.instantiate()
	add_child(game)
	Lan.match_started.connect(_match_started)
	Lan.offer_received.connect(_offer)
	Lan.snapshot_received.connect(func(frame: Dictionary) -> void: latest = frame)
	Lan.match_ended.connect(_match_ended)
	setup_at = Time.get_ticks_msec()
	if role == "host":
		_check(Lan.start_host("Ведущий теста", "vulkan", "quick", 2, "127.0.0.1", port) == OK, "ENet host bound")
		print("PROFILE OPEN")
	elif role == "guest":
		_check(Lan.join_host("127.0.0.1:%d" % port, "Напарник теста", "mortis") == OK, "ENet guest connection started")
	else:
		_check(Lan.can_reconnect() and Lan.reconnect_last() == OK, "new process can rejoin the just-finished run")

func _match_started(_config: Dictionary) -> void:
	_check(Lan.local_seat() == (0 if role == "host" else 1), "exact authority seat")
	_check(is_instance_valid(game.get_node_or_null("LanMatch")), "entry mounted the production GameMatch")
	started = true
	print("PROFILE JOINED SEAT ", Lan.local_seat())

func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - setup_at > 120000:
		_check(false, "fixture deadline")
		return
	if not started:
		if role == "return":
			return
		var local: Dictionary = (Lan.lobby().get("players", {}) as Dictionary).get(Lan.local_seat(), {})
		if not voted_ready and bool(local.get("connected", false)):
			voted_ready = Lan.set_ready(true)
		if role == "host" and voted_ready:
			var people: Dictionary = Lan.lobby().get("players", {})
			if bool(people.get(0, {}).get("ready", false)) and bool(people.get(1, {}).get("ready", false)):
				_check(Lan.request_start(), "actual two-ready-seat lobby gate")
		return
	if first_result.is_empty() and role != "return":
		_check_presentation()
	if not first_result.is_empty() or role != "host":
		return
	var match_node: Variant = game.get_node_or_null("LanMatch")
	if not is_instance_valid(match_node) or match_node.run == null or not Lan.seat_connected(1):
		return
	var run: Variant = match_node.run
	var wave: int = int(run.director.completed_waves)
	if wave in [5, 8, 12] and not seen_forms.has(wave):
		for i: int in [0, 1]:
			var actor: Dictionary = match_node.combat.boss_stats(i)
			_check(bool(actor.awakened) and int(actor.evolution) == (0 if wave == 5 else (1 if wave == 8 else 2)), "actual combat form at round %d for seat %d" % [wave, i])
		seen_forms[wave] = true
		print("PROFILE FORMS WAVE ", wave)
	# Keep network and regular ready logic real. Only shorten periods otherwise spent
	# waiting on combat/empty intermissions; normal reward logic still generates the receipt.
	if run.director.phase in ["wave", "endless"]:
		for _i: int in range(17):
			if run.director.phase != "wave":
				break
			for actor: Variant in match_node.opponents.values():
				if is_instance_valid(actor) and not bool(actor.get("twin_down")) and bool(actor.call("is_alive")):
					actor.call("receive_hit", 99999.0, actor.global_position, 0.0, host_clock % 2, "acid")
					host_clock += 1
			run.advance(.25, match_node.opponents.size(), true)
	elif run.director.phase == "break":
		var ready: Dictionary = run.snapshot().get("private_pick_complete", {})
		if bool(ready.get(0, false)) and bool(ready.get(1, false)):
			for _i: int in range(18):
				if run.director.phase != "break":
					break
				run.advance(.25, match_node.opponents.size(), true)

func _offer(data: Dictionary) -> void:
	var choices: Array = data.get("cards", [])
	if choices.size() != 3 or role == "return":
		return
	var wave: int = int(data.get("wave", 0))
	if selections.has(wave):
		return
	var selected: Dictionary = choices[0]
	if wave < 4:
		# Keep a fresh mutation slot for the deterministic fourth-break presentation check.
		# A valid randomly offered early mutation is not a gameplay failure.
		for offered: Dictionary in choices:
			if (offered.get("ability_change", {}) as Dictionary).is_empty():
				selected = offered
				break
	var card: String = str(selected.get("id", ""))
	if wave == 4:
		slot_change = selected.get("ability_change", {})
		_check(not slot_change.is_empty() and slot_change.get("to") != slot_change.get("from"), "fourth private choice changes a real button")
	_check(Lan.submit_upgrade(str(data.get("offer_id", "")), card), "authenticated personal choice at wave %d for %s" % [wave, role])
	selections[wave] = card

func _check_presentation() -> void:
	if latest.is_empty() or not is_instance_valid(game.get_node_or_null("LanMatch")):
		return
	var match_node: Variant = game.get_node("LanMatch")
	var hud: Variant = match_node.hud
	if not is_instance_valid(hud):
		return
	var frame: Dictionary = latest.get("wave", {})
	var wave: int = int(frame.get("completed_waves", 0))
	var target: int = 12 if wave >= 12 else (8 if wave >= 8 else (5 if wave >= 5 else 0))
	var tier: int = 2 if target == 12 else (1 if target == 8 else 0)
	var suffix: String = "_apex" if tier == 2 else ("_evo" if tier == 1 else "")
	var seats: Dictionary = latest.get("players", {})
	var map: Dictionary = latest.get("builds", {})
	if target > 0 and not confirmed_native.has(target) and seats.size() == 2:
		var synchronized: bool = true
		for seat: int in [0, 1]:
			var v: Dictionary = seats.get(seat, {})
			var p: Dictionary = match_node.combat.players.get(seat, {})
			var h: String = str(v.get("boss", ""))
			var expected: String = "res://assets/actors/%s%s.glb" % [h, suffix]
			var avatar: Variant = p.get("rig")
			if not bool(v.get("awakened", false)) or int(v.get("evolution", -1)) != tier or not is_instance_valid(avatar) or not is_instance_valid(avatar.anim):
				synchronized = false
				continue
			if avatar.skin.get_child(0).scene_file_path != expected:
				synchronized = false
				continue
			var frame_presentation: Dictionary = hud._hero_widgets[seat]
			var texture: Variant = frame_presentation.get("portrait").get("_texture") if is_instance_valid(frame_presentation.get("portrait")) else null
			if not texture is Texture2D or texture.get_width() != 320 or texture.get_height() != 320:
				synchronized = false
		if synchronized:
			confirmed_native[target] = true
			print("PROFILE VIEW ", role, " ", target, " ", suffix if not suffix.is_empty() else "awakened")
	if mutation_readable or slot_change.is_empty() or map.is_empty():
		return
	var local: Dictionary = map.get(Lan.local_seat(), {})
	var changed: String = str(slot_change.get("slot", ""))
	var found: Dictionary = local.get("variants", {})
	if str(found.get(changed, "")) == str(slot_change.get("id", "")):
		var displayed: Variant = hud._skills.get(changed, {}).get("name")
		if is_instance_valid(displayed) and String(displayed.text) == str(slot_change.get("to", "")):
			mutation_readable = true
			print("PROFILE MUTATION HUD ", role)

func _match_ended(receipt: Dictionary) -> void:
	if not _check(first_result.is_empty(), "transport exposes exactly one result in each live process"):
		return
	first_result = str(receipt.get("run_id", ""))
	digest = receipt.duplicate(true)
	call_deferred("_verify_profiles")

func _verify_profiles() -> void:
	var own_hero: String = "vulkan" if role == "host" else "mortis"
	var other: String = "mortis" if role == "host" else "vulkan"
	var profile: Profile = Profile.new()
	var from_disk: Dictionary = profile.load_from_disk()
	_check(digest.get("victory", false) and int(digest.get("completed_waves", -1)) == 15, "genuine terminal Quick victory received from host simulation")
	_check(str(digest.get("mode")) == "quick" and int(digest.get("difficulty", 0)) == 2, "correct run category and difficulty")
	_check(not first_result.is_empty() and from_disk.wins == 1 and from_disk.total_runs == 1 and from_disk.crystals == 39, "exactly one real receipt/career credit from game_root")
	_check(from_disk.mastery.get(own_hero, {}).get("xp", 0) == 590 and from_disk.mastery.get(other, {}).get("xp", -1) == 0, "only this seat's hero receives mastery")
	_check(from_disk.nightmare_unlocked, "actual first win opens Nightmare")
	var badges: Dictionary = {}
	var rows: Dictionary = {}
	for badge: Dictionary in from_disk.career.achievements:
		badges[str(badge.id)] = badge
	for row: Dictionary in from_disk.career.records:
		rows[str(row.id)] = int(row.value)
	_check(from_disk.career.total == 22 and bool(badges.get("quick_clear", {}).get("unlocked", false)), "career badges generated from actual win")
	_check(bool(badges.get("unscathed", {}).get("unlocked", false)), "zero-down evidence was carried from the authoritative combat events")
	_check(int(badges.get("trio_of_duets", {}).get("progress", 0)) == 1, "both clients recognize the same actual distinct pair")
	_check(rows.get("fastest_quick", 0) > 0 and rows.get("best_kills", 0) > 0 and rows.get("best_wave", 0) == 15, "real time, kills and highest wave recorded")
	if role != "return":
		_check(selections.size() == 14, "both seats got fourteen personal breaks before the final wave")
		_check(confirmed_native.size() == 3 and mutation_readable, "all three installed native forms plus the true changed ability label on this seat")
	if role == "host":
		_check(seen_forms.size() == 3 and host_clock > 10, "all three transformations and real enemies exercised")
		_check(not Lan.publish_match_end(digest), "already finished room cannot republish its receipt")
	var previous: String = FileAccess.get_file_as_string(Profile.PATH)
	# A replay reaching the local receiver despite transport deduplication must still not write.
	game.call("_record_result", digest)
	_check(FileAccess.get_file_as_string(Profile.PATH) == previous, "local receipt replay is byte-for-byte idempotent")
	print("PROFILE AWARDED ", role, " ", first_result)
	# Leave the room live for the independently launched guest's process restart.
	if role == "return":
		get_tree().create_timer(0.7, true, false, true).timeout.connect(func(): game.call("request_quit"))

func _check(value: bool, message: String) -> bool:
	if not value:
		push_error("PROFILE ENTRY FAIL: " + message)
		get_tree().quit(1)
	return value
