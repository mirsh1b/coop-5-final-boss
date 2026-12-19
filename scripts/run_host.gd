extends RefCounted
## Host-only run coordinator. It neither reads inputs nor opens sockets.
## The root forwards only validated seat requests and renders public copies.

const TeamRoute = preload("res://waves/team_route.gd")
const Waves = preload("res://waves/wave_director.gd")
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const Build = preload("res://scripts/progression/run_build.gd")
const Draft = preload("res://scripts/progression/upgrade_draft.gd")

signal world_event(event: Dictionary)
signal offer_changed(seat: int, offer: Dictionary)
signal build_changed(seat: int, build_snapshot: Dictionary)
signal finished(receipt: Dictionary)

const MODES: Dictionary = {"quick": 15, "classic": 30, "endless": 30}
const MAX_GOLD := 999_999

var director := Waves.new()
var team_route := TeamRoute.new()
var _daily := false
var _solo := false
var _seats: Array[int] = [0, 1]
var draft := Draft.new()
var mode := "quick"
var difficulty := 2
var seed_value: int = 1
var run_id := ""
var team_gold := 0
var players: Dictionary = {}
var builds: Dictionary = {}
var statistics: Dictionary = {}
var unlocked_drafts: Dictionary = {}
var _counted_units: Dictionary = {}
var _gold_fractions: Array[float] = [0.0, 0.0]
var _started := false
var _ended := false
var _finished_victory := false
var _pair_casts := 0
var _ready_choices: Dictionary = {}

func configure(config: Dictionary, allow_test_practice := false, solo := false) -> bool:
	if _started:
		return false
	var choice := str(config.get("mode", "quick"))
	if solo and (choice != "quick" or config.has("challenge_day")):
		return false
	if not MODES.has(choice) and (not allow_test_practice or choice != "practice"):
		return false
	var members: Variant = config.get("players", {})
	if not members is Dictionary:
		return false
	var seats: Array[int] = [0]
	if not solo:
		seats.append(1)
	if solo and (members.size() != 1 or not members.has(0)):
		return false
	var usable: Dictionary = {}
	for seat: int in seats:
		var member: Variant = members.get(seat, members.get(str(seat), {}))
		if not member is Dictionary:
			return false
		var hero := str(member.get("boss", ""))
		if not Catalog.is_enabled(hero):
			return false
		var label := str(member.get("nickname", "")).strip_edges().left(24)
		if label.is_empty():
			label = "Ведущий" if seat == 0 else "Напарник"
		usable[seat] = {"boss": hero, "nickname": label}
		# Keep daily runs on their common opening. Legacy/ordinary configurations
		# without a selection use precisely the original kit.
		if not config.has("challenge_day") and member.get("opening_style") is String:
			usable[seat]["opening_style"] = member.opening_style
		var packs: Variant = member.get("draft_unlocks", [])
		var safe: Array[String] = []
		if packs is Array:
			var owned: Dictionary = _valid_packs()
			for id: Variant in packs:
				if id is String and owned.has(id) and not safe.has(id) and safe.size() < 2:
					safe.append(id)
		unlocked_drafts[seat] = safe
	team_route = TeamRoute.new()
	_solo = solo
	_seats = seats
	_daily = config.has("challenge_day")
	mode = choice
	difficulty = clampi(int(config.get("difficulty", 2)), 1, 4)
	seed_value = int(config.get("seed", 1))
	run_id = Crypto.new().generate_random_bytes(16).hex_encode()
	_pair_casts = 0
	team_gold = 0
	_gold_fractions = [0.0, 0.0]
	players = usable
	director.configure(_wave_limit(), difficulty, seed_value)
	draft.configure(seed_value, run_id)
	for seat: int in _seats:
		var model: Build = Build.new(str(players[seat]["boss"]))
		model.install_mastery_opening(str(players[seat].get("opening_style", "")))
		builds[seat] = model
		statistics[seat] = {"kills": 0, "damage": 0.0, "healing": 0.0, "revives": 0, "downs": 0}
	return true

