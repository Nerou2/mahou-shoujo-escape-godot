extends ColorRect

signal closed

const State := preload("res://factory/run_state.gd")
const Slots := State.Slots
const StruggleAssist := preload("res://modpanel/struggle.gd")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")

const PAGE_SIZE := 4
const PAGE_COUNT := Slots.COUNT / PAGE_SIZE

var stage
var saving := false
var page := 0
var tabs: Array[Button] = []
var rows: Array[Button] = []
# Keep only the displayed fields and revision. Applying a choice re-reads the full slot.
var records: Array[Dictionary] = []
var occupancy := Style.label("",20,Style.Quiet)
var message: Label
var back := Button.new()
var confirm := Button.new()
var delete_mode := Button.new()
var deletion := {}
var pending := 0
var blocked := ""
var timeline := HBoxContainer.new()
var history: Array[int] = []
const HISTORY_SIZE := 6
var jumps: Array[Button] = []
var newer := Button.new()
var older := Button.new()
var _offset := 0
var _column := 0
var _latest := -1
var _empty := -1
var recent := Button.new()
var vacant := Button.new()
var grid := HBoxContainer.new()
var _tracking := false
var _start := Vector2.ZERO
var _swiped := false
var _pull := 0.0
var _snap: Tween
var _turn: Tween
var _turn_light := 0.0
var _reverse := false
var _saved: Tween
var _saved_light := 0.0
var _saved_index := -1
var saved_slot := 0

static func draw_tray(canvas: Control, c: Vector2, save: bool) -> void:
	var ink := Style.Mint if save else Style.Highlight
	canvas.draw_polyline(PackedVector2Array([c + Vector2(-10,3), c + Vector2(-10,9),
		c + Vector2(10,9), c + Vector2(10,3)]), ink, 2, true)
	var tip := c + Vector2(0, 3 if save else -10)
	var wing := 6 if save else -6
	canvas.draw_line(c + Vector2(0,-10), c + Vector2(0,3), ink, 2)
	canvas.draw_polyline(PackedVector2Array([tip - Vector2(6,wing), tip, tip + Vector2(6,-wing)]), ink, 2, true)

