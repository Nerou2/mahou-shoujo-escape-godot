extends ScrollContainer

const Runtime := preload("res://modpanel/scene_runtime.gd")
const Mode := preload("res://modpanel/availability.gd")
const BASE_TITLES := {"wall":"墙壁", "hook":"挂钩", "crevice":"墙缝", "plate":"压板", "wire":"绊线", "laser":"红外线", "arm":"机械臂", "spring":"魔力泉", "vent":"通风管"}
var TITLES := BASE_TITLES.merged(Runtime.Furniture.TITLES)
const PAIRS := ["wall", "wire", "laser", "vent"]
const WALL_MOUNT := ["hook", "crevice"]
const MINT := Color("#87f5d4")
const BLUE := Color("#8dccff")
const GOLD := Color("#ffcf81")
const GOOD := Color("#76f3a9")
const BAD := Color("#ff8380")
const INK := Color("#0d1825")
signal edited()

var _host
var _map
var _runtime
var _box := VBoxContainer.new()
var _mode := OptionButton.new()
var _tables := OptionButton.new()
var _height := OptionButton.new()
var _rotation := OptionButton.new()
var _amount := SpinBox.new()
var _length := SpinBox.new()
var _enabled := CheckButton.new()
var _grate_a := CheckButton.new()
var _grate_b := CheckButton.new()
var _list := OptionButton.new()
var _buttons := {}
var _entries: Array = []
var _title: Label
var _help: Label
var _pos: Label
var _actions: HBoxContainer
var _confirm: HBoxContainer
var _properties: VBoxContainer
var _amount_label: Label
var _apply_button: Button
var _kind := ""
var _selected := 0
var _first := Vector2.INF
var _pointer := Vector2.INF
var _down := Vector2.INF
var _pan := Vector2.ZERO
var _drag := {}
var _handle := -1
var _ghost := {}
var _pending := false
var _moved := false
var _syncing := false
var _copy_delta := Vector2.ZERO
var _toast := ""
var _names := []

func _button(parent: Control, text: String, callback: Callable) -> Button:
	var b: Button = _host.button(parent, text, callback)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	return b

func _label(parent: Control, text: String, color: Color) -> Label:
	var label: Label = _host.label(parent, text)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", color)
	return label

func _choice(parent: Control, menu: OptionButton, name_text: String, names: Array) -> void:
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.accessibility_name = name_text
	menu.add_theme_font_size_override("font_size", 15)
	for item in names: menu.add_item(item)
	parent.add_child(menu)

func setup(host, map_view) -> void:
	_host = host
	_map = map_view
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size.x = 330.0
	size_flags_horizontal = Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 7)
	add_child(_box)
	var top: HBoxContainer = host.row(_box)
	_choice(top, _mode, "保存方式", ["临时 · 本次游戏", "持久 · 随存档"])
	var undo := _button(top, "撤销", _undo)
	undo.size_flags_horizontal = Control.SIZE_SHRINK_END
	undo.custom_minimum_size.x = 76
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	_box.add_child(grid)
	for key in TITLES:
		if key in Runtime.Furniture.Furnishing.TABLES and key!="monitor-console": continue
		var b := _button(grid, TITLES[key], begin.bind(key))
		b.toggle_mode = true
		_buttons[key] = b
	var desk_names := ["桌台 · 选择类型"]
	for key in Runtime.Furniture.Furnishing.TABLES:
		desk_names.append(TITLES[key])
	_choice(_box,_tables,"放置桌台",desk_names)
	_tables.item_selected.connect(_table_selected)
	_box.add_child(HSeparator.new())
	_choice(_box, _list, "已放置的设施", [])
	_list.item_selected.connect(_jump)
	_title = _label(_box, "", MINT)
	_title.add_theme_font_size_override("font_size", 17)
	_properties = VBoxContainer.new()
	_properties.add_theme_constant_override("separation", 5)
	_box.add_child(_properties)
	_choice(_properties, _height, "安装高度", ["高度 · 低", "高度 · 中", "高度 · 高"])
	_choice(_properties, _rotation, "工作朝向", ["朝右 →", "朝下 ↓", "朝左 ←", "朝上 ↑"])
	var line: HBoxContainer = host.row(_properties)
	_amount_label = _label(line, "耐久", BLUE)
	_amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_amount.min_value = 0.0
	_amount.step = 0.1
	_amount.accessibility_name = "剩余数值"
	line.add_child(_amount)
	var span_line: HBoxContainer = host.row(_properties)
	_label(span_line, "长度", BLUE)
	_length.min_value = 16.0
	_length.max_value = 10000.0
	_length.step = 0.1
	_length.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_length.accessibility_name = "线段长度"
	span_line.add_child(_length)
	_length.value_changed.connect(_configuration.unbind(1))
	for flag in [_enabled, _grate_a, _grate_b]:
		flag.add_theme_font_size_override("font_size", 15)
		_properties.add_child(flag)
		flag.toggled.connect(_configuration.unbind(1))
	_grate_a.text = "入口格栅完好"
	_grate_b.text = "出口格栅完好"
	for menu in [_mode, _height, _rotation]:
		menu.item_selected.connect(_configuration.unbind(1))
	_amount.value_changed.connect(_configuration.unbind(1))
	_pos = _label(_box, "", BLUE)
	_actions = host.row(_box)
	_apply_button = _button(_actions, "应用属性", _apply)
	_button(_actions, "复制", _copy)
	_button(_actions, "删除", _remove).add_theme_color_override("font_color", BAD)
	_confirm = host.row(_box)
	_button(_confirm, "确认连带删除", _remove.bind(true)).add_theme_color_override("font_color", BAD)
	_button(_confirm, "取消", _dismiss)
	_help = _label(_box, "", GOLD)
	_map.mouse_exited.connect(_mouse_out)

