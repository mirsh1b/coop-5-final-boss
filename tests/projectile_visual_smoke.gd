extends SceneTree
## Pure visuals: the combat world still owns all projectile positions and hits.
const Shape = preload("res://scripts/combat/projectile_visual.gd")
const FX = preload("res://scripts/combat/combat_fx.gd")
var checks := 0
var fails := 0

func _initialize() -> void: call_deferred("_run")
func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(why)

func _run() -> void:
	var render := Shape.new()
	var pigment := Color("6dbffd")
	var signatures: Dictionary = {}
	for style: StringName in Shape.STYLES:
		var a := render.make(style, pigment, 0.85)
		var other := render.make(style, pigment, 2.0)
		root.add_child(a)
		root.add_child(other)
		var geometry: Mesh = a.mesh
		_check(geometry == other.mesh and a.material_override == other.material_override, str(style) + " reuses immutable resources across radii")
		_check(a.get_child_count() == 0 and geometry.get_surface_count() == 1 and a.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, str(style) + " exactly one render object/surface, no effect shadows")
		var cols: PackedColorArray = geometry.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var lo := 100.0
		var hi := -100.0
		for dye in cols:
			lo = minf(lo,dye.get_luminance()); hi = maxf(hi,dye.get_luminance())
		_check(hi - lo > 0.23 and (a.material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, str(style) + " contrasting opaque facets without alpha overdraw")
		var box := a.get_aabb()
		if style == &"fire_wave":
			_check(is_equal_approx(box.size.x,2.0) and box.position.z>=-0.94 and box.end.z>=0.76 and box.size.y>0.95,
				"fire crest keeps its broad combat width and a visible side silhouette")
			_check(a.scale.is_equal_approx(Vector3(1.2,1.0,1.0)) and other.scale.is_equal_approx(Vector3(2.0,1.0,1.0)),
				"larger waves widen but do not inflate into the camera")
		else:
			_check(box.position.z >= -1.01 and box.end.z >= 1.65 and box.position.x >= -1.05 and box.end.x <= 1.05, str(style) + " forward edge stays within original head radius and wake lies behind")
		var verts: PackedVector3Array = geometry.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		signatures[hash(verts)] = true
		_check(verts.size() < 370 and verts.size() % 3 == 0, str(style) + " compact triangle count")
		a.look_at_from_position(Vector3(2,2,1),Vector3(10,2,1))
		_check((-a.global_transform.basis.z).normalized().is_equal_approx(Vector3.RIGHT) and other.position == Vector3.ZERO, str(style) + " independent transform, leading end faces travel")
		a.free(); other.free()
	_check(signatures.size() == Shape.STYLES.size(), "each style keeps a distinct silhouette even at the same pigment")
	var fx := FX.new()
	root.add_child(fx)
	var hit_zone := render.make(&"acid_spit", pigment,1.1)
	fx.add_child(hit_zone)
	fx._track(hit_zone,0.42,"projectile",{"velocity":Vector3.RIGHT*23, "projectile":44})
	fx.shots[44]=hit_zone
	fx._process(0.1)
	_check(hit_zone.position.is_equal_approx(Vector3.RIGHT*2.3),"normal render motion is not altered by the custom geometry")
	fx._process(0.35)
	_check(fx.shots.is_empty() and fx.items.is_empty() and hit_zone.is_queued_for_deletion(),"ordinary expiry removes only cosmetic state")
	var crest := render.make(&"fire_wave", Color("ff873c"), 3.3)
	fx.add_child(crest)
	fx._track(crest, 1.2, "projectile", {"velocity":Vector3.FORWARD*23,"projectile":45})
	fx.shots[45]=crest
	var other := render.make(&"shock_bolt",pigment,1.0)
	fx.add_child(other)
	fx._track(other,.65,"projectile",{"velocity":Vector3.RIGHT*2.0,"projectile":46})
	fx.shots[46]=other
	fx._retire_projectile(45)
	fx._retire_projectile(45)
	_check(crest.is_queued_for_deletion() and not crest.visible and fx.items.size()==1 and not fx.shots.has(45) and fx.shots.has(46),
		"confirmed hit/cover ending retires the exact cosmetic record at once, duplicates do nothing")
	other.free()
	fx._process(.03)
	_check(fx.items.is_empty() and fx.shots.is_empty(), "a freed visual is pruned before reading it as a typed Node3D")
	print("Projectile art: %d/%d, independent posed single surfaces and normal lifetime." % [checks-fails,checks])
	quit(0 if fails == 0 else 1)
