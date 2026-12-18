extends SceneTree
const Citadel = preload("res://arena/stronghold.tscn")
const Frostkeep = preload("res://arena/frostkeep.tscn")
const SunPalace = preload("res://arena/sun_palace.tscn")
const SkyTerrace = preload("res://arena/sky_terrace.tscn")
const AstralBorough = preload("res://arena/astral_borough.tscn")
const WORLD := "res://scripts/combat/combat_world.gd"
const CATALOG := "res://scripts/progression/boss_catalog.gd"
const SHOP := "res://scripts/citadel/workshop_view.gd"
const BOSSES := ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"]
const BUILDINGS := ["barracks", "tower", "portal", "altar", "forge", "throne"]
var _checks := 0
var _fail := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_fail += 1
		push_error(reason)


func _run() -> void:
	var actors := load(WORLD) as Script
	var catalog := load(CATALOG) as Script
	var shop_factory := load(SHOP) as Script
	if actors == null or catalog == null or shop_factory == null:
		push_error("requires integrated combat, boss catalog and workshop")
		quit(1)
		return
	var widest := ""
	var tallest := ""
	var max_width := 0.0
	var max_height := 0.0
	for id: String in BOSSES:
		var config: Dictionary = catalog.call("get_character", id)
		var radius: float = float(config["physical_radius"])
		var height: float = float(config["height"])
		if radius > max_width:
			widest = id
			max_width = radius
		if height > max_height:
			tallest = id
			max_height = height
	await _probe(Citadel, actors, shop_factory, widest, tallest)
	await _probe(Frostkeep, actors, shop_factory, widest, tallest)
	await _probe(SunPalace, actors, shop_factory, widest, tallest)
	await _probe(SkyTerrace, actors, shop_factory, widest, tallest)
	await _probe(AstralBorough, actors, shop_factory, widest, tallest)
	print("Grown boss paths: %d checks, %d failures" % [_checks, _fail])
	quit(1 if _fail else 0)


func _probe(scene: PackedScene, actors: Script, shop_factory: Script, widest: String, tallest: String) -> void:
	var realm = scene.instantiate()
	root.add_child(realm)
	var world = actors.new()
	realm.add_child(world)
	world.call("setup", {0: {"boss": widest}, 1: {"boss": tallest}}, true, 0)
	# Exercise the bound with a maximal test build. This creates the exact
	# production body and model without changing production movement or colliders.
	for seat in 2:
		world.call("apply_build", seat, {"scale": 5.1, "awakened": true, "evolution": 2})
	var shop: Node3D = shop_factory.new()
	realm.add_child(shop)
	var offers: Array = []
	var places: Array[Vector3] = realm.call("build_spots")
	for i in places.size():
		offers.append({"id": BUILDINGS[i], "level": 5, "pos": places[i]})
	shop.call("apply_offers", offers)
	await physics_frame
	await physics_frame
	var players: Dictionary = world.get("players")
	var layout: String = realm.call("arena_id")
	for seat in 2:
		var grown: Dictionary = players[seat]
		var tested: CharacterBody3D = grown["body"]
		var shape: CapsuleShape3D = grown["avatar_shape"]
		_check(is_equal_approx(float(grown["scale"]), 3.72) and int(grown["evolution"]) == 2 and tested.collision_mask == 1,
			layout + " actual production actor at maximal visual scale")
		var rails := [0.0, -1.8, 1.8]
		for x: float in rails:
			var inner_extent: float = 22.0 if absf(x) < 0.01 else 15.0
			tested.global_position = Vector3(x, 0, -inner_extent)
			_check(_walk(tested, Vector3(x, 0, inner_extent)), layout + " grown boss can cross central courtyard")
			_check(_walk(tested, Vector3(x, 0, -inner_extent)), layout + " grown boss can return without a dead-end")
		for stand: Vector3 in places:
			tested.global_position = Vector3.ZERO
			var approach: Vector3 = stand - stand.normalized() * 1.86
			_check(_walk(tested, approach), layout + " grown boss can approach a real high-tier workshop pedestal")
		for lane in 8:
			tested.global_position = realm.call("spawn_at", lane, 0, 1)
			var radial: Vector3 = tested.global_position.normalized()
			var boundary_reached := not _walk(tested, radial * 35.0)
			_check(boundary_reached and tested.global_position.length() < 32.10, layout + " collision rim stops a grown boss before the ledge")
			_check(_walk(tested, radial * 27.2), layout + " grown boss can leave every perimeter wall")
		print("Grown ", grown["boss"], " ", layout, " visual scale=", grown["scale"], " capsule=", shape.radius, "/", shape.height)
	root.remove_child(realm)
	realm.queue_free()


func _walk(body: CharacterBody3D, target: Vector3) -> bool:
	var vector: Vector3 = target - body.global_position
	var steps: int = maxi(1, ceili(vector.length() / 0.18))
	for _i in steps:
		if body.move_and_collide(vector / float(steps)) != null:
			return false
	return body.global_position.distance_squared_to(target) < 0.001