func open(stage) -> void:
	if not Mode.allows_tools(): return
	_runtime = Runtime.for_stage(stage)
	_mode.select(0)
	_names.clear()
	_entries.clear()
	show()
	refresh()
	_select(0)
	scroll_vertical = 0

func close() -> void:
	hide()
	_runtime = null
	_entries.clear()
	_names.clear()
	_clear_gesture()
	_ghost.clear()
	_selected = 0
	_kind = ""
	_list.get_popup().hide()

func _clear_gesture() -> void:
	_down = Vector2.INF
	_pointer = Vector2.INF
	_first = Vector2.INF
	_drag = {}
	_handle = -1
	_moved = false
	_pending = false
	_copy_delta = Vector2.ZERO
	_toast = ""
	_ghost = {}

func _entry(id: int) -> Dictionary:
	for row in _entries:
		if row.id == id: return row
	return {}

func refresh() -> void:
	if not _runtime or not is_visible_in_tree(): return
	_entries = _runtime.list_entries()
	var names := ["已放置  %d  ·  选择设施" % _entries.size()]
	var idx := 0
	for row in _entries:
		if row.id == _selected: idx = names.size()
		names.append("%s  #%d    %s" % [TITLES[row.kind], row.id, "持久" if row.persistent else "临时"])
	if names != _names and not _list.get_popup().visible:
		_names = names
		_list.clear()
		for text in names: _list.add_item(text)
		_list.select(idx)
	if _selected and not idx: _select(0)
	_map.queue_redraw()

func _jump(index: int) -> void:
	if not index or index > _entries.size():
		_select(0)
		return
	var row: Dictionary = _entries[index - 1]
	_select(row.id)
	_map.focus_detail(row.a)

func _select(id: int) -> void:
	_clear_gesture()
	var row := _entry(id)
	_selected = id if not row.is_empty() else 0
	_kind = row.get("kind", "")
	_list.select(_entries.find(row) + 1 if _selected else 0)
	_form(row)

func _table_selected(index: int) -> void:
	if index<=0:
		_select(0)
		return
	begin(Runtime.Furniture.Furnishing.TABLES[index-1])

func begin(kind: String) -> void:
	if not _runtime: return
	if not TITLES.has(kind) or (not _selected and _kind == kind):
		_select(0)
		return
	_clear_gesture()
	_selected = 0
	_kind = kind
	_list.select(0)
	_form({})

