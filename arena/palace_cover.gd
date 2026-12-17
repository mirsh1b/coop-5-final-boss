extends "res://arena/breakable.gd"
## All three silhouettes use ordinary terrain damage and the same authority/replication
## contract as the other courts. No decorative mesh doubles as another collision body.
const SKINS := {
	"sun_obelisk": preload("res://assets/models/arena/sun_palace/sun_obelisk.glb"),
	"tile_screen": preload("res://assets/models/arena/sun_palace/tile_screen.glb"),
	"cistern_jar": preload("res://assets/models/arena/sun_palace/cistern_jar.glb"),
}
const SHARDS := preload("res://assets/models/arena/sun_palace/pottery_shards.glb")
const STRENGTH := {"sun_obelisk": 124.0, "tile_screen": 94.0, "cistern_jar": 68.0}

func setup(id: int, kind: String, at: Vector3, authority: bool = true) -> void:
	super.setup(id, kind, at, authority)
	max_hp = float(STRENGTH.get(kind, 94.0))
	hp = max_hp

func _build() -> void:
	var intact := (SKINS[prop_kind] as PackedScene).instantiate() as Node3D
	_intact.add_child(intact)
	var shards := SHARDS.instantiate() as Node3D
	shards.rotation.y = float(prop_id % 7) * 0.81
	shards.scale = Vector3(1.48, 1.28, 0.92) if prop_kind == "tile_screen" else Vector3.ONE
	_rubble.add_child(shards)
	if prop_kind == "tile_screen":
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.46, 1.72, 0.69)
		_collider.shape = shape
		_collider.position.y = shape.size.y * 0.5
	else:
		var shape := CylinderShape3D.new()
		shape.height = 2.71 if prop_kind == "sun_obelisk" else 1.23
		shape.radius = 0.67 if prop_kind == "sun_obelisk" else 0.64
		_collider.shape = shape
		_collider.position.y = shape.height * 0.5
