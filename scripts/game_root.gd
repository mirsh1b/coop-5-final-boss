extends Node

const Preview := preload("res://scripts/menu_vista.gd")

var backdrop: Node3D
var shell: CanvasLayer

func _ready() -> void:
	backdrop = Preview.new()
	backdrop.name = "MenuVista"
	add_child(backdrop)
	_make_splash()
	print("BOSS BROTHERS: project entry loaded")

func _make_splash() -> void:
	shell = CanvasLayer.new()
	shell.name = "TitleShell"
	add_child(shell)
	var surface := Control.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_child(surface)
	var padding := MarginContainer.new()
	padding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	padding.add_theme_constant_override("margin_left", 54)
	padding.add_theme_constant_override("margin_right", 32)
	padding.add_theme_constant_override("margin_top", 36)
	padding.add_theme_constant_override("margin_bottom", 30)
	surface.add_child(padding)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 11)
	padding.add_child(column)
	var intro := _label("ТРОННЫЙ ЗАЛ · КООПЕРАТИВ НА ДВОИХ", 14, Color("#ffbd80"))
	column.add_child(intro)
	column.add_child(_label("BOSS\nBROTHERS", 54, Color("#fff2db")))
	column.add_child(_label("Мы финальные боссы", 23, Color("#d1c2d6")))
	var stretch := Control.new()
	stretch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stretch)
	column.add_child(_label("Сборка проекта · Godot 4", 13, Color("#c4adbd")))

func _label(value: String, pixels: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_outline_color", Color("#170f1b"))
	label.add_theme_constant_override("outline_size", 5)
	return label