func _form(row: Dictionary) -> void:
	_syncing = true
	var picked := _selected != 0
	_tables.select(Runtime.Furniture.Furnishing.TABLES.find(_kind)+1)
	for key in _buttons:
		_buttons[key].set_pressed_no_signal(key == _kind and not picked)
	_title.text = ("%s  #%d" % [TITLES[_kind], _selected] if picked else "放置" + TITLES[_kind]) if _kind else "选择一种设施"
	_properties.visible = not _kind.is_empty()
	_height.visible = _kind in ["hook","crevice","wire"]
	_rotation.visible = _kind in ["arm","cart"]
	_amount.get_parent().visible = _kind in ["spring","hook","cart","turret"]
	_length.get_parent().visible = picked and _kind in ["wall","wire","laser"]
	if _length.get_parent().visible: _length.set_value_no_signal(row.a.distance_to(row.b))
	_amount_label.text = "剩余魔力" if _kind == "spring" else "剩余耐久"
	if _kind=="cart": _amount_label.text = "低钩耐久"
	if _kind=="turret": _amount_label.text = "生命值"
	_amount.max_value = 150.0 if _kind == "spring" else (23.0 if _kind=="turret" else 130.0)
	_amount.step = 1.0 if _kind=="turret" else 0.1
	_amount.set_value_no_signal(row.get("hp" if _kind=="turret" else "value", _amount.max_value))
	_height.select(clampi(int(row.get("height", 1)), 0, 2))
	_rotation.select(posmod(roundi(float(row.get("angle", 0.0)) / (PI * 0.5)), 4))
	if picked: _mode.select(int(row.persistent))
	_enabled.visible = _kind in ["plate","wire","laser","arm","crevice","cart","turret"]
	_enabled.text = {"cart":"安装低位挂钩","turret":"炮台工作","crevice":"墙缝可用","plate":"压板待触发", "arm":"机械臂工作", "wire":"绊线待触发", "laser":"红外线启用"}.get(_kind, "")
	_enabled.set_pressed_no_signal(row.get("enabled", true))
	_grate_a.visible = _kind == "vent"
	_grate_b.visible = _grate_a.visible
	_grate_a.set_pressed_no_signal(row.get("grate_a",true))
	_grate_b.set_pressed_no_signal(row.get("grate_b",true))
	_syncing = false
	_show_state()
	_map.queue_redraw()

func _configuration() -> void:
	if _syncing or not _runtime: return
	_pending = false
	_toast = ""
	if _selected:
		_propose(_edited_row())
	elif _pointer.is_finite():
		_hover(_pointer)
	_show_state()

func _show_state() -> void:
	_confirm.visible = _pending
	_actions.visible = _selected != 0 and not _pending
	_apply_button.disabled = not _ghost.is_empty() and not _ghost.get("ok", false)
	var row := _ghost if not _ghost.is_empty() else _entry(_selected)
	_pos.visible = not row.is_empty()
	if _pos.visible:
		var a: Vector2 = row.a
		var b: Vector2 = row.get("b", a)
		_pos.text = "X %.1f   Y %.1f" % [a.x, a.y]
		if _kind in PAIRS:
			_pos.text += "   →   %.1f, %.1f" % [b.x, b.y]
			if _kind != "vent" and not _selected: _pos.text += "\n长度  %.1f" % a.distance_to(b)
		if _kind == "crevice":
			_pos.text += "    已安装工具" if row.get("occupied",false) else "    空置"
		_pos.add_theme_color_override("font_color", (GOOD if row.get("ok",true) else BAD) if not _ghost.is_empty() else BLUE)
	var hint := "在地图上点选自建设施，拖动可移动。"
	if not _selected and _kind:
		hint = "在地图上单击放置。"
		if _kind in WALL_MOUNT: hint = "靠近可达墙面，绿色预览表示可以安装。红色表示不可放置。"
		if _kind in PAIRS:
			hint = "单击选择终点。" if _first.is_finite() else "依次单击起点和终点。"
			if _kind == "vent": hint += " 两端都要贴墙。"
			else: hint += " 自动对齐横向或纵向。"
		if _copy_delta != Vector2.ZERO: hint = "单击复制到此处，保持原有长度和方向。"
	elif _selected:
		hint = "拖动可移动，修改设置后点“应用属性”。"
		if _kind in PAIRS: hint = "拖动端点可调整位置，拖动中段可整体移动。"
		if _kind == "crevice" and row.get("occupied",false): hint = "停用或删除墙缝后，里面的工具会落在地上。"
	if _kind=="cart": hint += " 方向决定挂钩所在的一侧，移动推车会带走挂钩。"
	if _kind=="monitor-console": hint += " 共用本轮的安保终端操作次数。"
	if _kind=="turret": hint += " 圆圈表示最远射程，实际攻击受视野限制。"
	if _kind in ["bed","stool"]: hint += " 请先离开床或圆凳再编辑。"
	if _toast: hint = _toast
	elif not _ghost.is_empty() and not _ghost.get("ok",false): hint = _ghost.get("message","当前位置不可用。")
	_help.text = hint
	_help.add_theme_color_override("font_color", BAD if _pending or (not _ghost.is_empty() and not _ghost.get("ok", false)) else GOLD)