func _valid_packs() -> Dictionary:
	var result: Dictionary = {}
	for item: Dictionary in Catalog.upgrades():
		var id := String(item.get("unlock", ""))
		if id.begins_with("draft.") and id.length() <= 48:
			result[id] = true
	return result

func _wave_limit() -> int:
	return int(MODES.get(mode, 5))

func begin() -> bool:
	if _started or builds.size() != _seats.size():
		return false
	if mode == "endless":
		if not director.has_method("start_endless") or not bool(director.call("start_endless")):
			return false
	elif not director.start_run():
		return false
	_started = true
	for seat: int in _seats:
		build_changed.emit(seat, build_for(seat))
	return true

func build_for(seat: int) -> Dictionary:
	var model: Variant = builds.get(seat)
	return model.snapshot() if model is Build else {}

func snapshot() -> Dictionary:
	var frame := director.snapshot()
	frame["mode"] = mode
	frame["team_gold"] = team_gold
	frame["run_id"] = run_id
	var ready: Dictionary = {}
	for seat: int in _seats:
		ready[seat] = bool(_ready_choices.get(seat, false))
	frame["private_pick_complete"] = ready
	if _solo:
		frame["endless_available"] = false
	if not team_route.state.is_empty() and director.phase not in ["win", "defeat"]:
		var left := float(frame.get("seconds_left", 0.0))
		if _ready_choices.get(0, false) and _ready_choices.get(1, false):
			left = minf(left, float(frame.get("minimum_break_left", left)))
		frame["team_choice"] = team_route.snapshot(director.wave_elapsed, left)
	return frame

func vote_team_choice(seat: int, offer_id: String, choice: String) -> bool:
	if _solo or not _started or _ended or director.phase != "break" or not team_route.vote(seat, offer_id, choice):
		return false
	if team_route.state == "accepted" and not director.reserve_charter(team_route.target_wave):
		team_route.state = "normal" # fail closed without delaying the private draft
	return true

func advance(delta: float, live_count: int, pair_connected: bool) -> void:
	if not _started or _ended or not pair_connected:
		return
	for event: Dictionary in director.advance(delta, live_count):
		_handle_lifecycle(event)
	team_route.tick(director.wave_elapsed)

func _handle_lifecycle(event: Dictionary) -> void:
	var kind := String(event.get("type", ""))
	if kind == "wave_started":
		team_route.begin_wave(int(event.get("wave", 0)))
		_ready_choices.clear()
	elif kind == "spawn" and bool(event.get("route_guard", false)):
		team_route.spawned(event, director.wave_elapsed)
	elif kind == "wave_cleared":
		var wave := int(event.get("wave", 0))
		team_route.finish_wave(wave)
		team_gold = mini(MAX_GOLD, team_gold + 19 + wave * 3)
		_evolve(wave)
	elif kind == "break_started":
		if not _solo:
			team_route.open_after(int(event.get("wave", 0)), mode, _daily, run_id)
		_begin_draft(int(event.get("wave", 0)))
	elif kind == "break_timeout":
		team_route.finish_offer()
		_close_unanswered()
	elif kind == "break_finished":
		team_route.finish_offer()
	elif kind in ["run_won", "run_failed"]:
		if kind == "run_failed":
			team_route.stop_on_defeat()
		_ended = true
		_finished_victory = kind == "run_won"
		finished.emit(result())
	world_event.emit(event.duplicate(true))

func _evolve(wave: int) -> void:
	for seat: int in _seats:
		var model: Build = builds[seat]
		if model.advance_evolution(wave, _wave_limit()):
			build_changed.emit(seat, model.snapshot())

func _begin_draft(wave: int) -> void:
	_ready_choices.clear()
	for seat: int in _seats:
		var offer: Dictionary = draft.open_offer(seat, wave, builds[seat], unlocked_drafts.get(seat, []), _solo)
		if offer.is_empty():
			_ready_choices[seat] = true
		offer_changed.emit(seat, offer)
	_counted_units.clear()

func pending_offer(seat: int) -> Dictionary:
	if director.phase != "break" or not seat in _seats or _ended:
		return {}
	var offer := draft.offer_for(seat)
	return offer if String(offer.get("chosen_id", "")).is_empty() else {}

