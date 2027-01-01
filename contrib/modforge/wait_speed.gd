extends Node

const RATES := [2, 4, 8, 16, 32]
var index := 0
var multiplier := 1
var toggle: Button
var speed: Button
var smoothed_camera: Camera2D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().connect("session_changed", _attach)
	get_window().focus_exited.connect(_stop)

func _attach(actor: Node) -> void:
	if not actor:
		return
	var stage: Node = get_parent().stage()
	if not stage: return
	var panel := stage.get_node_or_null("Overlay/Location/CommandPanel")
	if not panel or not "pause_button" in panel:
		return
	var row: Control = panel.pause_button.get_parent()
	toggle = _button(row, "WaitToggle", 62)
	speed = _button(row, "WaitRate", 52)
	toggle.pressed.connect(_toggle)
	speed.pressed.connect(_cycle)
	speed.tooltip_text = "切换等待速度（-）  2× → 4× → 8× → 16× → 32×"
	stage.tree_exiting.connect(_stop, CONNECT_ONE_SHOT)
	_refresh()
	panel.call_deferred("_queue_layout")

func _button(row: Control, id: String, width: int) -> Button:
	var b := Button.new()
	b.name = id
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(width, 34)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("242237") if state == "normal" else Color("493958")
		box.border_color = Color("8c799c") if state == "normal" else Color("ffe098")
		box.set_border_width_all(1)
		box.set_corner_radius_all(7)
		b.add_theme_stylebox_override(state, box)
	row.add_child(b)
	return b

func _refresh() -> void:
	toggle.text = "停止" if multiplier > 1 else "等待"
	toggle.tooltip_text = "停止等待（=）" if multiplier > 1 else "开始等待（=）"
	speed.text = "%d×" % RATES[index]
	for b in [toggle, speed]:
		b.add_theme_color_override("font_color", Color("ffe098") if multiplier > 1 else Color("efe8ff"))

func _shortcut_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.get_modifiers_mask() != 0:
		return
	if get_tree().paused or not is_instance_valid(toggle) or not toggle.is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	match event.keycode:
		KEY_EQUAL: _toggle()
		KEY_MINUS: _cycle()
		_: return
	get_viewport().set_input_as_handled()

func _toggle() -> void:
	_apply(1 if multiplier > 1 else RATES[index])

func _cycle() -> void:
	index = (index + 1) % RATES.size()
	_apply(RATES[index] if multiplier > 1 else 1)

func _apply(rate: int) -> void:
	var ratio := float(rate) / multiplier
	# The transformation cut-in also saves and restores the current time scale.
	var stage := get_tree().current_scene
	if stage and rate != multiplier:
		for child in stage.get_children():
			if "previous_speed" in child and "intro" in child and child.intro > 0:
				child.previous_speed *= ratio
	if rate > 1:
		_guard_camera()
	Engine.time_scale *= ratio
	multiplier = rate
	if rate == 1:
		_restore_camera()
	if is_instance_valid(toggle):
		_refresh()

func _stop() -> void:
	if multiplier > 1:
		_apply(1)

func _restore_camera() -> void:
	if is_instance_valid(smoothed_camera):
		smoothed_camera.position_smoothing_enabled = true
		if smoothed_camera.is_inside_tree():
			smoothed_camera.reset_smoothing()
	smoothed_camera = null

func _guard_camera() -> void:
	# Camera2D smoothing can overshoot repeatedly when time_scale inflates delta.
	var camera := get_viewport().get_camera_2d()
	if camera != smoothed_camera:
		_restore_camera()
	if camera and camera.position_smoothing_enabled:
		smoothed_camera = camera
		camera.position_smoothing_enabled = false
		camera.reset_smoothing()
		camera.force_update_scroll()

func _process(_delta: float) -> void:
	if multiplier > 1 and (get_tree().paused or not is_instance_valid(toggle) or not toggle.is_visible_in_tree()):
		_stop()
	elif multiplier > 1:
		_guard_camera()
