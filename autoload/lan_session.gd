extends Node
## Two logical seats on a literal IPv4 LAN. The ENet peer ID is never a player ID.
## Control, offers and results are reliable; replaceable input/snapshots have independent channels.

signal lobby_updated(lobby: Dictionary)
signal connection_status_changed(status: String, detail: String)
signal connection_report_changed(report: Dictionary)
signal seat_status_changed(seat: int, connected: bool)
signal world_readiness_changed(seat: int, ready: bool)
signal room_closed(detail: String)
signal lobby_returned
signal match_started(config: Dictionary)
signal snapshot_received(snapshot: Dictionary)
signal input_received(seat: int, input: Dictionary)
signal offer_received(offer: Dictionary)
signal offer_acknowledged(offer_id: String, card_id: String)
signal upgrade_chosen(seat: int, offer_id: String, card_id: String)
signal action_received(seat: int, kind: String, data: Dictionary)
signal match_ended(result: Dictionary)
signal previous_result_received(result: Dictionary)

const AttemptReport = preload("res://scripts/lan_join_report.gd")

const PORT := 7777
# An older guest cannot consent to a team charter it cannot display.
# Reject mixed games before admission, without changing old wallets or daily seeds.
const PROTOCOL := 6
const DAILY_RULESET := 3 # transport-only changes must not reroll today’s challenge
const DAILY_RULE_SALT := "boss-brothers.daily.rules-1"
const DAILY_ARENA := "citadel"
const SERVER := 1
const MODES := ["quick", "classic", "endless"]
const ARENAS := ["citadel", "frostkeep", "sun_palace", "sky_terrace", "astral_borough"]
const FROSTKEEP_RESOURCE := "res://arena/frostkeep.tscn"
const SUN_PALACE_RESOURCE := "res://arena/sun_palace.tscn"
const SKY_TERRACE_RESOURCE := "res://arena/sky_terrace.tscn"
const ASTRAL_BOROUGH_RESOURCE := "res://arena/astral_borough.tscn"
const BOSS_IDS := ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"]
const INPUT_COUNTERS := ["primary", "special", "q", "e", "ultimate", "dash", "jump", "pair"]
const ACTIONS := ["build", "endless", "reroll", "world_ready", "rally", "rally_reply", "frame_seen", "team_choice"]
const DRAFT_PACKS := ["draft.ember_ledger", "draft.bone_registry", "draft.half_throne", "draft.storm_mason"]
const STATE_BYTES := 196608
const CHUNK_BYTES := 900
const WIRE_BYTES := CHUNK_BYTES * 144
const CHUNK_EXPIRES_MS := 600
const BASELINE_EXPIRES_MS := 3600
const HANDSHAKE_MS := 7000
const RETRY_MS := 33000
const RESERVATION_MS := 55000
const HOST_FAREWELL_MS := 165
const GUEST_LOBBY_FAREWELL_MS := 165
const TICKET_PATH := "user://lan-seat.cfg"
enum Role { NONE, HOST, GUEST }

var _role: int = Role.NONE
var _peer: ENetMultiplayerPeer
var _guest_peer := 0
var _waiting: Dictionary = {}
var _kick_at: Dictionary = {}
var _playable: Array[String] = ["vulkan", "mortis"]
var _lobby_revision := 0
var _local_drafts: Array[String] = []
var _local_openings: Dictionary = {}
var _opening_rules: Dictionary = {}
var _nightmare_unlocked := false
var _endless_unlocked := false
var _players: Dictionary = {}
var _world_loaded: Array[bool] = [false, false]
var _lobby_cache: Dictionary = {}
var _match: Dictionary = {}
var _result: Dictionary = {}
var _previous_result: Dictionary = {} # one finished run, only for the same reserved guest
var _tx_wire := PackedByteArray()
var _tx_raw_size := 0
# Reliable catch-up frames and replaceable live frames use independent bounded
# slots: a newer incomplete live sample cannot erase a complete recovery copy.
class FrameParts:
	var wire := PackedByteArray()
	var sequence := -1
	var expected := 0
	var byte_count := 0
	var raw_count := 0
	var expires := 0

	func clear() -> void:
		wire = PackedByteArray()
		sequence = -1
		expected = 0
		byte_count = 0
		raw_count = 0
		expires = 0

var _rx_live := FrameParts.new()
var _rx_base := FrameParts.new()
var _offers: Dictionary = {}
var _offer: Dictionary = {}
var _offer_pending := ""
var _snapshot_sequence := 0
var _seen_snapshot := -1
var _host_input_sequence := -1
var _peer_input_sequence := -1
var _next_input_at := 0
var _next_action_at: Dictionary = {}
var _next_control_at := 0
var _room_id := ""
var _host_token := ""
var _guest_token := ""
var _last_status := "offline"
var _last_detail := ""
var _nick := ""
var _boss := "vulkan"
var _ip := ""
var _port := PORT
var _mode := "quick"
var _arena_id := "citadel"
var _daily := false
var _challenge_day := ""
var _daily_seed := 0
var _normal_rules: Dictionary = {}
var _next_day_check := 0
var _difficulty := 2
var _round := 0
var _admitted := false
var _resume_only := false
var _recover_until := 0
var _retry_at := 0
var _deadline := 0
var _reserve_until := 0
var _host_farewell_until := 0
var _guest_lobby_farewell_until := 0
var _next_lobby_at := 0
var _disk: Dictionary = {}
# One bounded local report. Replay credentials live in _disk/_guest_token, not
# in the report, its observers, the clipboard, or the private retry arguments.
var _connection_report: Dictionary = {}
var _retry_attempt: Dictionary = {}
var _join_stage := "transport"
var _join_issue: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_disk = _load_ticket()
	var roster_source := "res://data/characters.json"
	if FileAccess.file_exists(roster_source):
		var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(roster_source))
		if catalog is Dictionary and catalog.get("characters") is Dictionary:
			var available: Array[String] = []
			for boss: String in BOSS_IDS:
				if bool(catalog.characters.get(boss, {}).get("enabled", false)):
					available.append(boss)
					var permitted: Array[String] = []
					var spec: Dictionary = catalog.characters[boss]
					for rule: Dictionary in spec.get("mastery_openings", []):
						var variant := str(rule.get("variant", ""))
						if bool(spec.get("alternates", {}).get(variant, {}).get("enabled", false)):
							permitted.append(variant)
					_opening_rules[boss] = permitted
			if not available.is_empty():
				_playable = available


static func parse_endpoint(text: String) -> Dictionary:
	if text.length() > 96:
		return {}
	var parts := text.strip_edges().split(":")
	if parts.size() > 2 or parts.is_empty():
		return {}
	var ip := parts[0]
	if address_kind(ip).is_empty():
		return {}
	var port := PORT
	if parts.size() == 2:
		var port_text := parts[1]
		if not port_text.is_valid_int() or port_text.length() > 5:
			return {}
		port = int(port_text)
		if port < 1 or port > 65535 or str(port) != port_text:
			return {}
	return {"ip": ip, "port": port}


static func address_kind(text: String) -> String:
	var parts := text.split(".")
	if parts.size() != 4:
		return ""
	var values: Array[int] = []
	for octet in parts:
		if octet.length() > 3 or not octet.is_valid_int():
			return ""
		var value := int(octet)
		if value < 0 or value > 255 or str(value) != octet:
			return ""
		values.append(value)
	var a := values[0]
	var b := values[1]
	if a == 127:
		return "loopback" if values[3] > 0 and values[3] < 255 else ""
	if a == 26:
		return "radmin" if text != "26.0.0.0" and text != "26.255.255.255" else ""
	# Only local/private interfaces: no DNS, hostnames, IPv6, public IP, NAT traversal or relays.
	if a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) or (a == 169 and b == 254):
		return "local" if values[3] > 0 and values[3] < 255 else ""
	return ""


