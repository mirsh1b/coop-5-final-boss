extends RefCounted
## Dense per-pigment MultiMeshes: the combat budget still counts individual
## sparks, but a formation of one color submits a single visible render object.
## Each effect owns this cache; no scene or material is retained after a run.
class Bucket:
	var view: MultiMeshInstance3D
	var mesh: MultiMesh
	var members: Array[Dictionary] = []
	var keep := false
	var capacity := 0
	var hull := AABB()

var groups: Dictionary = {}

func add_spark(parent: Node3D, geometry: Mesh, surface: Material, item: Dictionary, tint: Color, keep: bool, max_particles: int) -> void:
	var group: Bucket = groups.get(tint)
	if group == null:
		group = Bucket.new()
		group.keep = keep
		group.mesh = MultiMesh.new()
		group.mesh.transform_format = MultiMesh.TRANSFORM_3D
		group.mesh.mesh = geometry
		group.view = MultiMeshInstance3D.new()
		group.view.multimesh = group.mesh
		group.view.material_override = surface
		group.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(group.view)
		groups[tint] = group
	var slot := group.members.size()
	# Conservative local bounds for the whole ballistic lifetime. Do not
	# require dynamic instance-buffer readback to discover a moving AABB.
	var start: Vector3 = (item.glyph as Transform3D).origin
	var lifetime: float = item.life
	var travel := AABB(start, Vector3.ZERO).expand(start + Vector3(item.velocity)*lifetime)
	travel = travel.grow(0.23 + 5.5*lifetime*lifetime)
	if slot == 0 or not group.hull.encloses(travel):
		group.hull = travel if slot == 0 else group.hull.merge(travel)
		group.view.custom_aabb = group.hull
	if slot >= group.capacity:
		# A MultiMesh resize clears earlier transforms. Restore the live dense
		# prefix; capacity doubles only on the rare, real high-water mark.
		group.capacity = mini(max_particles, maxi(8, group.capacity*2))
		group.mesh.instance_count = group.capacity
		group.mesh.visible_instance_count = 0
		for i in slot:
			group.mesh.set_instance_transform(i, group.members[i].glyph)
	item.slot = slot
	item.tint = tint
	group.members.append(item)
	group.mesh.set_instance_transform(slot, item.glyph)
	group.mesh.visible_instance_count = slot+1
	if slot == 0:
		group.view.show()

func move_spark(item: Dictionary, dt: float, progress: float) -> void:
	var glyph: Transform3D = item.glyph
	glyph.origin += Vector3(item.velocity)*dt
	item.velocity += Vector3.DOWN*11.0*dt
	glyph.basis = (item.axes as Basis).scaled(Vector3.ONE * ((1.0-progress*0.8)*float(item.size)))
	item.glyph = glyph
	var group: Bucket = groups[item.tint]
	group.mesh.set_instance_transform(item.slot, glyph)

func retire(item: Dictionary) -> void:
	if not item.has("slot"):
		return
	var tint: Color = item.tint
	var group: Bucket = groups[tint]
	var last := group.members.size()-1
	var slot: int = item.slot
	if slot != last:
		var survivor: Dictionary = group.members[last]
		group.members[slot] = survivor
		survivor.slot = slot
		group.mesh.set_instance_transform(slot, survivor.glyph)
	group.members.pop_back()
	item.erase("slot")
	group.mesh.visible_instance_count = last
	if last > 0:
		return
	group.view.hide()
	# Arbitrary uncached colors never make the persistent palette grow.
	if not group.keep:
		group.view.queue_free()
		groups.erase(tint)
