extends SceneTree

const Store = preload("res://scripts/citadel/workshop.gd")
const View = preload("res://scripts/citadel/workshop_view.gd")

func _initialize() -> void:
	call_deferred("_main")

func find(shop: RefCounted, key: String) -> Dictionary:
	for row: Dictionary in shop.offers():
		if row["id"] == key:
			return row
	return {}

func buy(shop: RefCounted, key: String, money: int, seat: int) -> Dictionary:
	var quote := find(shop,key)
	return shop.buy(key, int(quote.get("level",-1)), int(quote.get("cost",-1)), money, true, seat)

func _main() -> void:
	var shop := Store.new()
	assert(shop.offers().size() == 8)
	assert(not shop.buy("tower", 0, 36, 900, false, 0)["ok"])
	assert(not buy(shop, "portal", 25, 0)["ok"])
	var first := buy(shop, "tower", 100, 0)
	assert(first["ok"] and first["paid"] == 36)
	assert(not shop.buy("tower", 0, 36, 200, true, 1)["ok"], "stale concurrent quote cannot spend more")
	for lv: int in range(1,5):
		assert(buy(shop, "tower", 1000, 1)["level"] == lv+1)
	assert(not buy(shop, "tower", 1000, 0)["ok"])
	for key: String in ["mine","forge","throne","barracks","altar"]:
		assert(buy(shop, key, 1000, 0)["ok"])
	assert(not buy(shop, "portal", 900, 1)["ok"])
	assert(not find(shop, "trap")["available"])
	var start := {"armor": 0.01,"damage":1.10}
	var buffed := shop.with_auras(start)
	assert(is_equal_approx(float(start["armor"]),0.01))
	assert(float(buffed["armor"]) > 0.02 and float(buffed["damage"]) > 1.10)
	shop.begin_wave()
	assert(shop.advance(0.25,false).is_empty())
	var coins := 0
	var bolt := 0
	for step: int in range(300):
		for effect: Dictionary in shop.advance(0.25,true):
			if effect["type"] == "gold": coins += 1
			if effect["type"] == "bolt": bolt += 1
	assert(coins == 2 and bolt > 5)
	var front: Vector3 = find(shop,"forge")["pos"]
	assert(shop.damage_from({"shape":"circle","pos":Vector3(999,0,999),"radius":1.4,"damage":120.0}).is_empty())
	assert(shop.damage_from({"shape":"circle","pos":front,"radius":0.24,"damage":125.0}).has("forge"))
	assert(not float(shop.with_auras(start)["armor"]) > float(start["armor"]))
	assert(buy(shop,"portal",1000,1)["ok"])
	var view := View.new()
	root.add_child(view)
	view.apply_offers(shop.offers())
	assert(view.get_child_count()==6)
	print("Workshop PASS: eight distinct trades, six visual pads, five tiers, quote race, aura/destruction, bounded income")
	quit()
