extends Control
# Lightweight dual-thumb horizontal range slider for DG-LAB intensity/random range.
# Supports mouse & touch dragging, step snapping, and silent external updates.
signal range_changed(min_value: int, max_value: int)

const TRACK_BG := Color("#2a3150")
const TRACK_EDGE := Color("#3d4a72")
const FILL_SINGLE := Color("#8a7dd4")
const FILL_RANGE := Color("#45b3a8")
const THUMB_FILL := Color("#e8edf8")
const THUMB_MIN := Color("#6de0d2")
const THUMB_MAX := Color("#c6beff")
const THUMB_R := 9.0
const TRACK_H := 6.0

var min_limit := 0
var max_limit := 100
var step := 1
var min_value := 0
var max_value := 0
var range_mode := false
var editable := true

var _dragging := -1 # -1 none, 0 min handle, 1 max handle
var _hover := -1
var _drag_pointer := -1


func _init() -> void:
	custom_minimum_size = Vector2(120, 26)
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func configure(p_max_limit: int, p_step: int, p_range_mode: bool, p_min_val: int, p_max_val: int, p_editable := true) -> void:
	max_limit = maxi(0, p_max_limit)
	step = maxi(1, p_step)
	range_mode = p_range_mode
	editable = p_editable
	if not editable: _dragging = -1
	max_value = clampi(p_max_val, min_limit, max_limit)
	min_value = clampi(p_min_val, min_limit, max_value)
	queue_redraw()


func _usable_width() -> float:
	return maxf(1.0, size.x - THUMB_R * 2.0)


func _val_to_x(v: int) -> float:
	if max_limit <= min_limit:
		return THUMB_R
	var t := clampf(float(v - min_limit) / float(max_limit - min_limit), 0.0, 1.0)
	return THUMB_R + t * _usable_width()


func _x_to_val(x: float) -> int:
	if max_limit <= min_limit:
		return min_limit
	var t := clampf((x - THUMB_R) / _usable_width(), 0.0, 1.0)
	var raw := min_limit + t * float(max_limit - min_limit)
	var snapped := roundi(raw / float(step)) * step
	return clampi(snapped, min_limit, max_limit)


func _pick_handle(x: float) -> int:
	if not range_mode:
		return 1
	var xmin := _val_to_x(min_value)
	var xmax := _val_to_x(max_value)
	var dmin := absf(x - xmin)
	var dmax := absf(x - xmax)
	if is_equal_approx(xmin, xmax):
		return 0 if x < xmin else 1
	return 0 if dmin < dmax else 1


func _apply_drag(x: float) -> void:
	if not editable or _dragging < 0:
		return
	var v := _x_to_val(x)
	var old_min := min_value
	var old_max := max_value
	if _dragging == 0:
		min_value = clampi(v, min_limit, max_value)
	else:
		max_value = clampi(v, min_value if range_mode else min_limit, max_limit)
		if not range_mode:
			min_value = mini(min_value, max_value)
	if min_value != old_min or max_value != old_max:
		queue_redraw()
		range_changed.emit(min_value, max_value)


func _gui_input(event: InputEvent) -> void:
	if not editable: return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var pointer: int = event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else -1
	if _dragging >= 0 and pointer != _drag_pointer: return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		if event.pressed:
			_drag_pointer = pointer
			_dragging = _pick_handle(event.position.x)
			_apply_drag(event.position.x)
		else:
			_dragging = -1
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion or event is InputEventScreenDrag:
		if _dragging >= 0:
			_apply_drag(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion:
			var next_hover := _pick_handle(event.position.x) if Rect2(Vector2.ZERO, size).has_point(event.position) else -1
			if next_hover != _hover:
				_hover = next_hover
				queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED]:
		_dragging = -1
		_hover = -1
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT and _dragging < 0 and _hover >= 0:
		_hover = -1
		queue_redraw()


func _draw() -> void:
	var cy := size.y * 0.5
	var x0 := THUMB_R
	var x1 := maxf(x0, size.x - THUMB_R)
	var track_rect := Rect2(x0, cy - TRACK_H * 0.5, x1 - x0, TRACK_H)
	draw_rect(track_rect, TRACK_BG, true)
	draw_rect(track_rect, TRACK_EDGE, false, 1.0)

	var xmin := _val_to_x(min_value) if range_mode else x0
	var xmax := _val_to_x(max_value)
	var fill_color := FILL_RANGE if range_mode else FILL_SINGLE
	if not editable:
		fill_color = fill_color.darkened(0.45)
	if xmax > xmin:
		draw_rect(Rect2(xmin, cy - TRACK_H * 0.5, xmax - xmin, TRACK_H), fill_color, true)

	if range_mode:
		var r_min := THUMB_R + (1.5 if _dragging == 0 or _hover == 0 else 0.0)
		draw_circle(Vector2(xmin, cy), r_min, THUMB_MIN if editable else TRACK_EDGE)
		draw_circle(Vector2(xmin, cy), maxf(2.0, r_min - 2.5), THUMB_FILL if editable else TRACK_BG)

	var r_max := THUMB_R + (1.5 if _dragging == 1 or _hover == 1 else 0.0)
	draw_circle(Vector2(xmax, cy), r_max, (THUMB_MAX if not range_mode else THUMB_MIN) if editable else TRACK_EDGE)
	draw_circle(Vector2(xmax, cy), maxf(2.0, r_max - 2.5), THUMB_FILL if editable else TRACK_BG)
