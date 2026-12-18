extends SceneTree
## Edge conditions independent of a machine's scheduling and socket buffers.
const Watch := preload("res://scripts/frame_watch.gd")
const Transport := preload("res://autoload/lan_session.gd")
var bad := 0
var received: Array[String] = []

func _check(ok: bool, why: String) -> void:
	if not ok:
		bad += 1
		push_error(why)

func _initialize() -> void:
	var watch := Watch.new()
	_check(not watch.tick(0, 3) and not watch.tick(4000, 4), "host slowdown alone does not freeze a pair")
	_check(not watch.observe(4100, 4, 4) and watch.last_ms == 4100, "fresh frame progress")
	_check(not watch.observe(6000, 4, 14) and watch.last_ms == 4100, "duplicate cannot keep the world moving")
	_check(not watch.tick(7100, 40) and watch.tick(7610, 41), "ordinary jitter allowed before threshold")
	_check(not watch.observe(7700, 41, 43) and not watch.observe(7700, 400, 43) and watch.hold_seq == 42,
			"neither old in-flight sample nor unissued serial can resume")
	_check(not watch.needs_copy(7700, 41) and watch.needs_copy(7701, 42) and not watch.needs_copy(7900, 43),
			"baseline waits for a new frozen frame and has a resend cooldown")
	_check(watch.needs_copy(9999, 60) and not watch.needs_copy(15000, 99) and watch.copies == 2, "bounded recovery bandwidth")
	_check(watch.observe(15010, 52, 99) and watch.hold_seq == 0, "one actual post-hold receipt unfreezes")
	watch.reset()
	_check(watch.last_ms < 0 and watch.copies == 0 and not watch.needs_copy(20000, 191), "fresh room carries no previous watch")
	# A steady flow of monotonically increasing receipts can be stale. Let
	# the display drift back gradually so there is never a 3.5s silence.
	var drift := Watch.new()
	var froze_at := -1
	var post_hold_late := false
	for wall: int in range(0, 16001, 100):
		var pub := 1 + floori(wall * 0.016)
		if drift.tick(wall, pub):
			froze_at = wall
		if wall > 0 and wall % 600 == 0:
			var age := mini(4800, roundi(wall * .60))
			var delivered := 1 + floori((wall - age) * 0.016)
			var resumed := drift.observe(wall, delivered, pub)
			if drift.hold_seq > 0 and delivered >= drift.hold_seq:
				post_hold_late = true
			_check(not resumed, "advancing delayed receipt cannot resume a backlog")
	_check(froze_at >= Watch.GAP_MS and froze_at < 12000 and post_hold_late and drift.hold_seq > 0, "host paused a continuous old stream, even after old frozen samples arrived")
	_check(drift.observe(16001, 256, 257) and drift.hold_seq == 0, "the newest complete field restores the pair")
	var slow := Watch.new()
	for wall: int in range(0, 14001, 200):
		var pub := 1 + floori(wall * .001)
		_check(not slow.tick(wall, pub), "do not penalize a 1fps authority")
		if wall > 5000 and wall % 1000 == 0:
			slow.observe(wall, maxi(1, pub - 4), pub)
	var link := Transport.new()
	link._admitted = true
	link._match = {"match_id": "test"}
	link.snapshot_received.connect(func(frame: Dictionary):
		received.append(str(frame.get("name"))))
	var reliable := var_to_bytes({"name": "frozen", "description": "возвращение".repeat(165)})
	var live := var_to_bytes({"name": "live", "description": "Новый кадр".repeat(173)})
	_feed(link, reliable, 10, 0, true)
	_feed(link, live, 11, 0, false)
	for part in range(1, ceili(float(reliable.size()) / 900.0)):
		_feed(link, reliable, 10, part, true)
	_check(received == ["frozen"], "complete reliable frame survives a newer incomplete live frame")
	for part in range(1, ceili(float(live.size()) / 900.0)):
		_feed(link, live, 11, part, false)
	_check(received == ["frozen", "live"], "newer complete live frame succeeds its baseline")
	for part in range(ceili(float(reliable.size()) / 900.0)):
		_feed(link, reliable, 10, part, true)
	_check(received.size() == 2, "delayed older baseline never rewinds a recovered world")
	link.free()
	if bad == 0:
		print("PASS frame watch: jitter, duplicates, frame floor, recovery rate and split fragment channels")
	quit(0 if bad == 0 else 1)

func _feed(link: Node, wire: PackedByteArray, serial: int, part: int, reliable: bool) -> void:
	var start := part * 900
	link.call("_consume_chunk", "test", serial, part, wire.size(), 0, wire.slice(start, mini(start + 900, wire.size())), reliable)