static func local_addresses() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	var seen := {}
	for iface: Dictionary in IP.get_local_interfaces():
		var description := str(iface.get("friendly", iface.get("name", "")))
		var identity := (description + " " + str(iface.get("name", ""))).to_lower()
		for value: Variant in iface.get("addresses", []):
			var ip := str(value)
			var kind := address_kind(ip)
			if kind.is_empty() or kind == "loopback" or seen.has(ip):
				continue
			seen[ip] = true
			var named := kind == "radmin" and ("radmin" in identity or "famatech" in identity)
			var label := "Radmin VPN" if named else ("Адрес 26.x (сверьте в Radmin)" if kind == "radmin" else "Локальная сеть")
			choices.append({"ip": ip, "kind": kind, "confirmed": named, "label": label, "interface": description})
	# Some platforms report an address without a readable adapter description.
	for address: String in IP.get_local_addresses():
		var kind := address_kind(address)
		if kind.is_empty() or kind == "loopback" or seen.has(address):
			continue
		seen[address] = true
		var label := "Адрес 26.x (сверьте в Radmin)" if kind == "radmin" else "Локальная сеть"
		choices.append({"ip": address, "kind": kind, "confirmed": false, "label": label, "interface": ""})
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _interface_priority(a) < _interface_priority(b) or (_interface_priority(a) == _interface_priority(b) and str(a.ip) < str(b.ip)))
	choices.append({"ip": "127.0.0.1", "kind": "loopback", "confirmed": false, "label": "Этот компьютер", "interface": ""})
	return choices


static func _interface_priority(entry: Dictionary) -> int:
	return 0 if bool(entry.confirmed) else (1 if entry.kind == "radmin" else 2)


static func recommended_bind() -> String:
	var addresses := local_addresses()
	for priority in range(3):
		var matching := addresses.filter(func(entry: Dictionary) -> bool:
			return entry.kind != "loopback" and _interface_priority(entry) == priority)
		if matching.size() == 1:
			return str(matching[0].ip)
		if matching.size() > 1:
			return ""
	return "127.0.0.1"


static func sanitize_nickname(value: String) -> String:
	var acceptable := ""
	for i in range(mini(value.length(), 96)):
		var cp := value.unicode_at(i)
		if (cp < 32 or (cp >= 127 and cp <= 159) or (cp >= 0x200b and cp <= 0x200f)
				or (cp >= 0x2028 and cp <= 0x202e) or (cp >= 0x2060 and cp <= 0x206f) or cp == 0xfeff):
			continue
		acceptable += char(cp)
		if acceptable.length() == 24:
			break
	return acceptable.strip_edges()


func can_start_local_practice() -> bool:
	return _role == Role.NONE and _peer == null


func is_host() -> bool:
	return _role == Role.HOST and _host_farewell_until == 0


func is_running() -> bool:
	return _host_farewell_until == 0 and not _match.is_empty() and _result.is_empty()


func local_seat() -> int:
	return 0 if is_host() else (1 if _role == Role.GUEST else -1)


func seat_connected(seat: int) -> bool:
	if is_host():
		return seat == 0 or (seat == 1 and _guest_peer > 0)
	if _role != Role.GUEST or not _admitted:
		return false
	var player: Dictionary = _lobby_cache.get("players", {}).get(seat, {})
	return bool(player.get("connected", false))


func is_world_ready(seat: int) -> bool:
	return seat >= 0 and seat <= 1 and _world_loaded[seat] and seat_connected(seat)


func world_pair_ready() -> bool:
	return is_world_ready(0) and is_world_ready(1)


func lobby() -> Dictionary:
	return _lobby_cache.duplicate(true)


func current_offer() -> Dictionary:
	var selected: Dictionary = _offers.get(0, {}) if is_host() else _offer
	return selected.duplicate(true)


func status() -> String:
	return _last_status


func status_detail() -> String:
	return _last_detail


func connection_report() -> Dictionary:
	return _connection_report.duplicate()


func clear_connection_report() -> void:
	if _connection_report.get("state", "") != "pending":
		_discard_connection_report()


func retry_connection() -> Error:
	if _peer != null or _recover_until > 0 or _admitted:
		return ERR_BUSY
	if _connection_report.get("state", "") != "failed" or not bool(_connection_report.get("retry", false)) or _retry_attempt.is_empty():
		return ERR_UNAVAILABLE
	if _role == Role.GUEST:
		return reconnect_last() # Active world/seat stays mounted during manual recovery.
	if _role != Role.NONE:
		return ERR_BUSY
	var again := _retry_attempt.duplicate()
	return _begin_join(str(again.endpoint), str(again.nick), str(again.boss), bool(again.resume))


func cancel_connection() -> bool:
	if _role == Role.GUEST and not _admitted:
		_reset_room()
		_discard_connection_report()
		_emit_status("offline", "")
		room_closed.emit("")
		return true
	if _role == Role.NONE and not _connection_report.is_empty():
		_discard_connection_report()
		_emit_status("offline", "")
		return true
	return false


func invite_address() -> String:
	return "%s:%d" % [_ip, _port] if is_host() else ""


func can_reconnect() -> bool:
	return not _disk.is_empty() or (_role == Role.GUEST and not _guest_token.is_empty())


func reconnect_address() -> String:
	return "%s:%d" % [_disk.get("ip", ""), _disk.get("port", PORT)] if can_reconnect() else ""


static func available_arenas() -> Array[String]:
	var arenas: Array[String] = ["citadel"]
	if ResourceLoader.exists(FROSTKEEP_RESOURCE, "PackedScene"):
		arenas.append("frostkeep")
	if ResourceLoader.exists(SUN_PALACE_RESOURCE, "PackedScene"):
		arenas.append("sun_palace")
	if ResourceLoader.exists(SKY_TERRACE_RESOURCE, "PackedScene"):
		arenas.append("sky_terrace")
	if ResourceLoader.exists(ASTRAL_BOROUGH_RESOURCE, "PackedScene"):
		arenas.append("astral_borough")
	return arenas


static func daily_setup(day: String = "") -> Dictionary:
	if day.is_empty():
		day = Time.get_date_string_from_system(true)
	if day.length() != 10 or day[4] != "-" or day[7] != "-":
		return {}
	var year := day.substr(0, 4)
	var month := day.substr(5, 2)
	var date := day.substr(8, 2)
	if not year.is_valid_int() or not month.is_valid_int() or not date.is_valid_int():
		return {}
	if int(year) < 1970 or int(month) < 1 or int(month) > 12 or int(date) < 1 or int(date) > 31:
		return {}
	if day != "%04d-%02d-%02d" % [int(year), int(month), int(date)]:
		return {}
	# Use explicit byte order, not platform hash() or the guest's local date.
	var bytes := ("%s|%d|%s" % [DAILY_RULE_SALT, DAILY_RULESET, day]).sha256_buffer()
	var seed := ((int(bytes[0]) << 24) | (int(bytes[1]) << 16) | (int(bytes[2]) << 8) | int(bytes[3])) & 0x7fffffff
	return {"challenge_day": day, "seed": maxi(1, seed), "arena_id": DAILY_ARENA, "mode": "quick", "difficulty": 2}


func configure_daily(enabled: bool) -> Error:
	if not is_host() or not _match.is_empty():
		return ERR_UNAUTHORIZED
	if enabled == _daily:
		if _daily:
			_refresh_daily_day()
		return OK
	if enabled:
		var setup := daily_setup()
		if setup.is_empty():
			return ERR_UNAVAILABLE
		_normal_rules = {"mode": _mode, "difficulty": _difficulty, "arena_id": _arena_id}
		_daily = true
		_apply_daily_setup(setup)
	else:
		_daily = false
		_challenge_day = ""
		_daily_seed = 0
		_next_day_check = 0
		_mode = str(_normal_rules.get("mode", "classic"))
		_difficulty = int(_normal_rules.get("difficulty", 2))
		_arena_id = str(_normal_rules.get("arena_id", "citadel"))
		if _mode == "endless" and not _endless_unlocked:
			_mode = "classic"
		if _difficulty == 4 and not _nightmare_unlocked:
			_difficulty = 3
		if not available_arenas().has(_arena_id):
			_arena_id = "citadel"
		_normal_rules.clear()
	_clear_ready_for_rules()
	return OK


func _apply_daily_setup(setup: Dictionary) -> void:
	_challenge_day = str(setup.challenge_day)
	_daily_seed = int(setup.seed)
	_arena_id = str(setup.arena_id)
	_mode = str(setup.mode)
	_difficulty = int(setup.difficulty)
	_next_day_check = Time.get_ticks_msec() + 950


func _refresh_daily_day(test_date: String = "") -> bool:
	if not is_host() or not _daily or not _match.is_empty():
		return false
	_next_day_check = Time.get_ticks_msec() + 950
	var setup := daily_setup(test_date)
	if setup.is_empty() or setup.challenge_day == _challenge_day:
		return false
	_apply_daily_setup(setup)
	_clear_ready_for_rules()
	return true


