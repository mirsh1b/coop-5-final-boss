extends SceneTree
## The ordinary unit actually pays two gold. An 18% card must not round to zero for a whole wave.
const Run = preload("res://scripts/run_host.gd")
const Build = preload("res://scripts/progression/run_build.gd")
var errors: Array[String] = []
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and errors.size() < 12: errors.append(label)

func _new_run() -> RefCounted:
	var run := Run.new()
	check(run.configure({"seed": 159, "mode": "quick", "difficulty": 4, "players": {0: {"boss":"vulkan"}, 1: {"boss":"mortis"}}}) and run.begin(), "real host starts a two-seat room")
	return run

func _initialize() -> void:
	var run := _new_run()
	var hero: Build = run.builds[0]
	check(hero.apply_upgrade("coin_bell"), "real common +18% earnings card")
	for i: int in range(25):
		check(run.record_kill(2 * i + 1, 0, 2), "actual ordinary bounty is accepted")
		check(not run.record_kill(2 * i + 1, 1, 2), "a duplicate cannot acquire the bonus fraction")
		check(run.record_kill(2 * i + 2, 1, 2), "unupgraded partner contributes only base")
	check(run.team_gold == 109, "25 common kills pay 59 to upgraded seat and 50 to ordinary seat, not 50+50")
	check(run.snapshot().team_gold == 109 and run.result().team_gold == 109, "shared spendable total matches the honest whole-gold ledger")
	# A killerless structure kill must not consume or multiply a player's residue.
	check(run.record_kill(120, -1, 2) and run.team_gold == 111, "unowned bounty pays exactly its base")
	var separate := _new_run()
	for seat: int in [0,1]:
		check(separate.builds[seat].apply_upgrade("coin_bell"), "separate run earned the card again")
		check(separate.record_kill(101+seat, seat, 2) and separate.team_gold == (seat+1)*2, "private fractions are not traded or gifted")
	# Rematches and an unused perk cannot mint a coin. Different bounties obey the same cumulative rate.
	for stacks: int in range(4):
		var sample := _new_run()
		for tier: int in range(stacks): sample.builds[1].apply_upgrade("coin_bell")
		var multiplier: float = sample.builds[1].snapshot().gold
		var total_base := 0
		for i: int in range(71):
			var amount: int = [2,2,2,2,5,12,17][i%7]
			total_base += amount
			check(sample.record_kill(1000+i,1,amount) and sample.team_gold == floori(total_base * multiplier + 0.000001), "no lost or invented coin at a real mixed bounty")
	if errors.is_empty(): print("Bounty carry PASS: common-foe yield 50→59 with +18%% only for the earner; %d two-seat real RunHost checks, no replay, rounding jackpots or currency on rematch." % checks)
	else:
		for msg: String in errors: push_error(msg)
	quit(int(not errors.is_empty()))
