extends Button

const Mode := preload("res://modpanel/availability.gd")
const Style := preload("res://modpanel/ui_skin.gd")
const HOME := Vector2(0.0, 0.5)
const INSET := Vector2(6, 6)
const DRAG_DISTANCE := 7.0
const FREE := -2
const MOUSE := -1

signal moved(ratio: Vector2)

var ratio := HOME
var _pointer := FREE
var _start := Vector2.ZERO
var _grab := Vector2.ZERO
var _drag := false
var _blocked := {}
var _emulated := false

func _ready() -> void:
	if not Mode.allows_tools():
		hide()
		return
	name = "ModLauncher"
	text = "MOD"
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle_mode = true
	add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var active: bool = state in ["pressed", "hover_pressed"]
		var hovered: bool = state in ["hover", "hover_pressed"]
		var fill := Color("#164940") if active else Color("#111c2bef")
		var edge := Style.GOLD if hovered else (Style.MINT if active else Color("#508b89"))
		var skin := Style.box(fill.lightened(0.08) if hovered else fill, edge, 11, 6, 4)
		skin.content_margin_left = 16
		skin.shadow_size = 3
		skin.shadow_color = Color(0, 0, 0, 0.23)
		add_theme_stylebox_override(state, skin)
		var color := Style.PAPER if active else Style.MINT
		add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", color)
	size = Vector2(64, 44)
	get_window().focus_exited.connect(cancel)

func _draw() -> void:
	var tint := Style.GOLD if _pointer != FREE else Style.MINT
	for i in 3:
		for x in [7.0, 11.0]:
			draw_circle(Vector2(x, size.y * 0.5 + (i - 1) * 5.0), 1.2, tint, true, -1, true)

func reflect(open: bool, key: String) -> void:
	set_pressed_no_signal(open)
	accessibility_name = ("关闭" if open else "打开") + " MOD 面板"
	tooltip_text = "%s（%s）\n按住左键可拖动" % [accessibility_name, key]

func _travel() -> Vector2:
	return (get_viewport().get_visible_rect().size - size - 2 * INSET).max(Vector2.ONE)

func place(value: Vector2) -> void:
	ratio = value.clamp(Vector2.ZERO, Vector2.ONE) if value.is_finite() else HOME
	position = (INSET + ratio * _travel()).round()

func reset() -> void:
	cancel()
	place(HOME)
	moved.emit(ratio)

func cancel() -> void:
	_end(true)
	_blocked.clear()
	_emulated = false

func _begin(id: int, point: Vector2) -> bool:
	if _pointer != FREE or not get_global_rect().has_point(point): return false
	_pointer = id
	_start = point
	_grab = point - position
	_drag = false
	# 角色还会在物理帧中直接查询移动动作。
	if InputMap.has_action("move_to_pointer"): Input.action_release("move_to_pointer")
	queue_redraw()
	return true

func _move(point: Vector2) -> void:
	if not _drag and _start.distance_to(point) < DRAG_DISTANCE: return
	_drag = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	place((point - _grab - INSET) / _travel())

func _end(aborted: bool) -> void:
	if _pointer == FREE: return
	_pointer = FREE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	queue_redraw()
	if _drag:
		_drag = false
		moved.emit(ratio)
	elif not aborted:
		pressed.emit()

# 先在面板的 _input 中处理完整手势。这样小游戏、地图和角色都不会收到按钮上的点击。
func consume(event: InputEvent) -> bool:
	if not visible: return false
	if event is InputEventMouseButton:
		var hit := get_global_rect().has_point(event.position)
		if event.button_index != MOUSE_BUTTON_LEFT:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
				return hit
			if event.pressed and (hit or _pointer != FREE):
				_blocked[event.button_index] = true
				return true
			return _blocked.erase(event.button_index)
		# 游戏开启了触摸模拟鼠标，触屏手势仅由原始触摸事件执行一次。
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			if event.pressed: _emulated = hit
			var used := _emulated
			if not event.pressed: _emulated = false
			return used
		if event.pressed: return _begin(MOUSE, event.position)
		if _pointer != MOUSE: return false
		if not event.canceled: _move(event.position)
		_end(event.canceled or not hit)
		return true
	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION: return _emulated
		if _pointer != MOUSE: return false
		_move(event.position)
		return true
	if event is InputEventScreenTouch:
		if event.pressed: return _begin(event.index, event.position)
		if _pointer != event.index: return false
		if not event.canceled: _move(event.position)
		_end(event.canceled or not get_global_rect().has_point(event.position))
		return true
	if event is InputEventScreenDrag and _pointer == event.index:
		_move(event.position)
		return true
	return false
