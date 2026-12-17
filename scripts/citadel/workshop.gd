extends RefCounted
## Host-only workshop transaction/state. Pure geometry and time; no inputs, nodes or sockets.
const Pattern = preload("res://enemies/attack_pattern.gd")
const MAX_LEVEL := 5
const FORGE_ARMOR_PER_TIER := 0.023
const THRONE_DAMAGE_PER_TIER := 0.038
const DEFAULT_SITES := [
	Vector3(-7,0,-7),Vector3(-7,0,7),Vector3(7,0,-7),
	Vector3(7,0,7),Vector3(-10,0,0),Vector3(10,0,0)
]
const ORDER: Array[String] = ["barracks","tower","forge","altar","portal","trap","mine","throne"]
const SPECS: Dictionary = {
	"barracks": {"name":"Казармы", "description":"Призывают в помощь бойца. До двух бойцов на этой площадке.", "cost":49, "period":13.5, "kind":"minion", "color":"#e7ad67"},
	"tower": {"name":"Дозорная башня", "description":"Бьёт одного ближайшего героя разрядом, пока тот в радиусе.", "cost":36, "period":3.7, "kind":"bolt", "color":"#e9bb65"},
	"forge": {"name":"Кузница", "description":"Оба босса получают немного брони, пока кузница стоит.", "cost":52, "period":0.0, "kind":"passive", "color":"#fd9262"},
	"altar": {"name":"Алтарь", "description":"Лечит самого раненого из живых боссов рядом. Не воскрешает.", "cost":39, "period":7.8, "kind":"heal", "color":"#74e0b1"},
	"portal": {"name":"Портал", "description":"Иногда призывает одного элитного стража. До двух с площадки.", "cost":66, "period":21.0, "kind":"elite", "color":"#b690ff"},
	"trap": {"name":"Лавовая ловушка", "description":"Периодически обжигает героев в небольшом круге.", "cost":44, "period":5.0, "kind":"burn", "color":"#ff7650"},
	"mine": {"name":"Рудник", "description":"Дважды за волну пополняет казну. Одну волну нельзя растягивать ради золота.", "cost":43, "period":13.0, "kind":"gold", "color":"#70cddd"},
	"throne": {"name":"Трон", "description":"Немного усиливает урон обоих боссов, пока стоит.", "cost":71, "period":0.0, "kind":"passive", "color":"#fdd66e"},
}

var _sites: Array[Vector3] = []
var _active: Dictionary = {}
var _tier_details: Dictionary = {}

func _init() -> void:
	set_sites(DEFAULT_SITES)
	for id: String in ORDER:
		var descriptions: Array[String] = []
		for level: int in range(1, MAX_LEVEL + 1):
			descriptions.append(_tier_description(SPECS[id], id, level))
		_tier_details[id] = descriptions

func set_sites(places: Array) -> void:
	if not _active.is_empty():
		return
	var valid: Array[Vector3] = []
	for at: Variant in places:
		if at is Vector3 and at.is_finite() and Vector2(at.x, at.z).length() < 16.0 and not valid.has(at) and valid.size() < 6:
			valid.append(Vector3(at.x, maxf(0.0, at.y), at.z))
	_sites.clear()
	if valid.size() == 6:
		_sites.assign(valid)
	else:
		_sites.assign(DEFAULT_SITES)

func _free_slot() -> int:
	var used: Array[int] = []
	for built: Dictionary in _active.values():
		used.append(int(built["slot"]))
	for n: int in range(_sites.size()):
		if not used.has(n):
			return n
	return -1

func _price(id: String, level: int) -> int:
	var base := int(SPECS[id]["cost"])
	return base + roundi(float(base) * 0.47 * float(level)) + maxi(0, level - 1) * 5

static func _repeat_seconds(def: Dictionary, level: int) -> float:
	return maxf(2.0, float(def["period"]) * (1.0 - 0.085 * float(level - 1)))

static func _effect_values(effect: String, level: int) -> Dictionary:
	match effect:
		"bolt": return {"radius": 12.0 + float(level) * 1.08, "amount": 10.0 + 5.0 * float(level)}
		"burn": return {"radius": 3.0 + float(level) * 0.61, "amount": 6.0 + 4.0 * float(level)}
		"heal": return {"radius": 7.0 + float(level) * 1.15, "amount": 7.0 + 5.0 * float(level)}
		"gold": return {"amount": 4 + 3 * level}
	return {}

static func _decimal(number: float) -> String:
	return ("%.1f" % number).replace(".", ",")

static func _tier_description(def: Dictionary, id: String, level: int) -> String:
	var effect: String = def["kind"]
	var values := _effect_values(effect, level)
	match effect:
		"bolt": return "%d базового урона ближайшей цели в радиусе %s м." % [values["amount"], _decimal(values["radius"])]
		"burn": return "%d базового урона целям в радиусе %s м." % [values["amount"], _decimal(values["radius"])]
		"heal": return "До %d здоровья живому боссу в радиусе %s м. Не воскрешает." % [values["amount"], _decimal(values["radius"])]
		"gold": return "До двух выплат по %d золота за волну." % values["amount"]
		"minion": return "Повторный призыв бойца через %s с, если есть место. До двух с площадки." % _decimal(_repeat_seconds(def, level))
		"elite": return "Повторный призыв стража через %s с, если есть место. До двух с площадки." % _decimal(_repeat_seconds(def, level))
	if id == "forge":
		return "До +%s п.п. брони обоим, пока кузница стоит." % _decimal(100.0 * FORGE_ARMOR_PER_TIER * level)
	if id == "throne":
		return "+%s%% к урону обоих, пока трон стоит." % _decimal(100.0 * THRONE_DAMAGE_PER_TIER * level)
	return str(def["description"])