func footer() -> String:
	var label_text := "持久设施随对局保存" if _mode.selected == 1 else "临时设施读档后消失"
	return "%s    ·    右键取消    ·    中键拖动平移    ·    滚轮缩放" % label_text

func _spec(row: Dictionary) -> Dictionary:
	var d := row.duplicate()
	d.id = _selected
	d.kind = _kind
	d.persistent = _mode.selected == 1
	d.height = _height.selected
	d.angle = float(_rotation.selected) * PI * 0.5
	d.value = _amount.value
	if _kind=="turret": d.hp = _amount.value
	d.enabled = _enabled.button_pressed
	d.grate_a = _grate_a.button_pressed
	d.grate_b = _grate_b.button_pressed
	return d

func _propose(row: Dictionary) -> void:
	if row.is_empty() or not _kind: return
	var spec := _spec(row)
	_ghost = spec.duplicate()
	_ghost.merge(_runtime.preview(spec), true)
	if _selected and _kind == "crevice": _ghost.occupied = _entry(_selected).get("occupied",false)
	_show_state()
	_map.queue_redraw()

func _result(result: Dictionary, select_result: bool) -> void:
	if not result.get("ok",false):
		_toast = result.get("message","无法执行此操作。")
		_host.note(_toast)
		_show_state()
		return
	var msg: String = result.get("message","")
	refresh()
	_select(int(result.get("id",0)) if select_result else 0)
	edited.emit()
	_host.note(msg if msg else "已更新场景。")

func _commit(row: Dictionary) -> void:
	if row.is_empty() or not _runtime: return
	_amount.apply()
	var spec := _spec(row)
	var valid: Dictionary = _runtime.preview(spec)
	if not valid.get("ok",false):
		_result(valid,false)
		return
	_result(_runtime.put(spec), true)

func _edited_row() -> Dictionary:
	var row := _entry(_selected).duplicate()
	if not row.is_empty() and _kind in ["wall","wire","laser"]:
		var delta: Vector2 = row.b - row.a
		if absf(delta.length() - _length.value) > 0.051:
			row.b = row.a + delta.normalized() * _length.value
	return row

func _apply() -> void:
	if _selected:
		_length.apply()
		_commit(_edited_row())

func _copy() -> void:
	var original := _entry(_selected)
	if original.is_empty(): return
	_clear_gesture()
	_selected = 0
	_list.select(0)
	_title.text = "复制" + TITLES[_kind]
	if _kind in PAIRS: _copy_delta = original.b - original.a
	_show_state()
	_map.queue_redraw()

func _remove(confirmed := false) -> void:
	if not _selected or not _runtime: return
	var result: Dictionary = _runtime.remove(_selected, confirmed)
	if result.get("needs_confirm",false):
		_pending = true
		_toast = result.get("message","删除墙壁也会移除附着在墙上的设施。")
		_show_state()
		return
	_result(result, false)

func _dismiss() -> void:
	_pending = false
	_toast = ""
	_show_state()

func _undo() -> void:
	if _runtime: _result(_runtime.undo(), false)

func _mouse_out() -> void:
	if not visible or _down.is_finite(): return
	if not _selected:
		_pointer = Vector2.INF
		_ghost = {}
		_show_state()
		_map.queue_redraw()

func _hit(pixel: Vector2) -> Dictionary:
	var closest := 14.0
	var found := {}
	for row in _entries:
		var a: Vector2 = _map.project(row.a)
		var b: Vector2 = _map.project(row.b) if row.kind in PAIRS else a
		var distance := pixel.distance_to(a)
		var which := 0
		if a != b:
			var other := pixel.distance_to(b)
			if minf(distance, other) < 11.0:
				which = 0 if distance < other else 1
				distance = minf(distance, other)
			else:
				which = 2
				distance = Geometry2D.get_closest_point_to_segment(pixel,a,b).distance_to(pixel) + 3.0
		if row.has("size") and Runtime.Furniture.bounds(row).has_point(_map.unproject(pixel)):
			distance = minf(distance,9.0)
		if row.id == _selected: distance -= 1.0
		if distance < closest:
			closest = distance
			found = {"row":row, "handle":which}
	return found

func _candidate(pixel: Vector2) -> Dictionary:
	var at: Vector2 = _map.unproject(pixel)
	if not _drag.is_empty():
		var shift: Vector2 = at - _map.unproject(_down)
		var d := _drag.duplicate()
		if _handle != 1: d.a += shift
		if _handle != 0 and _kind in PAIRS: d.b += shift
		return d
	if _first.is_finite(): return {"a":_first, "b":at}
	return {"a":at, "b":at + _copy_delta}

