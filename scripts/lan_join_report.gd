extends RefCounted
## Local view only. Nothing here is an RPC field or a log record. Existing v6
## peers send the same fixed reason strings; only exact known reasons may be
## mapped to a more specific diagnosis. Never surface arbitrary remote prose.

const VERSION := "Версии игры отличаются. Установите одну и ту же сборку на обоих компьютерах."
const FULL := "В комнате уже два игрока."
const RESERVED := "Место напарника сохранено за прежним игроком. Используйте его «Переподключиться»."
const EXPIRED := "Старая комната закрыта. Если ведущий создал новую, подключитесь к ней по IP."
const CLOSING := "Прежнее соединение ещё закрывается. Повторяем вход…"
const CLOSED := "Ведущий закрыл комнату."
const WAITING := "Не удалось согласовать сетевую версию."
const INVALID_PLAYER := "Некорректное имя или выбранный босс."
const PENDING := ["connecting", "checking_room", "restoring", "retry_wait"]
const FAILURES := {
	"invalid_address": "Введите IPv4 из Radmin VPN или локальной сети. Можно добавить :7777 после адреса.",
	"invalid_selection": "Проверьте имя и выбранного босса.",
	"route_unavailable": "На этом компьютере не найден подходящий интерфейс. Проверьте общую сеть или Radmin VPN.",
	"bind_failed": "Не удалось открыть выбранный UDP-порт. Проверьте интерфейс и свободен ли порт.",
	"transport_start": "Не удалось запустить подключение. Проверьте сеть и попробуйте ещё раз.",
	"no_response": "Ведущий не отвечает. Проверьте адрес, UDP-порт и открыта ли комната.",
	"connection_ended": "Связь с ведущим прервалась. Проверьте, что комната открыта.",
	"handshake_timeout": "Связь установлена, но комната не подтвердила вход вовремя.",
	"handshake_failed": "Ведущий не подтвердил вход до закрытия соединения.",
	"version_mismatch": VERSION, "room_full": FULL, "seat_reserved": RESERVED,
	"room_rejected": "Комната не приняла вход. Уточните адрес у ведущего.",
	"seat_expired": EXPIRED, "seat_closing": "Прежнее соединение ещё закрывается. Попробуйте через секунду.",
	"seat_missing": "Последнее место в комнате не сохранено. Введите адрес ведущего.",
	"room_closed": CLOSED,
}


static func make(operation: String, state: String, stage: String, code: String, retry: bool = false) -> Dictionary:
	if operation not in ["host", "join", "resume"] or stage not in ["address", "transport", "room", "restore"]:
		return {}
	if not ((state == "pending" and code in PENDING) or (state == "failed" and FAILURES.has(code))):
		return {}
	return {"operation": operation, "state": state, "stage": stage, "code": code, "retry": state == "failed" and retry}


static func message(code: String) -> String:
	return str(FAILURES.get(code, FAILURES.room_rejected))


static func known_refusal(detail: String, retryable: bool, stale: bool, restoring: bool) -> String:
	if detail.length() > 160:
		return "room_rejected"
	match detail:
		VERSION: return "version_mismatch"
		FULL: return "room_full"
		RESERVED: return "seat_reserved"
		WAITING: return "handshake_timeout" # A silent handshake doesn't prove a different version.
		EXPIRED: return "seat_expired" if stale and restoring else "room_rejected"
		CLOSING: return "seat_closing" if retryable and restoring else "room_rejected"
	return "room_rejected"
