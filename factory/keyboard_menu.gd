extends VBoxContainer

const Keys := preload("res://factory/key_bindings.gd")
const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Device := preload("res://factory/input_device.gd")

var tabs := {}
var buttons := {}
var caps := {}
var page := "移动"
var lookup := Button.new()
var _query := 0
var _match := 0
var listening: StringName = &""
var pending := {}
var status := Style.label("", 17, Style.Quiet)
var confirm := Button.new()
var cancel := Button.new()
var reset := Button.new()
var undo := Button.new()
var redo := Button.new()
var future: Array[Dictionary] = []
var history: Array[Dictionary] = []
var restores := {}
var rows := {}
var flashes := {}
var grid := GridContainer.new()
@onready var settings := get_node("/root/KeyboardBindings") as Keys

func _button(parent: Container, button: Button, caption: String, callback: Callable) -> void:
	button.text = caption
	button.custom_minimum_size = Vector2(90,45)
	Night.action(button)
	Device.bind_menu_accept(button)
	button.pressed.connect(callback)
	parent.add_child(button)

func _ready() -> void:
	lookup.text = "查按键"
	lookup.custom_minimum_size = Vector2(110,54)
	lookup.toggle_mode = true
	Night.action(lookup)
	Device.bind_menu_accept(lookup)
	lookup.pressed.connect(_lookup_mode)
	add_theme_constant_override("separation", 16)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	for group in Keys.Groups:
		var tab := Button.new()
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		_button(bar,tab,group,select_page.bind(group))
		tab.toggle_mode = true
		tab.add_theme_color_override("font_pressed_color", Night.Gold)
		tabs[group] = tab
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 8)
	grid.custom_minimum_size = Vector2(694, 6*53+5*8)
	add_child(grid)
	for action in Keys.labels:
		var button := Button.new()
		var row := HBoxContainer.new()
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(row)
		rows[action] = row
		_button(row,button,Keys.labels[action],listen.bind(action))
		var restore := Button.new()
		_button(row,restore,"",_restore_one.bind(action))
		restore.custom_minimum_size.x = 46
		restore.tooltip_text = tr("恢复「%s」 · %s") % [tr(Keys.labels[action]),tr(Keys.key_name(Keys.defaults[action]))]
		restore.accessibility_name = restore.tooltip_text
		restore.draw.connect(_draw_restore.bind(restore))
		restores[action] = restore
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46 if Keys.Groups["交互"].has(action) else 53
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.resized.connect(func():
			if button.size.x <= 134: return
			var points := Keys.fit_key(button.get_theme_font("font"),tr(button.text),button.size.x - 134,18)
			if button.get_theme_font_size("font_size") != points:
				button.add_theme_font_size_override("font_size",points)
		)
		var cap := Style.label("",17,Night.Gold)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cap.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(cap)
		cap.set_anchors_preset(PRESET_CENTER_RIGHT)
		cap.offset_left = -115
		cap.offset_right = -10
		cap.offset_top = -17
		cap.offset_bottom = 17
		cap.add_theme_stylebox_override("normal",Style.box(Night.Ink,Night.Rim,4,0,5))
		caps[action] = cap
		buttons[action] = button
	add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	add_child(foot)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(status)
	_button(foot,confirm,"交换",_accept)
	_button(foot,cancel,"取消",stop)
	_button(foot,undo,"撤销",_undo)
	undo.tooltip_text = tr("撤销上次改键 · Ctrl+Z")
	_button(foot,redo,"重做",_redo)
	redo.tooltip_text = tr("重做改键 · Ctrl+Y")
	_button(foot,reset,"恢复默认",_reset)
	select_page(page)

func select_page(group: String) -> void:
	if page != group: Style.reveal(grid)
	page = group
	grid.add_theme_constant_override("v_separation", 6 if group == "交互" else 8)
	for key in tabs:
		tabs[key].set_pressed_no_signal(key == group)
	for action in buttons:
		rows[action].visible = Keys.Groups[group].has(action)
	stop()

