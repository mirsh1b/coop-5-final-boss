extends RefCounted
## Shared Russian UI styles. No downloaded fonts; title picks a system serif with Cyrillic fallback.

const PAPER := Color("#f7ebd6")
const DIM := Color("#b5b1c3")
const GOLD := Color("#edbc79")
const CINDER := Color("#ee7964")
const TEAL := Color("#8bd9c5")
const BASE := Color("#141122")
const MID := Color("#211b32")
const LINE := Color("#584656")
const BODY_SIZE := 17
static var _title_font: Font

static func palette() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = BODY_SIZE
	theme.set_color("font_color", "Label", PAPER)
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", PAPER)
	theme.set_color("font_disabled_color", "Button", Color("#8b8494"))
	theme.set_color("font_color", "OptionButton", PAPER)
	theme.set_color("font_hover_color", "OptionButton", PAPER)
	theme.set_color("font_pressed_color", "OptionButton", PAPER)
	theme.set_color("font_color", "LineEdit", PAPER)
	theme.set_color("font_placeholder_color", "LineEdit", DIM)
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_color("selection_color", "LineEdit", Color("#5d3e52"))
	theme.set_color("font_color", "CheckButton", PAPER)
	for node_type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", node_type, surface(MID, LINE, 10, 12))
		theme.set_stylebox("hover", node_type, surface(Color("#35233f"), GOLD.darkened(.25), 10, 12))
		theme.set_stylebox("pressed", node_type, surface(Color("#42293f"), GOLD, 10, 12))
		theme.set_stylebox("disabled", node_type, surface(Color("#1b1827"), Color("#3e3445"), 10, 12))
		theme.set_stylebox("focus", node_type, focus_ring())
	var popup := surface(Color("#211a31"), GOLD.darkened(.37), 8, 9)
	theme.set_stylebox("panel", "PopupMenu", popup)
	theme.set_stylebox("hover", "PopupMenu", surface(Color("#503245"), LINE, 6, 6))
	theme.set_color("font_color", "PopupMenu", PAPER)
	theme.set_color("font_hover_color", "PopupMenu", PAPER)
	theme.set_color("font_disabled_color", "PopupMenu", DIM.darkened(.25))
	theme.set_constant("v_separation", "PopupMenu", 10)
	theme.set_stylebox("normal", "LineEdit", surface(Color("#100f1b"), LINE, 9, 11))
	theme.set_stylebox("focus", "LineEdit", focus_ring())
	theme.set_stylebox("read_only", "LineEdit", surface(Color("#100f1b"), LINE, 9, 11))
	theme.set_stylebox("slider", "HSlider", surface(Color("#2c253e"), LINE, 4))
	theme.set_stylebox("grabber_area", "HSlider", surface(GOLD.darkened(.33), Color.TRANSPARENT, 4))
	theme.set_stylebox("grabber_area_highlight", "HSlider", surface(GOLD, Color.TRANSPARENT, 4))
	var separator := StyleBoxLine.new()
	separator.color = LINE
	separator.thickness = 1
	theme.set_stylebox("separator", "HSeparator", separator)
	theme.set_stylebox("panel", "PanelContainer", surface(BASE, LINE, 12, 15))
	theme.set_color("font_color", "TooltipLabel", PAPER)
	theme.set_stylebox("panel", "TooltipPanel", surface(BASE, LINE, 7, 8))
	return theme

static func surface(tint: Color, border: Color, corner: int = 12, padding: int = 0, shadow: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.border_color = border
	box.set_border_width_all(1 if border.a > 0.0 else 0)
	box.set_corner_radius_all(corner)
	box.anti_aliasing_size = .8
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	if shadow > 0:
		box.shadow_color = Color(0, 0, 0, .34)
		box.shadow_size = shadow
		box.shadow_offset = Vector2(0, 5)
	return box

static func focus_ring() -> StyleBoxFlat:
	var box := surface(Color.TRANSPARENT, GOLD, 10)
	box.draw_center = false
	box.set_border_width_all(2)
	box.expand_margin_left = 1
	box.expand_margin_top = 1
	box.expand_margin_right = 1
	box.expand_margin_bottom = 1
	return box

static func display_font() -> Font:
	if not _title_font:
		var type := SystemFont.new()
		type.font_names = PackedStringArray(["Georgia", "DejaVu Serif", "Noto Serif", "Liberation Serif"])
		type.font_weight = 800
		type.allow_system_fallback = true
		_title_font = type
	return _title_font

static func label(text: String, pixels: int = BODY_SIZE, ink: Color = PAPER, wrap: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", ink)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node

static func title(text: String, pixels: int, ink: Color = PAPER) -> Label:
	var node := label(text, pixels, ink)
	node.add_theme_font_override("font", display_font())
	return node

static func outlined(node: Label, pixels: int = 4) -> Label:
	node.add_theme_color_override("font_outline_color", Color("#0c0913"))
	node.add_theme_constant_override("outline_size", pixels)
	return node

static func button(text: String, callback: Callable, primary: bool = false) -> Button:
	var node := Button.new()
	node.text = text
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.custom_minimum_size.y = 44.0
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if callback.is_valid():
		node.pressed.connect(callback)
	if primary:
		highlight(node)
	return node

static func highlight(node: Button) -> void:
	const INK := Color("#201421")
	node.add_theme_stylebox_override("normal", surface(Color("#e5b36f"), Color("#fff1bb"), 9, 12))
	node.add_theme_stylebox_override("hover", surface(Color("#f8c886"), Color("#fff1bb"), 9, 12))
	node.add_theme_stylebox_override("pressed", surface(Color("#c89860"), Color("#fff1bb"), 9, 12))
	# The usual golden outline disappears on the primary button's golden face.
	# An inset dark ring stays distinct in normal, hover and pressed states.
	var contrast := focus_ring()
	contrast.border_color = Color("#28192e")
	contrast.set_border_width_all(3)
	contrast.expand_margin_left = -2
	contrast.expand_margin_top = -2
	contrast.expand_margin_right = -2
	contrast.expand_margin_bottom = -2
	node.add_theme_stylebox_override("focus", contrast)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		node.add_theme_color_override(c, INK)

static func column(gap: int = 10) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box

static func row(gap: int = 9) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box

static func card(inside: Control, tint: Color = BASE, rim: Color = LINE, padding: int = 16, shadow: int = 6) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", surface(tint, rim, 12, padding, shadow))
	panel.add_child(inside)
	return panel

static func flex(parent: Container) -> Control:
	var empty := Control.new()
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(empty)
	return empty

static func tag(text: String, ink: Color, fill: Color = Color("#2e2135")) -> PanelContainer:
	var label_node := label(text, 13, ink)
	label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var panel := card(label_node, fill, ink.darkened(.58), 7, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return panel

static func bar(ink: Color, minimum_height: float = 13.0) -> ProgressBar:
	var node := ProgressBar.new()
	node.min_value = 0.0
	node.max_value = 1.0
	node.step = 0.0
	node.show_percentage = false
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.custom_minimum_size.y = minimum_height
	node.add_theme_stylebox_override("background", surface(Color("#151222"), Color("#574658"), 6))
	node.add_theme_stylebox_override("fill", surface(ink, ink.lightened(.21), 6))
	return node

static func rarity_color(value: String) -> Color:
	match value:
		"uncommon": return Color("#81d3a6")
		"rare": return Color("#7cbdf1")
		"epic": return Color("#c1a2ff")
		"legendary": return Color("#ffc47d")
	return Color("#d6c7bf")
