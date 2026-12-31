extends Node

const Keys := preload("res://factory/key_bindings.gd")

signal changed
var using_gamepad := false
var using_touch := OS.has_feature("mobile")
var _pointer_finger := -1
var _pending_pointer := false
var show_action_names: bool:
	get: return OS.has_feature("mobile") or using_touch

# Godot sends the emulated mouse press just before the corresponding touch.
# The finger that owns the mouse is not necessarily index zero.
func extra_press(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and event.pressed and event.index != _pointer_finger

# Keep menu confirmation local to the focused control; A also moves items in the field.
static func bind_menu_accept(button: BaseButton) -> void:
	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	var shortcut := Shortcut.new()
	shortcut.events = [confirm]
	button.shortcut = shortcut
	button.shortcut_context = button
	button.shortcut_in_tooltip = false

# Android back is a navigation action, not a keyboard device change.
static func navigate_back(viewport: Viewport) -> void:
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	viewport.push_input(back)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		navigate_back(get_viewport())

func _ready() -> void:
	get_node("/root/KeyboardBindings").changed.connect(changed.emit)

func interaction_key(alternate := false) -> String:
	if using_touch: return ""
	if using_gamepad: return "B" if alternate else "X"
	return Keys.label(&"mouth_nudge" if alternate else &"interact")

func interaction_hint(action: String, hold := false, alternate := false) -> String:
	var key := interaction_key(alternate)
	if key.is_empty(): return tr("长按　") + tr(action) if hold else tr(action)
	return (tr("长按 ") if hold else "") + key + "　" + tr(action)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		_pending_pointer = event.pressed
	elif event is InputEventScreenTouch and event.pressed and _pending_pointer:
		_pointer_finger = event.index
		_pending_pointer = false
	var pad := using_gamepad
	var touch := using_touch
	if event is InputEventScreenTouch or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		touch = true
		pad = false
	elif event is InputEventJoypadButton and event.pressed:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.25:
		pad = true
	elif event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed:
		pad = false
	elif event is InputEventMouseMotion and not event.relative.is_zero_approx():
		touch = false
		pad = false
	if pad or (event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION) or event is InputEventKey:
		touch = false
	if pad != using_gamepad or touch != using_touch:
		using_touch = touch
		using_gamepad = pad
		changed.emit()