func set_nightmare_unlocked(unlocked: bool) -> void:
	_nightmare_unlocked = unlocked
	if is_host() and _match.is_empty() and not unlocked and _difficulty == 4:
		configure(_mode, 3)


func set_endless_unlocked(unlocked: bool) -> void:
	_endless_unlocked = unlocked
	if is_host() and _match.is_empty() and not unlocked and _mode == "endless":
		configure("classic", _difficulty)


func set_draft_unlocks(ids: Array[String]) -> bool:
	return set_local_loadout(ids, _local_openings)


func set_local_loadout(packs: Array[String], openings: Dictionary) -> bool:
	if not _match.is_empty() or not _valid_packs(packs) or openings.size() > BOSS_IDS.size():
		return false
	for hero: Variant in openings:
		if not hero is String or not openings[hero] is String or not _opening_rules.get(hero, []).has(openings[hero]):
			return false
	_local_drafts = packs.duplicate()
	_local_openings = openings.duplicate()
	if is_host():
		_host_set_packs(0, _wire_loadout(str(_players[0].boss)))
	elif _role == Role.GUEST and _admitted:
		_guest_packs.rpc_id(SERVER, _wire_loadout(_boss))
	return true


# Old/standard loadouts remain a simple array of zero to two pack IDs. An
# explicit mastery selection appends just the active hero's choice to the same
# private reliable payload; never send a player's other heroes or XP.
func _wire_loadout(hero: String) -> Array:
	var wire: Array = []
	wire.append_array(_local_drafts)
	var selected := str(_local_openings.get(hero, ""))
	if not selected.is_empty():
		wire.append({"opening_style": selected})
	return wire


func _decode_loadout(wire: Array, hero: String) -> Dictionary:
	if wire.size() > 3:
		return {}
	var packs: Array = wire.duplicate()
	var style := ""
	if not packs.is_empty() and packs.back() is Dictionary:
		var choice: Dictionary = packs.pop_back()
		if choice.size() != 1 or not choice.get("opening_style") is String or not _opening_rules.get(hero, []).has(choice.opening_style):
			return {}
		style = str(choice.opening_style)
	if not _valid_packs(packs):
		return {}
	return {"draft_unlocks": packs, "opening_style": style}


func start_host(nickname: String, boss: String, mode: String = "quick", difficulty: int = 2, bind_ip: String = "", port: int = PORT, arena_id: String = "citadel") -> Error:
	if _guest_lobby_farewell_until > 0:
		return _attempt_error(ERR_BUSY, "host", "transport", "seat_closing")
	if _role != Role.NONE:
		return ERR_ALREADY_IN_USE
	_discard_connection_report()
	var clean := sanitize_nickname(nickname)
	if clean.is_empty() or not _playable.has(boss) or not MODES.has(mode) or difficulty < 1 or difficulty > 4:
		return _attempt_error(ERR_INVALID_PARAMETER, "host", "address", "invalid_selection")
	if difficulty == 4 and not _nightmare_unlocked:
		return _problem(ERR_UNAUTHORIZED, "Кошмарная сложность откроется после первой победы.")
	if mode == "endless" and not _endless_unlocked:
		return _problem(ERR_UNAUTHORIZED, "Бесконечный режим откроется после первой победы.")
	if not available_arenas().has(arena_id):
		return _problem(ERR_UNAVAILABLE, "Выбранная арена недоступна в этой сборке.")
	if bind_ip.is_empty():
		bind_ip = recommended_bind()
	if not local_addresses().any(func(entry: Dictionary) -> bool: return entry.ip == bind_ip) or port < 1 or port > 65535:
		return _attempt_error(ERR_INVALID_PARAMETER, "host", "address", "invalid_address")
	var net := ENetMultiplayerPeer.new()
	net.set_bind_ip(bind_ip)
	var error := net.create_server(port, 3, 3)
	if error != OK:
		return _attempt_error(error, "host", "transport", "bind_failed")
	_role = Role.HOST
	_ip = bind_ip
	_port = port
	_mode = mode
	_arena_id = arena_id
	_difficulty = difficulty
	_room_id = Crypto.new().generate_random_bytes(12).hex_encode()
	_players[0] = _member(clean, boss, _wire_loadout(boss))
	_players[1] = {}
	_attach(net)
	_emit_status("hosting", "Лобби открыто. Отправьте напарнику адрес " + invite_address() + ".")
	seat_status_changed.emit(0, true)
	_broadcast_lobby()
	return OK


func join_host(endpoint: String, nickname: String, boss: String) -> Error:
	return _begin_join(endpoint, nickname, boss, false)


func _begin_join(endpoint: String, nickname: String, boss: String, resume: bool) -> Error:
	var operation := "resume" if resume else "join"
	if _guest_lobby_farewell_until > 0:
		return _attempt_error(ERR_BUSY, operation, "transport", "seat_closing")
	if _role != Role.NONE:
		return ERR_ALREADY_IN_USE
	_discard_connection_report()
	var parsed := parse_endpoint(endpoint)
	if parsed.is_empty():
		return _attempt_error(ERR_INVALID_PARAMETER, operation, "address", "invalid_address")
	var clean := sanitize_nickname(nickname)
	if clean.is_empty() or not _playable.has(boss):
		return _attempt_error(ERR_INVALID_PARAMETER, operation, "address", "invalid_selection")
	_nick = clean
	_boss = boss
	_ip = str(parsed.ip)
	_port = int(parsed.port)
	_guest_token = str(_disk.get("token", "")) if _disk.get("ip") == _ip and _disk.get("port") == _port else ""
	if resume and _guest_token.is_empty():
		return _attempt_error(ERR_UNAVAILABLE, operation, "restore", "seat_missing")
	# A replay with a matching saved place may only restore it. A deliberate new
	# Join is still separate and may enter a new room at the same address.
	_remember_attempt(resume or not _guest_token.is_empty())
	_role = Role.GUEST
	_resume_only = resume
	_recover_until = Time.get_ticks_msec() + RETRY_MS if resume else 0
	_join_issue.clear()
	var error := _connect_guest()
	if error != OK:
		var stage := str(_join_issue.stage)
		var code := str(_join_issue.code)
		if stage == "address":
			_end_join(operation, stage, code, "error", true)
		else:
			_fail_join(stage, code)
		return error
	_emit_status("recovering" if resume else "connecting", "Возвращаем вас в комнату…" if resume else "Подключаемся к ведущему…")
	return OK


func reconnect_last() -> Error:
	if _role == Role.GUEST and not _admitted:
		if _peer != null or _recover_until > 0:
			return ERR_BUSY # Do not extend or replace the active attempt on repeated clicks.
		if not _guest_token.is_empty():
			_resume_only = true
			_remember_attempt(true)
			_join_issue.clear()
			_recover_until = Time.get_ticks_msec() + RETRY_MS
			_retry_at = Time.get_ticks_msec()
			_set_attempt("resume", "pending", "transport", "retry_wait")
			_emit_status("recovering", "Возвращаем вас в комнату…")
			return OK
	if _role != Role.NONE:
		return ERR_UNAVAILABLE
	if _disk.is_empty():
		_discard_connection_report()
		return _attempt_error(ERR_UNAVAILABLE, "resume", "restore", "seat_missing")
	return _begin_join(reconnect_address(), str(_disk.get("nick", "Напарник")), str(_disk.get("boss", "mortis")), true)


static func _route_available(ip: String) -> bool:
	var kind := address_kind(ip)
	if kind == "loopback":
		return true
	if kind.is_empty():
		return false
	# A 26.x destination is only offered over an installed local 26.x interface.
	# We never create a tunnel, resolve a hostname, alter routes or probe a public server.
	return local_addresses().any(func(item: Dictionary) -> bool: return item.kind == kind)

func set_ready(value: bool) -> bool:
	if not _match.is_empty() or local_seat() < 0:
		return false
	if is_host():
		return _host_set_ready(0, value)
	if not _admitted:
		return false
	_guest_ready.rpc_id(SERVER, value, int(_lobby_cache.get("revision", 0)))
	return true


func set_identity(nickname: String, boss: String) -> bool:
	var clean := sanitize_nickname(nickname)
	if clean.is_empty() or not _playable.has(boss) or not _match.is_empty() or local_seat() < 0:
		return false
	if is_host():
		return _host_set_identity(0, clean, boss)
	if not _admitted:
		return false
	_guest_identity.rpc_id(SERVER, clean, boss)
	# Same reliable channel: validate against the new hero. The host already
	# clears the old selection on an accepted boss change.
	if _local_openings.has(boss):
		_guest_packs.rpc_id(SERVER, _wire_loadout(boss))
	return true


