extends Control

const Item := preload("res://items/item.gd")
const Style := preload("res://factory/interface_finish.gd")
var mask := 0
var corner := 0
var range_label := ""

func _init() -> void:
	custom_minimum_size = Vector2(44, 34)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_PASS
	focus_mode = FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and mask:
		var label := range_label
		range_label = ""
		set_range(mask,corner,label)

func present(info: Array) -> void:
	var data: Dictionary = info.back() if not info.is_empty() and info.back() is Dictionary else {}
	set_range(data.get("height", 0), data.get("corner", 0), data.get("height_label", "高度"))

func set_range(levels: int, edge := 0, label := "高度") -> void:
	visible = levels != 0
	if not visible:
		mask = 0
		return
	if mask == levels and corner == edge and range_label == label:
		return
	range_label = label
	var hint := tr(label) + "　" + Item.format_heights(levels)
	if edge:
		hint += tr("\n桌角　") + Item.format_heights(edge)
	mask = levels
	corner = edge
	tooltip_text = hint
	accessibility_name = hint
	queue_redraw()

func _draw() -> void:
	draw_style_box(Style.box(Style.Inset, Style.Highlight if has_focus() else Style.Edge, 0, 0, 4), Rect2(Vector2.ZERO, size))
	var ink := Style.Quiet
	draw_circle(Vector2(12, 7), 2.7, ink, true, -1, true)
	draw_line(Vector2(12, 12), Vector2(12, 20), ink, 4, true)
	draw_polyline(PackedVector2Array([Vector2(7,18), Vector2(9,12), Vector2(15,12), Vector2(17,18)]), ink, 2, true)
	draw_polyline(PackedVector2Array([Vector2(8,28), Vector2(12,20), Vector2(16,28)]), ink, 2, true)
	for i in 3:
		var level := 1 << i
		var y := 23 - i * 9
		if mask & level:
			draw_rect(Rect2(21, y, 15, 6), Style.HeightColors[level])
		else:
			draw_rect(Rect2(21, y + 2, 5, 2), Style.Edge)
			draw_rect(Rect2(30, y + 2, 6, 2), Style.Edge)
		if corner == level:
			draw_colored_polygon(PackedVector2Array([Vector2(36,y+3), Vector2(41,y), Vector2(41,y+6)]), Color("#ffd392"))
