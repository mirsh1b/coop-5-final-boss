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

func _verify_tier_quotes() -> void:
	var matched := 0
	for key: String in Store.ORDER:
		var shop := Store.new()
		var effect: String = Store.SPECS[key]["kind"]
		for tier: int in range(1, 6):
			var description: String = find(shop, key)["description"]
			assert(description.begins_with("После постройки: " if tier == 1 else "После улучшения: "))
			assert(description.length() <= 100, "%s quote must stay compact" % key)
			assert(buy(shop, key, 500, 0)["level"] == tier)
			shop.begin_wave()
			var emitted: Array[Dictionary] = []
			var stamps: Array[float] = []
			for tick: int in range(121):
				for item: Dictionary in shop.advance(0.25, true):
					emitted.append(item)
					stamps.append(float(tick + 1) * .25)
			if effect == "passive":
				assert(emitted.is_empty())
				var boosted := shop.with_auras({"armor":0.10,"damage":1.0})
				var bonus: float = float(boosted["armor"]) - 0.10 if key == "forge" else float(boosted["damage"]) - 1.0
				var percent := ("%.1f" % (100.0 * bonus)).replace(".", ",")
				assert(("+" + percent) in description)
			else:
				assert(emitted.size() >= 2 and emitted[0]["id"] == key and emitted[1]["level"] == tier)
				if effect in ["bolt", "burn", "heal", "gold"]:
					assert(str(int(emitted[0]["amount"])) in description)
				if effect in ["bolt", "burn", "heal"]:
					assert((("%.1f" % float(emitted[0]["radius"])).replace(".", ",") + " м") in description)
				if effect == "gold":
					assert(emitted.size() == 2)
				if effect in ["minion", "elite"]:
					var seconds := float(Store.SPECS[key]["period"]) * (1.0 - 0.085 * float(tier - 1))
					assert(absf((stamps[1] - stamps[0]) - seconds) <= 0.25)
					assert((("%.1f" % seconds).replace(".", ",") + " с") in description)
			if tier == 5:
				var cap: Dictionary = find(shop, key)
				assert(not cap["available"] and String(cap["description"]).begins_with("Сейчас: "))
				assert(String(cap["description"]).trim_prefix("Сейчас: ") == description.trim_prefix("После улучшения: "))
			matched += 1
	assert(matched == 40)
	print("Workshop quotes: all 40 displayed tiers matched actual effect/interval/cap outputs.")

func _main() -> void:
	_verify_tier_quotes()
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
	var mounted := 0
	for key: String in View.ORIGINAL_IDS:
		# Exercise every skin separately despite there being only six legal live pads.
		var isolated := Store.new()
		assert(buy(isolated,key,1000,1)["ok"])
		view.apply_offers(isolated.offers())
		await process_frame
		var live: Dictionary = view._models[key]
		var node: Node3D = live["node"]
		var condition: Label3D = live["meter"]
		assert(node.position == find(isolated,key)["pos"] and not condition.visible)
		if view._import_cache.get(key) is PackedScene:
			mounted += 1
		var hp := float(find(isolated,key)["max_hp"])
		isolated.damage_from({"shape":"circle","pos":node.position,"radius":0.4,"damage":hp * 0.76})
		view.apply_offers(isolated.offers())
		assert(view._models[key]["node"] == node and condition.visible and condition.text.ends_with(" / 100"))
		isolated.damage_from({"shape":"circle","pos":node.position,"radius":0.4,"damage":hp})
		view.apply_offers(isolated.offers())
		assert(not view._models.has(key))
		await process_frame
		assert(not is_instance_valid(node))
	if "--require-art" in OS.get_cmdline_user_args():
		assert(mounted == 8)
	print("Workshop PASS: eight distinct trades (%d original skins), local damage meters, six pads, five tiers, quote race, aura/workshop destruction, bounded income" % mounted)
	quit()