func configure(mode: String, difficulty: int) -> Error:
	if not is_host() or not _match.is_empty() or _daily:
		return ERR_UNAUTHORIZED
	if not MODES.has(mode) or difficulty < 1 or difficulty > 4:
		return ERR_INVALID_PARAMETER
	if (difficulty == 4 and not _nightmare_unlocked) or (mode == "endless" and not _endless_unlocked):
		return ERR_UNAUTHORIZED
	if mode != _mode or difficulty != _difficulty:
		_mode = mode
		_difficulty = difficulty
		_clear_ready_for_rules()
	return OK


func configure_arena(id: String) -> Error:
	if not is_host() or not _match.is_empty() or _daily:
		return ERR_UNAUTHORIZED
	if not ARENAS.has(id):
		return ERR_INVALID_PARAMETER
	if not available_arenas().has(id):
		return ERR_UNAVAILABLE
	if _arena_id != id:
		_arena_id = id
		_clear_ready_for_rules()
	return OK


func _clear_ready_for_rules() -> void:
	_lobby_revision += 1
	for peer: Dictionary in _players.values():
		if not peer.is_empty():
			peer.ready = false
	_broadcast_lobby()


func request_start() -> bool:
	if not is_host() or not _match.is_empty() or _guest_peer <= 0:
		return false
	# Midnight cannot start a different seed on already-consented Ready flags.
	if _daily and _refresh_daily_day():
		return false
	for entry: Dictionary in _players.values():
		if not entry.get("ready", false):
			return false
	_previous_result.clear()
	_round += 1
	_world_loaded = [false, false]
	_match = {
		"match_id": "%s:%d" % [_room_id, _round],
		"mode": _mode, "difficulty": _difficulty, "seed": _daily_seed if _daily else randi(), "arena_id": _arena_id,
		"players": {0: _match_player(0), 1: _match_player(1)},
	}
	if _daily:
		_match["challenge_day"] = _challenge_day
	_host_input_sequence = -1
	_peer_input_sequence = -1
	_next_input_at = 0
	_next_action_at.clear()
	_broadcast_lobby()
	_match_remote.rpc_id(_guest_peer, _guest_config())
	_emit_status("match", "")
	match_started.emit(_match.duplicate(true))
	return true


func release_disconnected_guest() -> bool:
	if not is_host() or not _match.is_empty() or _guest_peer > 0 or not _players.has(1) or _players[1].is_empty():
		return false
	_players[1] = {}
	_host_token = ""
	_previous_result.clear()
	_reserve_until = 0
	_broadcast_lobby()
	return true


func submit_input(data: Dictionary) -> void:
	if not is_running() or not seat_connected(1):
		return
	if is_host():
		if _valid_input(data) and int(data.seq) > _host_input_sequence:
			_host_input_sequence = int(data.seq)
			input_received.emit(0, data)
	elif _admitted:
		_input_remote.rpc_id(SERVER, str(_match.match_id), data)


func publish_snapshot(snapshot: Dictionary) -> void:
	if not is_host() or _match.is_empty() or not _result.is_empty():
		return
	# The local HUD does not wait on packet encoding or the remote seat.
	snapshot_received.emit(snapshot)
	var raw := var_to_bytes(snapshot)
	if raw.is_empty() or raw.size() > STATE_BYTES:
		return
	var wire := raw
	var raw_size := 0
	if raw.size() > CHUNK_BYTES:
		var compact := raw.compress(FileAccess.COMPRESSION_ZSTD)
		if not compact.is_empty() and compact.size() + 16 < raw.size():
			wire = compact
			raw_size = raw.size()
	if wire.size() > WIRE_BYTES:
		return
	_snapshot_sequence += 1
	_tx_wire = wire
	_tx_raw_size = raw_size
	if _guest_peer > 0:
		_send_frame(_guest_peer, false)


func repeat_world_baseline() -> void:
	if is_host() and is_running() and _guest_peer > 0 and not _tx_wire.is_empty():
		_send_frame(_guest_peer, true)


func _send_frame(peer: int, baseline: bool) -> void:
	var bytes := _tx_wire.size()
	for offset in range(0, bytes, CHUNK_BYTES):
		var part := floori(float(offset) / CHUNK_BYTES)
		var payload := _tx_wire.slice(offset, mini(offset + CHUNK_BYTES, bytes))
		if baseline:
			_baseline_remote.rpc_id(peer, str(_match.match_id), _snapshot_sequence, part, bytes, _tx_raw_size, payload)
		else:
			_snapshot_remote.rpc_id(peer, str(_match.match_id), _snapshot_sequence, part, bytes, _tx_raw_size, payload)


func _clear_assembly() -> void:
	_rx_base.clear()
	_rx_live.clear()


func publish_offer(seat: int, offer: Dictionary) -> bool:
	if not is_host() or not is_running() or seat < 0 or seat > 1:
		return false
	if not offer.is_empty():
		var cards: Variant = offer.get("cards")
		var offer_id: Variant = offer.get("offer_id")
		if not cards is Array or cards.size() != 3 or not offer_id is String or offer_id.is_empty() or offer_id.length() > 96:
			return false
		for card: Variant in cards:
			if not card is Dictionary or not card.get("id") is String or str(card.id).length() > 96:
				return false
	_offers[seat] = offer.duplicate(true)
	if seat == 0:
		offer_received.emit(offer.duplicate(true))
	elif _guest_peer > 0:
		_offer_remote.rpc_id(_guest_peer, str(_match.match_id), offer)
	return true


func submit_upgrade(offer_id: String, card_id: String) -> bool:
	if not is_running() or local_seat() < 0 or not _contains_card(current_offer(), offer_id, card_id):
		return false
	if is_host():
		return _host_upgrade(0, offer_id, card_id)
	if not _admitted or not _offer_pending.is_empty():
		return false
	_offer_pending = offer_id
	if rpc_id(SERVER, "_upgrade_remote", str(_match.match_id), offer_id, card_id) != OK:
		_offer_pending = ""
		return false
	return true


func submit_action(kind: String, data: Dictionary = {}) -> bool:
	if not is_running() or not _valid_action(kind, data):
		return false
	if is_host():
		if kind == "world_ready":
			return _host_world_ready(0)
		action_received.emit(0, kind, data)
		return true
	if not _admitted:
		return false
	_action_remote.rpc_id(SERVER, str(_match.match_id), kind, data)
	return true


func _host_world_ready(seat: int) -> bool:
	if not is_host() or not is_running() or not seat_connected(seat):
		return false
	if not _world_loaded[seat]:
		_world_loaded[seat] = true
		_send_loaded()
		world_readiness_changed.emit(seat, true)
	return true


func _send_loaded() -> void:
	if is_host() and _guest_peer > 0 and not _match.is_empty():
		_world_remote.rpc_id(_guest_peer, str(_match.match_id), _world_loaded[0], _world_loaded[1])


func publish_match_end(result: Dictionary) -> bool:
	if not is_host() or _match.is_empty() or not _result.is_empty() or result.is_empty():
		return false
	_result = result.duplicate(true)
	_result["match_id"] = _match.match_id
	_result["arena_id"] = str(_match.get("arena_id", "citadel"))
	if _match.has("challenge_day"):
		_result["challenge_day"] = str(_match.challenge_day)
	_offers.clear()
	offer_received.emit({})
	if _guest_peer > 0:
		_result_remote.rpc_id(_guest_peer, str(_match.match_id), _result)
	_broadcast_lobby()
	_emit_status("finished", "")
	match_ended.emit(_result.duplicate(true))
	return true


func return_to_lobby() -> bool:
	if not is_host() or _result.is_empty():
		return false
	# A disconnected guest may never have received the final reliable packet.
	# Parking only this room's final receipt lets its original seat bank the
	# result from the lobby rather than reopening the old match or its UI.
	_previous_result = _result.duplicate(true) if not str(_result.get("run_id", "")).is_empty() else {}
	_match.clear()
	_world_loaded = [false, false]
	_result.clear()
	_tx_wire = PackedByteArray()
	_tx_raw_size = 0
	_clear_assembly()
	_lobby_revision += 1
	for player: Dictionary in _players.values():
		if not player.is_empty():
			player.ready = false
	# In the same reliable channel, send the authoritative reset before the
	# client's return handler opens the lobby or takes a new Ready action.
	_broadcast_lobby()
	if _guest_peer > 0:
		_return_remote.rpc_id(_guest_peer)
		# Local listeners are now free to leave or close the window. Hand the
		# queued reliable room transition to ENet before notifying them.
		_flush()
	_emit_status("hosting", "Лобби открыто. Оба игрока могут подготовиться к новому забегу.")
	lobby_returned.emit()
	return true


