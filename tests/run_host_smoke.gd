extends SceneTree

const Run = preload("res://scripts/run_host.gd")

var spawned: Array[Dictionary] = []
var emitted: Array[Dictionary] = []
var offers: Dictionary = {}
var results: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_main")

func _main() -> void:
	var host := Run.new()
	var config := {"mode": "practice", "difficulty": 2, "seed": 911, "players": {
		0: {"boss": "vulkan", "nickname": "Ведущий"}, 1: {"boss": "mortis", "nickname": "Напарник"},
	}}
	assert(not host.configure(config))
	assert(host.configure(config, true))
	host.world_event.connect(func(e: Dictionary):
		emitted.append(e)
		if e.get("type") == "spawn":
			spawned.append(e)
	)
	host.offer_changed.connect(func(seat: int, data: Dictionary): offers[seat] = data)
	host.finished.connect(func(receipt: Dictionary): results.append(receipt))
	assert(host.begin() and not host.begin())
	host.advance(0.25, 0, false)
	assert(emitted.is_empty(), "No waves advance while a seat is missing")
	var first_pick := false
	var frame := 0
	while results.is_empty() and frame < 4000:
		frame += 1
		host.advance(0.25, 0, true)
		for unit: Dictionary in spawned:
			var id := int(unit["spawn_id"])
			assert(host.record_kill(id, 0, 3))
			assert(not host.record_kill(id, 1, 3))
		spawned.clear()
		if host.director.phase == "break" and not first_pick and offers.has(0) and offers.has(1):
			var a: Dictionary = offers[0]
			var b: Dictionary = offers[1]
			assert(a["offer_id"] != b["offer_id"])
			assert(not host.choose(1, String(a["offer_id"]), String(a["cards"][0]["id"])))
			assert(host.choose(0, String(a["offer_id"]), String(a["cards"][0]["id"])))
			assert(not host.choose(0, String(a["offer_id"]), String(a["cards"][0]["id"])))
			assert(host.director.phase == "break")
			assert(host.choose(1, String(b["offer_id"]), String(b["cards"][0]["id"])))
			first_pick = true
	assert(first_pick and results.size() == 1)
	var done: Dictionary = results[0]
	assert(done["victory"] == true and int(done["completed_waves"]) == 5)
	assert(int(done["players"][0]["kills"]) > 0 and int(done["players"][1]["kills"]) == 0)
	assert(int(done["team_gold"]) > 0)
	host.advance(0.25, 0, true)
	assert(results.size() == 1)
	print("Host run coordinator: real wave clocks, private first choice, timeout defaults, deduplicated shared economy, one result (PASS)")
	quit()