func choose(seat: int, offer_id: String, card_id: String) -> bool:
	if _ended or director.phase != "break" or not seat in _seats:
		return false
	var choice := draft.choose(seat, offer_id, card_id, builds[seat])
	if not bool(choice.get("ok", false)):
		return false
	_ready_choices[seat] = true
	build_changed.emit(seat, builds[seat].snapshot())
	offer_changed.emit(seat, draft.offer_for(seat))
	if bool(_ready_choices.get(0, false)) and (_solo or bool(_ready_choices.get(1, false))):
		director.accept_break()
		# If both cards were chosen after the regular minimum, the ordinary
		# break is now committed. Don't accept a late ballot in the fraction of
		# a frame before the director emits break_finished.
		if team_route.state == "open" and float(director.snapshot().minimum_break_left) <= 0.0:
			team_route.finish_offer()
	return true

func _close_unanswered() -> void:
	for seat: int in _seats:
		if bool(_ready_choices.get(seat, false)):
			continue
		var offer: Dictionary = draft.offer_for(seat)
		var cards: Array = offer.get("cards", [])
		if not cards.is_empty():
			choose(seat, String(offer.get("offer_id", "")), String(cards[0].get("id", "")))

func team_fell() -> void:
	if _ended or not _started:
		return
	director.fail_run()

func record_kill(entity_id: int, seat: int, gold: int) -> bool:
	if _ended or not _started or director.phase not in ["wave", "endless"] or entity_id < 1 or _counted_units.has(entity_id):
		return false
	_counted_units[entity_id] = true
	if seat in _seats:
		var row: Dictionary = statistics[seat]
		row["kills"] = int(row["kills"]) + 1
	var payout := clampi(gold, 0, 100)
	if seat in _seats:
		var multiplier := clampf(float(build_for(seat).get("gold", 1.0)), 1.0, 4.0)
		# An ordinary drop is 2 gold. Rounding each 2 × 1.18 back to 2 made a
		# whole wave of the advertised perk worthless; rounding upward overpaid others.
		var earned := float(payout) * multiplier + _gold_fractions[seat]
		payout = floori(earned + 0.000001)
		_gold_fractions[seat] = maxf(0.0, earned - float(payout))
	team_gold = mini(MAX_GOLD, team_gold + payout)
	var earned := team_route.defeated(entity_id, seat, director.wave_elapsed)
	if earned > 0:
		team_route.paid = mini(earned, MAX_GOLD - team_gold)
		team_gold += team_route.paid
	return true

## Called only for a completed two-seat cast, never for a key press, an armed
## invitation or an effect tick. One team count, independent of who pressed last.
func record_pair_cast() -> void:
	if not _solo and _started and not _ended and director.phase in ["wave", "endless"]:
		_pair_casts = mini(9_999_999, _pair_casts + 1)

func tally(seat: int, key: String, value: float) -> void:
	if _ended or not _started or not seat in _seats or not key in ["damage", "healing", "revives", "downs"] or not is_finite(value) or value <= 0.0:
		return
	var row: Dictionary = statistics[seat]
	row[key] = minf(9_999_999.0, float(row[key]) + value)

func result() -> Dictionary:
	var clock := director.snapshot()
	var records: Dictionary = {}
	for seat: int in _seats:
		var row: Dictionary = statistics.get(seat, {}).duplicate(true)
		row.merge(players.get(seat, {}), false)
		row["hero"] = str(row.get("boss", "vulkan"))
		records[seat] = row
	var result_data := {
		"run_id": run_id, "mode": mode, "victory": _finished_victory,
		"waves": int(clock.get("completed_waves", 0)), "completed_waves": int(clock.get("completed_waves", 0)),
		"active_seconds": float(clock.get("active_elapsed", 0.0)), "difficulty": difficulty,
		"team_gold": team_gold, "pair_casts": _pair_casts, "players": records, "stats": records.duplicate(true),
	}
	if _solo:
		result_data["solo"] = true
	if _ended:
		var receipt := team_route.final_receipt()
		if not receipt.is_empty(): result_data["team_route_receipt"] = receipt
	return result_data