func leave(retain_reconnect: bool = true) -> void:
	if _host_farewell_until > 0 or _guest_lobby_farewell_until > 0:
		return
	_discard_connection_report()
	var had_room := _role != Role.NONE
	var retain := retain_reconnect and not _match.is_empty()
	if is_host():
		if _guest_peer > 0:
			# ENet disconnect can otherwise preempt a reliable RPC in the same
			# receive poll. Retire the room locally now and leave the held socket
			# live briefly so the existing authority notice can be processed.
			_host_farewell_until = Time.get_ticks_msec() + HOST_FAREWELL_MS
			_close_remote.rpc_id(_guest_peer, AttemptReport.CLOSED)
			_flush()
			_emit_status("offline", "")
			room_closed.emit("")
			return
	elif _role == Role.GUEST:
		if _admitted:
			_depart_remote.rpc_id(SERVER)
			_flush()
			if _match.is_empty():
				# This is an intentional pregame exit, not a lost battle seat.
				# Keep the old socket just long enough for the existing departure
				# to arrive, without accepting any further room state locally.
				_guest_lobby_farewell_until = Time.get_ticks_msec() + GUEST_LOBBY_FAREWELL_MS
				_role = Role.NONE
				_admitted = false
				_guest_token = ""
				forget_reconnect()
				_emit_status("offline", "")
				room_closed.emit("")
				return
		if not retain and (_admitted or not retain_reconnect):
			forget_reconnect() # Abandoning an unadmitted attempt is not leaving the old seat.
	_reset_room()
	_emit_status("offline", "")
	if had_room:
		room_closed.emit("")


func forget_reconnect() -> void:
	if _disk.is_empty():
		return
	_disk.clear()
	if FileAccess.file_exists(TICKET_PATH):
		DirAccess.remove_absolute(TICKET_PATH)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _host_farewell_until > 0:
		if now >= _host_farewell_until:
			_reset_room()
		return
	if _guest_lobby_farewell_until > 0:
		if now >= _guest_lobby_farewell_until:
			_reset_room()
			_emit_status("offline", "")
		return
	if _rx_live.expires > 0 and now > _rx_live.expires:
		_rx_live.clear()
	if _rx_base.expires > 0 and now > _rx_base.expires:
		_rx_base.clear()
	if is_host():
		if _daily and _match.is_empty() and now >= _next_day_check:
			_refresh_daily_day()
		for id: Variant in _kick_at.keys():
			if now > int(_kick_at[id]):
				_kick_at.erase(id)
				if multiplayer.get_peers().has(int(id)):
					_peer.disconnect_peer(int(id))
		for id: Variant in _waiting.keys():
			if now > int(_waiting[id]):
				_waiting.erase(id)
				_reject_peer(int(id), AttemptReport.WAITING)
		if _guest_peer == 0 and _reserve_until > 0 and now > _reserve_until and _match.is_empty():
			release_disconnected_guest()
		if _guest_peer > 0 and now >= _next_lobby_at:
			_broadcast_lobby()
	elif _role == Role.GUEST and not _admitted:
		if _recover_until > 0 and now >= _recover_until:
			_finish_recovery_timeout()
			return
		if _deadline > 0 and now >= _deadline:
			_fail_join(_join_stage, "no_response" if _join_stage == "transport" else "handshake_timeout")
			return
		if _retry_at > 0 and now >= _retry_at and _peer == null and _recover_until > now:
			_retry_at = 0
			if _connect_guest() != OK:
				_retry_at = now + 2300
				_set_attempt("resume", "pending", str(_join_issue.stage), "retry_wait")


func _member(nickname: String, boss: String, drafts: Array = []) -> Dictionary:
	var member: Dictionary = _decode_loadout(drafts, boss)
	member.merge({"nickname": nickname, "boss": boss, "ready": false})
	return member


func _match_player(seat: int) -> Dictionary:
	var player := _public_player(seat)
	var stored: Dictionary = _players.get(seat, {})
	player["draft_unlocks"] = stored.get("draft_unlocks", []).duplicate()
	if not _daily and not str(stored.get("opening_style", "")).is_empty():
		player["opening_style"] = stored.opening_style
	return player


func _guest_config() -> Dictionary:
	if _match.is_empty():
		return {}
	var config := _match.duplicate(true)
	config.players[0]["draft_unlocks"] = []
	return config


static func _valid_packs(ids: Array) -> bool:
	if ids.size() > 2:
		return false
	var seen := {}
	for id: Variant in ids:
		if not id is String or not DRAFT_PACKS.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true


func _host_set_packs(seat: int, ids: Array) -> bool:
	if not _match.is_empty() or not seat_connected(seat):
		return false
	var player: Dictionary = _players.get(seat, {})
	var loadout := _decode_loadout(ids, str(player.get("boss", "")))
	if player.is_empty() or loadout.is_empty():
		return false
	if player.get("draft_unlocks", []) != loadout.draft_unlocks or str(player.get("opening_style", "")) != str(loadout.opening_style):
		player.merge(loadout, true)
		player.ready = false
		_lobby_revision += 1
		_broadcast_lobby()
	return true


func _public_player(seat: int) -> Dictionary:
	var ret: Dictionary = _players.get(seat, {}).duplicate()
	if not ret.is_empty():
		ret.erase("draft_unlocks")
		# The equipped move for this lobby hero is visible to the pair, like
		# the hero itself. Other heroes, private packs and XP stay private.
		if _daily or str(ret.get("opening_style", "")).is_empty():
			ret.erase("opening_style")
		ret["connected"] = seat_connected(seat)
		ret["ping_ms"] = 0 if seat == 0 else _ping()
	return ret


func _ping() -> int:
	if _peer == null or _guest_peer <= 0:
		return -1
	var connection := _peer.get_peer(_guest_peer)
	if not is_instance_valid(connection):
		return -1
	return maxi(0, roundi(connection.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))


func _make_lobby() -> Dictionary:
	return {"room_id": _room_id, "invite": invite_address(), "mode": _mode, "difficulty": _difficulty, "arena_id": _arena_id,
		"daily": _daily, "challenge_day": _challenge_day, "running": not _match.is_empty() and _result.is_empty(), "finished": not _result.is_empty(), "revision": _lobby_revision,
		"players": {0: _public_player(0), 1: _public_player(1)}}


func _broadcast_lobby() -> void:
	_next_lobby_at = Time.get_ticks_msec() + 1900
	_lobby_cache = _make_lobby()
	if _guest_peer > 0:
		_lobby_remote.rpc_id(_guest_peer, _lobby_cache)
	lobby_updated.emit(_lobby_cache.duplicate(true))


func _host_set_ready(seat: int, checked: bool) -> bool:
	if not _match.is_empty() or not seat_connected(seat) or not _players.has(seat):
		return false
	if _players[seat].ready != checked:
		_players[seat].ready = checked
		_broadcast_lobby()
	return true


func _host_set_identity(seat: int, clean: String, boss: String) -> bool:
	if not _match.is_empty() or not seat_connected(seat) or clean.is_empty() or not _playable.has(boss):
		return false
	if _players[seat].nickname != clean or _players[seat].boss != boss:
		var player: Dictionary = _players[seat]
		if player.boss != boss:
			player["opening_style"] = str(_local_openings.get(boss, "")) if seat == 0 else ""
		player.nickname = clean
		player.boss = boss
		player.ready = false
		_lobby_revision += 1
		var other: Dictionary = _players.get(1 - seat, {})
		if not other.is_empty():
			other.ready = false
		_broadcast_lobby()
	return true


func _connect_guest() -> Error:
	if not _route_available(_ip):
		_join_issue = {"stage": "address", "code": "route_unavailable"}
		return ERR_UNAVAILABLE
	var net := ENetMultiplayerPeer.new()
	var error := net.create_client(_ip, _port, 3)
	if error != OK:
		_join_issue = {"stage": "transport", "code": "transport_start"}
		return error
	_join_stage = "transport"
	_attach(net)
	_deadline = Time.get_ticks_msec() + HANDSHAKE_MS
	_set_attempt(_join_operation(), "pending", "transport", "connecting")
	return OK