func _ready() -> void:
	name = "SaveMenu"
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#060b14ac") if not stage else Color.TRANSPARENT
	if not stage:
		theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"), 18)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	Night.frame(panel)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	panel.add_child(column)
	var header := Style.print_header(column)
	var icon := Control.new()
	icon.custom_minimum_size.x = 26
	icon.draw.connect(func(): draw_tray(icon, icon.size * .5, saving))
	header.add_child(icon)
	header.add_child(Style.label("存档" if saving else "读档", 30, Style.Paper, true))
	header.add_child(occupancy)
	header.add_spacer(false)
	for i in PAGE_COUNT:
		var tab := Button.new()
		var start := i * PAGE_SIZE
		tab.text = "%02d–%02d" % [start + 1, start + PAGE_SIZE]
		tab.custom_minimum_size = Vector2(112,56)
		tab.toggle_mode = true
		Night.action(tab)
		tab.add_theme_color_override("font_pressed_color", Night.Gold)
		tab.pressed.connect(_show_page.bind(i))
		tab.draw.connect(_draw_tab.bind(i))
		header.add_child(tab)
		Device.bind_menu_accept(tab)
		tabs.append(tab)
	grid.add_theme_constant_override("separation",16)
	column.add_child(grid)
	if saving:
		blocked = State.blocked(stage)
	for i in Slots.COUNT:
		var button := Button.new()
		button.custom_minimum_size = Vector2(288,234)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		Night.action(button)
		button.pressed.connect(_choose.bind(i+1))
		button.focus_entered.connect(_focus_slot.bind(i))
		button.draw.connect(_draw_slot.bind(i))
		grid.add_child(button)
		Device.bind_menu_accept(button)
		rows.append(button)
	timeline.add_theme_constant_override("separation",4)
	column.add_child(timeline)
	var clock := Control.new()
	clock.custom_minimum_size.x = 40
	clock.tooltip_text = "最近存档"
	clock.draw.connect(func():
		var c := clock.size*.5
		clock.draw_arc(c,11,0,TAU,32,Style.Mint,2,true)
		clock.draw_polyline(PackedVector2Array([c+Vector2(0,-7),c,c+Vector2(5,3)]),Style.Mint,2,true)
	)
	timeline.add_child(clock)
	for arrow in [newer,older]:
		arrow.custom_minimum_size = Vector2(48,48)
		arrow.text = "‹" if arrow==newer else "›"
		arrow.tooltip_text = "较新存档" if arrow==newer else "较早存档"
		Night.action(arrow,false,2)
		Device.bind_menu_accept(arrow)
		arrow.pressed.connect(_history_page.bind(-1 if arrow==newer else 1))
		timeline.add_child(arrow)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",12)
	column.add_child(footer)
	for button in [recent,vacant]:
		button.custom_minimum_size = Vector2(142,52)
		Night.action(button)
		Device.bind_menu_accept(button)
		footer.add_child(button)
		button.pressed.connect(_jump.bind(button))
	recent.tooltip_text = "跳到最新存档"
	vacant.tooltip_text = "跳到首个空存档"
	message = Style.label(blocked,18,Style.Quiet)
	message.size_flags_horizontal = SIZE_EXPAND_FILL
	if Slots.BuildMode.allows_panel(): message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(message)
	delete_mode.text = "删除"
	delete_mode.toggle_mode = true
	delete_mode.custom_minimum_size = Vector2(112,52)
	Night.action(delete_mode)
	delete_mode.add_theme_color_override("font_pressed_color",Color("#ffabab"))
	Device.bind_menu_accept(delete_mode)
	footer.add_child(delete_mode)
	delete_mode.toggled.connect(_toggle_delete)
	confirm.theme_type_variation = &"PrimaryAction"
	confirm.hide()
	back.text = "返回"
	for button in [confirm,back]:
		button.custom_minimum_size = Vector2(112,52)
		Night.action(button, button == confirm)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		footer.add_child(button)
		Device.bind_menu_accept(button)
	back.pressed.connect(_back)
	confirm.pressed.connect(_apply)
	records.resize(rows.size())
	for i in rows.size():
		_set_slot(i,Slots.read(i+1))
	var used := _enable_rows()
	if not saving and used == 0: message.text = "暂无存档"
	var focus := _empty if saving and _empty >= 0 else _latest
	_show_page(maxi(0,focus) / PAGE_SIZE, focus)
	Style.reveal(panel)

func _focus_slot(index: int) -> void:
	_column = index % PAGE_SIZE
	if timeline.visible:
		var pos := history.find(index)
		if pos>=0 and (pos<_offset or pos>=_offset+HISTORY_SIZE):
			_offset = pos/HISTORY_SIZE*HISTORY_SIZE
			_sync_history()
		for j in jumps.size():
			jumps[j].set_pressed_no_signal(pos==_offset+j)
	tabs[page].queue_redraw()

func _history_page(direction: int) -> void:
	_offset += direction*HISTORY_SIZE
	_sync_history()
	if newer.disabled: older.grab_focus()
	elif older.disabled: newer.grab_focus()

func _sync_history() -> void:
	timeline.visible = history.size()>1
	if not timeline.visible: return
	newer.visible = history.size()>HISTORY_SIZE
	older.visible = newer.visible
	newer.disabled = _offset==0
	older.disabled = _offset+HISTORY_SIZE>=history.size()
	while jumps.size()<mini(history.size(),HISTORY_SIZE):
		var key := Button.new()
		key.custom_minimum_size = Vector2(170,48)
		key.toggle_mode = true
		key.clip_text = true
		key.add_theme_font_size_override("font_size",17)
		Night.action(key,false,3)
		key.add_theme_color_override("font_pressed_color",Night.Gold)
		Device.bind_menu_accept(key)
		key.pressed.connect(_visit.bind(jumps.size()))
		jumps.append(key)
		timeline.add_child(key)
	timeline.move_child(older,-1)
	for j in jumps.size():
		var key := jumps[j]
		key.visible = _offset+j<history.size()
		if not key.visible: continue
		var index := history[_offset+j]
		var data: Dictionary = records[index].data
		key.disabled = not blocked.is_empty()
		key.text = "%02d  %s  %s" % [index+1,data.room.left(5),data.time.substr(11,5)]
		key.tooltip_text = rows[index].tooltip_text
		key.accessibility_name = rows[index].accessibility_name
		key.set_pressed_no_signal(false)

