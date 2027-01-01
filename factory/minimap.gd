extends "res://map_view.gd"

const Options := preload("res://factory/display_options.gd")
const Field := preload("res://factory/playfield.gd")
var _bounds := Rect2()
var _tray := Rect2()
var _star := Rect2()
var _layout := Options.minimap_layout
var _sizing := false

func _ready() -> void:
	_marks.draw.connect(_draw_grip)
	visibility_changed.connect(_cancel_drag)

func restore_layout() -> void:
	_clear_gesture()
	_layout = Options.minimap_layout
	_place_map()

func arrange(console: Control, mission: Control) -> void:
	var bottom: float = minf(console.poses.position.y - 16, console.spell_dock.position.y - 8)
	var area := Rect2(Vector2(12, Field.HEADER + 8),Vector2(console.dock.size.x - 24,bottom - Field.HEADER - 8))
	if not area.has_area(): return
	var tray: Rect2 = console.bag.item_row.get_global_rect() if console.bag.item_row.visible else Rect2()
	if tray.has_area(): tray = tray.grow(console.bag.TrayPadding * console.bag.item_row.scale.x)
	if console.spells.context.visible:
		var context: Rect2 = console.spells.context.get_rect()
		tray = tray.merge(context) if tray.has_area() else context
	var button: Button = console.hud.transformation_button
	var star := button.get_global_rect() if button and button.is_visible_in_tree() else Rect2()
	if area != _bounds or tray != _tray or star != _star:
		_bounds = area
		_tray = tray
		_star = star
		_place_map()
	# Keep the objective in the same left column even when the map is dragged away.
	mission.size.x = minf(size.x,console.spells.actions.position.x - area.position.x - 8)
	var goal := Rect2(Vector2(area.position.x,bottom - mission.size.y - 4),mission.size)
	if visible and goal.intersects(Rect2(position,size * scale).grow(4)):
		var above := position.y - mission.size.y - 4
		if above >= area.position.y:
			goal.position.y = above
		else:
			goal.position.x = position.x + size.x * scale.x + 4
			goal.position.y = position.y
	mission.position = goal.position

func _place_map() -> void:
	if not _bounds.has_area(): return
	var limit := _bounds.size / size
	scale = Vector2.ONE * minf(_layout.z,minf(limit.x,limit.y))
	position = _bounds.position + (_bounds.size - size * scale) * Vector2(_layout.x,_layout.y)
	# Temporary item and spell actions must not overwrite the player's saved anchor.
	for action: Rect2 in [_tray,_star]:
		if action.has_area() and action.grow(4).intersects(Rect2(position,size * scale)):
			position.y = maxf(_bounds.position.y, action.position.y - 4 - size.y * scale.y)

func _move_to(at: Vector2, factor: float) -> void:
	_layout.z = clampf(factor,Options.MAP_MIN,Options.MAP_MAX)
	var travel := _bounds.size - size * _layout.z
	var relative := at - _bounds.position
	if travel.x > 0: _layout.x = clampf(relative.x / travel.x,0,1)
	if travel.y > 0: _layout.y = clampf(relative.y / travel.y,0,1)
	_place_map()

func _commit() -> void:
	if _layout != Options.minimap_layout:
		Options.store_option("interface","minimap",_layout)

func _cancel_drag() -> void:
	restore_layout()
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_marks.queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED, NOTIFICATION_PAUSED]:
		_cancel_drag()

func _draw_grip() -> void:
	var corner := Vector2(size.x-5,5)
	var tint := Gold if _sizing and _pressed else Mint
	for offset in [5,11,17]:
		_marks.draw_line(corner - Vector2(offset,0),corner + Vector2(0,offset),Ink,4,true)
		_marks.draw_line(corner - Vector2(offset,0),corner + Vector2(0,offset),tint,1.8,true)

func _on_grip(at: Vector2) -> bool:
	var reach := maxf(26,(42 if device.using_touch else 24) / scale.x)
	return at.x >= size.x-reach and at.y <= reach

func _get_tooltip(at: Vector2) -> String:
	if _pressed or device.using_touch: return ""
	if _on_grip(at): return "拖动缩放"
	var tip := super(at)
	return tip if tip else "点击展开　拖动移位　滚轮缩放"

func _gui_input(event: InputEvent) -> void:
	if not _bounds.has_area(): return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_map(event)
		accept_event()
		return
	if not event is InputEventMouse: return
	# The joystick may own the emulated mouse while another finger moves the map.
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	# Local coordinates move with the map. Measure gestures in its parent's space.
	var at: Vector2 = get_transform() * event.position
	if event is InputEventMouseMotion:
		if not _pressed:
			mouse_default_cursor_shape = CURSOR_BDIAGSIZE if _on_grip(event.position) else CURSOR_POINTING_HAND
			return
		_drag_to(at)
		accept_event()
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and not _pressed:
			_layout.z = clampf(_layout.z + (.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -.1),Options.MAP_MIN,Options.MAP_MAX)
			_place_map()
			_commit()
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	accept_event()
	_pointer(event,at)

func _pointer(event: InputEvent, at: Vector2) -> void:
	if event.canceled:
		_cancel_drag()
	elif event.pressed:
		_origin = at
		_last_drag = at
		_sizing = _on_grip(event.position)
		_pressed = true
		_dragging = false
		_marks.queue_redraw()
	elif _pressed:
		_drag_to(at)
		var clicked := not _dragging and not _sizing and Rect2(Vector2.ZERO,size).has_point(event.position)
		_pressed = false
		_dragging = false
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_marks.queue_redraw()
		_commit()
		if clicked: expand_requested.emit()

func _drag_to(at: Vector2) -> void:
	if not _dragging and at.distance_squared_to(_origin) <= 64: return
	_dragging = true
	var delta := at - _last_drag
	if delta.is_zero_approx(): return
	_last_drag = at
	if _sizing:
		var factor := clampf(scale.x + delta.dot(Vector2(size.x,-size.y)) / size.length_squared(),Options.MAP_MIN,Options.MAP_MAX)
		_move_to(position + Vector2(0,size.y*(scale.y-factor)),factor)
	else:
		mouse_default_cursor_shape = CURSOR_MOVE
		_move_to(position + delta,scale.x)

func _touch_map(event: InputEvent) -> void:
	var at: Vector2 = get_transform() * event.position
	if event is InputEventScreenTouch and event.pressed:
		if _contacts.size() >= 2: return
		_contacts[event.index] = at
		if _contacts.size() == 1:
			_pointer(event,at)
			return
		_sizing = false
		_dragging = true
	elif not _contacts.has(event.index):
		return
	elif event is InputEventScreenTouch:
		_contacts.erase(event.index)
		if event.canceled or _contacts.is_empty():
			_pointer(event,at)
		else:
			_pinch_span = 0
			_last_drag = _contacts.values()[0]
		return
	var motion: Vector2 = (at - _contacts[event.index]) * .5
	_contacts[event.index] = at
	if _contacts.size() == 1:
		_drag_to(at)
		return
	var points := _contacts.values()
	var span := maxf(20,points[0].distance_to(points[1]))
	if _pinch_span > 0:
		var center: Vector2 = points[0].lerp(points[1],.5)
		var factor := clampf(scale.x * span / _pinch_span,Options.MAP_MIN,Options.MAP_MAX)
		_move_to(center + (position - center + motion) * factor / scale.x,factor)
	_pinch_span = span