func _attach(net: ENetMultiplayerPeer) -> void:
	var scene_multiplayer := multiplayer as SceneMultiplayer
	if scene_multiplayer:
		scene_multiplayer.server_relay = false
		scene_multiplayer.allow_object_decoding = false
	_peer = net
	multiplayer.multiplayer_peer = net


func _flush() -> void:
	if _peer and _peer.get_host():
		_peer.get_host().flush()


func _drop_transport() -> void:
	_deadline = 0
	var old := _peer
	_peer = null
	if old != null:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		old.close()


func _reset_room() -> void:
	_role = Role.NONE
	_host_farewell_until = 0
	_guest_lobby_farewell_until = 0
	_drop_transport()
	_guest_peer = 0
	_waiting.clear()
	_kick_at.clear()
	_lobby_revision = 0
	_arena_id = "citadel"
	_daily = false
	_challenge_day = ""
	_daily_seed = 0
	_normal_rules.clear()
	_next_day_check = 0
	_players.clear()
	_match.clear()
	_previous_result.clear()
	_world_loaded = [false, false]
	_result.clear()
	_offers.clear()
	_offer.clear()
	_offer_pending = ""
	_lobby_cache.clear()
	_tx_wire = PackedByteArray()
	_tx_raw_size = 0
	_clear_assembly()
	_snapshot_sequence = 0
	_seen_snapshot = -1
	_host_input_sequence = -1
	_peer_input_sequence = -1
	_next_input_at = 0
	_next_action_at.clear()
	_next_control_at = 0
	_round = 0
	_recover_until = 0
	_retry_at = 0
	_reserve_until = 0
	_room_id = ""
	_host_token = ""
	_guest_token = ""
	_admitted = false
	_resume_only = false
	_join_stage = "transport"
	_join_issue.clear()


func _join_operation() -> String:
	return "resume" if _resume_only else "join"


func _remember_attempt(resume: bool) -> void:
	_retry_attempt = {"endpoint": "%s:%d" % [_ip, _port], "nick": _nick, "boss": _boss, "resume": resume}


func _set_attempt(operation: String, state: String, stage: String, code: String, retry: bool = false) -> void:
	var next := AttemptReport.make(operation, state, stage, code, retry and not _retry_attempt.is_empty())
	if _connection_report != next:
		_connection_report = next
		connection_report_changed.emit(connection_report())


func _discard_connection_report() -> void:
	_retry_attempt.clear()
	if not _connection_report.is_empty():
		_connection_report = {}
		connection_report_changed.emit({})


func _attempt_error(error: Error, operation: String, stage: String, code: String) -> Error:
	_set_attempt(operation, "failed", stage, code)
	return _problem(error, AttemptReport.message(code))


func _end_join(operation: String, stage: String, code: String, status_name: String, retry: bool) -> void:
	_reset_room()
	if not retry:
		_retry_attempt.clear()
	_set_attempt(operation, "failed", stage, code, retry)
	var detail := AttemptReport.message(code)
	_emit_status(status_name, detail)
	room_closed.emit(detail)


func _finish_recovery_timeout() -> void:
	# Keep the original in-memory place and any mounted run. A manual retry
	# starts a new bounded window with the same seat, never ordinary admission.
	var stage := str(_join_issue.get("stage", _join_stage))
	var code := str(_join_issue.get("code", "no_response" if _join_stage == "transport" else "handshake_timeout"))
	_retry_at = 0
	_recover_until = 0
	_drop_transport()
	_set_attempt("resume", "failed", stage, code, true)
	_emit_status("unreachable", AttemptReport.message(code))


func _problem(error: Error, detail: String) -> Error:
	_emit_status("error", detail)
	return error


func _emit_status(status_name: String, detail: String) -> void:
	if _last_status == status_name and _last_detail == detail:
		return
	_last_status = status_name
	_last_detail = detail
	connection_status_changed.emit(status_name, detail)


func _from_guest() -> bool:
	return is_host() and _guest_peer > 0 and multiplayer.get_remote_sender_id() == _guest_peer


func _for_match(id: String) -> bool:
	return not _match.is_empty() and _match.get("match_id") == id


func _can_control() -> bool:
	var now := Time.get_ticks_msec()
	if now < _next_control_at:
		return false
	_next_control_at = now + 70
	return true


func _tune_peer(id: int) -> void:
	var connection := _peer.get_peer(id) if _peer else null
	if is_instance_valid(connection):
		connection.ping_interval(500)
		connection.set_timeout(16, 3000, 8500)


func _on_peer_connected(id: int) -> void:
	if _host_farewell_until > 0:
		if _peer and id != _guest_peer:
			_peer.disconnect_peer(id, true)
		return
	if not is_host() or _peer == null:
		return
	var info := _peer.get_peer(id)
	var kind := address_kind(info.get_remote_address()) if is_instance_valid(info) else ""
	if kind.is_empty() or kind != address_kind(_ip):
		_peer.disconnect_peer(id, true)
		return
	_tune_peer(id)
	_waiting[id] = Time.get_ticks_msec() + HANDSHAKE_MS


func _on_connected() -> void:
	if _role != Role.GUEST or _admitted or _peer == null:
		return
	_tune_peer(SERVER)
	_join_stage = "restore" if _resume_only else "room"
	if rpc_id(SERVER, "_hello", PROTOCOL, _nick, _boss, _guest_token, _wire_loadout(_boss), _resume_only) != OK:
		_fail_join(_join_stage, "handshake_failed")
		return
	_set_attempt(_join_operation(), "pending", _join_stage, "restoring" if _resume_only else "checking_room")


func _on_connection_failed() -> void:
	if _role == Role.GUEST and not _admitted and _peer != null:
		_fail_join(_join_stage, "no_response" if _join_stage == "transport" else "handshake_failed")


func _on_server_disconnected() -> void:
	if _role != Role.GUEST or _peer == null:
		return
	if not _admitted:
		_fail_join(_join_stage, "connection_ended" if _join_stage == "transport" else "handshake_failed")
		return
	_admitted = false
	_resume_only = true
	_remember_attempt(true)
	_join_issue = {"stage": "transport", "code": "connection_ended"}
	for seat in [0, 1]:
		if _world_loaded[seat]:
			_world_loaded[seat] = false
			world_readiness_changed.emit(seat, false)
	# A reliable pick may still be queued on the dead connection. The old
	# HUD must not keep waiting for it or offer it again before the host
	# confirms whether this private offer is still open on the new link.
	var had_offer := not _offer.is_empty() or not _offer_pending.is_empty()
	_offer.clear()
	_offer_pending = ""
	_clear_assembly()
	_drop_transport()
	_recover_until = Time.get_ticks_msec() + RETRY_MS
	_retry_at = Time.get_ticks_msec() + 750
	_set_attempt("resume", "pending", "transport", "retry_wait")
	seat_status_changed.emit(0, false)
	seat_status_changed.emit(1, false)
	_emit_status("recovering", "Связь потеряна. Ищем прежнюю комнату…")
	if had_offer:
		offer_received.emit({})


func _fail_join(stage: String, code: String) -> void:
	if _recover_until > 0:
		_join_issue = {"stage": stage, "code": code}
		if Time.get_ticks_msec() >= _recover_until:
			_finish_recovery_timeout()
			return
		_drop_transport()
		_retry_at = Time.get_ticks_msec() + 2150
		_set_attempt("resume", "pending", stage, "retry_wait")
		_emit_status("recovering", "Возвращаем вас в комнату…")
		return
	_end_join(_join_operation(), stage, code, "error", true)


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	_waiting.erase(id)
	_kick_at.erase(id)
	if id == _guest_peer:
		_guest_disconnected(false)


func _guest_disconnected(release: bool) -> void:
	if _guest_peer < 1:
		return
	_guest_peer = 0
	if _world_loaded[1]:
		_world_loaded[1] = false
		world_readiness_changed.emit(1, false)
	_peer_input_sequence = -1
	_next_input_at = 0
	_next_action_at.clear()
	if _players.has(1) and not _players[1].is_empty():
		_players[1].ready = false
	if _match.is_empty():
		if release:
			_players[1] = {}
			_host_token = ""
			_previous_result.clear()
			_reserve_until = 0
		else:
			_reserve_until = Time.get_ticks_msec() + RESERVATION_MS
		_players[0].ready = false
	seat_status_changed.emit(1, false)
	_broadcast_lobby()


