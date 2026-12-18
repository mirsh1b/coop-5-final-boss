extends RefCounted
## A loaded seat can still stop receiving complete battlefield frames.
## Wall time detects the gap; the frame floor avoids penalizing a stalled host.
const GAP_MS := 3500
const ACK_PERIOD_MS := 600
const COPY_RETRY_MS := 2200
const MIN_LIVE_FRAMES := 18
var last_ms := -1
var last_seq := 0
var hold_seq := 0
var copies := 0
var next_copy_ms := 0

func reset() -> void:
	last_ms = -1
	last_seq = 0
	hold_seq = 0
	copies = 0
	next_copy_ms = 0

func tick(now: int, published: int) -> bool:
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