func offers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var free := _free_slot()
	for id: String in ORDER:
		var def: Dictionary = SPECS[id]
		var place: Dictionary = _active.get(id, {})
		var level := int(place.get("level", 0))
		var exists := level > 0
		var can := level < MAX_LEVEL and (exists or free >= 0)
		var reason := "Максимальный уровень" if level >= MAX_LEVEL else ("Все шесть мест заняты" if not can else "")
		var quote_title := "Сейчас: " if level >= MAX_LEVEL else ("После улучшения: " if exists else "После постройки: ")
		var description := quote_title + String(_tier_details[id][mini(level, MAX_LEVEL - 1)])
		result.append({
			"id": id, "name": def["name"], "description": description, "color": def["color"],
			"cost": _price(id, level), "level": level, "max_level": MAX_LEVEL,
			"available": can, "disabled_reason": reason, "slot": int(place.get("slot", -1)),
			"pos": place.get("pos", Vector3.ZERO), "hp": float(place.get("hp", 0.0)),
			"max_hp": float(place.get("max_hp", 0.0)),
		})
	return result

func buy(id: String, level_quote: int, cost_quote: int, available_gold: int, during_break: bool, seat: int) -> Dictionary:
	if not during_break or not seat in [0, 1] or not SPECS.has(id):
		return {"ok":false,"error":"Нет такой покупки в этой фазе"}
	var current: Dictionary = _active.get(id, {})
	var level := int(current.get("level", 0))
	var price := _price(id, level)
	if level != level_quote or price != cost_quote:
		return {"ok":false,"error":"Цена уже изменилась"}
	if level >= MAX_LEVEL or price > available_gold:
		return {"ok":false,"error":"Предел или недостаточно золота"}
	var slot := int(current.get("slot", -1))
	if slot < 0:
		slot = _free_slot()
	if slot < 0:
		return {"ok":false,"error":"Нет свободного места"}
	var new_level := level + 1
	var top_hp := 100.0 + float(new_level - 1) * 41.0
	var healed := top_hp if level == 0 else minf(top_hp, float(current.get("hp", 0.0)) + 68.0)
	_active[id] = {
		"level": new_level, "slot": slot, "pos": _sites[slot], "hp": healed, "max_hp": top_hp,
		"buyer": seat if level == 0 else int(current.get("buyer", seat)), "wait": 2.4, "paid": 0,
	}
	return {"ok":true,"paid":price,"id":id,"level":new_level,"slot":slot}

func begin_wave() -> void:
	for building: Dictionary in _active.values():
		building["wait"] = 2.6 + 0.42 * float(building["slot"])
		building["paid"] = 0

func advance(delta: float, combat_active: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not combat_active or not is_finite(delta) or delta <= 0.0:
		return result
	var elapsed := minf(delta, 0.25)
	for id: String in ORDER:
		if not _active.has(id):
			continue
		var built: Dictionary = _active[id]
		var def: Dictionary = SPECS[id]
		var effect := String(def["kind"])
		if effect == "passive" or (effect == "gold" and int(built["paid"]) >= 2):
			continue
		built["wait"] = float(built["wait"]) - elapsed
		if float(built["wait"]) > 0.0:
			continue
		var level := int(built["level"])
		built["wait"] = _repeat_seconds(def, level)
		var data := {"type":effect,"id":id,"level":level,"pos":built["pos"],"seat":int(built["buyer"])}
		data.merge(_effect_values(effect, level))
		if effect == "gold":
			built["paid"] = int(built["paid"]) + 1
		result.append(data)
	return result

func damage_from(intent: Dictionary) -> Array[String]:
	var broken: Array[String] = []
	var hit_position: Variant = intent.get("pos")
	var shape := String(intent.get("shape", ""))
	if not hit_position is Vector3 or not hit_position.is_finite() or bool(intent.get("support", false)) or not shape in ["circle","line","arc"]:
		return broken
	if not intent.has("radius") or (shape == "line" and (not intent.get("end") is Vector3 or not intent.has("width"))) or (shape == "arc" and (not intent.get("forward") is Vector3 or not intent.has("angle"))):
		return broken
	var amount := clampf(float(intent.get("damage", 0.0)), 0.0, 140.0)
	if not is_finite(amount) or amount <= 0.0:
		return broken
	for id: String in ORDER:
		if not _active.has(id):
			continue
		var built: Dictionary = _active[id]
		if not Pattern.contains(intent, built["pos"], 0.52):
			continue
		built["hp"] = maxf(0.0, float(built["hp"]) - amount)
		if float(built["hp"]) == 0.0:
			broken.append(id)
			_active.erase(id)
	return broken

func with_auras(build: Dictionary) -> Dictionary:
	var out := build.duplicate(true)
	var forge: int = int((_active.get("forge", {}) as Dictionary).get("level", 0))
	var throne: int = int((_active.get("throne", {}) as Dictionary).get("level", 0))
	if forge > 0:
		out["armor"] = minf(0.72, float(out.get("armor", 0.0)) + FORGE_ARMOR_PER_TIER * float(forge))
	if throne > 0:
		out["damage"] = float(out.get("damage", 1.0)) * (1.0 + THRONE_DAMAGE_PER_TIER * float(throne))
	return out