func _reject_peer(id: int, detail: String, retryable: bool = false, stale_ticket: bool = false) -> void:
	if _peer == null or not multiplayer.get_peers().has(id):
		return
	_rejected.rpc_id(id, detail, retryable, stale_ticket)
	_flush()
	# A graceful disconnect may preempt an application packet in the same ENet poll.
	_kick_at[id] = Time.get_ticks_msec() + 300


func _owns_disk_ticket() -> bool:
	return not _guest_token.is_empty() and _disk.get("token") == _guest_token and _disk.get("ip") == _ip and _disk.get("port") == _port


func _load_ticket() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(TICKET_PATH) != OK:
		return {}
	var ip := str(cfg.get_value("seat", "ip", ""))
	var port := int(cfg.get_value("seat", "port", 0))
	var key := str(cfg.get_value("seat", "token", ""))
	var boss := str(cfg.get_value("seat", "boss", ""))
	if parse_endpoint("%s:%d" % [ip, port]).is_empty() or key.length() != 48 or not key.is_valid_hex_number() or not BOSS_IDS.has(boss):
		return {}
	return {"ip": ip, "port": port, "token": key, "boss": boss, "nick": str(cfg.get_value("seat", "nick", "Напарник"))}


func _store_ticket() -> void:
	_disk = {"ip": _ip, "port": _port, "token": _guest_token, "boss": _boss, "nick": _nick}
	var cfg := ConfigFile.new()
	for key: String in _disk:
		cfg.set_value("seat", key, _disk[key])
	cfg.save(TICKET_PATH)


static func _valid_input(data: Dictionary) -> bool:
	if data.size() > 22 or not data.get("seq") is int or int(data.seq) < 0 or int(data.seq) > 2_000_000_000:
		return false
	for name: Variant in data:
		if not name is String and not name is StringName:
			return false
		var value: Variant = data[name]
		match String(name):
			"seq":
				continue
			"move":
				if not value is Vector2 or not value.is_finite() or value.length_squared() > 1.21:
					return false
			"aim":
				if not value is Vector3 or not value.is_finite() or value.length_squared() > 1e10:
					return false
			"yaw", "pitch":
				if (not value is float and not value is int) or not is_finite(float(value)) or absf(float(value)) > 1e5:
					return false
			"held":
				if not value is int or value < 0 or value > 65535:
					return false
			_:
				if not INPUT_COUNTERS.has(String(name)) or not value is int or value < 0 or value > 2_000_000_000:
					return false
	return true


static func _valid_action(kind: String, data: Dictionary) -> bool:
	if not ACTIONS.has(kind) or data.size() > 5:
		return false
	if kind in ["world_ready", "rally"]:
		return data.is_empty()
	if kind == "team_choice":
		return data.size() == 2 and data.get("id") is String and not str(data.id).is_empty() and str(data.id).length() <= 80 and data.get("choice") is String and data.choice in ["normal", "risk"]
	if kind == "frame_seen":
		return data.size() == 1 and data.get("seq") is int and int(data.seq) > 0 and int(data.seq) <= 2_000_000_000
	if kind == "rally_reply":
		return data.size() == 1 and data.get("id") is int and int(data.id) > 0 and int(data.id) <= 2_000_000_000
	for key: Variant in data:
		if not key is String or key.length() > 24:
			return false
		var value: Variant = data[key]
		if value is String and value.length() <= 64:
			continue
		if value is int and absi(value) <= 1_000_000:
			continue
		if value is Vector3 and value.is_finite() and value.length_squared() <= 1e10:
			continue
		if value is Vector2 and value.is_finite() and value.length_squared() <= 1e10:
			continue
		return false
	return true


static func _contains_card(offer: Dictionary, offer_id: String, card_id: String) -> bool:
	if offer.is_empty() or offer.get("offer_id") != offer_id or offer_id.length() > 96 or card_id.length() > 96:
		return false
	for card: Dictionary in offer.get("cards", []):
		if card.get("id") == card_id:
			return true
	return false


func _host_upgrade(seat: int, offer_id: String, card_id: String) -> bool:
	if not is_running() or not _contains_card(_offers.get(seat, {}), offer_id, card_id):
		return false
	_offers.erase(seat)
	upgrade_chosen.emit(seat, offer_id, card_id)
	if seat == 0:
		offer_acknowledged.emit(offer_id, card_id)
	elif _guest_peer > 0:
		_ack_remote.rpc_id(_guest_peer, str(_match.get("match_id", "")), offer_id, card_id)
	return true


@rpc("any_peer", "call_remote", "reliable", 0)
func _hello(version: int, nickname: String, boss: String, token: String, drafts: Array, resume: bool) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if not _waiting.has(id):
		return
	_waiting.erase(id)
	if version != PROTOCOL:
		_reject_peer(id, AttemptReport.VERSION)
		return
	var returning := not _host_token.is_empty() and token == _host_token
	if resume and not returning:
		_reject_peer(id, AttemptReport.EXPIRED, false, true)
		return
	if _guest_peer > 0:
		var why := AttemptReport.CLOSING if returning else AttemptReport.FULL
		_reject_peer(id, why, returning)
		return
	if not returning and (not _match.is_empty() or not _players.get(1, {}).is_empty()):
		_reject_peer(id, AttemptReport.RESERVED)
		return
	var clean := sanitize_nickname(nickname)
	if not returning and (clean.is_empty() or not _playable.has(boss) or _decode_loadout(drafts, boss).is_empty()):
		_reject_peer(id, AttemptReport.INVALID_PLAYER)
		return
	if not returning:
		_previous_result.clear()
		_host_token = Crypto.new().generate_random_bytes(24).hex_encode()
		_players[1] = _member(clean, boss, drafts)
	_guest_peer = id
	_peer_input_sequence = -1
	_next_input_at = 0
	_next_action_at.clear()
	_next_control_at = 0
	_reserve_until = 0
	var welcome := _make_lobby()
	if returning and _match.is_empty() and not _previous_result.is_empty():
		welcome["_previous_result"] = _previous_result
	_welcome.rpc_id(id, welcome, _host_token, _guest_config(), returning)
	if not _match.is_empty():
		_send_loaded()
		if not _tx_wire.is_empty():
			_send_frame(id, true)
		_offer_remote.rpc_id(id, str(_match.match_id), _offers.get(1, {}))
		if not _result.is_empty():
			_result_remote.rpc_id(id, str(_match.match_id), _result)
	seat_status_changed.emit(1, true)
	_broadcast_lobby()


@rpc("authority", "call_remote", "reliable", 0)
func _welcome(incoming: Dictionary, token: String, config: Dictionary, returning: bool) -> void:
	if _role != Role.GUEST or _admitted or _peer == null:
		return
	if token.length() != 48 or not token.is_valid_hex_number():
		_fail_join(_join_stage, "handshake_failed")
		return
	if _resume_only and (not returning or token != _guest_token):
		_end_join("resume", "restore", "room_rejected", "rejected", true)
		return # Never replace the saved seat with an unconfirmed new admission.
	_admitted = true
	_resume_only = false
	_deadline = 0
	_retry_at = 0
	_recover_until = 0
	_guest_token = token
	var previous: Variant = incoming.get("_previous_result", {})
	_lobby_cache = incoming.duplicate()
	_lobby_cache.erase("_previous_result")
	_room_id = str(incoming.get("room_id", ""))
	var own: Dictionary = incoming.get("players", {}).get(1, {})
	_nick = str(own.get("nickname", _nick))
	_boss = str(own.get("boss", _boss))
	_store_ticket()
	_discard_connection_report()
	lobby_updated.emit(_lobby_cache.duplicate(true))
	if config.is_empty():
		if not _match.is_empty():
			_guest_return()
		_emit_status("lobby", "Вы вернулись в комнату." if returning else "Соединение установлено. Отметьте готовность.")
	else:
		_begin_guest_match(config)
		_emit_status("match", "Связь восстановлена." if returning else "")
	seat_status_changed.emit(0, true)
	seat_status_changed.emit(1, true)
	if returning and config.is_empty() and previous is Dictionary and not previous.is_empty() and str(previous.get("match_id", "")).begins_with(_room_id + ":"):
		previous_result_received.emit(previous.duplicate(true))