func _visit(j: int) -> void:
	_locate(history[_offset+j])

func _locate(index: int) -> void:
	if pending or index < 0 or rows[index].disabled: return
	_show_page(index / PAGE_SIZE,index)
	_stop_saved()
	_saved_index = index
	_saved = create_tween()
	_saved.tween_method(_saved_frame,.65,0.0,.32)

func _jump(button: Button) -> void:
	var index := _latest if button == recent else _empty
	_locate(index)

func _stop_saved() -> void:
	if _saved:
		_saved.kill()
		_saved = null
		_saved_frame(0.0)

func _show_page(index: int, focus := -1, direction := 0) -> void:
	var changed := page != index
	if changed:
		if focus < 0:
			var first := index*PAGE_SIZE
			for i in range(first,first+PAGE_SIZE):
				if not rows[i].disabled and (focus<0 or absi(i%PAGE_SIZE-_column)<absi(focus%PAGE_SIZE-_column)):
					focus = i
		_stop_saved()
		if not delete_mode.button_pressed and blocked.is_empty() and (saving or _latest >= 0): message.text = ""
		_reverse = direction<0 if direction else index < page
		if _turn: _turn.kill()
		_turn = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_turn.tween_method(_turn_frame,1.0,0.0,.28)
	page = index
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == page)
	for i in rows.size():
		rows[i].visible = i / PAGE_SIZE == page
		if focus < 0 and rows[i].visible and not rows[i].disabled:
			focus = i
	if focus >= 0 and not rows[focus].disabled:
		rows[focus].grab_focus()
	else:
		tabs[page].grab_focus()
		for key in jumps: key.set_pressed_no_signal(false)

func _turn_frame(light: float) -> void:
	_turn_light = light
	for i in PAGE_SIZE:
		rows[page*PAGE_SIZE+i].queue_redraw()

func _saved_frame(light: float) -> void:
	_saved_light = light
	rows[_saved_index].queue_redraw()

func _draw_tab(index: int) -> void:
	var tab := tabs[index]
	var ink := Night.Gold if tab.button_pressed else Night.Violet
	var step := (tab.size.x - 28) / PAGE_SIZE
	for j in PAGE_SIZE:
		var slot := index * PAGE_SIZE + j
		var record := records[slot]
		var tint := ink if record.has("data") else (Style.Gold if record.has("error") else Color(ink,.18))
		if slot == _latest: tint = Style.Mint
		var active := index==page and (pending==slot+1 or rows[slot].has_focus())
		tab.draw_rect(Rect2(15+j*step,tab.size.y-10,step-3,5 if active else 3),Night.Gold if active else tint)

func _slot_flags(record: Dictionary) -> String:
	var flags := PackedStringArray()
	if record.data.get("preset",false): flags.append(tr("预设局"))
	if record.data.debug: flags.append("调试")
	if record.get("backup",false): flags.append("备份")
	return " · ".join(flags)

func _set_slot(i: int, record: Dictionary) -> void:
	if record.has("data"):
		var data: Dictionary = record.data
		record = record.duplicate()
		var seconds := int(data.get("run_seconds",0))
		var duration := "%02d:%02d:%02d" % [seconds/3600,seconds/60%60,seconds%60] if data.has("run_seconds") else ""
		record.data = {"time":data.time, "room":data.room, "debug":data.debug, "duration":duration, "alert":data.shift.alert}
		if data.get("preset",false): record.data.preset = true
	records[i] = record
	var caption: String = record.get("error","空存档")
	if record.has("data"):
		caption = ("%s %s %s" % [record.data.room, record.data.time, _slot_flags(record)]).strip_edges()
		caption += "　%s　警戒 %s" % [record.data.duration,record.data.alert]
	var button := rows[i]
	button.accessibility_name = "%02d　%s" % [i+1,caption]
	button.tooltip_text = caption if not record.is_empty() else ""
	button.queue_redraw()
	tabs[i / PAGE_SIZE].queue_redraw()

