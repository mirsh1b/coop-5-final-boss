extends SceneTree
## Audit of the optional career timer against the actual active-wave scheduler.
## This is an optimistic lower bound with no live enemies, never a real play time.
const Director = preload("res://waves/wave_director.gd")
const Career = preload("res://scripts/progression/career_ledger.gd")
const STEP: float = 1.0 / 60.0
const SEEDS: Array[int] = [1, 404, 1440, 9613, 22018, 120179, 997364, 20261217]

func _initialize() -> void:
	var fastest: float = INF
	var slowest: float = 0.0
	var runs: int = 0
	var playable_window: bool = true
	for tier: int in [2, 3, 4]:
		for seed: int in SEEDS:
			var scenario: Director = Director.new()
			scenario.configure(15, tier, seed)
			scenario.start_run()
			for _step: int in range(120000):
				if scenario.phase == "break":
					scenario.accept_break()
				scenario.advance(STEP, 0)
				if scenario.phase == "win":
					break
			var receipt: Dictionary = scenario.snapshot()
			var active: float = float(receipt.get("active_elapsed", -1))
			if scenario.phase != "win" or active <= 0.0 or int(receipt.get("completed_waves", 0)) != 15:
				push_error("Optimistic Quick fixture did not reach its genuine scheduled ending")
				quit(1)
				return
			fastest = minf(fastest, active)
			slowest = maxf(slowest, active)
			runs += 1
			playable_window = playable_window and ceili(active) < Career.SPEED_TARGET
	if not playable_window:
		push_error("At least one sampled Quick schedule cannot reach even the optimistic career cutoff")
		quit(1)
		return
	print("Career pace lower-bound PASS: %d actual Quick plans from %.2f to %.2f active seconds, all below the %ds goal; no enemies survive in this audit fixture." % [runs, fastest, slowest, Career.SPEED_TARGET])
	quit(0)
