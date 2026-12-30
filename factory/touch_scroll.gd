extends ScrollContainer

var drag_surface: Control
var swipe := preload("res://factory/list_swipe.gd").new()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		set_process_input(is_visible_in_tree())
	if what in [NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED]:
		_end_swipe(true)

func _end_swipe(cancel_tap: bool) -> void:
	if not swipe.start.is_finite(): return
	swipe.start = Vector2.INF
	if cancel_tap and not swipe.scrolling:
		propagate_notification(NOTIFICATION_SCROLL_BEGIN)
	if cancel_tap or swipe.scrolling:
		propagate_notification(NOTIFICATION_SCROLL_END)
	swipe.scrolling = false

func _input(event: InputEvent) -> void:
	if event.device != InputEvent.DEVICE_ID_EMULATION or not event is InputEventMouse: return
	var bar := get_v_scroll_bar()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_end_swipe(true)
			if bar.max_value <= bar.page: return
			# Only claim the actual hit, leaving overlays, sliders and model rotation alone.
			var hit := get_viewport().gui_get_hovered_control()
			if not hit or (hit != self and not is_ancestor_of(hit)): return
			if hit is Range or hit is LineEdit or hit == drag_surface: return
			swipe.begin(event.position, bar)
		elif swipe.start.is_finite():
			_end_swipe(event.canceled or swipe.start.distance_to(event.position) > swipe.Slop)
	elif event is InputEventMouseMotion and swipe.start.is_finite():
		var was_scrolling := swipe.scrolling
		swipe.move(event.position, bar)
		if swipe.scrolling and not was_scrolling:
			# Disarm the pressed button even if the finger returns to its original row.
			propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		get_viewport().set_input_as_handled()
