extends RefCounted

const BODY := preload("res://factory/art/fonts/body.otf")
const INK := Color("#101924")
const FACE := Color("#192534")
const EDGE := Color("#33465b")
const QUIET := Color("#afc2d7")
const PAPER := Color("#eef4ff")
const MINT := Color("#85e4cc")
const GOLD := Color("#f4d39d")

static func box(fill: Color, edge: Color, radius: int, x: int, y: int) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.set_corner_radius_all(radius)
	if edge.a > 0:
		skin.border_color = edge
		skin.set_border_width_all(1)
	skin.content_margin_left = x
	skin.content_margin_right = x
	skin.content_margin_top = y
	skin.content_margin_bottom = y
	return skin

static func theme() -> Theme:
	var design := Theme.new()
	design.default_font = BODY
	design.default_font_size = 17
	design.set_constant("separation", "HBoxContainer", 8)
	design.set_constant("separation", "VBoxContainer", 10)
	design.set_color("font_color", "Label", PAPER)
	var normal := box(Color("#24364b"), Color("#40566f"), 6, 12, 6)
	var hover := box(Color("#2b4559"), MINT, 6, 12, 6)
	var down := box(Color("#1e4b4c"), MINT, 6, 12, 6)
	var focus := box(Color.TRANSPARENT, GOLD, 6, 0, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	for kind in ["Button", "OptionButton"]:
		design.set_stylebox("normal", kind, normal)
		design.set_stylebox("hover", kind, hover)
		design.set_stylebox("pressed", kind, down)
		design.set_stylebox("hover_pressed", kind, down)
		design.set_stylebox("disabled", kind, box(FACE, EDGE, 6, 12, 6))
		design.set_color("font_disabled_color", kind, Color("#94a4b9"))
	for kind in ["Button", "OptionButton", "CheckBox", "CheckButton", "LineEdit", "TextEdit"]:
		design.set_color("font_color", kind, PAPER)
		design.set_color("font_pressed_color", kind, MINT)
		design.set_color("font_hover_pressed_color", kind, MINT)
		design.set_color("font_hover_color", kind, Color.WHITE)
		design.set_stylebox("focus", kind, focus)
	for kind in ["LineEdit", "TextEdit", "ItemList", "Tree"]:
		design.set_stylebox("normal", kind, box(INK, EDGE, 6, 8, 6))
		design.set_stylebox("read_only", kind, box(INK, EDGE, 6, 8, 6))
	design.set_stylebox("panel", "PopupMenu", box(FACE, EDGE, 8, 8, 8))
	design.set_stylebox("hover", "PopupMenu", hover)
	design.set_constant("v_separation", "PopupMenu", 12)
	design.set_stylebox("background", "ProgressBar", box(INK, Color.TRANSPARENT, 5, 0, 0))
	design.set_stylebox("fill", "ProgressBar", box(MINT, Color.TRANSPARENT, 5, 0, 0))
	return design

static func tint(item: Label, color: Color, points: int) -> Label:
	item.add_theme_color_override("font_color", color)
	item.add_theme_font_size_override("font_size", points)
	return item

static func nav(item: Button, selected: bool) -> void:
	var fill := Color("#1d4649") if selected else Color.TRANSPARENT
	var border := Color("#356864") if selected else Color.TRANSPARENT
	item.add_theme_stylebox_override("normal", box(fill, border, 7, 15, 10))
	item.add_theme_color_override("font_color", MINT if selected else QUIET)

static func emblem(area: Control) -> void:
	for i in 3:
		var y := 6.0 + i * 9.0
		var x := [11.0, 24.0, 15.0][i] as float
		area.draw_line(Vector2(4, y), Vector2(31, y), MINT, 2, true)
		area.draw_circle(Vector2(x, y), 4, INK, true, -1, true)
		area.draw_circle(Vector2(x, y), 3, MINT, false, 2, true)
