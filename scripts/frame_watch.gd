extends RefCounted
## A loaded seat can still stop receiving complete battlefield frames.
## Wall time detects the gap; the frame floor avoids penalizing a stalled host.
const GAP_MS := 3500
const ACK_PERIOD_MS := 600
const COPY_RETRY_MS := 2200
const MIN_LIVE_FRAMES := 18
const SAMPLE_MS := 250
const HISTORY_SLOTS := 16 # ceil(GAP_MS / SAMPLE_MS) + two; no per-frame allocation
var _stamp_seq := PackedInt64Array()
var _stamp_time := PackedInt64Array()
var _first := 0
var _count := 0
var _next_stamp := 0
var _too_old_through := -1
var last_ms := -1
var last_seq := 0
var hold_seq := 0
var copies := 0
var next_copy_ms := 0

func _init() -> void:
	_stamp_seq.resize(HISTORY_SLOTS)
	_stamp_time.resize(HISTORY_SLOTS)

func reset() -> void:
	_first = 0
	_count = 0
	_next_stamp = 0
	_too_old_through = -1
	last_ms = -1
	last_seq = 0
	hold_seq = 0
	copies = 0
	next_copy_ms = 0

func _mark_publication(now: int, published: int) -> void:
	# Each retired mark proves all frames through this serial had already
	# been published GAP_MS ago. A growing replay queue can send a new
	# acknowledgment every half-second without ever showing live combat.
	while _count > 0 and now - _stamp_time[_first] >= GAP_MS:
		_too_old_through = maxi(_too_old_through, _stamp_seq[_first])
		_first = (_first + 1) % HISTORY_SLOTS
		_count -= 1
	if now >= _next_stamp and _count < HISTORY_SLOTS:
		var slot := (_first + _count) % HISTORY_SLOTS
		_stamp_time[slot] = now
		_stamp_seq[slot] = published
		_count += 1
		_next_stamp = now + SAMPLE_MS

func tick(now: int, published: int) -> bool:
	if now >= _next_stamp:
		_mark_publication(now, published)
	if last_ms < 0:
		last_ms = now
		last_seq = published
	elif hold_seq == 0 and now - last_ms >= GAP_MS and published - last_seq >= MIN_LIVE_FRAMES:
		hold_seq = published + 1 # require a view of the battlefield *after* freezing it
		copies = 0
		next_copy_ms = now
		return true
	return false

func observe(now: int, seen: int, published: int) -> bool:
	if last_ms < 0 or seen <= last_seq or seen > published:
		return false
	# Use both real time and the existing minimum number of advanced frames.
	# A slow host or a time-scaled test isn't mistaken for a backlogged guest.
	if seen <= _too_old_through and published - seen >= MIN_LIVE_FRAMES:
		return false
	last_seq = seen
	if hold_seq > 0 and seen < hold_seq:
		return false
	last_ms = now
	if hold_seq == 0:
		return false
	hold_seq = 0
	return true

func needs_copy(now: int, published: int) -> bool:
	if hold_seq == 0 or published < hold_seq or copies >= 2 or now < next_copy_ms:
		return false
	copies += 1
	next_copy_ms = now + COPY_RETRY_MS
	return true