func _hover(pixel: Vector2) -> void:
	_pointer = pixel
	if _kind.is_empty() or (_selected and _drag.is_empty()):
		_map.mouse_default_cursor_shape = Control.CURSOR_CROSS if _hit(pixel).is_empty() else Control.CURSOR_DRAG
		return
	_toast = ""
	if _kind in PAIRS and not _first.is_finite() and _copy_delta == Vector2.ZERO and _drag.is_empty():
		if _down.is_finite() and _moved:
			_first = _map.unproject(_down)
			_propose(_candidate(pixel))
			return
		_ghost = {}
		_map.queue_redraw()
		return
	_propose(_candidate(pixel))

func pointer(event: InputEvent) -> bool:
	if not _runtime or not is_visible_in_tree(): return false
	if event is InputEventMouseMotion:
		if _down.is_finite():
			_moved = _moved or _down.distance_to(event.position) >= 4.0
			if not _moved: return true
			if _handle == -2:
				_map.center = _pan - (event.position - _down) / _map._scale
				_map._transform_map()
				_map.queue_redraw()
				return true
		_hover(event.position)
		return true
	if not event is InputEventMouseButton: return false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and not _down.is_finite():
			_map.step_zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.position)
			_hover(event.position)
		return true
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed: _select(0)
		return true
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]: return true
	if event.pressed:
		_map._transform_map()
		var hit := _hit(event.position) if not _kind or _selected else {}
		if _pending: _dismiss()
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.shift_pressed:
			_handle = -2
		elif not hit.is_empty():
			_select(hit.row.id)
			_drag = hit.row.duplicate()
			_handle = hit.handle
		else:
			_handle = -2 if not _kind or _selected else -1
		_pan = _map.center
		_down = event.position
		_moved = false
		return true
	if not _down.is_finite(): return true
	var inside: bool = Rect2(Vector2.ZERO, _map.size).has_point(event.position) and not event.canceled
	if inside and _handle == -2:
		if not _moved and event.button_index == MOUSE_BUTTON_LEFT and not event.shift_pressed: _select(0)
	elif inside and (_drag.is_empty() or _moved):
		if _kind in PAIRS and not _first.is_finite() and _copy_delta == Vector2.ZERO and _drag.is_empty():
			_first = _map.unproject(_down)
			_pointer = event.position
			_show_state()
			_map.queue_redraw()
			if _moved: _commit(_candidate(event.position))
		else:
			_commit(_candidate(event.position))
	if not inside or not _drag.is_empty():
		if not inside and _moved and _handle != -2: _first = Vector2.INF
		_ghost = {}
		_show_state()
		_map.queue_redraw()
	_down = Vector2.INF
	_drag = {}
	_handle = -1
	_moved = false
	return true

func paint() -> void:
	if not _runtime: return
	var selected := _entry(_selected)
	for walls in [true,false]:
		for item in _entries:
			if (item.kind == "wall") == walls and item.id != _selected:
				_draw_item(item, BLUE if item.persistent else GOLD, false)
		if not selected.is_empty() and (selected.kind == "wall") == walls:
			_draw_item(selected, MINT, _ghost.is_empty())
	if not _ghost.is_empty():
		_draw_item(_ghost, GOOD if _ghost.get("ok",false) else BAD, true)
	elif _kind in PAIRS and not _selected:
		if _first.is_finite(): _paint_pin(_map.project(_first), "A", MINT)
		elif _pointer.is_finite(): _paint_pin(_pointer, "A", GOLD)

