extends "res://arena/breakable.gd"
const MODELS := {"sluice_stone":preload("res://assets/models/arena/sky_terrace/sluice_stone.glb"),
	"root_screen":preload("res://assets/models/arena/sky_terrace/root_screen.glb"),
	"spring_rock":preload("res://assets/models/arena/sky_terrace/spring_rock.glb")}
const SHARDS:=preload("res://assets/models/arena/sky_terrace/moss_shards.glb")

func setup(id:int,kind:String,at:Vector3,authority:bool=true) -> void:
	super.setup(id,kind,at,authority)
	max_hp=float({"sluice_stone":124.0,"root_screen":88.0,"spring_rock":70.0}.get(kind,94.0));hp=max_hp

func _build() -> void:
	_intact.add_child((MODELS[prop_kind] as PackedScene).instantiate())
	var chips:=SHARDS.instantiate() as Node3D; chips.rotation.y=prop_id*.73
	if prop_kind=="root_screen":chips.scale=Vector3(1.65,1.0,.90)
	_rubble.add_child(chips)
	if prop_kind=="root_screen":
		var shape:=BoxShape3D.new();shape.size=Vector3(2.40,1.02,.76);_collider.shape=shape;_collider.position.y=shape.size.y*.5
	else:
		var shape:=CylinderShape3D.new();shape.radius=.67 if prop_kind=="sluice_stone" else .59
		shape.height=2.78 if prop_kind=="sluice_stone" else 1.14;_collider.shape=shape;_collider.position.y=shape.height*.5