func _draw_slot(i: int) -> void:
	var button := rows[i]
	var record := records[i]
	var w := button.size.x
	var font := button.get_theme_font("font")
	var selected := pending == i + 1
	var ink := Style.Gold if selected else (Style.Quiet if button.disabled else Style.Print)
	var tint := Night.Gold if selected else (Night.Violet if record.has("data") else Style.Quiet)
	var mark := Vector2(w*.5,70) + Vector2(_pull,0)
	var area := Rect2(Vector2.ZERO,button.size).grow(-4)
	if _turn_light > 0:
		var order := i % PAGE_SIZE
		if _reverse: order = PAGE_SIZE-1-order
		var t := clampf(_turn_light*(1.0+order*.48),0,1)
		mark.x += (-1 if _reverse else 1)*16*t
		Night.wash(button,area,Color(Night.Violet,t*.19),Color(Night.Violet,0))
	if selected or (not button.disabled and (button.has_focus() or button.is_hovered())):
		var edge := Style.Gold if selected else Style.Mint
		Night.wash(button,area,Color(edge,.12),Color(edge,0),true)
		button.draw_line(Vector2(22,5),Vector2(w-22,5),edge,3)
	if i == _latest:
		var c := Vector2(21,22)
		button.draw_arc(c,9,0,TAU,32,Style.Mint,1.7,true)
		button.draw_polyline(PackedVector2Array([c+Vector2(0,-6),c,c+Vector2(4,2)]),Style.Mint,1.7,true)
	if i == _saved_index and _saved_light > 0:
		var k := _saved_light
		button.draw_arc(mark,43+22*(1-k),0,TAU,56,Color(Style.Mint,k),2,true)
		Style.spark(button,mark+Vector2(37,-35),11*k,Style.Mint)
	if record.has("data"):
		Night.orbit(button,mark,38,tint)
		button.draw_arc(mark,38,-2.85,-.86,32,tint,2,true)
		Style.spark(button,mark+Vector2(25,-29),6,tint)
	else:
		button.draw_arc(mark,38,0,TAU,64,Color(tint,.28),1.5,true)
	button.draw_string(font, Vector2(mark.x-w*.5,80), "%02d" % (i+1), HORIZONTAL_ALIGNMENT_CENTER, w, 30, tint)
	if record.is_empty():
		var c := Vector2(w*.5,174)
		for side in [-1,1]:
			Night.line(button,c+Vector2(side*26,0),c+Vector2(side*96,0),Color(tint,.42))
		button.draw_line(c - Vector2(10,0), c + Vector2(10,0), tint, 2)
		if saving: button.draw_line(c - Vector2(0,10), c + Vector2(0,10), tint, 2)
		return
	if record.has("error"):
		button.draw_string(font, Vector2(12,180), record.error, HORIZONTAL_ALIGNMENT_CENTER, w-24, 18, Style.Gold)
		return
	var data: Dictionary = record.data
	var flags := _slot_flags(record)
	if not flags.is_empty():
		button.draw_string(font, Vector2(14,26), flags, HORIZONTAL_ALIGNMENT_RIGHT, w-28, 16, Style.Gold)
	var room: String = data.room if not data.room.is_empty() else "—"
	button.draw_string(font, Vector2(12,141), room, HORIZONTAL_ALIGNMENT_CENTER, w-24, 24, ink)
	var stamp: String = data.time if button.has_focus() or button.is_hovered() or selected else data.time.left(16)
	button.draw_string(font, Vector2(12,169), stamp, HORIZONTAL_ALIGNMENT_CENTER, w-24, 19, Style.Quiet)

	var center := Vector2(30,204)
	if not data.duration.is_empty():
		button.draw_arc(center,8,0,TAU,24,Style.Mint,1.6,true)
		button.draw_polyline(PackedVector2Array([center+Vector2(0,-5),center,center+Vector2(4,2)]),Style.Mint,1.6,true)
		button.draw_string(font,center+Vector2(16,6),data.duration,HORIZONTAL_ALIGNMENT_LEFT,130,18,Style.Print)
	var alert: int = data.alert
	var rank := Slots.Alert.tier_for(alert)
	var color: Color = [Style.Mint,Style.Highlight,Style.Gold,Color("#ff9c9c")][rank]
	for bar in 4:
		var h := 5+bar*4
		button.draw_rect(Rect2(w-88+bar*6,212-h,4,h),color if bar <= rank else Style.Edge)
	button.draw_string(font,Vector2(w-60,210),str(alert),HORIZONTAL_ALIGNMENT_RIGHT,38,18,color)

