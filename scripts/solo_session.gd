extends Node
## In-process link for one real controller. This object never touches MultiplayerAPI,
## tickets, invitations, the LAN singleton, or the progression ledger.

const Validators = preload("res://autoload/lan_session.gd")

@warning_ignore("unused_signal")
signal match_started(config: Dictionary) # The local world mounts directly, not via a room event.
@warning_ignore("unused_signal")
signal seat_status_changed(seat: int, connected: bool) # The local seat never disconnects.
signal world_readiness_changed(seat: int, ready: bool)
signal connection_status_changed(status: String, detail: String)
signal input_received(seat: int, input: Dictionary)
signal snapshot_received(snapshot: Dictionary)
signal offer_received(offer: Dictionary)
signal offer_acknowledged(offer_id: String, card_id: String)
signal upgrade_chosen(seat: int, offer_id: String, card_id: String)
signal action_received(seat: int, kind: String, data: Dictionary)
signal match_ended(result: Dictionary)
signal room_closed(detail: String)
signal lobby_returned

var _config: Dictionary
var _offer: Dictionary = {}
var _ready_local := false
var _finished := false
var _left := false
var _input_seq := -1


func _init(config: Dictionary = {}) -> void:
	_config = config.duplicate(true)


func local_seat() -> int:
	return 0 if not _left else -1


func is_host() -> bool:
	return false # A local authority is not a LAN room host.


func is_running() -> bool:
	return not _config.is_empty() and not _finished and not _left


func seat_connected(seat: int) -> bool:
	return seat == 0 and not _left


func is_world_ready(seat: int) -> bool:
	return seat_connected(seat) and _ready_local


func world_pair_ready() -> bool:
	# Shared view contract: all *participating* worlds have loaded. No second seat.
	return is_world_ready(0)


func invite_address() -> String:
	return ""


func reconnect_last() -> Error:
	return ERR_UNAVAILABLE


func submit_input(data: Dictionary) -> void:
	if not is_running() or not _ready_local or not Validators._valid_input(data) or int(data.seq) <= _input_seq:
		return
	_input_seq = int(data.seq)
	input_received.emit(0, data)


func submit_action(kind: String, data: Dictionary = {}) -> bool:
	if not is_running():
		return false
	match kind:
		"world_ready":
			if not data.is_empty():
				return false
			if not _ready_local:
				_ready_local = true
				world_readiness_changed.emit(0, true)
				connection_status_changed.emit("match", "")
			return true
		"build":
			if not _ready_local or not Validators._valid_action(kind, data):
				return false
			action_received.emit(0, kind, data)
			return true
	return false # Never dispatch a team ballot, a frame ACK, rally, or a LAN control.


func publish_snapshot(frame: Dictionary) -> void:
	if is_running():
		snapshot_received.emit(frame)


func current_offer() -> Dictionary:
	return _offer.duplicate(true)


func publish_offer(seat: int, offer: Dictionary) -> bool:
	if seat != 0 or not is_running():
		return false
	_offer = offer.duplicate(true)
	offer_received.emit(_offer.duplicate(true))
	return true


func submit_upgrade(offer_id: String, card_id: String) -> bool:
	if not is_running() or not Validators._contains_card(_offer, offer_id, card_id):
		return false
	_offer = {}
	upgrade_chosen.emit(0, offer_id, card_id)
	offer_acknowledged.emit(offer_id, card_id)
	return true


func publish_match_end(result: Dictionary) -> bool:
	if not is_running() or result.is_empty():
		return false
	_finished = true
	_offer = {}
	var terminal := result.duplicate(true)
	terminal["solo"] = true
	terminal["match_id"] = _config.match_id
	terminal["arena_id"] = _config.arena_id
	offer_received.emit({})
	connection_status_changed.emit("finished", "")
	match_ended.emit(terminal)
	return true


func return_to_lobby() -> bool:
	if _left or not _finished:
		return false
	_left = true
	lobby_returned.emit()
	return true


func leave(_retain_reconnect: bool = true) -> void:
	if not _left:
		_left = true
		_offer.clear()
		room_closed.emit("")