func _draw_item(row: Dictionary, color: Color, detailed: bool) -> void:
	var kind: String = row.kind
	var a: Vector2 = _map.project(row.a)
	var b: Vector2 = _map.project(row.b) if kind in PAIRS else a
	var scale_px: float = _map._scale
	if row.has("size"):
		var size_px: Vector2 = row.size*scale_px
		var box := Rect2(a-size_px*0.5,size_px)
		_map.draw_rect(box,Color(color,0.21))
		_map.draw_rect(box,color,false,1.5)
		if kind=="cart" and row.enabled:
			var at: Vector2 = _map.project(Runtime.Furniture.pin(row))
			_map.draw_circle(at,4.0,color)
			if detailed:
				_arrow(at,row.normal,color)
				_map.draw_arc(at,19*scale_px,0,TAU,48,color,1.25,true)
	if not row.get("enabled", true) and not detailed and kind!="cart":
		color = color.lerp(Color("#8994a6"),0.65)
	if kind in PAIRS:
		if kind == "vent":
			_map.draw_dashed_line(a,b,color,2.0,7.0)
		else:
			var thickness := maxf(2.5,float(row.get("width",13.0 if kind=="wall" else 1.0)) * scale_px)
			_map.draw_line(a,b,Color(INK,0.87),thickness+2.5,true)
			_map.draw_line(a,b,color,thickness,true)
		if detailed and kind in ["wire","laser"]:
			var area := Rect2(a,b-a).abs().grow(maxf(1.0,0.5 * scale_px))
			_map.draw_rect(area,Color(color,0.10))
			_map.draw_rect(area,Color(color,0.65),false,1.0)
		if detailed:
			_paint_pin(a,"A",color)
			_paint_pin(b,"B",color)
		else:
			_map.draw_circle(a,4.0,color)
			_map.draw_circle(b,4.0,color)
	if detailed:
		var radius: float = row.get("radius", 0.0)
		if kind == "plate":
			var size_px := Vector2.ONE * 2.0 * maxf(9.0,radius) * scale_px
			_map.draw_rect(Rect2(a - size_px * 0.5, size_px),Color(color,0.24))
			_map.draw_rect(Rect2(a - size_px * 0.5, size_px),color,false,1.5)
		elif kind == "hook":
			var contact: Vector2 = a + row.get("normal",Vector2.ZERO) * 4.0 * scale_px
			_map.draw_circle(contact,19.0 * scale_px,Color(color,0.12))
			_map.draw_arc(contact,19.0 * scale_px,0.0,TAU,48,Color(color,0.8),1.5,true)
		elif kind == "crevice":
			_face_range(a,row.get("normal",Vector2.ZERO),19.0,19.0,color)
		elif kind == "vent":
			_face_range(a,row.get("normal",Vector2.ZERO),20.0,11.0,color)
			_face_range(b,row.get("normal_b",Vector2.ZERO),20.0,11.0,color)
		elif radius > 0.0:
			var length_px := radius * scale_px
			_map.draw_circle(a,length_px,Color(color,0.11))
			_map.draw_arc(a,length_px,0.0,TAU,48,Color(color,0.85),1.25,true)
		if kind in WALL_MOUNT or kind in ["arm","vent"]:
			var face: Vector2 = row.get("normal",Vector2.RIGHT.rotated(float(row.get("angle",0.0))))
			if kind == "arm": face = Vector2.RIGHT.rotated(float(row.get("angle",0.0)))
			_arrow(a,face,color)
			if kind == "vent": _arrow(b,row.get("normal_b",Vector2.ZERO),color)
	if kind not in PAIRS or not detailed:
		_paint_pin((a + b) * 0.5, TITLES[kind].left(1),color)

func _face_range(at: Vector2, normal: Vector2, radius: float, half: float, color: Color) -> void:
	if normal.is_zero_approx(): return
	var scale_px: float = _map._scale
	var points := PackedVector2Array()
	var span := asin(half / radius)
	if half < radius: points.append(at - normal.rotated(PI*0.5) * half * scale_px)
	for i in 25:
		points.append(at + normal.rotated(lerpf(-span,span,float(i)/24.0)) * radius * scale_px)
	if half < radius: points.append(at + normal.rotated(PI*0.5) * half * scale_px)
	_map.draw_colored_polygon(points, Color(color,0.18))
	points.append(points[0])
	_map.draw_polyline(points,Color(color,0.8),1.3,true)

func _arrow(pos: Vector2, vector: Vector2, color: Color) -> void:
	if vector.length_squared() < 0.01: return
	var dir := vector.normalized()
	var tip := pos + dir * 29.0
	_map.draw_line(pos,tip,color,2.0,true)
	for turn in [-0.45,0.45]:
		_map.draw_line(tip,tip - dir.rotated(turn)*8.0,color,2.5,true)

func _paint_pin(pixel: Vector2, text: String, color: Color) -> void:
	if not Rect2(Vector2.ZERO,_map.size).grow(14.0).has_point(pixel): return
	var font: Font = _map.get_theme_default_font()
	_map.draw_circle(pixel,11.0,INK)
	_map.draw_arc(pixel,10.0,0.0,TAU,24,color,1.7,true)
	_map.draw_string(font,pixel+Vector2(-10,roundf((font.get_ascent(13)-font.get_descent(13))*0.5)),text,HORIZONTAL_ALIGNMENT_CENTER,20,13,color)
