extends "res://arena/breakable.gd"
## The two linked lamps share the same authoritative HP as regular destructible cover.
const LAMP := preload("res://assets/models/arena/astral_borough/ward_lamp.glb")
const COUNTER := preload("res://assets/models/arena/astral_borough/book_counter.glb")
const CHIPS := preload("res://assets/models/arena/astral_borough/ink_rubble.glb")

func setup(id: int, kind: String, at: Vector3, authority: bool = true) -> void:
	super.setup(id, kind, at, authority)
	max_hp = 124.0 if kind == "ward_lamp" else 80.0
	hp = max_hp

func _build() -> void:
	var model: Node3D
	if prop_kind == "ward_lamp":
		model = LAMP.instantiate()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = .64
		cylinder.height = 2.71
		_collider.shape = cylinder
		_collider.position.y = cylinder.height * .5
	else:
		model = COUNTER.instantiate()
		var box := BoxShape3D.new()
		box.size = Vector3(1.38, 1.10, 1.05)
		_collider.shape = box
		_collider.position.y = box.size.y * .5
	_intact.add_child(model)
	var pile := CHIPS.instantiate() as Node3D
	pile.rotation.y = float(prop_id) * .68
	_rubble.add_child(pile)