func _toggle_delete(enabled: bool) -> void:
	_stop_saved()
	delete_mode.text = "取消删除" if enabled else "删除"
	message.text = "选择要删除的存档" if enabled else blocked
	_enable_rows()
	_show_page(page)

func _enable_rows() -> int:
	var previous := _latest
	history.clear()
	_empty = -1
	for tab in tabs: tab.disabled = false
	var used := 0
	for i in rows.size():
		if not records[i].is_empty(): used += 1
		elif _empty < 0: _empty = i
		if records[i].has("data"): history.append(i)
		if delete_mode.button_pressed:
			rows[i].disabled = records[i].is_empty()
		else:
			rows[i].disabled = not blocked.is_empty() or (not saving and not records[i].has("data"))
		rows[i].mouse_default_cursor_shape = CURSOR_ARROW if rows[i].disabled else CURSOR_POINTING_HAND
	history.sort_custom(func(a: int,b: int):
		var t: String = records[a].data.time
		if t==records[b].data.time:
			if b+1==saved_slot: return false
			return a+1==saved_slot or a<b
		return t>records[b].data.time)
	_latest = history.front() if history else -1
	_offset = mini(_offset,maxi(0,history.size()-1)/HISTORY_SIZE*HISTORY_SIZE)
	_sync_history()
	if previous != _latest:
		for index in [previous,_latest]:
			if index >= 0:
				rows[index].queue_redraw()
				tabs[index / PAGE_SIZE].queue_redraw()
	recent.visible = _latest >= 0
	vacant.visible = saving and _empty >= 0 and blocked.is_empty()
	if recent.visible: recent.text = "最新　%02d" % (_latest+1)
	if vacant.visible: vacant.text = "空档　%02d" % (_empty+1)
	delete_mode.visible = used > 0
	if delete_mode.button_pressed: vacant.hide()
	occupancy.text = "%d / %d" % [used, Slots.COUNT]
	return used

func _choose(slot: int) -> void:
	if pending or _swiped: return
	_stop_saved()
	pending = slot
	if delete_mode.button_pressed:
		if records[slot-1].is_empty():
			pending = 0
			return
		deletion = Slots.deletion_revision(slot)
	elif saving and records[slot-1].is_empty():
		# A second instance may have filled an empty slot since the menu opened.
		_set_slot(slot-1,Slots.read(slot))
	if not delete_mode.button_pressed and ((saving and records[slot-1].is_empty()) or (not saving and not stage)):
		_apply()
		return
	delete_mode.hide()
	recent.hide()
	vacant.hide()
	newer.disabled = true
	older.disabled = true
	for key in jumps: key.disabled = true
	for tab in tabs: tab.disabled = true
	for row in rows:
		row.disabled = true
		row.mouse_default_cursor_shape = CURSOR_ARROW
		if row.visible and row != rows[slot-1]: row.modulate.a = .5
	message.text = "覆盖当前存档？" if saving else "读取后，未保存的进度会丢失。"
	back.text = "取消"
	confirm.text = ("覆盖 " if saving else "读取 ") + "%02d" % slot
	if delete_mode.button_pressed:
		message.text = "删除 %02d 号存档及其备份？此操作无法撤销。" % slot
		confirm.text = "删除 %02d" % slot
	confirm.show()
	Style.reveal(confirm)
	back.grab_focus()