func _refresh(message: String = "") -> void:
	for group in tabs:
		var count := 0
		for id in Keys.Groups[group]:
			if id in buttons and Keys.bindings[id] != Keys.defaults[id]: count += 1
		tabs[group].text = group if count == 0 else "%s · %d" % [tr(group),count]
	for action in buttons:
		restores[action].visible = listening == &"" and pending.is_empty() and Keys.bindings[action] != Keys.defaults[action]
		var waiting: bool = listening == action or (pending.has(action) and pending[action] != Keys.bindings[action])
		var label := tr(Keys.key_name(Keys.bindings[action]))
		var cap: Label = caps[action]
		cap.text = label
		if waiting and pending.is_empty():
			cap.text = tr("请按键")
		elif waiting:
			var next := tr(Keys.key_name(pending[action]))
			cap.text = label + " → " + next
			if cap.get_theme_font("font").get_string_size(cap.text,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x > 94: cap.text = next
		cap.add_theme_font_size_override("font_size",Keys.fit_key(cap.get_theme_font("font"),cap.text,94,17))
		cap.add_theme_color_override("font_color",Style.Ink if waiting else (Night.Gold if Keys.bindings[action] == Keys.defaults[action] else Style.Mint))
		cap.add_theme_stylebox_override("normal",Style.box(Night.Gold if waiting else Night.Ink,Night.Gold if waiting else Night.Rim,4,0,5))
		buttons[action].accessibility_name = tr(Keys.labels[action]) + "　" + cap.text
	confirm.visible = not pending.is_empty()
	cancel.visible = listening != &"" or confirm.visible or lookup.button_pressed
	reset.visible = not cancel.visible
	undo.visible = reset.visible and not history.is_empty()
	redo.visible = reset.visible and not future.is_empty()
	reset.disabled = Keys.bindings == Keys.defaults
	status.text = message
	if message.is_empty():
		match page:
			"移动": status.text = "移动也支持方向键。防摔、挣扎和挂钩共用移动键。"
			"小游戏": status.text = "撬锁也支持回车和鼠标左键。"

func _lookup_mode() -> void:
	if not lookup.button_pressed:
		stop()
		return
	pending = {}
	listening = &""
	_query = 0
	_refresh("重复按键可切换同键操作。")

func _find_binding(code: int) -> void:
	var matches: Array[StringName] = []
	for action in Keys.bindings:
		if Keys.bindings[action] == code: matches.append(action)
	if not matches:
		status.text = tr(Keys.key_name(code)) + tr("　未分配")
		return
	_match = (_match+1)%matches.size() if code==_query else 0
	_query = code
	var action := matches[_match]
	for group in Keys.Groups:
		if Keys.Groups[group].has(action):
			select_page(group)
			break
	lookup.set_pressed_no_signal(true)
	var label: String = tr(Keys.key_name(code))+"　"+tr(Keys.labels[action])
	if matches.size()>1: label += "　%d / %d" % [_match+1,matches.size()]
	_refresh(label)
	buttons[action].grab_focus()
	_flash(action,Style.Mint)

func stop() -> void:
	lookup.set_pressed_no_signal(false)
	listening = &""
	pending = {}
	_refresh()

func listen(action: StringName) -> void:
	lookup.set_pressed_no_signal(false)
	pending = {}
	listening = action
	_refresh(tr("「%s」新按键　Esc 取消") % tr(Keys.labels[action]))

func _reset() -> void:
	listening = &""
	pending = Keys.defaults
	confirm.text = "恢复"
	_refresh("恢复默认按键？")
	cancel.grab_focus()

func _draw_restore(button: Button) -> void:
	var center := button.size * .5
	button.draw_arc(center,10,-PI*.72,PI*.96,30,Style.Mint,2,true)
	button.draw_polyline(PackedVector2Array([center+Vector2(-6,-14),center+Vector2(-7,-7),center+Vector2(0,-6)]),Style.Mint,2,true)

func _restore_one(action: StringName) -> void:
	listen(action)
	_propose(Keys.defaults[action])
	if listening and pending.is_empty(): buttons[action].grab_focus()

func _undo() -> void:
	_replay(history,future)

func _redo() -> void:
	_replay(future,history)

func _replay(source: Array[Dictionary], destination: Array[Dictionary]) -> void:
	if source.is_empty(): return
	var entry: Dictionary = source.pop_back()
	destination.append({"layout":Keys.bindings,"action":entry.action,"page":entry.page})
	select_page(entry.page)
	_commit(entry.layout,entry.action)

func _accept() -> void:
	future.clear()
	history.append({"layout":Keys.bindings,"action":listening,"page":page})
	if history.size() > 32: history.pop_front()
	_commit(pending,listening)

func _commit(layout: Dictionary, action: StringName) -> void:
	var previous := Keys.bindings
	var saved := settings.save_layout(layout)
	stop()
	for id in Keys.Groups[page]:
		if previous[id] != Keys.bindings[id]: _flash(id,Style.Mint)
	if not saved: status.text = "改键已生效，保存失败。"
	if action != &"": buttons[action].grab_focus()
	else: tabs[page].grab_focus()

func _flash(action: StringName, color: Color) -> void:
	if flashes.has(action): flashes[action].kill()
	var cap: Label = caps[action]
	var skin := cap.get_theme_stylebox("normal") as StyleBoxFlat
	var base := Night.Gold if listening == action else Night.Ink
	skin.bg_color = base.lerp(color,.55)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	flashes[action] = tween
	tween.tween_property(skin,"bg_color",base,.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func handle(event: InputEvent) -> bool:
	if not cancel.visible:
		var step := 0
		if event is InputEventKey and event.pressed:
			if event.is_command_or_control_pressed() and event.keycode in [KEY_Z,KEY_Y]:
				if not event.echo:
					if event.keycode==KEY_Y or event.shift_pressed: _redo()
					else: _undo()
				return true
			if event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
				step = 1 if event.keycode==KEY_PAGEDOWN else -1
		elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			step = 1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and get_global_rect().has_point(event.position):
			step = 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if step:
			var groups := Keys.Groups.keys()
			select_page(groups[posmod(groups.find(page)+step,groups.size())])
			tabs[page].grab_focus()
			return true
		return false
	var secondary: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if secondary or event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		var origin: Button = lookup if lookup.button_pressed else buttons.get(listening,reset)
		stop()
		origin.grab_focus()
		return true
	if not pending.is_empty(): return false
	if event is InputEventMouseButton and -event.button_index in Keys.MarkerButtons:
		if not lookup.button_pressed and listening != &"map_marker": return false
		if event.pressed:
			if lookup.button_pressed: _find_binding(-event.button_index)
			else: _propose(-event.button_index)
		return true
	if not event is InputEventKey: return false
	if not event.pressed or event.echo: return true
	var code := Keys.code_of(event)
	if lookup.button_pressed:
		_find_binding(code)
		return true
	if not Keys.allowed(code) or event.alt_pressed or event.is_command_or_control_pressed() or event.meta_pressed:
		_flash(listening,Color("#ff817d"))
		status.text = "该按键不可用"
		return true
	_propose(code)
	return true

func _propose(code: int) -> void:
	if code == Keys.bindings[listening]:
		stop()
		return
	var other := Keys.conflict(Keys.bindings, listening, code)
	if other != &"" and (Keys.bindings[listening] == KEY_NONE or Keys.bindings[listening] in Keys.MarkerButtons):
		_flash(listening,Color("#ff817d"))
		status.text = tr("该键已用于「%s」") % tr(Keys.labels[other])
		return
	var proposal := Keys.bindings.duplicate()
	proposal[listening] = code
	if other != &"": proposal[other] = Keys.bindings[listening]
	if not Keys.valid(proposal):
		_flash(listening,Color("#ff817d"))
		status.text = "该键用于地图操作" if proposal[&"map"] in Keys.MapCommands or proposal[&"map_marker"] in Keys.MapCommands else "换键后仍有冲突"
		return
	pending = proposal
	if other == &"":
		_accept()
	else:
		confirm.text = "交换"
		var source := tr(Keys.labels[other])
		for group in Keys.Groups:
			if group != page and Keys.Groups[group].has(other):
				source = tr(group) + " · " + source
		_refresh("%s　%s ↔ %s" % [tr(Keys.key_name(code)),source,tr(Keys.labels[listening])])
		cancel.grab_focus()
