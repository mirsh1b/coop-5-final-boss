extends RefCounted
## Human-readable descriptions for local-only typed attempt reports.
## Never display untrusted peer text, speculate about a firewall, or turn a
## failed transfer into an automatically retried network action.
const PENDING := {
	"connecting": "Устанавливаем связь с ведущим…",
	"checking_room": "Связь есть. Проверяем, может ли комната вас принять…",
	"restoring": "Возвращаем вас на сохранённое место…",
	"retry_wait": "Связь прервалась. Ждём повторной попытки…",
}
const FAILED := {
	"invalid_address": "Нужен IPv4 из локальной сети или Radmin VPN, при необходимости с портом.",
	"invalid_selection": "Проверьте имя и выбранного босса.",
	"route_unavailable": "На этом ПК нет нужного сетевого подключения. Проверьте общую сеть или Radmin VPN.",
	"bind_failed": "Не удалось открыть комнату на этом адресе. Проверьте сетевой интерфейс и порт.",
	"transport_start": "Подключение не началось. Проверьте сеть и попробуйте ещё раз.",
	"no_response": "Ответа от ведущего нет. Проверьте адрес и убедитесь, что комната открыта.",
	"connection_ended": "Связь с ведущим прервалась. Убедитесь, что комната ещё открыта.",
	"handshake_timeout": "Комната не успела подтвердить вход. Проверьте, что у обоих игра открыта.",
	"handshake_failed": "Подключение оборвалось до входа. Убедитесь, что комната ещё открыта.",
	"version_mismatch": "Сборки игры разные. Распакуйте одинаковый архив на обоих ПК.",
	"room_full": "В комнате уже два игрока.",
	"seat_reserved": "Место сохранено за прежним игроком. Ведущий может освободить его до начала забега.",
	"room_rejected": "Комната не приняла вход. Уточните адрес у ведущего.",
	"seat_expired": "Сохранённое место уже недоступно. Запросите новое приглашение.",
	"seat_missing": "Сохранённого места нет. Вставьте новый адрес от ведущего.",
	"room_closed": "Ведущий закрыл комнату. Нужно новое приглашение.",
	"seat_closing": "Предыдущий вход ещё закрывается. Попробуйте через секунду.",
}
const TITLES := {"address":"Адрес", "transport":"Связь", "room":"Комната", "restore":"Возврат"}


static func read(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var row: Dictionary = value
	var operation: Variant = row.get("operation")
	var state: Variant = row.get("state")
	var stage: Variant = row.get("stage")
	var code: Variant = row.get("code")
	if not operation is String or not operation in ["host", "join", "resume"] or not stage is String or not TITLES.has(stage) or not code is String:
		return {}
	var map := PENDING if state == "pending" else FAILED if state == "failed" else {}
	if not map.has(code): return {}
	var explanation := "%s: %s" % [str(TITLES[stage]), str(map[code])]
	return {"operation":operation, "state":state, "text":explanation, "retry":state=="failed" and row.get("retry", false) == true}