@rpc("authority", "call_remote", "reliable", 0)
func _rejected(detail: String, retryable: bool, stale_ticket: bool) -> void:
	if _role != Role.GUEST or _admitted or _peer == null:
		return
	var code := AttemptReport.known_refusal(detail, retryable, stale_ticket and _resume_only, _resume_only or _owns_disk_ticket())
	var stage := "restore" if code in ["seat_closing", "seat_expired"] or (code == "handshake_timeout" and _resume_only) else "room"
	if code == "seat_closing":
		_fail_join(stage, code)
		return
	if code == "seat_expired" and _owns_disk_ticket():
		forget_reconnect() # A definitive answer to this exact seat, not a network timeout.
	_end_join(_join_operation(), stage, code, "rejected", code != "seat_expired")


@rpc("any_peer", "call_remote", "reliable", 0)
func _guest_ready(value: bool, revision: int) -> void:
	if _from_guest() and revision == _lobby_revision and _can_control():
		_host_set_ready(1, value)


@rpc("any_peer", "call_remote", "reliable", 0)
func _guest_identity(nickname: String, boss: String) -> void:
	if _from_guest() and _can_control():
		_host_set_identity(1, sanitize_nickname(nickname), boss)


@rpc("any_peer", "call_remote", "reliable", 0)
func _guest_packs(ids: Array) -> void:
	if _from_guest():
		_host_set_packs(1, ids)


@rpc("any_peer", "call_remote", "reliable", 0)
func _depart_remote() -> void:
	if _from_guest():
		var id := _guest_peer
		_guest_disconnected(_match.is_empty())
		_peer.disconnect_peer(id)


@rpc("authority", "call_remote", "reliable", 0)
func _lobby_remote(incoming: Dictionary) -> void:
	if _role == Role.GUEST and _admitted and incoming != _lobby_cache:
		_lobby_cache = incoming
		var me: Dictionary = incoming.get("players", {}).get(1, {})
		if not me.is_empty() and (_boss != me.boss or _nick != me.nickname):
			_boss = me.boss
			_nick = me.nickname
			_store_ticket()
		lobby_updated.emit(_lobby_cache.duplicate(true))


func _begin_guest_match(config: Dictionary) -> void:
	if _match.get("match_id", "") != config.get("match_id", ""):
		_world_loaded = [false, false]
		_seen_snapshot = -1
		_clear_assembly()
		_offer.clear()
		_offer_pending = ""
		_result.clear()
		_match = config
		match_started.emit(config.duplicate(true))


@rpc("authority", "call_remote", "reliable", 0)
func _match_remote(config: Dictionary) -> void:
	if _role == Role.GUEST and _admitted:
		_emit_status("match", "")
		_begin_guest_match(config)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _input_remote(match_id: String, data: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if not _from_guest() or not is_running() or not _for_match(match_id) or now < _next_input_at:
		return
	_next_input_at = now + 9
	if _valid_input(data) and int(data.seq) > _peer_input_sequence:
		_peer_input_sequence = int(data.seq)
		input_received.emit(1, data)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _snapshot_remote(match_id: String, number: int, part: int, wire_size: int, raw_size: int, payload: PackedByteArray) -> void:
	_consume_chunk(match_id, number, part, wire_size, raw_size, payload)


@rpc("authority", "call_remote", "reliable", 0)
func _baseline_remote(match_id: String, number: int, part: int, wire_size: int, raw_size: int, payload: PackedByteArray) -> void:
	_consume_chunk(match_id, number, part, wire_size, raw_size, payload, true)


func _consume_chunk(match_id: String, number: int, part: int, wire_size: int, raw_size: int, payload: PackedByteArray, baseline := false) -> void:
	var slot := _rx_base if baseline else _rx_live
	if not _admitted or not _for_match(match_id) or number <= _seen_snapshot or number < slot.sequence:
		return
	if (wire_size < 1 or wire_size > WIRE_BYTES or raw_size < 0 or raw_size > STATE_BYTES
			or (raw_size > 0 and raw_size <= wire_size) or part < 0 or part >= ceili(float(wire_size) / CHUNK_BYTES)):
		return
	var count := mini(CHUNK_BYTES, wire_size - part * CHUNK_BYTES)
	if payload.size() != count:
		return
	var now := Time.get_ticks_msec()
	if part == 0 and number > slot.sequence:
		slot.clear()
		slot.sequence = number
		slot.byte_count = wire_size
		slot.raw_count = raw_size
		slot.expires = now + (BASELINE_EXPIRES_MS if baseline else CHUNK_EXPIRES_MS)
	if number != slot.sequence or slot.byte_count != wire_size or slot.raw_count != raw_size or now > slot.expires:
		return
	if part != slot.expected:
		# With lost samples, use only the last whole frame; no partial transforms are legal.
		if part > slot.expected:
			slot.clear()
		return
	slot.wire.append_array(payload)
	slot.expected += 1
	if slot.wire.size() != wire_size:
		return
	var raw := slot.wire if raw_size == 0 else slot.wire.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	slot.clear()
	if raw.is_empty() or (raw_size > 0 and raw.size() != raw_size):
		return
	var snapshot: Variant = bytes_to_var(raw)
	if snapshot is Dictionary:
		_seen_snapshot = number
		snapshot_received.emit(snapshot)

@rpc("authority", "call_remote", "reliable", 0)
func _offer_remote(match_id: String, draft: Dictionary) -> void:
	if _admitted and _for_match(match_id) and _result.is_empty():
		if draft.get("offer_id") != _offer.get("offer_id") or draft.is_empty():
			_offer_pending = ""
		_offer = draft.duplicate(true)
		offer_received.emit(draft)


@rpc("any_peer", "call_remote", "reliable", 0)
func _upgrade_remote(match_id: String, offer_id: String, card_id: String) -> void:
	if _from_guest() and _for_match(match_id):
		_host_upgrade(1, offer_id, card_id)


@rpc("authority", "call_remote", "reliable", 0)
func _ack_remote(match_id: String, offer_id: String, card_id: String) -> void:
	if _admitted and _for_match(match_id):
		if _offer.get("offer_id") == offer_id:
			_offer.clear()
			_offer_pending = ""
		offer_acknowledged.emit(offer_id, card_id)


@rpc("any_peer", "call_remote", "reliable", 0)
func _action_remote(match_id: String, kind: String, data: Dictionary) -> void:
	if not _from_guest() or not is_running() or not _for_match(match_id) or not _valid_action(kind, data):
		return
	if kind == "world_ready":
		_host_world_ready(1)
		return
	var now := Time.get_ticks_msec()
	# Calling and acknowledging the other player's call are independent
	# intents. A rapid reply should not discard a valid purchase or call.
	var bucket := kind if kind in ["rally", "rally_reply", "frame_seen", "team_choice"] else "other"
	if now >= int(_next_action_at.get(bucket, 0)):
		_next_action_at[bucket] = now + 150
		action_received.emit(1, kind, data)


@rpc("authority", "call_remote", "reliable", 0)
func _world_remote(match_id: String, host_ready: bool, guest_ready: bool) -> void:
	if not _admitted or not _for_match(match_id):
		return
	var next: Array[bool] = [host_ready, guest_ready]
	for seat in [0, 1]:
		if _world_loaded[seat] != next[seat]:
			_world_loaded[seat] = next[seat]
			world_readiness_changed.emit(seat, next[seat])


@rpc("authority", "call_remote", "reliable", 0)
func _result_remote(match_id: String, result: Dictionary) -> void:
	if _admitted and _for_match(match_id) and _result.is_empty():
		_result = result
		_offer.clear()
		_offer_pending = ""
		offer_received.emit({})
		_emit_status("finished", "")
		match_ended.emit(result.duplicate(true))


func _guest_return() -> void:
	_match.clear()
	_world_loaded = [false, false]
	_result.clear()
	_offer.clear()
	_offer_pending = ""
	_seen_snapshot = -1
	_clear_assembly()
	_emit_status("lobby", "Можно подготовиться к новому забегу.")
	lobby_returned.emit()


@rpc("authority", "call_remote", "reliable", 0)
func _return_remote() -> void:
	if _admitted:
		_guest_return()


@rpc("authority", "call_remote", "reliable", 0)
func _close_remote(detail: String) -> void:
	if _role == Role.GUEST and _admitted and detail == AttemptReport.CLOSED:
		if _owns_disk_ticket():
			forget_reconnect()
		_end_join("resume", "restore", "room_closed", "closed", false)