func _apply() -> void:
	if not pending: return
	var slot := pending
	var shown := records[slot-1]
	if delete_mode.button_pressed:
		var error := Slots.erase(slot,shown,deletion)
		_set_slot(slot-1,Slots.read(slot))
		if saved_slot == slot and records[slot-1].is_empty(): saved_slot = 0
		_reset(error if not error.is_empty() else "已删除 %02d 号存档" % slot)
		return
	if saving and Slots.BuildMode.allows_panel():
		blocked = State.blocked(stage)
		if not blocked.is_empty():
			_reset(blocked)
			return
	var saved := saving and Slots.write(slot,State.capture(stage),shown)
	var write_error := Slots.last_error if saving and not saved and Slots.BuildMode.allows_panel() else ""
	var current := Slots.read(slot)
	_set_slot(slot-1,current)
	if saved:
		StruggleAssist.remember_chase(get_node_or_null("/root/ModPanel"),stage,slot,current,shown)
		saved_slot = slot
		_reset("已保存至 %02d" % slot)
		_saved_index = slot-1
		_saved = create_tween()
		_saved.tween_method(_saved_frame,1.0,0.0,.6)
	elif not write_error.is_empty():
		_reset(write_error)
	elif not Slots.same_revision(shown,current):
		_reset("存档已更新，请重新选择")
	elif saving:
		_reset("保存失败，请检查存档目录和可用空间")
	elif not Slots.load_run(get_tree(),StruggleAssist.for_load(get_node_or_null("/root/ModPanel"),slot,current)):
		_reset("读取失败")

func _reset(text: String) -> void:
	delete_mode.set_pressed_no_signal(false)
	delete_mode.text = "删除"
	deletion = {}
	message.text = text
	confirm.hide()
	back.text = "返回"
	var row := rows[pending-1]
	pending = 0
	for button in rows:
		if button.visible: button.modulate.a = 1.0
	_enable_rows()
	tabs[page].queue_redraw()
	if row.disabled: back.grab_focus()
	else: row.grab_focus()

func _back() -> void:
	if pending:
		_reset(blocked)
	elif delete_mode.button_pressed:
		delete_mode.button_pressed = false
	else:
		set_process_input(false)
		hide()
		closed.emit()
		queue_free()

func _set_pull(amount: float) -> void:
	_pull = amount
	for i in PAGE_SIZE: rows[page*PAGE_SIZE+i].queue_redraw()

func _gesture(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _tracking:
		var delta: Vector2 = event.position - _start
		if delta.length() >= 18: _swiped = true
		if _swiped: _set_pull(clampf(delta.x*.15,-18,18))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _snap: _snap.kill()
			if _pull: _set_pull(0.0)
			_tracking = grid.get_global_rect().has_point(event.position)
			_swiped = false
			_start = event.position
		elif _tracking:
			_tracking = false
			var delta: Vector2 = event.position - _start
			if delta.length() >= 18: _swiped = true
			if event.canceled: _swiped = true
			if not event.canceled and absf(delta.x) >= 60 and absf(delta.x) > absf(delta.y)*1.3:
				_show_page(wrapi(page - int(signf(delta.x)),0,PAGE_COUNT),-1,-int(signf(delta.x)))
			if _swiped:
				_snap = create_tween()
				_snap.tween_method(_set_pull,_pull,0.0,.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_clear_swipe.call_deferred()

func _clear_swipe() -> void:
	_swiped = false

func _input(event: InputEvent) -> void:
	if not pending: _gesture(event)
	var secondary: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if secondary or event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,JOY_BUTTON_START]):
		get_viewport().set_input_as_handled()
		_back()
		return
	if pending or _tracking or not event.is_pressed() or event.is_echo(): return
	var step := 0
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: step = -1
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: step = 1
	elif event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER: step = -1
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER: step = 1
	elif event is InputEventKey and event.keycode in [KEY_HOME,KEY_END]:
		_show_page(0 if event.keycode == KEY_HOME else PAGE_COUNT-1)
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventKey and event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		step = 1 if event.keycode==KEY_PAGEDOWN else -1
	elif event.is_action_pressed("ui_page_up"): step = -1
	elif event.is_action_pressed("ui_page_down"): step = 1
	if step:
		get_viewport().set_input_as_handled()
		if event is InputEventKey and event.ctrl_pressed and history.size()>1:
			var current := history.find(rows.find(get_viewport().gui_get_focus_owner() as Button))
			var next := posmod(current+step,history.size()) if current>=0 else (0 if step>0 else history.size()-1)
			_locate(history[next])
		else:
			_show_page(wrapi(page + step, 0, PAGE_COUNT),-1,step)
