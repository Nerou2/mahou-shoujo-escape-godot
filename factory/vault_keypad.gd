extends ColorRect

signal wrong_code

const Style := preload("res://factory/interface_finish.gd")
var stage: Node
var door: Node2D
var _digits := ""
var _cells: Array[Label] = []
var _confirm: Button
var _error := Label.new()

func _ready() -> void:
	name = "VaultKeypad"
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#0a1024ba")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"), 20)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.window())
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var header := Style.print_header(column)
	var title := Style.label(door.get_parent().title(), 25, Style.Print, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(80, 44)
	back.pressed.connect(_close)
	header.add_child(back)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	for i in 4:
		var digit := Style.label("", 34)
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		digit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		digit.custom_minimum_size.y = 66
		digit.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(digit)
		_cells.append(digit)
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_error.custom_minimum_size.y = 66
	_error.size_flags_horizontal = SIZE_EXPAND_FILL
	_error.add_theme_color_override("font_color",Color("#ff9e99"))
	_error.add_theme_stylebox_override("normal", Style.box(Style.Ink, Style.Edge, 0, 0))
	row.add_child(_error)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for key in ["1","2","3","4","5","6","7","8","9","退格","0","确认"]:
		var button := Button.new()
		button.text = key
		button.custom_minimum_size = Vector2(110, 58)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 22 if key.length() > 1 else 26)
		button.pressed.connect(_press.bind(key))
		grid.add_child(button)
	_confirm = grid.get_child(-1)
	_confirm.add_theme_color_override("font_color", Style.Mint)
	_refresh()
	grid.get_child(0).grab_focus()
	get_tree().paused = true

func _refresh(wrong := false) -> void:
	var message := tr("密码错误") if wrong else ""
	_error.visible = wrong and message.length() != 4
	_error.text = message if _error.visible else ""
	for i in 4:
		_cells[i].visible = not _error.visible
		if _error.visible: continue
		var border := Style.Mint if i == _digits.length() else Style.Edge
		_cells[i].text = message[i] if wrong else _digits.substr(i, 1)
		_cells[i].add_theme_color_override("font_color", Color("#ff9e99") if wrong else Style.Paper)
		_cells[i].add_theme_stylebox_override("normal", Style.box(Style.Ink, Style.Edge if wrong else border, 0, 0))
	_confirm.disabled = _digits.length() < 4

func _press(key: String) -> void:
	if key == "退格":
		_digits = _digits.left(-1)
	elif key == "确认":
		if _digits.length() != 4: return
		if not door.has_lock or stage.interaction_slot(door) < 0:
			_close()
			return
		if door.unlock(_digits):
			stage.player.action_resolved.emit(true)
			_close()
			return
		_digits = ""
		_refresh(true)
		wrong_code.emit()
		return
	elif _digits.length() < 4:
		_digits += key
	_refresh()

func _close() -> void:
	hide()
	get_tree().paused = false
	queue_free()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_close()
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode
		var key := ""
		if code >= KEY_0 and code <= KEY_9: key = str(code - KEY_0)
		elif code >= KEY_KP_0 and code <= KEY_KP_9: key = str(code - KEY_KP_0)
		elif code == KEY_BACKSPACE: key = "退格"
		elif code in [KEY_ENTER, KEY_KP_ENTER]: key = "确认"
		else: return
		get_viewport().set_input_as_handled()
		_press(key)
