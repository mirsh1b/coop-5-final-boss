extends RefCounted
## Owner-only cosmetic policy. It never modifies shared material resources or save data.

const ORIGINAL := "original"
const SILVER := "moon_silver"
const METAL := ["copper", "gold", "old_gold", "electrum", "ivory_low", "iron"]
const CLOTH := ["cape", "cape_edge", "stone_lit", "lit_storm"]

static func medal_earned(profile: Dictionary) -> bool:
	var victories: Variant = profile.get("wins", 0)
	return str(profile.get("read_error", "")).is_empty() and victories is int and victories > 0

static func allowed(profile: Dictionary, requested: Variant) -> String:
	return SILVER if requested == SILVER and medal_earned(profile) else ORIGINAL

static func apply_to(model: Node3D, requested: String) -> int:
	if not is_instance_valid(model):
		return 0
	var enabled := requested == SILVER
	var replacements: Dictionary = {}
	var replaced := 0
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		var marked: PackedInt32Array = view.get_meta("bb_local_silver_surfaces", PackedInt32Array())
		for surface: int in marked:
			view.set_surface_override_material(surface, null)
		if not enabled:
			if view.has_meta("bb_local_silver_surfaces"):
				view.remove_meta("bb_local_silver_surfaces")
			continue
		marked.clear()
		for surface: int in range(view.mesh.get_surface_count()):
			var source := view.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or source.emission_enabled or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var key := source.resource_name.to_lower()
			if not (METAL.has(key) or CLOTH.has(key)) or view.get_surface_override_material(surface) != null:
				continue
			var id := source.get_instance_id()
			if not replacements.has(id):
				var trim := source.duplicate() as StandardMaterial3D
				var target := Color("#91b3d2") if METAL.has(key) else Color("#52697c")
				trim.albedo_color = source.albedo_color.lerp(target, 0.78)
				trim.resource_name = "Local Moon Silver · " + key
				replacements[id] = trim
			view.set_surface_override_material(surface, replacements[id])
			marked.append(surface)
			replaced += 1
		if not marked.is_empty():
			view.set_meta("bb_local_silver_surfaces", marked)
	return replaced
