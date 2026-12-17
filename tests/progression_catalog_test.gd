extends SceneTree

const Catalog = preload("res://scripts/progression/boss_catalog.gd")
var failures: Array[String] = []

func check(value: bool, why: String) -> void:
	if not value:
		failures.append(why)

func _initialize() -> void:
	var roster: Array[Dictionary] = Catalog.roster()
	check(roster.size() == 6, "six stable roster IDs")
	var names: Array[String] = []
	for card: Dictionary in roster:
		var id: String = str(card.id)
		names.append(id)
		check(not str(card.get("role", "")).is_empty(), id + " role")
		check((card.get("ability_names") as Dictionary).size() == 6, id + " six ability labels")
		var character: Dictionary = Catalog.get_character(id)
		check(float(character.get("max_hp", 0)) > 0 and float(character.get("move_speed", 0)) > 0, id + " body stats")
		check((character.get("evolutions") as Array).size() == 2, id + " distinct forms")
		check(str(character.model) == "res://assets/actors/%s.glb" % id, id + " agreed model ID")
		check(str(card.portrait) == "res://assets/actors/portraits/%s.webp" % id, id + " agreed native portrait path")
		for slot: String in Catalog.SLOTS:
			var ability: Dictionary = Catalog.get_ability(id, slot)
			check(not ability.is_empty() and float(ability.cooldown) > 0.0 and float(ability.range) > 0.0, id + " slot " + slot)
	check(names == ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"], "stable roster order")
	var enabled: Array[String] = []
	var starters: Array[String] = []
	for card: Dictionary in Catalog.roster(false):
		enabled.append(str(card.id))
		if bool(card.get("starter", false)):
			starters.append(str(card.id))
	check(enabled == ["vulkan", "mortis", "gromm", "zevron", "drakar", "glups"], "all six real playable kits")
	check(starters == ["vulkan", "mortis"], "exactly two immediately selectable starters")
	var one: Dictionary = Catalog.get_ability("vulkan", "primary")
	one.damage = 0
	check(float(Catalog.get_ability("vulkan", "primary").damage) > 0.0, "caller cannot poison source data")
	check(Catalog.get_character("missing").is_empty(), "invalid ids do not silently grant a hero")
	check(Catalog.get_ability("vulkan", "missing").is_empty(), "invalid slots are rejected")
	if failures.is_empty():
		print("Boss catalog: six stable data definitions, six skills each, six implemented and two free starters, requested model paths, isolated copies (PASS)")
	else:
		for failure: String in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)
