extends Control

const Collar := preload("res://player/shock_collar.gd")
const GOLD := Color("#ffda79")
const CYAN := Color("#7ddfd3")
const MUTED := Color("#71829c")
const RAIL := Color("#263347")
var collar: Collar

func _init() -> void:
	custom_minimum_size = Vector2(120, 33)
	size_flags_horizontal = SIZE_EXPAND_FILL
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	hide()

func display(device: Collar) -> void:
	collar = device
	visible = collar != null
	if not collar: return
	accessibility_name = _details()
	accessibility_description = _progress()
	queue_redraw()

func _details() -> String:
	var mode := "随机" if collar.mode == Collar.Mode.RANDOM else "固定"
	if collar.switched_off: mode = "已关闭"
	elif not collar.ready: mode = "电量不足"
	var charge := String.num(collar.charge, 1).trim_suffix(".0")
	return tr("%s %d档  %s/%d") % [tr(mode), collar.strength, charge, int(collar.capacity)]

func _progress() -> String:
	return tr("动作累计 %.2f / %d 秒") % [collar.activity, Collar.ACTION_PERIOD]

func _get_tooltip(_at: Vector2) -> String:
	if not collar: return ""
	return tr("电击强度与电量　%s\n%s") % [_details(), _progress()]

func _draw() -> void:
	if not collar: return
	var active := collar.ready
	var flash := collar.flash / Collar.FLASH_TIME
	var ink := (GOLD if active else MUTED).lerp(Color.WHITE, flash)
	var details := has_focus() or get_viewport().gui_get_hovered_control() == self
	var y := 23.0 if details else 16.0
	var bolt := PackedVector2Array([Vector2(10,-10),Vector2(18,-10),Vector2(12,-2),Vector2(19,-2),Vector2(6,11),Vector2(9,2),Vector2(3,2)])
	draw_set_transform(Vector2(0, y))
	draw_colored_polygon(bolt, ink)
	if collar.switched_off:
		draw_line(Vector2(2,-9),Vector2(20,9),Color("#ec9992"),2.2,true)
	for i in 3:
		var height := 6.0 + 4.0 * i
		draw_rect(Rect2(24 + i*6, 7-height, 4, height), ink if i < collar.strength else RAIL)
	var w := size.x - 54.0
	var tint := CYAN if active else (MUTED if collar.switched_off else Color("#eb8b79"))
	draw_rect(Rect2(47,-6,w,11), RAIL)
	draw_rect(Rect2(47,-6,w,11), MUTED,false,1)
	draw_rect(Rect2(49,-4,(w-4)*collar.charge/collar.capacity,7), tint.lerp(Color.WHITE,flash))
	draw_rect(Rect2(49+w,-3,3,5), MUTED)
	draw_rect(Rect2(47,8,w,2), RAIL)
	draw_rect(Rect2(47,8,w*collar.activity/Collar.ACTION_PERIOD,2), ink)
	if details:
		draw_string(get_theme_default_font(), Vector2(0, -12), _details(), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 12, Color("#d2daff"))
		if size.x >= 240:
			draw_string(get_theme_default_font(), Vector2(0, -12), _progress(), HORIZONTAL_ALIGNMENT_LEFT, size.x, 12, ink)
