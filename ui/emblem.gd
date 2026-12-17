extends Control
## Small readable geometric boss portraits. File-backed portraits take precedence in the roster.
var element := "fire"
var ink := Color("#f4a163")
var _texture: Texture2D
var _portrait := ""
static var _portraits: Dictionary = {}


func show_boss(info: Dictionary) -> void:
	var chosen_element := str(info.get("element", "fire"))
	var chosen_ink := Color.from_string(str(info.get("color", "")), Color("#a49aaa"))
	var path := str(info.get("portrait", ""))
	if not path.begins_with("res://assets/actors/portraits/"):
		path = ""
	if _portrait == path and element == chosen_element and ink == chosen_ink:
		return
	element = chosen_element
	ink = chosen_ink
	_portrait = path
	_texture = null
	if not path.is_empty() and ResourceLoader.exists(path):
		if not _portraits.has(path):
			_portraits[path] = load(path) as Texture2D
		_texture = _portraits[path]
	queue_redraw()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	queue_redraw()

func _draw() -> void:
	var r := minf(size.x, size.y) * .42
	var o := size * .5
	if r < 2.0:
		return
	var b := func(points: Array, color: Color) -> void:
		var polygon := PackedVector2Array()
		for point: Vector2 in points:
			polygon.append(o + point * r)
		draw_colored_polygon(polygon, color)
	var border := PackedVector2Array([o + Vector2(-.8, -.58) * r, o + Vector2(.8, -.58) * r, o + Vector2(.94, .30) * r,
		o + Vector2(.0, .95) * r, o + Vector2(-.94, .30) * r, o + Vector2(-.8, -.58) * r])
	draw_colored_polygon(border.slice(0, 5), Color("#151220").lerp(ink, .22))
	draw_polyline(border, ink.darkened(.13), maxf(1.0, r * .059), true)
	if _texture:
		var ratio := _texture.get_size().aspect()
		var extent := Vector2(minf(1.64, 1.58 * ratio), minf(1.58, 1.64 / ratio)) * r
		draw_texture_rect(_texture, Rect2(o - extent * .5 + Vector2(0, .04 * r), extent), false)
		return
	match element:
		"death", "necrotic", "undead":
			b.call([Vector2(-.4,.22),Vector2(-.48,-.12),Vector2(-.32,-.37),Vector2(.32,-.37),Vector2(.48,-.12),Vector2(.4,.22),Vector2(.24,.34),Vector2(.22,.52),Vector2(-.22,.52),Vector2(-.24,.34)], ink)
			draw_circle(o + Vector2(-.18,.06) * r, r * .11, Color("#191527"))
			draw_circle(o + Vector2(.18,.06) * r, r * .11, Color("#191527"))
			b.call([Vector2(-.07,.3),Vector2(0,.21),Vector2(.07,.3)], Color("#191527"))
			b.call([Vector2(-.36,-.41),Vector2(-.43,-.7),Vector2(-.14,-.57),Vector2(0,-.83),Vector2(.14,-.57),Vector2(.43,-.7),Vector2(.36,-.41)], ink.lightened(.27))
		"stone", "earth":
			b.call([Vector2(-.6,.34), Vector2(-.32,-.35), Vector2(-.09,-.48), Vector2(.15,-.31), Vector2(.34,-.35), Vector2(.61,.34), Vector2(.19,.48), Vector2(-.21,.48)], ink)
			b.call([Vector2(-.29,.31), Vector2(-.08,-.35), Vector2(.20,-.1), Vector2(.09,.14), Vector2(.33,.37)], ink.lightened(.23))
		"storm", "lightning":
			b.call([Vector2(.18,-.65),Vector2(-.41,.07),Vector2(-.03,.07),Vector2(-.17,.62),Vector2(.43,-.02),Vector2(.04,-.02)], ink.lightened(.15))
		"dragon":
			b.call([Vector2(-.53,-.26),Vector2(-.32,.26),Vector2(-.11,-.01),Vector2(.11,-.01),Vector2(.33,.26),Vector2(.55,-.27),Vector2(.15,-.13),Vector2(.13,-.41),Vector2(0,-.62),Vector2(-.16,-.39),Vector2(-.13,-.13)], ink)
		"acid", "slime":
			b.call([Vector2(-.49,.36),Vector2(-.4,.03),Vector2(-.22,-.16),Vector2(-.27,-.49),Vector2(.02,-.24),Vector2(.23,-.55),Vector2(.22,-.17),Vector2(.44,.07),Vector2(.50,.36),Vector2(.10,.45),Vector2(-.25,.45)], ink)
			draw_circle(o + Vector2(-.16,.16) * r, r * .054, Color("#191527"))
			draw_circle(o + Vector2(.16,.16) * r, r * .054, Color("#191527"))
		_:
			b.call([Vector2(-.37,.29),Vector2(-.39,.0),Vector2(-.14,-.29),Vector2(-.16,-.06),Vector2(.09,-.36),Vector2(.1,-.69),Vector2(.41,-.26),Vector2(.44,.1),Vector2(.3,.4),Vector2(.0,.5)], ink)
			b.call([Vector2(-.19,.26),Vector2(-.11,.08),Vector2(-.02,.22),Vector2(.19,-.13),Vector2(.26,.06),Vector2(.28,.31),Vector2(.11,.44),Vector2(-.02,.46)], ink.lightened(.35))
