extends RefCounted
## Host-only: one optional charter, two immutable consents, one earned treasury payment.
## Uses the director's active wave clock: no profile, inventory, private card or wall-time state.
const Plan = preload("res://waves/wave_plan.gd")
const REWARD := 70
const LIMIT := 24.0
const TOTAL := 3
const BATCH_SLOT := 80 # Standard batches keep their identities. This ID belongs only to the charter.
const GROUP := "charter_convoy"
var id := ""
var state := ""
var target_wave := 0
var paid := 0
var _final_state := "" # settled outcome only, retained after the live HUD retires
var votes: Dictionary = {0:"", 1:""}
var _taken := false
var _guards: Dictionary = {}
var _credited := 0
var _start := -1.0

func open_after(wave: int, mode: String, daily: bool, run_id: String) -> void:
	if _taken or daily or mode not in ["quick", "classic", "endless"]:
		return
	if wave != (7 if mode == "quick" else 13):
		return
	_taken = true
	target_wave = wave + 1
	id = "%s:charter:%d" % [run_id, wave]
	state = "open"

func vote(seat: int, offer: String, choice: String) -> bool:
	if state != "open" or offer != id or seat not in [0,1] or choice not in ["normal", "risk"] or not str(votes[seat]).is_empty():
		return false
	votes[seat] = choice
	# The result is unanimous-only, but arrival order must not decide whose
	# voice appears. Even when the first reply is a veto, the partner may
	# record theirs until the *existing* private-draft deadline.
	if not str(votes[0]).is_empty() and not str(votes[1]).is_empty():
		state = "accepted" if votes[0] == "risk" and votes[1] == "risk" else "normal"
	return true

func finish_offer() -> void:
	if state == "open":
		state = "normal"

func begin_wave(wave: int) -> void:
	if state == "normal" or (target_wave > 0 and wave > target_wave):
		state = ""

func spawned(spawn: Dictionary, wave_clock: float) -> void:
	if state not in ["accepted","active"] or int(spawn.get("wave",0)) != target_wave or str(spawn.get("group","")) != GROUP or not bool(spawn.get("route_guard", false)):
		return
	var key := int(spawn.get("spawn_id", -1))
	if key < 1 or _guards.has(key) or _guards.size() >= TOTAL:
		return
	_guards[key] = false
	if _start < 0.0:
		_start = wave_clock
		state = "active"

func tick(wave_clock: float) -> void:
	if state == "active" and wave_clock - _start >= LIMIT:
		_settle("missed")

func defeated(key: int, seat: int, wave_clock: float) -> int:
	tick(wave_clock)
	if state != "active" or not _guards.has(key) or bool(_guards[key]):
		return 0
	_guards[key] = true
	if seat not in [0,1]:
		_settle("missed")
		return 0
	_credited += 1
	if _credited < TOTAL:
		return 0
	_settle("earned") # terminal before crediting; duplicate death reports can never pay again
	return REWARD

func finish_wave(wave: int) -> void:
	if wave == target_wave and state in ["accepted", "active"]:
		_settle("missed")

func _settle(verdict: String) -> void:
	state = verdict
	_final_state = verdict

func final_receipt() -> Dictionary:
	# This is a read-only account of what already happened to the team's run
	# treasury, never an award. Ignored/declined/Daily matches have no entry.
	return {} if _final_state.is_empty() else {"state":_final_state,"target_wave":target_wave,"paid":paid}

func stop_on_defeat() -> void:
	# A terminal run cannot leave a live clock, unpaid guards or an open
	# ballot behind either result screen. An already-earned deposit stands.
	if state in ["accepted", "active"]:
		_settle("missed")
	else:
		finish_offer()

func snapshot(wave_clock: float, break_left: float) -> Dictionary:
	if state.is_empty():
		return {}
	var left := maxf(0.0, break_left) if state == "open" else (maxf(0.0, LIMIT - (wave_clock - _start)) if state == "active" else 0.0)
	return {"id":id,"state":state,"votes":votes.duplicate(),"target_wave":target_wave,"reward":REWARD,
		"total":TOTAL,"remaining":TOTAL-_credited,"seconds_left":left,"limit":LIMIT,"paid":paid}

static func add_squad(recipe: Dictionary, difficulty_key: String, seed_value: int) -> void:
	# Completely finish generating the stock recipe first. Only the opted-in
	# wave receives this extra warned batch; default RNG, ids and caps are untouched.
	var batches: Array = recipe["batches"]
	var wave := int(recipe["wave"])
	var at_index := clampi(floori(float(batches.size()) * 0.38), 1, batches.size() - 1)
	var before: Dictionary = batches[at_index-1]
	var after: Dictionary = batches[at_index]
	var lane := posmod(int(after["lane"]) + 4, Plan.LANES)
	var rng := RandomNumberGenerator.new()
	rng.seed = posmod(seed_value, 2147483647) + wave * 11579 + 404
	var tier: Dictionary = Plan.DIFFICULTIES[difficulty_key]
	var roles := ["shieldbearer", "rider", "healer"]
	var names := ["Щит обоза", "Всадник обоза", "Лекарь обоза"]
	var units: Array[Dictionary] = []
	for i in TOTAL:
		units.append(Plan._unit(str(roles[i]), lane, i, TOTAL, wave, tier, rng,
			{"elite":i == 0,"gold":false,"route_guard":true,"label":names[i]}))
	batches.insert(at_index, {"at":(float(before["at"])+float(after["at"]))*.5, "lane":lane, "group":GROUP,
		"batch_id":wave*100+BATCH_SLOT,"label":"Три стража обоза", "lead":1.8,
		"tactic_hint":"Перехват обоза\nТри метки «ОБОЗ» · 24 секунды с их выхода", "units":units})
	recipe["planned"] = int(recipe["planned"]) + TOTAL
